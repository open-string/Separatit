import CoreAudio
import CoreMIDI
import Foundation
import os
import CFeedbackCanceller

/// What went wrong, without wording. `Strings` describes it in the language on screen.
enum RouteError: Error {
    enum Step: String {
        case createCapture, connectOutput, connectCapture, prepareProcessing, startProcessing
    }

    case noOutput
    case interrupted
    case overloaded
    case noAudio(suggestsPermission: Bool)
    case noFeedbackGuard
    case afcUnavailable
    case noChannels
    case unsupportedRate
    case unsupportedFormat
    case missingModel
    case midiInput
    case virtualOutput
    case systemAudioUnavailable
    case systemOutputChanged
    case modelFailed
    case coreAudio(Step, suggestsPermission: Bool)

    var suggestsPermission: Bool {
        switch self {
        case .noChannels: true
        case .noAudio(let suggests), .coreAudio(_, let suggests): suggests
        default: false
        }
    }
}

enum HAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, initial: T) -> T? {
        var property = address(selector)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &value) {
            AudioObjectGetPropertyData(object, &property, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? value : nil
    }

    static func objectIDs(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var property = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &property, 0, nil, &size) == noErr, size > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / stride)
        let status = ids.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(object, &property, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? Array(ids.prefix(Int(size) / stride)) : []
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var property = address(selector)
        var value: CFString?
        var size = UInt32(MemoryLayout<CFString?>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &property, 0, nil, &size, $0)
        }
        guard status == noErr, let value else { return nil }
        return value as String
    }

    static func processID(for pid: pid_t) -> AudioObjectID? {
        var pid = pid
        var property = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: object))
        let status = AudioObjectGetPropertyData(system, &property, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        return status == noErr && object != kAudioObjectUnknown ? object : nil
    }

    static func channelCount(_ object: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var property = address(kAudioDevicePropertyStreamConfiguration, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &property, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        guard AudioObjectGetPropertyData(object, &property, 0, nil, &size, memory) == noErr else { return 0 }
        return UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to: AudioBufferList.self))
            .reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func stereoChannels(_ device: AudioDeviceID) -> (Int, Int) {
        var property = address(kAudioDevicePropertyPreferredChannelsForStereo, scope: kAudioObjectPropertyScopeOutput)
        var channels: [UInt32] = [0, 0]
        var size = UInt32(channels.count * MemoryLayout<UInt32>.size)
        let status = channels.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(device, &property, 0, nil, &size, $0.baseAddress!)
        }
        guard status == noErr, channels[0] > 0, channels[1] > 0, channels[0] != channels[1] else { return (0, 1) }
        return (Int(channels[0]) - 1, Int(channels[1]) - 1)
    }
}

enum CaptureSource: Equatable {
    case system
    case application([AudioObjectID])
    case legacySystem
    case monitorOnly

    static var supportsProcessTaps: Bool {
        if #available(macOS 14.4, *) { return true }
        return false
    }
}

struct RouteRequest: Equatable {
    let source: CaptureSource
    let output: AudioEndpoint
    let practice: PracticeInput?
    let tier: SeparationTier

    init(source: CaptureSource, output: AudioEndpoint, practice: PracticeInput?, tier: SeparationTier) {
        self.source = source
        self.output = output
        self.practice = practice
        // Without separation the tier changes nothing, so it must not restart the route.
        self.tier = source == .monitorOnly ? .powerSaving : tier
    }
}

final class AudioRoute {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var renderer: StemRender?
    private let callbacks = AtomicUInt64()
    private var captureChannel: Int?
    private var legacyOutput: LegacySystemOutput?
    private var instrumentChannel: Int?
    private var feedbackCanceller: OpaquePointer?
    private(set) var midiMonitor: MIDIPracticeMonitor?
    private(set) var instrumentLoadFailed = false
    private let splitVirtualTracks: Bool
    private let playbackMonitor: Bool
    let separationTier: SeparationTier
    private let requestedMonitorFade = AtomicFlag()
    private let completedMonitorFade = AtomicFlag()
    private var fadeFramesRemaining: Int?
    private var leftChannel = 0
    private var rightChannel: Int?
    private let controls: MixControls
    private let meters: MixMeters
    private var jamGain: JamGain
    private(set) var outputRate: Double = 0
    private let recording = OSAllocatedUnfairLock<OutputRecording?>(initialState: nil)
    private let recordingArmed = AtomicFlag()
    private let recordingError = AtomicFlag()

    init(request: RouteRequest, controls: MixControls, meters: MixMeters, keyboardNotes: MIDINotes,
         models: SeparationModelCache, playConnectionCue: Bool = true,
         stillCurrent: () -> Bool) throws {
        self.controls = controls
        self.meters = meters
        jamGain = JamGain(level: controls.jamTarget, rate: request.output.rate)
        let output = request.output
        playbackMonitor = !output.loopback
        separationTier = request.tier
        splitVirtualTracks = output.loopback && output.outputs == 2 && output.uid != VirtualAudioDevice.systemInput.uid
        let tapProcesses: [AudioObjectID]?
        let loopback: AudioEndpoint?
        switch request.source {
        case .system:
            // The rendered mix is excluded from its own system audio tap.
            guard let ownProcess = HAL.processID(for: getpid()) else { throw RouteError.noFeedbackGuard }
            tapProcesses = [ownProcess]
            loopback = nil
        case .application(let processes):
            tapProcesses = processes
            loopback = nil
        case .legacySystem:
            guard let endpoint = try? VirtualAudioDevice.systemInput.create() else { throw RouteError.systemAudioUnavailable }
            loopback = endpoint
            tapProcesses = nil
        case .monitorOnly:
            tapProcesses = nil
            loopback = nil
        }

        let inputScope = kAudioObjectPropertyScopeInput
        let outputScope = kAudioObjectPropertyScopeOutput
        var inputCount = output.inputs
        var inputDevices: [AudioEndpoint] = []
        if case .audio(let input, let channel) = request.practice {
            guard input.id != output.id || !input.loopback else { throw RouteError.noFeedbackGuard }
            guard (0..<input.inputs).contains(channel) else { throw RouteError.noChannels }
            if input.id == output.id {
                instrumentChannel = channel
            } else {
                instrumentChannel = inputCount + channel
                inputDevices.append(input)
                inputCount += input.inputs
            }
        }
        if let loopback {
            guard output.id != loopback.id, !inputDevices.contains(where: { $0.id == loopback.id }) else {
                throw RouteError.noFeedbackGuard
            }
            legacyOutput = try LegacySystemOutput(capture: loopback)
            captureChannel = inputCount
            inputDevices.append(loopback)
            inputCount += loopback.inputs
        }

        do {
            var properties: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Separatit",
                kAudioAggregateDeviceUIDKey: "app.sonicanvas.stemmixer." + UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceMainSubDeviceKey: output.uid,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output.uid, kAudioSubDeviceDriftCompensationKey: 0]]
                    + inputDevices.map { [kAudioSubDeviceUIDKey: $0.uid, kAudioSubDeviceDriftCompensationKey: 1] },
            ]
            if let tapProcesses {
                var descriptionUID: NSString?
                let status = SeparatitCreateProcessTap(tapProcesses.map(NSNumber.init(value:)), request.source == .system, true,
                                                        &tap, &descriptionUID)
                try check(status, .createCapture, permission: true)
                guard let uid = HAL.string(tap, kAudioTapPropertyUID) ?? descriptionUID as String? else {
                    throw RouteError.coreAudio(.connectCapture, suggestsPermission: false)
                }
                // A tap and the playback device can use different clocks.
                properties[kAudioAggregateDeviceTapListKey] = [[kAudioSubTapUIDKey: uid, kAudioSubTapDriftCompensationKey: 1]]
                properties[kAudioAggregateDeviceTapAutoStartKey] = true
                // HAL appends tap channels after all subdevice input streams.
                captureChannel = inputCount
                inputCount += 2
            }
            try check(AudioHardwareCreateAggregateDevice(properties as CFDictionary, &aggregate), .connectOutput)

            var ready = false
            for _ in 0..<80 {
                ready = HAL.channelCount(aggregate, scope: outputScope) >= output.outputs
                    && HAL.channelCount(aggregate, scope: inputScope) >= inputCount
                if ready { break }
                Thread.sleep(forTimeInterval: 0.025)
            }
            guard ready else { throw RouteError.noChannels }

            let stereo = splitVirtualTracks ? (0, 1) : HAL.stereoChannels(output.id)
            leftChannel = stereo.0 < output.outputs ? stereo.0 : 0
            rightChannel = output.outputs < 2 ? nil : (stereo.1 < output.outputs ? stereo.1 : 1)
            if rightChannel == leftChannel { rightChannel = leftChannel == 0 ? 1 : 0 }
            try validateFormat(inputScope)
            try validateFormat(outputScope)
            let rate = HAL.read(aggregate, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0
            guard (8_000...384_000).contains(rate) else { throw RouteError.unsupportedRate }
            outputRate = rate
            if request.practice?.midiInstrument != nil { configureMIDIBuffer(rate: rate) }
            jamGain = JamGain(level: controls.jamTarget, rate: rate)
            if case .audio(let input, _) = request.practice, !input.loopback, !output.loopback {
                guard let afc = sm_afc_open(Int32(rate.rounded()), rightChannel == nil ? 0 : 1) else {
                    throw RouteError.afcUnavailable
                }
                feedbackCanceller = afc
            }
            if let instrument = request.practice?.midiInstrument {
                let endpoint: MIDIEndpointRef?
                let notes: MIDINotes
                if case .midi(let device, _) = request.practice {
                    endpoint = device.endpoint
                    notes = MIDINotes()
                } else {
                    endpoint = nil
                    notes = keyboardNotes
                }
                do {
                    midiMonitor = try MIDIPracticeMonitor(endpoint: endpoint, rate: rate, instrument: instrument, notes: notes)
                } catch where instrument.isPlugin {
                    midiMonitor = try MIDIPracticeMonitor(endpoint: endpoint, rate: rate, instrument: .piano, notes: notes)
                    instrumentLoadFailed = true
                }
            }
            if captureChannel != nil {
                renderer = try StemRender(rate: Int(rate.rounded()), model: models.acquire(request.tier),
                                          controls: controls, meters: meters, monitorTransition: playbackMonitor,
                                          playConnectionCue: playConnectionCue)
            }

            guard stillCurrent() else { throw CancellationError() }
            let callback: AudioDeviceIOProc = { _, _, input, inputTime, output, outputTime, context in
                guard let context else { return noErr }
                Unmanaged<AudioRoute>.fromOpaque(context).takeUnretainedValue()
                    .render(input, inputTime.pointee, output, outputTime.pointee)
                return noErr
            }
            try check(AudioDeviceCreateIOProcID(aggregate, callback, Unmanaged.passUnretained(self).toOpaque(), &proc), .prepareProcessing)
            try check(AudioDeviceStart(aggregate, proc), .startProcessing, permission: tapProcesses != nil)
            // Redirect playback once the mixer can deliver audio to the monitor device.
            try legacyOutput?.start()
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    var latency: Int { renderer?.latencyMilliseconds ?? 0 }
    var isSeparating: Bool { renderer != nil }
    var callbackCount: UInt64 { callbacks.load() }
    var hasSignal: Bool { renderer?.hasSignal.load() ?? false }
    var hasFailed: Bool { renderer?.workerFailed == true }
    var missedFrames: Int64 { renderer?.missedFrames ?? 0 }
    var stepP95: Double { renderer?.stepP95 ?? 0 }
    var stepBudget: Double { renderer?.stepBudget ?? 0 }
    var recordingFailed: Bool { recordingError.load() }
    var recordsStereo: Bool { rightChannel != nil }

    func attachRecording(_ take: OutputRecording) -> Bool {
        guard proc != nil, take.matches(rate: outputRate, stereo: recordsStereo),
              !recordingArmed.load() else { return false }
        recording.withLock { $0 = take }
        recordingError.store(false)
        recordingArmed.store(true)
        return true
    }

    func detachRecording() {
        recordingArmed.store(false)
        recording.withLock { $0 = nil }
    }

    func fadeOutMonitor() {
        guard playbackMonitor, proc != nil else { return }
        requestedMonitorFade.store(true)
        let deadline = ContinuousClock.now + .milliseconds(60)
        while !completedMonitorFade.load() && ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.002)
        }
    }

    func cancelMonitorFade() { requestedMonitorFade.store(false) }

    func stop() {
        legacyOutput?.stop()
        legacyOutput = nil
        if let proc {
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
            self.proc = nil
        }
        if aggregate != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregate)
            aggregate = kAudioObjectUnknown
        }
        if #available(macOS 14.4, *), tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
        renderer = nil
        midiMonitor = nil
        sm_afc_close(feedbackCanceller)
        feedbackCanceller = nil
    }

    private func configureMIDIBuffer(rate: Double) {
        // Request about one 128-frame block at 48 kHz on our private route.
        // Keep smaller buffers, and allow drivers with fixed sizes to use their default.
        guard let current = HAL.read(aggregate, kAudioDevicePropertyBufferFrameSize, initial: UInt32(0)),
              let range = HAL.read(aggregate, kAudioDevicePropertyBufferFrameSizeRange, initial: AudioValueRange()),
              range.mMinimum >= 1, range.mMinimum <= range.mMaximum else { return }
        let target = exp2(round(log2(rate * 128 / 48_000)))
        let frames = max(ceil(range.mMinimum), min(target, floor(range.mMaximum)))
        guard frames >= 1, frames < Double(current) else { return }
        var preferred = UInt32(frames)
        var property = HAL.address(kAudioDevicePropertyBufferFrameSize)
        AudioObjectSetPropertyData(aggregate, &property, 0, nil, UInt32(MemoryLayout.size(ofValue: preferred)), &preferred)
    }

    private func validateFormat(_ scope: AudioObjectPropertyScope) throws {
        let streams = HAL.objectIDs(aggregate, kAudioDevicePropertyStreams, scope: scope)
        for stream in streams {
            guard let format = HAL.read(stream, kAudioStreamPropertyVirtualFormat, initial: AudioStreamBasicDescription()),
                  format.mFormatID == kAudioFormatLinearPCM,
                  format.mBitsPerChannel == 32,
                  format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else {
                throw RouteError.unsupportedFormat
            }
        }
    }

    private func render(_ input: UnsafePointer<AudioBufferList>, _ inputTime: AudioTimeStamp,
                        _ output: UnsafeMutablePointer<AudioBufferList>, _ outputTime: AudioTimeStamp) {
        callbacks.wrappingIncrement()
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        guard let outputL = AudioChannel.find(leftChannel, in: outputs) else { return }
        let outputR = rightChannel.flatMap { AudioChannel.find($0, in: outputs) }
        if rightChannel != nil && outputR == nil { return }

        // A two-channel virtual output exposes independent mono tracks. The buffers
        // were cleared above, so track 2 stays silent unless the mic writes to it.
        let mixRight = splitVirtualTracks ? nil : outputR
        if let renderer, let captureChannel {
            let inputL = AudioChannel.find(captureChannel, in: inputs)
            let inputR = AudioChannel.find(captureChannel + 1, in: inputs)
            renderer.render(inputL: inputL, inputR: inputR, outputL: outputL, outputR: mixRight,
                            monitorTransition: !recordingArmed.load())
        }

        // Practice audio is mixed at the device rate after the model's delay line.
        jamGain.target = controls.jamTarget
        var jamPeak: Float = 0
        let live = instrumentChannel.flatMap { AudioChannel.find($0, in: inputs) }
        if let feedbackCanceller {
            let adc = inputTime.mFlags.contains(.sampleTimeValid) ? inputTime.mSampleTime : .nan
            let dac = outputTime.mFlags.contains(.sampleTimeValid) ? outputTime.mSampleTime : .nan
            jamPeak = jamGain.mixMicrophone(live, at: adc, into: outputL, right: outputR, at: dac, afc: feedbackCanceller)
        } else if let live {
            guard let destination = splitVirtualTracks ? outputR : outputL else { return }
            let frames = min(live.frames, destination.frames, mixRight?.frames ?? destination.frames)
            for frame in 0..<frames {
                let sample = live[frame] * jamGain.next()
                destination[frame] = monitorSum(destination[frame], sample)
                if let mixRight { mixRight[frame] = monitorSum(mixRight[frame], sample) }
                jamPeak = max(jamPeak, abs(sample))
            }
        } else if let midiMonitor {
            jamPeak = midiMonitor.mix(into: outputL, right: mixRight, gain: &jamGain)
        }
        meters.recordJam(jamPeak)
        if recordingArmed.load() {
            recording.withLockIfAvailableUnchecked { take in
                guard let take else { return }
                take.append(outputL, outputR, splitVirtualTracks: splitVirtualTracks)
                if take.writeError != noErr { recordingError.store(true) }
            }
        }
        let fadingOut = requestedMonitorFade.load()
        if fadingOut || fadeFramesRemaining != nil {
            let length = max(1, Int(outputRate * 0.012))
            var remaining = fadeFramesRemaining ?? length
            for frame in 0..<min(outputL.frames, outputR?.frames ?? outputL.frames) {
                remaining = fadingOut ? max(0, remaining - 1) : min(length, remaining + 1)
                let gain = Float(remaining) / Float(length)
                outputL[frame] *= gain
                if let outputR { outputR[frame] *= gain }
            }
            fadeFramesRemaining = !fadingOut && remaining == length ? nil : remaining
            completedMonitorFade.store(fadingOut && remaining == 0)
        }
    }

    private func check(_ status: OSStatus, _ step: RouteError.Step, permission: Bool = false) throws {
        guard status != noErr else { return }
        NSLog("Separatit Core Audio: %@ (%d)", step.rawValue, status)
        throw RouteError.coreAudio(step, suggestsPermission: permission)
    }
}
