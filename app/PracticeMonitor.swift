import AppKit
import AudioToolbox
import AVFoundation
import CoreAudioKit
import CoreMIDI
import Foundation
import os
import CStemPlugins
import CSynthDrums

// The input callback and output render share a bounded preallocated queue.
final class MIDINotes: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = [UInt32](repeating: 0, count: 256)
    private var count = 0
    private var overflow = false
    private var rendering = [UInt32](repeating: 0, count: 256)

    func send(_ status: UInt8, _ a: UInt8, _ b: UInt8) {
        lock.lock()
        append(UInt32(status) << 16 | UInt32(a) << 8 | UInt32(b))
        lock.unlock()
    }

    func receive(_ list: UnsafePointer<MIDIEventList>) {
        lock.lock()
        MIDIEventListForEachEvent(list, { context, _, message in
            guard let context, message.type == .channelVoice1 else { return }
            let notes = Unmanaged<MIDINotes>.fromOpaque(context).takeUnretainedValue()
            let voice = message.channelVoice1
            let bytes: (UInt8, UInt8)
            switch voice.status {
            case .noteOff, .noteOn: bytes = (voice.note.number, voice.note.velocity)
            case .polyPressure: bytes = (voice.polyPressure.noteNumber, voice.polyPressure.pressure)
            case .controlChange: bytes = (voice.controlChange.index, voice.controlChange.data)
            case .programChange: bytes = (voice.program, 0)
            case .channelPressure: bytes = (voice.channelPressure, 0)
            case .pitchBend: bytes = (UInt8(voice.pitchBend & 127), UInt8((voice.pitchBend >> 7) & 127))
            default: return
            }
            let status = (UInt32(voice.status.rawValue) << 4) | UInt32(voice.channel)
            notes.append(status << 16 | UInt32(bytes.0) << 8 | UInt32(bytes.1))
        }, Unmanaged.passUnretained(self).toOpaque())
        lock.unlock()
    }

    // Called with the queue locked.
    private func append(_ message: UInt32) {
        if count < pending.count {
            pending[count] = message
            count += 1
        } else {
            overflow = true
        }
    }

    func drain(if includeMIDI: Bool = true, _ consume: (UnsafePointer<UInt32>?, Int) -> Void) {
        guard includeMIDI, lock.try() else {
            consume(nil, 0)
            return
        }
        let size = count
        let reset = overflow
        swap(&rendering, &pending)
        count = 0
        overflow = false
        lock.unlock()

        if reset {
            for channel in 0..<16 { rendering[channel] = (0xB0 | UInt32(channel)) << 16 | (120 << 8) }
        }
        rendering.withUnsafeBufferPointer { consume($0.baseAddress, reset ? 16 : size) }
    }
}

/// Render the selected instrument on the same device callback as the backing mix.
final class MIDIPracticeMonitor: @unchecked Sendable {
    private enum Backend {
        case audioUnit(AudioUnit, channels: UInt32, owner: AVAudioUnit?)
        case vst(OpaquePointer)
        case synthDrums(OpaquePointer)
    }

    private let notes: MIDINotes
    private let backend: Backend
    private let buffers: UnsafeMutableAudioBufferListPointer
    private let samples: UnsafeMutablePointer<Float>
    private static let capacity = 4096
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0
    private var sampleTime: Float64 = 0
    private var disposed = false

    init(endpoint: MIDIEndpointRef?, rate: Float64, instrument: MIDIInstrument = .piano, notes: MIDINotes = MIDINotes()) throws {
        self.notes = notes
        backend = try Self.makeInstrument(instrument, rate: rate)
        buffers = AudioBufferList.allocate(maximumBuffers: 2)
        samples = .allocate(capacity: Self.capacity * 2)
        samples.initialize(repeating: 0, count: Self.capacity * 2)
        buffers[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 0, mData: samples)
        buffers[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 0, mData: samples.advanced(by: Self.capacity))

        guard let endpoint else { return }
        do {
            try Self.check(MIDIClientCreate("Separatit Sing/Jam" as CFString, nil, nil, &client))
            try Self.check(MIDIInputPortCreateWithProtocol(client, "Sing/Jam Input" as CFString, ._1_0, &port) { [notes] events, _ in
                notes.receive(events)
            })
            try Self.check(MIDIPortConnectSource(port, endpoint, nil))
        } catch {
            dispose()
            throw error
        }
    }

    deinit { dispose() }

    private static func makeInstrument(_ instrument: MIDIInstrument, rate: Double) throws -> Backend {
        switch instrument.source {
        case .synthDrums:
            guard let kit = sm_drums_open(rate) else { throw RouteError.midiInput }
            return .synthDrums(kit)
        case .vst(let path, let classID):
            let open = {
                var message = [CChar](repeating: 0, count: 256)
                let plugin = sm_vst_open(path, classID, rate, &message, Int32(message.count))
                if plugin == nil { NSLog("Separatit plug-in: %@", String(cString: message)) }
                return plugin
            }
            let plugin = Thread.isMainThread ? open() : DispatchQueue.main.sync(execute: open)
            guard let plugin else { throw RouteError.midiInput }
            return .vst(plugin)
        case .audioUnit(let type, let subtype, let manufacturer):
            let description = AudioComponentDescription(componentType: type, componentSubType: subtype,
                                                        componentManufacturer: manufacturer, componentFlags: 0, componentFlagsMask: 0)
            // Krotos Studio AU 2.7.1 can dereference a null pointer while restoring its
            // startup preset on the main thread. Let the route fall back to the piano.
            if hasKnownStartupCrash(description) {
                NSLog("Separatit: Krotos Studio AU 2.7.1 skipped after a reproducible startup crash.")
                throw RouteError.midiInput
            }
            let box = OSAllocatedUnfairLock<AVAudioUnit?>(uncheckedState: nil)
            let finished = DispatchSemaphore(value: 0)
            // This waits on the route worker, allowing AU instantiation to use the main run loop.
            AVAudioUnit.instantiate(with: description, options: []) { owner, error in
                if let error { NSLog("Separatit Audio Unit: %@", error.localizedDescription) }
                box.withLockUnchecked { $0 = owner }
                finished.signal()
            }
            guard finished.wait(timeout: .now() + 10) == .success,
                  let owner = box.withLockUnchecked({ $0 }) else { throw RouteError.midiInput }
            let channels = try prepare(owner.audioUnit, rate: rate)
            return .audioUnit(owner.audioUnit, channels: channels, owner: owner)
        case .piano:
            var description = AudioComponentDescription(componentType: kAudioUnitType_MusicDevice,
                                                        componentSubType: kAudioUnitSubType_DLSSynth,
                                                        componentManufacturer: kAudioUnitManufacturer_Apple,
                                                        componentFlags: 0, componentFlagsMask: 0)
            var instance: AudioUnit?
            guard let component = AudioComponentFindNext(nil, &description),
                  AudioComponentInstanceNew(component, &instance) == noErr, let instance else {
                throw RouteError.midiInput
            }
            let channels: UInt32
            do {
                channels = try prepare(instance, rate: rate)
            } catch {
                AudioComponentInstanceDispose(instance)
                throw error
            }
            MusicDeviceMIDIEvent(instance, 0xC0, 0, 0, 0)
            return .audioUnit(instance, channels: channels, owner: nil)
        }
    }

    private static func hasKnownStartupCrash(_ description: AudioComponentDescription) -> Bool {
        let krotosStudioSubtype: UInt32 = 0x4B73_7475 // Kstu
        let krotosManufacturer: UInt32 = 0x4D61_6E75 // Manu
        guard description.componentType == kAudioUnitType_MusicDevice,
              description.componentSubType == krotosStudioSubtype,
              description.componentManufacturer == krotosManufacturer else { return false }
        var filter = description
        var version: UInt32 = 0
        guard let component = AudioComponentFindNext(nil, &filter),
              AudioComponentGetVersion(component, &version) == noErr else { return false }
        return version == 0x0002_0701
    }

    private static func prepare(_ unit: AudioUnit, rate: Double) throws -> UInt32 {
        var format = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
            mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0
        )
        var maxSlice = UInt32(capacity)
        let formatSize = UInt32(MemoryLayout.size(ofValue: format))
        if AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, formatSize) != noErr {
            format.mChannelsPerFrame = 1
            try check(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, formatSize))
        }
        try check(AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0,
                                       &maxSlice, UInt32(MemoryLayout.size(ofValue: maxSlice))))
        try check(AudioUnitInitialize(unit))
        return format.mChannelsPerFrame
    }

    var hasEditor: Bool {
        switch backend {
        case .audioUnit(_, _, let owner): owner != nil
        case .vst: true
        case .synthDrums: false
        }
    }

    @MainActor func requestEditor(_ completion: @escaping @MainActor (NSViewController?) -> Void) {
        switch backend {
        case .synthDrums:
            completion(nil)
        case .vst(let plugin):
            guard let pointer = sm_vst_editor_view(plugin) else { completion(nil); return }
            completion(Self.viewController(for: Unmanaged<NSView>.fromOpaque(pointer).takeUnretainedValue()))
        case .audioUnit(let unit, _, let owner):
            guard let owner else { completion(nil); return }
            if let pointer = sm_au_editor_view(UnsafeMutableRawPointer(unit)) {
                completion(Self.viewController(for: Unmanaged<NSView>.fromOpaque(pointer).takeRetainedValue()))
                return
            }
            owner.auAudioUnit.requestViewController { [self] controller in
                DispatchQueue.main.async {
                    guard case .audioUnit(let unit, _, _) = self.backend else { completion(nil); return }
                    if let controller {
                        completion(controller)
                    } else {
                        let view = AUGenericView(audioUnit: unit)
                        view.showsExpertParameters = true
                        completion(Self.viewController(for: view))
                    }
                }
            }
        }
    }

    @MainActor private static func viewController(for view: NSView) -> NSViewController {
        let controller = NSViewController()
        controller.view = view
        controller.preferredContentSize = view.frame.size
        return controller
    }

    @MainActor func removeEditor() {
        if case .vst(let plugin) = backend { sm_vst_remove_editor(plugin) }
    }

    func mix(into left: AudioChannel, right: AudioChannel?, gain: inout JamGain) -> Float {
        let frames = min(left.frames, right?.frames ?? left.frames)
        var peak: Float = 0
        var offset = 0
        while offset < frames {
            let count = min(Self.capacity, frames - offset)
            if render(count, includeMIDI: offset == 0) {
                for frame in 0..<count {
                    let sampleGain = gain.next()
                    let l = samples[frame] * sampleGain
                    let r = samples[Self.capacity + frame] * sampleGain
                    if let right {
                        left[offset + frame] = monitorSum(left[offset + frame], l)
                        right[offset + frame] = monitorSum(right[offset + frame], r)
                        peak = max(peak, max(abs(l), abs(r)))
                    } else {
                        let mono = (l + r) * 0.5
                        left[offset + frame] = monitorSum(left[offset + frame], mono)
                        peak = max(peak, abs(mono))
                    }
                }
            }
            offset += count
        }
        return peak
    }

    private func render(_ count: Int, includeMIDI: Bool) -> Bool {
        switch backend {
        case .synthDrums(let kit):
            notes.drain(if: includeMIDI) { words, size in
                sm_drums_render(kit, words, Int32(size), samples, samples.advanced(by: Self.capacity), Int32(count))
            }
            return true
        case .vst(let plugin):
            notes.drain(if: includeMIDI) { words, size in
                sm_vst_process(plugin, words, Int32(size), samples, samples.advanced(by: Self.capacity), Int32(count))
            }
            return true
        case .audioUnit(let unit, let channels, _):
            if includeMIDI {
                notes.drain { words, size in
                    guard let words else { return }
                    for index in 0..<size {
                        let word = words[index]
                        MusicDeviceMIDIEvent(unit, word >> 16, (word >> 8) & 127, word & 127, 0)
                    }
                }
            }
            buffers.unsafeMutablePointer.pointee.mNumberBuffers = channels
            let bytes = UInt32(count * MemoryLayout<Float>.size)
            buffers[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: samples)
            samples.update(repeating: 0, count: count)
            let right = samples.advanced(by: Self.capacity)
            if channels == 2 {
                right.update(repeating: 0, count: count)
                buffers[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: right)
            }
            var time = AudioTimeStamp()
            time.mSampleTime = sampleTime
            time.mFlags = .sampleTimeValid
            var flags: AudioUnitRenderActionFlags = []
            sampleTime += Float64(count)
            guard AudioUnitRender(unit, &flags, &time, 0, UInt32(count), buffers.unsafeMutablePointer) == noErr else { return false }
            if channels == 1 { right.update(from: samples, count: count) }
            return true
        }
    }

    private func dispose() {
        guard !disposed else { return }
        disposed = true
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
        switch backend {
        case .synthDrums(let kit):
            sm_drums_close(kit)
        case .vst(let plugin):
            if Thread.isMainThread { sm_vst_close(plugin) }
            else {
                let address = UInt(bitPattern: plugin)
                DispatchQueue.main.async { sm_vst_close(OpaquePointer(bitPattern: address)) }
            }
        case .audioUnit(let unit, _, let owner):
            AudioUnitUninitialize(unit)
            if owner == nil { AudioComponentInstanceDispose(unit) }
        }
        buffers.unsafeMutablePointer.deallocate()
        samples.deinitialize(count: Self.capacity * 2)
        samples.deallocate()
    }

    private static func check(_ status: OSStatus) throws {
        guard status == noErr else {
            NSLog("Separatit Sing/Jam MIDI: %d", status)
            throw RouteError.midiInput
        }
    }
}

func monitorSum(_ mix: Float, _ input: Float) -> Float {
    input.isFinite ? min(1, max(-1, mix + input)) : mix
}
