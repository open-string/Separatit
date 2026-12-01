import AudioToolbox
import CoreMIDI
import Foundation

// The input callback and output render share a bounded preallocated queue.
private final class MIDINotes: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = [UInt32](repeating: 0, count: 256)
    private var count = 0
    private var overflow = false
    private var rendering = [UInt32](repeating: 0, count: 256)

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

    func play(into unit: AudioUnit) {
        guard lock.try() else { return }
        let size = count
        let reset = overflow
        swap(&rendering, &pending)
        count = 0
        overflow = false
        lock.unlock()

        if reset {
            for channel: UInt32 in 0..<16 {
                MusicDeviceMIDIEvent(unit, 0xB0 | channel, 120, 0, 0)
            }
            return
        }
        for index in 0..<size {
            let word = rendering[index]
            MusicDeviceMIDIEvent(unit, word >> 16, (word >> 8) & 127, word & 127, 0)
        }
    }
}

/// The synth renders on the output device clock, alongside a physical practice input.
final class MIDIPracticeMonitor {
    private let notes = MIDINotes()
    private let unit: AudioUnit
    private let buffers: UnsafeMutableAudioBufferListPointer
    private let samples: UnsafeMutablePointer<Float>
    private static let capacity = 4096
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0
    private var sampleTime: Float64 = 0
    private var disposed = false

    init(endpoint: MIDIEndpointRef, rate: Float64) throws {
        var description = AudioComponentDescription(componentType: kAudioUnitType_MusicDevice,
                                                    componentSubType: kAudioUnitSubType_DLSSynth,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple,
                                                    componentFlags: 0, componentFlagsMask: 0)
        var instance: AudioUnit?
        guard let component = AudioComponentFindNext(nil, &description),
              AudioComponentInstanceNew(component, &instance) == noErr, let instance else {
            throw RouteError.midiInput
        }
        unit = instance
        buffers = AudioBufferList.allocate(maximumBuffers: 2)
        samples = .allocate(capacity: Self.capacity * 2)
        buffers[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 0, mData: samples)
        buffers[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 0, mData: samples.advanced(by: Self.capacity))

        var format = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
            mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0
        )
        var maxSlice = UInt32(Self.capacity)
        do {
            try Self.check(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0,
                                                &format, UInt32(MemoryLayout.size(ofValue: format))))
            try Self.check(AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0,
                                                &maxSlice, UInt32(MemoryLayout.size(ofValue: maxSlice))))
            try Self.check(AudioUnitInitialize(unit))
            // Touch the default piano before the first real-time render.
            MusicDeviceMIDIEvent(unit, 0xC0, 0, 0, 0)
            try Self.check(MIDIClientCreate("Stem Mixer Practice" as CFString, nil, nil, &client))
            try Self.check(MIDIInputPortCreateWithProtocol(client, "Practice Input" as CFString, ._1_0, &port) { [notes] events, _ in
                notes.receive(events)
            })
            try Self.check(MIDIPortConnectSource(port, endpoint, nil))
        } catch {
            dispose()
            throw error
        }
    }

    deinit { dispose() }

    func mix(into left: AudioChannel, right: AudioChannel?) {
        notes.play(into: unit)
        let frames = min(left.frames, right?.frames ?? left.frames)
        var offset = 0
        while offset < frames {
            let count = min(Self.capacity, frames - offset)
            buffers[0].mDataByteSize = UInt32(count * 4)
            buffers[1].mDataByteSize = UInt32(count * 4)
            var time = AudioTimeStamp()
            time.mSampleTime = sampleTime
            time.mFlags = .sampleTimeValid
            var flags: AudioUnitRenderActionFlags = []
            sampleTime += Float64(count)
            if AudioUnitRender(unit, &flags, &time, 0, UInt32(count), buffers.unsafeMutablePointer) == noErr {
                for frame in 0..<count {
                    let l = samples[frame]
                    let r = samples[Self.capacity + frame]
                    if let right {
                        left[offset + frame] = monitorSum(left[offset + frame], l)
                        right[offset + frame] = monitorSum(right[offset + frame], r)
                    } else {
                        left[offset + frame] = monitorSum(left[offset + frame], (l + r) * 0.5)
                    }
                }
            }
            offset += count
        }
    }

    private func dispose() {
        guard !disposed else { return }
        disposed = true
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
        buffers.unsafeMutablePointer.deallocate()
        samples.deallocate()
    }

    private static func check(_ status: OSStatus) throws {
        guard status == noErr else {
            NSLog("Stem Mixer MIDI practice: %d", status)
            throw RouteError.midiInput
        }
    }
}

func monitorSum(_ mix: Float, _ input: Float) -> Float {
    input.isFinite ? min(1, max(-1, mix + input)) : mix
}
