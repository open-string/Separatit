import CoreAudio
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

struct SystemOutput: Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String?
    let rate: Int

    static func current() -> SystemOutput? {
        guard let id = HAL.read(HAL.system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioDeviceID(0)),
              id != kAudioObjectUnknown,
              let uid = HAL.string(id, kAudioDevicePropertyDeviceUID),
              let rate = HAL.read(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)),
              (8_000...384_000).contains(rate) else { return nil }
        return SystemOutput(id: id, uid: uid, name: HAL.string(id, kAudioObjectPropertyName), rate: Int(rate.rounded()))
    }
}

enum CaptureSource: Equatable {
    case system
    case application([AudioObjectID])
}

struct RouteRequest: Equatable {
    let source: CaptureSource
    let output: SystemOutput
}

final class AudioRoute {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var renderer: StemRender?
    private let callbacks = Atomic<UInt64>(0)
    private var tapChannel = 0
    private var leftChannel = 0
    private var rightChannel: Int?

    init(request: RouteRequest, controls: MixControls, meters: MixMeters) throws {
        let output = request.output
        let description: CATapDescription
        switch request.source {
        case .system:
            // Render in the same process excluded here, so system capture cannot feed back.
            guard let ownProcess = HAL.processID(for: getpid()) else {
                throw RouteError.noFeedbackGuard
            }
            description = CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcess])
        case .application(let processes):
            description = CATapDescription(stereoMixdownOfProcesses: processes)
        }
        description.name = "Stem Mixer"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped

        do {
            try check(AudioHardwareCreateProcessTap(description, &tap), .createCapture, permission: true)
            let uid = HAL.string(tap, kAudioTapPropertyUID) ?? description.uuid.uuidString
            let properties: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Stem Mixer",
                kAudioAggregateDeviceUIDKey: "app.sonicanvas.stemmixer." + UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
            ]
            try check(AudioHardwareCreateAggregateDevice(properties as CFDictionary, &aggregate), .connectOutput)
            // The physical output is the clock for both halves of this private aggregate.
            // Setting the subdevice list after creation follows the existing Sonicanvas tap path.
            try check(HAL.setList([output.uid], on: aggregate, kAudioAggregateDevicePropertyFullSubDeviceList), .connectOutput)
            try check(HAL.setList([uid], on: aggregate, kAudioAggregateDevicePropertyTapList), .connectCapture, permission: true)

            let inputScope = kAudioObjectPropertyScopeInput
            let outputScope = kAudioObjectPropertyScopeOutput
            // HAL appends tap input channels after any inputs on the physical subdevice.
            tapChannel = HAL.channelCount(output.id, scope: inputScope)
            var outputCount = 0
            for _ in 0..<80 {
                outputCount = HAL.channelCount(aggregate, scope: outputScope)
                if outputCount > 0, HAL.channelCount(aggregate, scope: inputScope) >= tapChannel + 2 { break }
                Thread.sleep(forTimeInterval: 0.025)
            }
            guard outputCount > 0, HAL.channelCount(aggregate, scope: inputScope) >= tapChannel + 2 else {
                throw RouteError.noChannels
            }
            let stereo = HAL.stereoChannels(output.id)
            leftChannel = stereo.0 < outputCount ? stereo.0 : 0
            rightChannel = outputCount < 2 ? nil : (stereo.1 < outputCount ? stereo.1 : 1)
            if rightChannel == leftChannel { rightChannel = leftChannel == 0 ? 1 : 0 }
            try validateFormat(inputScope)
            try validateFormat(outputScope)
            let rate = HAL.read(aggregate, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0
            guard (8_000...384_000).contains(rate) else {
                throw RouteError.unsupportedRate
            }
            renderer = try StemRender(rate: Int(rate.rounded()), controls: controls, meters: meters)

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
        guard let renderer else { return }
        guard let inputL = AudioChannel.find(tapChannel, in: inputs),
              let inputR = AudioChannel.find(tapChannel + 1, in: inputs),
              let outputL = AudioChannel.find(leftChannel, in: outputs) else { return }
        let outputR = rightChannel.flatMap { AudioChannel.find($0, in: outputs) }
        // An idle tap or a device switch can leave a buffer without samples.
        if rightChannel != nil && outputR == nil { return }
        renderer.render(inputL: inputL, inputR: inputR, outputL: outputL, outputR: outputR)
    }

    private func check(_ status: OSStatus, _ step: RouteError.Step, permission: Bool = false) throws {
        guard status != noErr else { return }
        NSLog("Stem Mixer Core Audio: %@ (%d)", step.rawValue, status)
        throw RouteError.coreAudio(step, suggestsPermission: permission)
    }
}
