// VST hosting for the Jam instrument input. The plug-in's control and editor
// lifecycle stays on AppKit's thread. The HAL callback only delivers MIDI and audio.
#import <AppKit/AppKit.h>
#import <AudioToolbox/AUCocoaUIView.h>
#import <AudioToolbox/AudioUnitProperties.h>
#include "stem_plugins.h"

#include <pluginterfaces/base/ibstream.h>
#include <pluginterfaces/gui/iplugview.h>
#include <pluginterfaces/vst/ivstaudioprocessor.h>
#include <pluginterfaces/vst/ivsteditcontroller.h>
#include <pluginterfaces/vst/ivstevents.h>
#include <pluginterfaces/vst/ivsthostapplication.h>
#include <pluginterfaces/vst/ivstparameterchanges.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <bitset>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>
#include <memory>
#include <mutex>
#include <vector>

struct SMVST {
    virtual ~SMVST() = default;
    virtual void process(const uint32_t*, int, float*, float*, int) = 0;
    virtual NSView* editorView() = 0;
    virtual void removeEditor() = 0;
};

namespace {
using namespace Steinberg;
using namespace Steinberg::Vst;

constexpr int maxFrames = 4096;
constexpr int maxChannels = 64;
constexpr int maxNotes = 256;

struct InstrumentError {
    const char* message;
};

void check(tresult result, const char* message) {
    if (result != kResultOk) throw InstrumentError{message};
}

bool equalID(const char* lhs, const char* rhs) { return std::memcmp(lhs, rhs, sizeof(TUID)) == 0; }

template <class Interface>
struct Release {
    void operator()(Interface* instance) const { if (instance) instance->release(); }
};

template <class Interface>
using Ref = std::unique_ptr<Interface, Release<Interface>>;

template <class Interface, class From>
Ref<Interface> query(From* instance, const TUID iid) {
    Interface* value = nullptr;
    if (instance && instance->queryInterface(iid, reinterpret_cast<void**>(&value)) == kResultOk)
        return Ref<Interface>(value);
    return {};
}

template <class Interface>
Ref<Interface> instantiate(IPluginFactory* factory, const char* cid, const TUID iid) {
    Interface* value = nullptr;
    if (factory->createInstance(cid, iid, reinterpret_cast<void**>(&value)) == kResultOk)
        return Ref<Interface>(value);
    return {};
}

#define HOST_REF(Interface) \
    tresult PLUGIN_API queryInterface(const TUID iid, void** object) override { \
        if (!object) return kInvalidArgument; \
        *object = nullptr; \
        if (!equalID(iid, Interface##_iid) && !equalID(iid, FUnknown_iid)) return kNoInterface; \
        *object = static_cast<Interface*>(this); \
        return kResultOk; \
    } \
    uint32 PLUGIN_API addRef() override { return 1; } \
    uint32 PLUGIN_API release() override { return 1; }

// The modules can register Objective-C classes, so keep loaded code available
// until process exit even when its last instrument instance is disposed.
struct BundleModule {
    void* binary;
    CFBundleRef bundle;
};

BundleModule loadBundle(NSString* path) {
    NSString* executable = [NSBundle bundleWithPath:path].executablePath;
    if (!executable) throw InstrumentError{"Plug-in executable is missing."};
    void* binary = dlopen(executable.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
    if (!binary) throw InstrumentError{"The plug-in could not load on Apple Silicon."};
    CFBundleRef bundle = CFBundleCreate(nullptr, (__bridge CFURLRef)[NSURL fileURLWithPath:path isDirectory:YES]);
    if (!bundle) {
        dlclose(binary);
        throw InstrumentError{"Invalid plug-in bundle."};
    }
    return {binary, bundle};
}

IPluginFactory* loadFactory(NSString* path) {
    static NSMutableDictionary<NSString*, NSValue*>* factories = [NSMutableDictionary new];
    if (NSValue* existing = factories[path]) return static_cast<IPluginFactory*>(existing.pointerValue);
    BundleModule module = loadBundle(path);
    auto entry = reinterpret_cast<bool (*)(CFBundleRef)>(dlsym(module.binary, "bundleEntry"));
    auto factory = reinterpret_cast<IPluginFactory* (*)()>(dlsym(module.binary, "GetPluginFactory"));
    if (!factory || (entry && !entry(module.bundle))) {
        CFRelease(module.bundle);
        dlclose(module.binary);
        throw InstrumentError{"VST3 module initialization failed."};
    }
    IPluginFactory* result = factory();
    if (!result) throw InstrumentError{"VST3 factory is missing."};
    factories[path] = [NSValue valueWithPointer:result];
    return result;
}

std::string classID(const TUID cid) {
    char value[33]{};
    for (int i = 0; i < 16; ++i) std::snprintf(value + i * 2, 3, "%02X", uint8_t(cid[i]));
    return value;
}

bool decodeID(const char* value, TUID& cid) {
    if (!value || std::strlen(value) != 32) return false;
    for (int i = 0; i < 16; ++i) {
        const auto digit = [](char c) {
            if (c >= '0' && c <= '9') return c - '0';
            if (c >= 'A' && c <= 'F') return c - 'A' + 10;
            return -1;
        };
        int hi = digit(value[2 * i]), lo = digit(value[2 * i + 1]);
        if (hi < 0 || lo < 0) return false;
        cid[i] = char((hi << 4) | lo);
    }
    return true;
}

struct MemoryStream : IBStream {
    HOST_REF(IBStream)
    std::vector<uint8_t> data;
    size_t position = 0;

    tresult PLUGIN_API read(void* dest, int32 count, int32* done) override {
        if (!dest || count < 0) return kInvalidArgument;
        size_t length = std::min(size_t(count), data.size() - position);
        if (length) std::memcpy(dest, data.data() + position, length);
        position += length;
        if (done) *done = int32(length);
        return length ? kResultOk : kResultFalse;
    }
    tresult PLUGIN_API write(void* src, int32 count, int32* done) override {
        if (!src || count < 0 || position + count > 32 * 1024 * 1024) return kInvalidArgument;
        data.resize(std::max(data.size(), position + count));
        if (count) std::memcpy(data.data() + position, src, count);
        position += count;
        if (done) *done = count;
        return kResultOk;
    }
    tresult PLUGIN_API seek(int64 offset, int32 mode, int64* result) override {
        const int64 base = mode == kIBSeekCur ? position : mode == kIBSeekEnd ? data.size() : 0;
        if (offset < -base || offset > int64(data.size()) - base) return kInvalidArgument;
        position = size_t(base + offset);
        if (result) *result = position;
        return kResultOk;
    }
    tresult PLUGIN_API tell(int64* result) override {
        if (!result) return kInvalidArgument;
        *result = position;
        return kResultOk;
    }
};

struct Events : IEventList {
    HOST_REF(IEventList)
    std::array<Event, 16 * 128 + maxNotes + 16> events{};
    int32 size = 0;

    int32 PLUGIN_API getEventCount() override { return size; }
    tresult PLUGIN_API getEvent(int32 index, Event& event) override {
        if (index < 0 || index >= size) return kInvalidArgument;
        event = events[index];
        return kResultOk;
    }
    tresult PLUGIN_API addEvent(Event& event) override {
        if (size >= int32(events.size())) return kOutOfMemory;
        events[size++] = event;
        return kResultOk;
    }
};

struct ParameterQueue : IParamValueQueue {
    HOST_REF(IParamValueQueue)
    ParamID id = kNoParamId;
    int32 offset = 0;
    ParamValue value = 0;
    bool ready = false;

    ParamID PLUGIN_API getParameterId() override { return id; }
    int32 PLUGIN_API getPointCount() override { return ready; }
    tresult PLUGIN_API getPoint(int32 index, int32& sample, ParamValue& point) override {
        if (index != 0 || !ready) return kInvalidArgument;
        sample = offset;
        point = value;
        return kResultOk;
    }
    tresult PLUGIN_API addPoint(int32 sample, ParamValue point, int32& index) override {
        offset = sample;
        value = point;
        ready = true;
        index = 0;
        return kResultOk;
    }
};

struct Changes : IParameterChanges {
    HOST_REF(IParameterChanges)
    std::array<ParameterQueue, 2048> queues{};
    int32 size = 0;

    int32 PLUGIN_API getParameterCount() override { return size; }
    IParamValueQueue* PLUGIN_API getParameterData(int32 index) override {
        return index >= 0 && index < size ? &queues[index] : nullptr;
    }
    IParamValueQueue* PLUGIN_API addParameterData(const ParamID& id, int32& index) override {
        for (index = 0; index < size; ++index)
            if (queues[index].id == id) return &queues[index];
        if (size >= int32(queues.size())) return nullptr;
        auto& queue = queues[size++];
        queue.id = id;
        queue.ready = false;
        return &queue;
    }
    void set(ParamID id, double value) {
        int32 index = 0;
        if (auto* queue = addParameterData(id, index)) queue->addPoint(0, value, index);
    }
};

struct VST3;
struct Host : IHostApplication, IComponentHandler, IPlugFrame {
    VST3* owner = nullptr;
    tresult PLUGIN_API queryInterface(const TUID iid, void** object) override {
        if (!object) return kInvalidArgument;
        *object = nullptr;
        if (equalID(iid, IHostApplication_iid) || equalID(iid, FUnknown_iid))
            *object = static_cast<IHostApplication*>(this);
        else if (equalID(iid, IComponentHandler_iid))
            *object = static_cast<IComponentHandler*>(this);
        else if (equalID(iid, IPlugFrame_iid))
            *object = static_cast<IPlugFrame*>(this);
        return *object ? kResultOk : kNoInterface;
    }
    uint32 PLUGIN_API addRef() override { return 1; }
    uint32 PLUGIN_API release() override { return 1; }
    tresult PLUGIN_API getName(String128 name) override {
        constexpr char16_t text[] = u"Stem Mixer";
        std::copy(std::begin(text), std::end(text), name);
        return kResultOk;
    }
    tresult PLUGIN_API createInstance(TUID, TUID, void** object) override {
        if (!object) return kInvalidArgument;
        *object = nullptr;
        return kNoInterface;
    }
    tresult PLUGIN_API beginEdit(ParamID) override { return kResultOk; }
    tresult PLUGIN_API performEdit(ParamID id, ParamValue value) override;
    tresult PLUGIN_API endEdit(ParamID) override { return kResultOk; }
    tresult PLUGIN_API restartComponent(int32 flags) override {
        return flags & ~(kParamValuesChanged | kParamTitlesChanged | kLatencyChanged) ? kNotImplemented : kResultOk;
    }
    tresult PLUGIN_API resizeView(IPlugView* view, ViewRect* rect) override;
};

struct AudioBusses {
    std::vector<AudioBusBuffers> buses;
    std::vector<std::array<float, maxFrames>> audio;
    std::vector<float*> channels;
    int main = -1;

    void prepare(IComponent* component, BusDirection direction) {
        const int count = component->getBusCount(kAudio, direction);
        if (count < 0 || count > 32) throw InstrumentError{"Unsupported VST3 bus layout."};
        buses.resize(count);
        int total = 0;
        for (int i = 0; i < count; ++i) {
            BusInfo info{};
            check(component->getBusInfo(kAudio, direction, i, info), "Invalid VST3 audio bus.");
            if (info.channelCount < 0 || info.channelCount > maxChannels - total)
                throw InstrumentError{"Unsupported VST3 channel layout."};
            const bool primary = direction == kOutput && main < 0 && info.busType == kMain && info.channelCount > 0;
            if (primary) {
                check(component->activateBus(kAudio, direction, i, true), "VST3 output could not be activated.");
                main = i;
            } else {
                component->activateBus(kAudio, direction, i, false);
            }
            buses[i].numChannels = info.channelCount;
            total += info.channelCount;
        }
        audio.resize(total);
        channels.resize(total);
        for (int i = 0; i < total; ++i) channels[i] = audio[i].data();
        int offset = 0;
        for (auto& bus : buses) {
            bus.channelBuffers32 = bus.numChannels ? channels.data() + offset : nullptr;
            offset += bus.numChannels;
        }
    }
};

struct VST3 : SMVST {
    Host host;
    const double rate;
    Ref<IComponent> component;
    Ref<IAudioProcessor> processor;
    Ref<IEditController> controller;
    Ref<IConnectionPoint> componentConnection;
    Ref<IConnectionPoint> controllerConnection;
    bool componentInitialized = false;
    bool controllerInitialized = false;
    bool active = false;
    bool processing = false;
    Ref<IPlugView> view;
    NSView* container = nil;
    AudioBusses inputs, outputs;
    std::array<std::array<ParamID, 130>, 16> midiMap;
    std::array<std::bitset<128>, 16> held{};
    Events incoming, outgoing;
    Changes edits, inputChanges, outputChanges;
    std::mutex editMutex;
    int64 position = 0;

    explicit VST3(double sampleRate) : rate(sampleRate) { host.owner = this; }

    void open(IPluginFactory* factory, const TUID id) {
        component = instantiate<IComponent>(factory, id, IComponent_iid);
        if (!component) throw InstrumentError{"VST3 class could not be created."};
        check(component->initialize(static_cast<IHostApplication*>(&host)), "VST3 could not initialize.");
        componentInitialized = true;
        processor = query<IAudioProcessor>(component.get(), IAudioProcessor_iid);
        if (!processor || component->getBusCount(kEvent, kInput) <= 0)
            throw InstrumentError{"The VST3 class has no MIDI instrument input."};

        controller = query<IEditController>(component.get(), IEditController_iid);
        if (!controller) {
            TUID controllerID{};
            if (component->getControllerClassId(controllerID) == kResultOk)
                controller = instantiate<IEditController>(factory, controllerID, IEditController_iid);
            if (controller) {
                check(controller->initialize(static_cast<IHostApplication*>(&host)), "VST3 editor could not initialize.");
                controllerInitialized = true;
            }
        }

        if (controller) {
            if (controllerInitialized) {
                componentConnection = query<IConnectionPoint>(component.get(), IConnectionPoint_iid);
                controllerConnection = query<IConnectionPoint>(controller.get(), IConnectionPoint_iid);
                if (componentConnection && controllerConnection) {
                    componentConnection->connect(controllerConnection.get());
                    controllerConnection->connect(componentConnection.get());
                }
            }
            controller->setComponentHandler(&host);
            MemoryStream state;
            if (component->getState(&state) == kResultOk) {
                state.position = 0;
                controller->setComponentState(&state);
            }
        }

        inputs.prepare(component.get(), kInput);
        outputs.prepare(component.get(), kOutput);
        if (outputs.main < 0) throw InstrumentError{"VST3 has no main audio output."};
        check(component->activateBus(kEvent, kInput, 0, true), "VST3 MIDI input could not be activated.");
        for (auto& ch : midiMap) ch.fill(kNoParamId);
        if (auto mapping = query<IMidiMapping>(controller.get(), IMidiMapping_iid)) {
            for (int16 ch = 0; ch < 16; ++ch) for (int16 cc = 0; cc < 130; ++cc) {
                ParamID id = kNoParamId;
                if (mapping->getMidiControllerAssignment(0, ch, cc, id) == kResultOk) midiMap[ch][cc] = id;
            }
        }
        check(processor->canProcessSampleSize(kSample32), "VST3 requires unsupported audio precision.");
        ProcessSetup setup{kRealtime, kSample32, maxFrames, rate};
        check(processor->setupProcessing(setup), "VST3 rejected the output sample rate.");
        check(component->setActive(true), "VST3 activation failed.");
        active = true;
    }

    ~VST3() override {
        removeEditor();
        if (processing) processor->setProcessing(false);
        if (active) component->setActive(false);
        if (controller) controller->setComponentHandler(nullptr);
        if (componentConnection && controllerConnection) {
            componentConnection->disconnect(controllerConnection.get());
            controllerConnection->disconnect(componentConnection.get());
        }
        componentConnection.reset();
        controllerConnection.reset();
        if (controllerInitialized) controller->terminate();
        controller.reset();
        processor.reset();
        if (componentInitialized) component->terminate();
    }

    void deliver(uint32_t word) {
        const int16 ch = (word >> 16) & 15;
        const int16 a = (word >> 8) & 127, b = word & 127;
        const auto status = (word >> 16) & 0xf0;
        Event event{};
        event.flags = Event::kIsLive;
        switch (status) {
        case 0x90:
            if (b) {
                event.type = Event::kNoteOnEvent;
                event.noteOn = {ch, a, 0, b / 127.f, 0, -1};
                incoming.addEvent(event);
                held[ch].set(a);
                break;
            }
            [[fallthrough]];
        case 0x80:
            event.type = Event::kNoteOffEvent;
            event.noteOff = {ch, a, b / 127.f, -1, 0};
            incoming.addEvent(event);
            held[ch].reset(a);
            break;
        case 0xa0:
            event.type = Event::kPolyPressureEvent;
            event.polyPressure = {ch, a, b / 127.f, -1};
            incoming.addEvent(event);
            break;
        case 0xb0:
            if (a == 120 || a == 123) {
                for (int16 note = 0; note < 128; ++note)
                    if (held[ch].test(note)) deliver((uint32_t(0x80 | ch) << 16) | (uint32_t(note) << 8));
                if (midiMap[ch][64] != kNoParamId) inputChanges.set(midiMap[ch][64], 0);
            }
            if (midiMap[ch][a] != kNoParamId) inputChanges.set(midiMap[ch][a], b / 127.0);
            break;
        case 0xd0:
            if (midiMap[ch][128] != kNoParamId) inputChanges.set(midiMap[ch][128], a / 127.0);
            break;
        case 0xe0:
            if (midiMap[ch][129] != kNoParamId) inputChanges.set(midiMap[ch][129], (a + 128 * b) / 16383.0);
            break;
        }
    }

    void process(const uint32_t* midi, int count, float* left, float* right, int frames) override {
        if (!processing) {
            processing = processor->setProcessing(true) == kResultOk;
            if (!processing) return;
        }
        incoming.size = outgoing.size = inputChanges.size = outputChanges.size = 0;
        if (editMutex.try_lock()) {
            for (int i = 0; i < edits.size; ++i) inputChanges.set(edits.queues[i].id, edits.queues[i].value);
            edits.size = 0;
            editMutex.unlock();
        }
        for (int i = 0; i < count; ++i) deliver(midi[i]);
        for (auto& bus : inputs.buses)
            bus.silenceFlags = bus.numChannels < 64 ? (uint64(1) << bus.numChannels) - 1 : ~uint64(0);
        for (auto& bus : outputs.buses) bus.silenceFlags = 0;
        for (auto& channel : outputs.audio) std::fill_n(channel.data(), frames, 0.f);
        ProcessContext context{};
        context.sampleRate = rate;
        context.projectTimeSamples = context.continousTimeSamples = position;
        context.state = ProcessContext::kContTimeValid;
        position += frames;
        ProcessData data{};
        data.processMode = kRealtime;
        data.symbolicSampleSize = kSample32;
        data.numSamples = frames;
        data.numInputs = int32(inputs.buses.size());
        data.numOutputs = int32(outputs.buses.size());
        data.inputs = inputs.buses.data();
        data.outputs = outputs.buses.data();
        data.inputParameterChanges = &inputChanges;
        data.outputParameterChanges = &outputChanges;
        data.inputEvents = &incoming;
        data.outputEvents = &outgoing;
        data.processContext = &context;
        if (processor->process(data) != kResultOk) return;
        const auto& bus = outputs.buses[outputs.main];
        std::copy_n(bus.channelBuffers32[0], frames, left);
        std::copy_n(bus.channelBuffers32[bus.numChannels > 1 ? 1 : 0], frames, right);
    }

    NSView* editorView() override {
        if (container) return container;
        if (!controller) return nil;
        view.reset(controller->createView(ViewType::kEditor));
        if (!view || view->isPlatformTypeSupported(kPlatformTypeNSView) != kResultOk) {
            view.reset();
            return nil;
        }
        ViewRect rect{};
        if (view->getSize(&rect) != kResultOk || rect.getWidth() < 1 || rect.getHeight() < 1) {
            view.reset();
            return nil;
        }
        container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, rect.getWidth(), rect.getHeight())];
        view->setFrame(&host);
        if (view->attached((__bridge void*)container, kPlatformTypeNSView) != kResultOk) {
            view->setFrame(nullptr);
            view.reset();
            container = nil;
        }
        return container;
    }

    void removeEditor() override {
        if (view) {
            view->removed();
            view->setFrame(nullptr);
            view.reset();
        }
        container = nil;
    }
};

tresult Host::performEdit(ParamID id, ParamValue value) {
    if (!std::isfinite(value)) return kInvalidArgument;
    std::lock_guard lock(owner->editMutex);
    owner->edits.set(id, std::clamp(value, 0.0, 1.0));
    return kResultOk;
}

tresult Host::resizeView(IPlugView* plugView, ViewRect* rect) {
    if (![NSThread isMainThread] || !rect || !owner->container || plugView != owner->view.get() ||
        rect->getWidth() <= 0 || rect->getHeight() <= 0) return kInvalidArgument;
    NSSize size = NSMakeSize(rect->getWidth(), rect->getHeight());
    if (owner->container.window) [owner->container.window setContentSize:size];
    [owner->container setFrameSize:size];
    return plugView->onSize(rect);
}

bool isVST3Instrument(IPluginFactory* factory, const PClassInfo& info, int32 index) {
    if (std::strcmp(info.category, kVstAudioEffectClass) != 0) return false;
    if (auto factory2 = query<IPluginFactory2>(factory, IPluginFactory2_iid)) {
        PClassInfo2 meta{};
        if (factory2->getClassInfo2(index, &meta) == kResultOk && meta.subCategories[0]) {
            const std::string categories(meta.subCategories, strnlen(meta.subCategories, sizeof(meta.subCategories)));
            return categories.find("Instrument") != std::string::npos || categories.find("Synth") != std::string::npos;
        }
    }
    Host host;
    auto component = instantiate<IComponent>(factory, info.cid, IComponent_iid);
    if (!component || component->initialize(static_cast<IHostApplication*>(&host)) != kResultOk) return false;
    const bool instrument = component->getBusCount(kEvent, kInput) > 0 &&
                            component->getBusCount(kAudio, kInput) == 0 &&
                            component->getBusCount(kAudio, kOutput) > 0;
    component->terminate();
    return instrument;
}

// Minimal 64-bit VST 2.4 ABI for native .vst instruments. No legacy SDK is
// needed. Only the operations used by a MIDI instrument host are declared.
namespace Legacy {
struct Effect;
using Dispatch = intptr_t (*)(Effect*, int32_t, int32_t, intptr_t, void*, float);
using Process = void (*)(Effect*, float**, float**, int32_t);
struct Effect {
    int32_t magic;
    Dispatch dispatch;
    Process accumulating;
    void (*setParameter)(Effect*, int32_t, float);
    float (*getParameter)(Effect*, int32_t);
    int32_t programs, parameters, inputs, outputs, flags;
    void* reserved;
    void* hostData;
    int32_t delay, qualityOff, qualityOn;
    float ioRatio;
    void* object;
    void* user;
    int32_t uniqueID, version;
    Process replacing;
};
static_assert(offsetof(Effect, replacing) == 120);

struct Note {
    int32_t type = 1, size = 32, offset = 0, flags = 1;
    int32_t length = 0, position = 0;
    uint8_t bytes[4]{};
    int8_t detune = 0, releaseVelocity = 0, reserved[2]{};
};
static_assert(sizeof(Note) == 32);

struct NoteList {
    int32_t count = 0;
    intptr_t reserved = 0;
    std::array<Note*, maxNotes> events{};
};

struct Rect { int16_t top, left, bottom, right; };
struct Time {
    double samplePosition, rate, nanoseconds, ppq, tempo, bar, loopStart, loopEnd;
    int32_t numerator, denominator, smpteOffset, smpteFrameRate, nextClock, flags;
};

enum PluginCommand {
    Open = 0, Close = 1, SetRate = 10, SetBlockSize = 11, MainsChanged = 12,
    EditorRect = 13, EditorOpen = 14, EditorClose = 15, EditorIdle = 19, ProcessEvents = 25,
    Category = 35, Name = 45, Start = 71, Stop = 72
};
enum HostCommand {
    Version = 1, GetTime = 7, SizeWindow = 15, GetRate = 16, GetBlockSize = 17,
    ProcessLevel = 23, Vendor = 32, Product = 33, VendorVersion = 34, Capability = 37
};

struct VST2 : SMVST {
    Effect* effect = nullptr;
    const double rate;
    bool active = false;
    std::atomic<int64_t> position{0};
    std::vector<std::array<float, maxFrames>> audio;
    std::vector<float*> inputs, outputs;
    std::array<Note, maxNotes> notes;
    NoteList noteList;
    NSView* container = nil;
    NSTimer* editorTimer = nil;

    explicit VST2(double sampleRate) : rate(sampleRate) {
        for (int i = 0; i < maxNotes; ++i) noteList.events[i] = &notes[i];
    }

    void open(NSString* path) {
        using Main = Effect* (*)(Dispatch);
        static NSMutableDictionary<NSString*, NSValue*>* entries = [NSMutableDictionary new];
        auto entry = reinterpret_cast<Main>(entries[path].pointerValue);
        if (!entry) {
            const auto module = loadBundle(path);
            entry = reinterpret_cast<Main>(dlsym(module.binary, "VSTPluginMain"));
            CFRelease(module.bundle);
            if (!entry) {
                dlclose(module.binary);
                throw InstrumentError{"Legacy VST entry point is missing."};
            }
            entries[path] = [NSValue valueWithPointer:reinterpret_cast<void*>(entry)];
        }

        auto* candidate = entry(hostCallback);
        if (!candidate || candidate->magic != 0x56737450 || !candidate->dispatch)
            throw InstrumentError{"Invalid legacy VST instrument."};
        effect = candidate;
        effect->hostData = this;
        call(Open);
        if (effect->outputs < 1 || effect->outputs > maxChannels ||
            effect->inputs < 0 || effect->inputs > maxChannels ||
            !effect->replacing || (!(effect->flags & (1 << 8)) && call(Category) != 2))
            throw InstrumentError{"The legacy VST is not a supported instrument."};
    }

    void activate() {
        inputs.resize(effect->inputs);
        outputs.resize(effect->outputs);
        audio.resize(inputs.size() + outputs.size());
        for (size_t i = 0; i < inputs.size(); ++i) inputs[i] = audio[i].data();
        for (size_t i = 0; i < outputs.size(); ++i) outputs[i] = audio[inputs.size() + i].data();
        call(SetRate, 0, 0, nullptr, float(rate));
        call(SetBlockSize, 0, maxFrames);
        call(MainsChanged, 0, 1);
        call(Start);
        active = true;
    }

    ~VST2() override {
        removeEditor();
        if (!effect) return;
        if (active) {
            call(Stop);
            call(MainsChanged, 0, 0);
        }
        call(Close);
    }

    intptr_t call(int opcode, int index = 0, intptr_t value = 0, void* ptr = nullptr, float option = 0) const {
        return effect->dispatch(effect, opcode, index, value, ptr, option);
    }

    static intptr_t hostCallback(Effect* effect, int32_t command, int32_t index, intptr_t value, void* ptr, float) {
        auto* host = effect ? static_cast<VST2*>(effect->hostData) : nullptr;
        switch (command) {
        case Version: return 2400;
        case GetRate: return intptr_t(host ? host->rate : 48000);
        case GetBlockSize: return maxFrames;
        case VendorVersion: return 1;
        case ProcessLevel: return [NSThread isMainThread] ? 1 : 2;
        case Vendor:
        case Product:
            if (!ptr) return 0;
            std::strcpy(static_cast<char*>(ptr), "Stem Mixer");
            return 1;
        case Capability:
            if (!ptr) return 0;
            for (const char* capability : {"sendVstEvents", "sendVstMidiEvent", "sendVstTimeInfo", "sizeWindow"})
                if (std::strcmp(static_cast<const char*>(ptr), capability) == 0) return 1;
            return 0;
        case GetTime: {
            static thread_local Time time{};
            const double sampleRate = host ? host->rate : 48000;
            const auto samplePosition = host ? host->position.load(std::memory_order_relaxed) : 0;
            time = {double(samplePosition), sampleRate, 0, 2 * samplePosition / sampleRate, 120, 0, 0, 0,
                    4, 4, 0, 0, 0, (1 << 9) | (1 << 10) | (1 << 13)};
            return reinterpret_cast<intptr_t>(&time);
        }
        case SizeWindow:
            if (!host || !host->container || ![NSThread isMainThread] || index <= 0 || value <= 0) return 0;
            [host->container.window setContentSize:NSMakeSize(index, value)];
            [host->container setFrameSize:NSMakeSize(index, value)];
            return 1;
        default: return 0;
        }
    }

    void process(const uint32_t* midi, int count, float* left, float* right, int frames) override {
        noteList.count = count;
        for (int i = 0; i < count; ++i) {
            notes[i].bytes[0] = (midi[i] >> 16) & 255;
            notes[i].bytes[1] = (midi[i] >> 8) & 127;
            notes[i].bytes[2] = midi[i] & 127;
        }
        if (count) call(ProcessEvents, 0, 0, &noteList);
        for (auto& channel : audio) std::fill_n(channel.data(), frames, 0.f);
        effect->replacing(effect, inputs.data(), outputs.data(), frames);
        position.fetch_add(frames, std::memory_order_relaxed);
        std::copy_n(outputs[0], frames, left);
        std::copy_n(outputs[outputs.size() > 1 ? 1 : 0], frames, right);
    }

    NSView* editorView() override {
        if (container) return container;
        if (!(effect->flags & 1)) return nil;
        Rect* rect = nullptr;
        call(EditorRect, 0, 0, &rect);
        const int width = rect ? std::max(1, rect->right - rect->left) : 640;
        const int height = rect ? std::max(1, rect->bottom - rect->top) : 400;
        container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
        call(EditorOpen, 0, 0, (__bridge void*)container);
        // Cocoa plug-ins may only return their size after the editor attaches.
        call(EditorRect, 0, 0, &rect);
        if (rect && rect->right > rect->left && rect->bottom > rect->top)
            [container setFrameSize:NSMakeSize(rect->right - rect->left, rect->bottom - rect->top)];
        if (!container.subviews.count && !rect) {
            removeEditor();
            return nil;
        }
        auto* plugin = this;
        editorTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer*) {
            plugin->call(EditorIdle);
        }];
        return container;
    }

    void removeEditor() override {
        if (!container) return;
        [editorTimer invalidate];
        editorTimer = nil;
        call(EditorClose);
        container = nil;
    }
};
} // namespace Legacy
} // namespace

SMVST* sm_vst_open(const char* path, const char* id, double rate, char* error, int errorSize) {
    try {
        NSString* bundlePath = [NSString stringWithUTF8String:path];
        if ([bundlePath.pathExtension.lowercaseString isEqualToString:@"vst"]) {
            auto plugin = std::make_unique<Legacy::VST2>(rate);
            plugin->open(bundlePath);
            plugin->activate();
            return plugin.release();
        }
        TUID uid{};
        if (!decodeID(id, uid)) throw InstrumentError{"Invalid VST3 instrument identity."};
        auto plugin = std::make_unique<VST3>(rate);
        plugin->open(loadFactory(bundlePath), uid);
        return plugin.release();
    } catch (const InstrumentError& failure) {
        if (error && errorSize > 0) std::snprintf(error, errorSize, "%s", failure.message);
    } catch (...) {
        if (error && errorSize > 0) std::snprintf(error, errorSize, "Could not initialize the instrument.");
    }
    return nullptr;
}

void sm_vst_close(SMVST* plugin) { delete plugin; }

void sm_vst_process(SMVST* plugin, const uint32_t* midi, int count, float* left, float* right, int frames) {
    if (!plugin || frames < 1 || frames > maxFrames) return;
    std::fill_n(left, frames, 0.f);
    std::fill_n(right, frames, 0.f);
    plugin->process(midi, std::clamp(count, 0, maxNotes), left, right, frames);
}

void* sm_vst_editor_view(SMVST* plugin) { return (__bridge void*)plugin->editorView(); }
void sm_vst_remove_editor(SMVST* plugin) { if (plugin) plugin->removeEditor(); }

void* sm_au_editor_view(void* audioUnit) {
    auto unit = static_cast<AudioUnit>(audioUnit);
    UInt32 size = 0;
    if (AudioUnitGetPropertyInfo(unit, kAudioUnitProperty_CocoaUI, kAudioUnitScope_Global, 0, &size, nullptr) != noErr ||
        size < sizeof(AudioUnitCocoaViewInfo)) return nullptr;
    std::unique_ptr<void, decltype(&std::free)> storage(std::malloc(size), &std::free);
    if (!storage || AudioUnitGetProperty(unit, kAudioUnitProperty_CocoaUI, kAudioUnitScope_Global, 0, storage.get(), &size) != noErr ||
        size < sizeof(AudioUnitCocoaViewInfo)) return nullptr;

    auto* info = static_cast<AudioUnitCocoaViewInfo*>(storage.get());
    NSURL* url = CFBridgingRelease(info->mCocoaAUViewBundleLocation);
    const size_t count = (size - offsetof(AudioUnitCocoaViewInfo, mCocoaAUViewClass)) / sizeof(CFStringRef);
    const auto* classNames = reinterpret_cast<const CFStringRef*>(
        static_cast<const char*>(storage.get()) + offsetof(AudioUnitCocoaViewInfo, mCocoaAUViewClass));
    NSBundle* bundle = url ? [NSBundle bundleWithURL:url] : nil;
    NSView* view = nil;
    for (size_t i = 0; i < count; ++i) {
        NSString* name = CFBridgingRelease(classNames[i]);
        if (view || !name) continue;
        id<AUCocoaUIBase> factory = [[bundle classNamed:name] new];
        if ([(id)factory respondsToSelector:@selector(uiViewForAudioUnit:withSize:)])
            view = [factory uiViewForAudioUnit:unit withSize:NSMakeSize(640, 400)];
    }
    return (__bridge_retained void*)view;
}

int sm_vst_probe(const char* path, const char* resultPath) {
    @try {
        NSMutableArray* classes = [NSMutableArray new];
        NSString* bundlePath = [NSString stringWithUTF8String:path];
        try {
            if ([bundlePath.pathExtension.lowercaseString isEqualToString:@"vst"]) {
                Legacy::VST2 plugin(48000);
                plugin.open(bundlePath);
                char name[256]{};
                plugin.call(Legacy::Name, 0, 0, name);
                NSString* title = [NSString stringWithUTF8String:name];
                [classes addObject:@{@"id": @"legacy", @"name": title.length ? title : bundlePath.lastPathComponent.stringByDeletingPathExtension}];
            } else {
                auto* factory = loadFactory(bundlePath);
                const int32 count = std::clamp(factory->countClasses(), 0, 4096);
                for (int32 i = 0; i < count; ++i) {
                    PClassInfo info{};
                    if (factory->getClassInfo(i, &info) != kResultOk || !isVST3Instrument(factory, info, i)) continue;
                    info.name[sizeof(info.name) - 1] = '\0';
                    NSString* title = [NSString stringWithUTF8String:info.name];
                    if (!title.length) continue;
                    [classes addObject:@{@"id": [NSString stringWithUTF8String:classID(info.cid).c_str()], @"name": title}];
                }
            }
        } catch (...) {
            return 3;
        }
        NSData* json = [NSJSONSerialization dataWithJSONObject:classes options:0 error:nil];
        return [json writeToFile:[NSString stringWithUTF8String:resultPath] atomically:YES] ? 0 : 4;
    } @catch (NSException*) {
        return 5;
    }
}
