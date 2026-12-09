#include <windows.h>
#include <audioclient.h>
#include <mmdeviceapi.h>
#include <objidl.h>
#include <propidl.h>

#include <algorithm>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <memory>
#include <new>

#include "feedback_canceller.h"
#include "srf_stream.h"
#include "synth_drums.h"

#define API extern "C" __declspec(dllexport)

API sm_drums* sep_drums_open(double rate) { return sm_drums_open(rate); }
API void sep_drums_close(sm_drums* kit) { sm_drums_close(kit); }
API void sep_drums_render(sm_drums* kit, const uint32_t* events, int count, float* left, float* right, int frames) {
    sm_drums_render(kit, events, count, left, right, frames);
}

API sm_afc* sep_afc_open(int rate, int stereo) { return sm_afc_open(rate, stereo); }

API void sep_afc_close(sm_afc* afc) { sm_afc_close(afc); }

API float sep_afc_mix(sm_afc* afc, const float* mic, int mic_frames, float* mix,
                      int frames, float* gain, float target) {
    // An explicitly selected WASAPI input channel is duplicated to stereo.
    return sm_afc_mix(afc, mic, mic_frames, 2, mix, 2, mix + 1, 2, frames, gain, target);
}

API float sep_afc_mix_master(sm_afc* afc, const float* mic, int mic_frames, float* mix,
                             int frames, float* gain, float target, const float* master) {
    return sm_afc_mix_master(afc, mic, mic_frames, 2, mix, 2, mix + 1, 2, frames, gain, target, master);
}

namespace {

template<class T> struct ComRelease {
    void operator()(T* value) const { if (value) value->Release(); }
};
template<class T> using Com = std::unique_ptr<T, ComRelease<T>>;

struct Activation final : IActivateAudioInterfaceCompletionHandler {
    std::atomic<ULONG> refs{1};
    HANDLE ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    HRESULT status = E_FAIL;
    Com<IAudioClient> client;

    ~Activation() { if (ready) CloseHandle(ready); }

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** output) override {
        if (!output) return E_POINTER;
        *output = nullptr;
        if (id != __uuidof(IUnknown) && id != __uuidof(IAgileObject) &&
            id != __uuidof(IActivateAudioInterfaceCompletionHandler)) return E_NOINTERFACE;
        *output = static_cast<IActivateAudioInterfaceCompletionHandler*>(this);
        AddRef();
        return S_OK;
    }

    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override {
        ULONG count = --refs;
        if (!count) delete this;
        return count;
    }

    HRESULT STDMETHODCALLTYPE ActivateCompleted(IActivateAudioInterfaceAsyncOperation* operation) override {
        IUnknown* raw = nullptr;
        HRESULT activation = E_FAIL;
        status = operation->GetActivateResult(&activation, &raw);
        Com<IUnknown> object(raw);
        if (SUCCEEDED(status)) status = activation;
        if (SUCCEEDED(status)) {
            IAudioClient* audio = nullptr;
            status = object->QueryInterface(IID_PPV_ARGS(&audio));
            client.reset(audio);
        }
        SetEvent(ready);
        return S_OK;
    }
};

struct Capture {
    Com<IAudioClient> client;
    Com<IAudioCaptureClient> input;
    BYTE* packet = nullptr;
    UINT32 frames = 0;
    UINT32 offset = 0;
    bool silent = false;
    bool started = false;

    ~Capture() {
        if (frames) input->ReleaseBuffer(frames);
        if (started) client->Stop();
    }
};

void report(char* text, int length, const char* stage, HRESULT code) {
    if (text && length > 0) std::snprintf(text, length, "%s (0x%08lx)", stage, static_cast<unsigned long>(code));
}

} // namespace

// vulkan-1.dll ships with the GPU driver and is delay-loaded (windows/native/CMakeLists.txt), so this DLL still loads on
// PCs without it. Nothing may reach the ggml backend registry, which initializes Vulkan, before this check passes.
static bool vulkan_loader_present() {
    static const bool present = LoadLibraryExW(L"vulkan-1.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32) != nullptr;
    return present;
}

// 1 and the adapter name when a discrete GPU can run the separator, else 0.
API int sep_gpu_name(char* name, int length) {
    if (name && length > 0) name[0] = 0;
    if (!vulkan_loader_present()) return 0;
    return srf_stream_discrete_gpu(name, length > 0 ? static_cast<size_t>(length) : 0);
}

API int sep_gpu_adapter(int ordinal, char* id, char* name, char* key, int size,
                        unsigned long long* free_bytes, unsigned long long* total_bytes) {
    if (!vulkan_loader_present() || size <= 0) return 0;
    return srf_stream_vulkan_adapter(ordinal, id, name, key, size_t(size), free_bytes, total_bytes);
}

API srf_stream* sep_gpu_probe(const char* path, const char* device, int tier, double* p95, char* error, int size) {
    if (!vulkan_loader_present() || !device || std::strncmp(device, "dev:Vulkan", 10) != 0) {
        if (size > 0) std::snprintf(error, size, "A Vulkan adapter and driver are required.");
        return nullptr;
    }
    return srf_stream_open_sprime_profiled(path, tier, device, p95, error, size > 0 ? size_t(size) : 0);
}

API unsigned long long sep_split_peak_model_bytes(srf_stream* stream) { return srf_stream_peak_model_bytes(stream); }

// SCNet runs independently of the ggml backend registry and the Vulkan loader.
API srf_stream* sep_split_open_on(const char* path, const char* backend, char* error, int length) {
    const size_t size = length > 0 ? static_cast<size_t>(length) : 0;
    if (backend && std::strcmp(backend, "scnet") == 0) return srf_stream_open_scnet(path, 0, error, size);
    if (backend && std::strcmp(backend, "cpu") != 0 && !vulkan_loader_present()) {
        if (size) std::snprintf(error, size, "No Vulkan driver is installed.");
        return nullptr;
    }
    if (backend && std::strcmp(backend, "gpu-standard") == 0)
        return srf_stream_open_sprime_tier(path, SRF_TIER_STANDARD, "gpu", error, size);
    return srf_stream_open_sprime_balanced_on(path, backend, error, size);
}

API srf_stream* sep_split_open(const char* path, char* error, int length) {
    return sep_split_open_on(path, "gpu", error, length);
}

API void sep_split_close(srf_stream* stream) { srf_stream_close(stream); }

API const char* sep_split_device(srf_stream* stream) { return srf_stream_device(stream); }

API const char* sep_split_error(srf_stream* stream) { return srf_stream_error(stream); }

API double sep_split_step_audio_ms(srf_stream* stream) { return srf_stream_step_audio_ms(stream); }

API double sep_split_total_ms(srf_stream* stream) { return srf_stream_step_ms_total(stream); }

API int sep_split_reset(srf_stream* stream) { return srf_stream_reset(stream); }

API int sep_split_delay(srf_stream* stream) { return srf_stream_delay_samples(stream); }

API long long sep_split_starved(srf_stream* stream) { return srf_stream_starved(stream); }

API long long sep_split_steps(srf_stream* stream) { return srf_stream_steps(stream); }

API double sep_split_p95_ms(srf_stream* stream) { return srf_stream_step_ms_p95(stream); }

API int sep_split_p95_profile(srf_stream* stream, srf_step_profile* profile) { return srf_stream_p95_profile(stream, profile); }

API int sep_split_vulkan_info(srf_stream* stream, char* info, int length) {
    return length > 0 && srf_stream_vulkan_info(stream, info, static_cast<size_t>(length));
}


API int sep_split_process(srf_stream* stream, const float* left, const float* right, int frames, float* out) {
    return srf_stream_process(stream, left, right, frames, out);
}

API srf_handoff* sep_handoff_open(int delay, int retime_dry) { return srf_handoff_open(delay, retime_dry); }

API void sep_handoff_close(srf_handoff* handoff) { srf_handoff_close(handoff); }

API int sep_handoff_prepare(srf_handoff* handoff, const float* left, const float* right, int frames,
                            int dry, int cue, int wet_ready, float* out) {
    return srf_handoff_prepare(handoff, left, right, frames, dry, cue, wet_ready, out);
}

// Uses the public AUDIOCLIENT_ACTIVATION_PARAMS wire layout. This also builds
// with Windows SDKs whose headers predate the process-loopback definitions.
API Capture* sep_capture_open(DWORD pid, int include, char* error, int length) {
    struct ProcessActivation { DWORD type, target, mode; };
    ProcessActivation request{1, pid, include ? 0u : 1u};
    PROPVARIANT parameters{};
    parameters.vt = VT_BLOB;
    parameters.blob = {sizeof(request), reinterpret_cast<BYTE*>(&request)};
    Com<Activation> completion(new (std::nothrow) Activation());
    if (!completion || !completion->ready) {
        report(error, length, "Could not create the audio activation event", E_OUTOFMEMORY);
        return nullptr;
    }

    IActivateAudioInterfaceAsyncOperation* raw = nullptr;
    HRESULT hr = ActivateAudioInterfaceAsync(L"VAD\\Process_Loopback", __uuidof(IAudioClient),
                                             &parameters, completion.get(), &raw);
    Com<IActivateAudioInterfaceAsyncOperation> operation(raw);
    if (SUCCEEDED(hr)) {
        if (WaitForSingleObject(completion->ready, 5000) != WAIT_OBJECT_0) hr = HRESULT_FROM_WIN32(ERROR_TIMEOUT);
        else hr = completion->status;
    }
    if (FAILED(hr)) {
        report(error, length, "Windows process loopback unavailable", hr);
        return nullptr;
    }

    auto capture = std::unique_ptr<Capture>(new (std::nothrow) Capture());
    if (!capture) {
        report(error, length, "Could not allocate audio capture", E_OUTOFMEMORY);
        return nullptr;
    }
    capture->client = std::move(completion->client);
    WAVEFORMATEX format{WAVE_FORMAT_PCM, 2, 44100, 176400, 4, 16, 0};
    hr = capture->client->Initialize(AUDCLNT_SHAREMODE_SHARED,
        AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM, 0, 0, &format, nullptr);
    if (SUCCEEDED(hr)) {
        IAudioCaptureClient* service = nullptr;
        hr = capture->client->GetService(IID_PPV_ARGS(&service));
        capture->input.reset(service);
    }
    if (SUCCEEDED(hr)) hr = capture->client->Start();
    if (FAILED(hr)) {
        report(error, length, "Could not start Windows loopback capture", hr);
        return nullptr;
    }
    capture->started = true;
    return capture.release();
}

API int sep_capture_read(Capture* capture, float* destination, int capacity) {
    if (!capture || !destination || capacity <= 0) return -1;
    int written = 0;
    while (written < capacity) {
        if (capture->frames == 0) {
            UINT32 waiting = 0;
            if (FAILED(capture->input->GetNextPacketSize(&waiting))) return -1;
            if (waiting == 0) break;
            DWORD flags = 0;
            if (FAILED(capture->input->GetBuffer(&capture->packet, &capture->frames, &flags, nullptr, nullptr))) return -1;
            if (!capture->frames) break;
            capture->silent = (flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0;
        }
        const UINT32 frames = std::min<UINT32>(capture->frames - capture->offset, capacity - written);
        float* dst = destination + written * 2;
        if (capture->silent) {
            std::fill_n(dst, frames * 2, 0.f);
        } else {
            const auto* samples = reinterpret_cast<const short*>(capture->packet) + capture->offset * 2;
            for (UINT32 i = 0; i < frames * 2; ++i) dst[i] = samples[i] * (1.f / 32768.f);
        }
        capture->offset += frames;
        written += frames;
        if (capture->offset == capture->frames) {
            HRESULT hr = capture->input->ReleaseBuffer(capture->frames);
            capture->frames = capture->offset = 0;
            if (FAILED(hr)) return -1;
        }
    }
    return written;
}

API void sep_capture_close(Capture* capture) { delete capture; }
