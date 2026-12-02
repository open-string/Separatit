import CoreAudio
import CoreMIDI
import Foundation
import Synchronization

/// What went wrong, without wording. `Strings` describes it in the language on screen.
enum RouteError: Error {
    enum Step: String {
        case createCapture, connectOutput, connectCapture, prepareProcessing, startProcessing
    }

    case noOutput
    case sourceLost
    case interrupted
    case noAudio(suggestsPermission: Bool)
    case noFeedbackGuard
    case noChannels
    case unsupportedRate
    case unsupportedFormat
    case missingModel
    case midiInput
    case virtualOutput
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

    static func setList(_ values: [String], on object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> OSStatus {
        var property = address(selector)
        var list = values as CFArray
        return withUnsafePointer(to: &list) {
            AudioObjectSetPropertyData(object, &property, 0, nil, UInt32(MemoryLayout<CFArray>.size), $0)
        }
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
    case monitorOnly
}

struct RouteRequest: Equatable {
    let source: CaptureSource
    let output: AudioEndpoint
    let practice: PracticeInput?
    let separate: Bool
    let tier: SeparationTier

    init(source: CaptureSource, output: AudioEndpoint, practice: PracticeInput?, separate: Bool = true,
         tier: SeparationTier = .powerSaving) {
        self.source = source
        self.output = output
        self.practice = practice
        self.separate = separate
        // Without separation the tier changes nothing, so it must not restart the route.
        self.tier = separate ? tier : .powerSaving
    }
}

final class AudioRoute {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var renderer: StemRender?
    private let callbacks = Atomic<UInt64>(0)
    private var tapChannel: Int?
    private var instrumentChannel: Int?
    private(set) var midiMonitor: MIDIPracticeMonitor?
    private(set) var instrumentLoadFailed = false
    private var leftChannel = 0
    private var rightChannel: Int?
    private let controls: MixControls
    private let meters: MixMeters
    private var jamGain: JamGain
    private var outputRate: Double = 0
    private let recordingArmed = Atomic<Bool>(false)
    private let recordingError = Atomic<Bool>(false)
    private let recording = Mutex<OutputRecording?>(nil)

    init(request: RouteRequest, controls: MixControls, meters: MixMeters, keyboardNotes: MIDINotes = MIDINotes()) throws {
        self.controls = controls
        self.meters = meters
        jamGain = JamGain(level: controls.jamTarget, rate: request.output.rate)
        let output = request.output
        let description: CATapDescription?
        switch request.source {
        case .system:
            // The rendered mix is excluded from its own system audio tap.
            guard let ownProcess = HAL.processID(for: getpid()) else { throw RouteError.noFeedbackGuard }
            description = CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcess])
        case .application(let processes):
            description = CATapDescription(stereoMixdownOfProcesses: processes)
        case .monitorOnly:
            description = nil
        }

        let inputScope = kAudioObjectPropertyScopeInput
        let outputScope = kAudioObjectPropertyScopeOutput
        var inputCount = output.inputs
        let extraInput: AudioEndpoint?
        if case .audio(let input, let channel) = request.practice {
            guard input.id != output.id || !input.loopback else { throw RouteError.noFeedbackGuard }
            guard (0..<input.inputs).contains(channel) else { throw RouteError.noChannels }
            let separateDevice = input.id != output.id
            extraInput = separateDevice ? input : nil
            instrumentChannel = (separateDevice ? inputCount : 0) + channel
            if separateDevice { inputCount += input.inputs }
        } else {
            extraInput = nil
        }

        do {
            var properties: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Separatit",
                kAudioAggregateDeviceUIDKey: "app.sonicanvas.stemmixer." + UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
            ]
            if let extraInput {
                // HAL aligns the input device to the selected output clock without a software queue.
                properties[kAudioAggregateDeviceMainSubDeviceKey] = output.uid
                properties[kAudioAggregateDeviceSubDeviceListKey] = [
                    [kAudioSubDeviceUIDKey: output.uid, kAudioSubDeviceDriftCompensationKey: 0],
                    [kAudioSubDeviceUIDKey: extraInput.uid, kAudioSubDeviceDriftCompensationKey: 1],
                ]
            }
            try check(AudioHardwareCreateAggregateDevice(properties as CFDictionary, &aggregate), .connectOutput)
            if extraInput == nil {
                try check(HAL.setList([output.uid], on: aggregate, kAudioAggregateDevicePropertyFullSubDeviceList), .connectOutput)
            }

            if let description {
                description.name = "Separatit"
                description.isPrivate = true
                description.muteBehavior = request.separate ? .mutedWhenTapped : .unmuted
                try check(AudioHardwareCreateProcessTap(description, &tap), .createCapture, permission: true)
                let uid = HAL.string(tap, kAudioTapPropertyUID) ?? description.uuid.uuidString
                try check(HAL.setList([uid], on: aggregate, kAudioAggregateDevicePropertyTapList), .connectCapture, permission: true)
                // HAL appends tap channels after all subdevice input streams.
                tapChannel = inputCount
                inputCount += 2
            }

            var ready = false
            for _ in 0..<80 {
                ready = HAL.channelCount(aggregate, scope: outputScope) >= output.outputs
                    && HAL.channelCount(aggregate, scope: inputScope) >= inputCount
                if ready { break }
                Thread.sleep(forTimeInterval: 0.025)
            }
            guard ready else { throw RouteError.noChannels }

            let stereo = HAL.stereoChannels(output.id)
            leftChannel = stereo.0 < output.outputs ? stereo.0 : 0
            rightChannel = output.outputs < 2 ? nil : (stereo.1 < output.outputs ? stereo.1 : 1)
            if rightChannel == leftChannel { rightChannel = leftChannel == 0 ? 1 : 0 }
            try validateFormat(inputScope)
            try validateFormat(outputScope)
            let rate = HAL.read(aggregate, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0
            guard (8_000...384_000).contains(rate) else { throw RouteError.unsupportedRate }
            outputRate = rate
            jamGain = JamGain(level: controls.jamTarget, rate: rate)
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
                    midiMonitor = try MIDIPracticeMonitor(endpoint: endpoint, rate: rate, notes: notes)
                    instrumentLoadFailed = true
                }
            }
            if request.separate, description != nil {
                renderer = try StemRender(rate: Int(rate.rounded()), tier: request.tier, controls: controls, meters: meters)
            }

            let callback: AudioDeviceIOProc = { _, _, input, _, output, _, context in
                guard let context else { return noErr }
                Unmanaged<AudioRoute>.fromOpaque(context).takeUnretainedValue().render(input, output)
                return noErr
            }
            try check(AudioDeviceCreateIOProcID(aggregate, callback, Unmanaged.passUnretained(self).toOpaque(), &proc), .prepareProcessing)
            try check(AudioDeviceStart(aggregate, proc), .startProcessing, permission: true)
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    var latency: Int { renderer?.latencyMilliseconds ?? 0 }
    var callbackCount: UInt64 { callbacks.load(ordering: .relaxed) }
    var hasSignal: Bool { renderer?.hasSignal.load(ordering: .relaxed) ?? false }
    var hasFailed: Bool { renderer?.workerFailed == true }

    var recordingFailed: Bool { recordingError.load(ordering: .relaxed) }

    @discardableResult func startRecording() throws -> OutputRecording {
        let take = try OutputRecording(rate: outputRate, stereo: rightChannel != nil)
        guard attachRecording(take) else { throw OutputRecording.Failure.unavailable }
        return take
    }

    func attachRecording(_ take: OutputRecording) -> Bool {
        guard proc != nil, !recordingArmed.load(ordering: .relaxed),
              take.matches(rate: outputRate, stereo: rightChannel != nil), !take.failed else { return false }
        recording.withLock { $0 = take }
        recordingError.store(false, ordering: .relaxed)
        recordingArmed.store(true, ordering: .relaxed)
        return true
    }

    @discardableResult func detachRecording() -> OutputRecording? {
        recordingArmed.store(false, ordering: .relaxed)
        return recording.withLock { active in
            let take = active
            active = nil
            return take
        }
    }

    func stopRecording() -> RecordingTake? { detachRecording()?.finish() }

    func stop() {
        if let proc {
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
            self.proc = nil
        }
        if aggregate != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregate)
            aggregate = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
        renderer = nil
        midiMonitor = nil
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

    private func render(_ input: UnsafePointer<AudioBufferList>, _ output: UnsafeMutablePointer<AudioBufferList>) {
        callbacks.wrappingAdd(1, ordering: .relaxed)
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        guard let outputL = AudioChannel.find(leftChannel, in: outputs) else { return }
        let outputR = rightChannel.flatMap { AudioChannel.find($0, in: outputs) }
        if rightChannel != nil && outputR == nil { return }

        var original: (AudioChannel, AudioChannel)?
        if let tapChannel,
           let inputL = AudioChannel.find(tapChannel, in: inputs),
           let inputR = AudioChannel.find(tapChannel + 1, in: inputs) {
            if let renderer {
                renderer.render(inputL: inputL, inputR: inputR, outputL: outputL, outputR: outputR)
            } else {
                original = (inputL, inputR)
            }
        }

        // Practice audio is mixed at the device rate after the model's delay line.
        jamGain.target = controls.jamTarget
        var jamPeak: Float = 0
        if let instrumentChannel, let live = AudioChannel.find(instrumentChannel, in: inputs) {
            let frames = min(live.frames, outputL.frames, outputR?.frames ?? outputL.frames)
            for frame in 0..<frames {
                let sample = live[frame] * jamGain.next()
                outputL[frame] = monitorSum(outputL[frame], sample)
                if let outputR { outputR[frame] = monitorSum(outputR[frame], sample) }
                jamPeak = max(jamPeak, abs(sample))
            }
        } else if let midiMonitor {
            jamPeak = midiMonitor.mix(into: outputL, right: outputR, gain: &jamGain)
        }
        meters.recordJam(jamPeak)
        if recordingArmed.load(ordering: .relaxed) {
            _ = recording.withLockIfAvailable { take in
                // An unmuted tap is already playing through macOS. Add it only to the WAV.
                take?.append(outputL, outputR, mutedStems: renderer == nil ? nil : controls.mutedStems,
                             original: original, hasJam: instrumentChannel != nil || midiMonitor != nil)
                if take?.failed == true { recordingError.store(true, ordering: .relaxed) }
            }
        }
    }

    private func check(_ status: OSStatus, _ step: RouteError.Step, permission: Bool = false) throws {
        guard status != noErr else { return }
        NSLog("Separatit Core Audio: %@ (%d)", step.rawValue, status)
        throw RouteError.coreAudio(step, suggestsPermission: permission)
    }
}
