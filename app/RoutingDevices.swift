import AppKit
import CoreAudio
import CoreMIDI
import Foundation

struct AudioEndpoint: Equatable, Identifiable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let rate: Float64
    let inputs: Int
    let outputs: Int
    let loopback: Bool
    let headphones: Bool

    static func available() -> [AudioEndpoint] {
        HAL.objectIDs(HAL.system, kAudioHardwarePropertyDevices).compactMap { id in
            guard let uid = HAL.string(id, kAudioDevicePropertyDeviceUID),
                  !uid.hasPrefix("app.sonicanvas.stemmixer."),
                  let name = HAL.string(id, kAudioObjectPropertyName),
                  let rate = HAL.read(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)),
                  (8_000...384_000).contains(rate) else { return nil }
            let inputs = HAL.channelCount(id, scope: kAudioObjectPropertyScopeInput)
            let outputs = HAL.channelCount(id, scope: kAudioObjectPropertyScopeOutput)
            guard inputs > 0 || outputs > 0 else { return nil }
            let transport = HAL.read(id, kAudioDevicePropertyTransportType, initial: UInt32(0))
            let headphones = outputs > 0 && usesHeadphoneOutput(id, builtIn: transport == kAudioDeviceTransportTypeBuiltIn)
            return AudioEndpoint(id: id, uid: uid, name: name, rate: rate, inputs: inputs, outputs: outputs,
                                 loopback: transport == kAudioDeviceTransportTypeVirtual, headphones: headphones)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func usesHeadphoneOutput(_ id: AudioDeviceID, builtIn: Bool) -> Bool {
        let scope = kAudioObjectPropertyScopeOutput
        let streams = HAL.objectIDs(id, kAudioDevicePropertyStreams, scope: scope)
        let headphoneStream = streams.contains {
            HAL.read($0, kAudioStreamPropertyTerminalType, initial: UInt32(0)) == kAudioStreamTerminalTypeHeadphones
        }
        // Some Macs expose the jack through the same device as the speakers.
        guard builtIn else { return headphoneStream }
        for element in [kAudioObjectPropertyElementMain, 1] {
            var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyJackIsConnected,
                                                     mScope: scope, mElement: element)
            var connected: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(id, &address, 0, nil, &size, &connected) == noErr {
                return connected != 0
            }
        }
        return headphoneStream
    }

    static var defaultOutputID: AudioDeviceID? {
        HAL.read(HAL.system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioDeviceID(0))
    }
}

struct MIDIEndpoint: Equatable, Identifiable {
    let id: MIDIUniqueID
    let endpoint: MIDIEndpointRef
    let name: String

    static func available() -> [MIDIEndpoint] {
        (0..<MIDIGetNumberOfSources()).compactMap { index in
            let source = MIDIGetSource(index)
            var identifier: MIDIUniqueID = 0
            var offline: Int32 = 0
            guard source != 0, MIDIObjectGetIntegerProperty(source, kMIDIPropertyUniqueID, &identifier) == noErr else { return nil }
            _ = MIDIObjectGetIntegerProperty(source, kMIDIPropertyOffline, &offline)
            guard offline == 0 else { return nil }
            var name: Unmanaged<CFString>?
            _ = MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name)
            let displayName = name.map { $0.takeRetainedValue() as String } ?? "MIDI \(identifier)"
            return MIDIEndpoint(id: identifier, endpoint: source, name: displayName)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

enum PracticeSelection: Hashable {
    case audio(String, Int)
    case midi(MIDIUniqueID)
    case keyboard

    var usesMIDI: Bool {
        switch self {
        case .midi, .keyboard: true
        case .audio: false
        }
    }
}

enum PracticeInput: Equatable {
    case audio(AudioEndpoint, Int)
    case midi(MIDIEndpoint, MIDIInstrument)
    case keyboard(MIDIInstrument)

    var midiInstrument: MIDIInstrument? {
        switch self {
        case .midi(_, let instrument), .keyboard(let instrument): instrument
        case .audio: nil
        }
    }
}

struct VirtualAudioDevice {
    // Keep the UID so existing sessions in recording apps still refer to the same device.
    static let twoTrackOutput = Self(uid: "SonicanvasVA_StemMixerTwoTrack_UID", name: "Virtual Device", channels: 2)
    static let systemInput = Self(uid: "SonicanvasVA_StemMixerSystem_UID", name: "Separatit System Audio", channels: 2)
    let uid: String
    let name: String
    let channels: Int

    private static let bundleID = "audio.sonicanvas.virtualaudio"
    private static let configuration: AudioObjectPropertySelector = 0x77766367 // wvcg

    static func isTwoTrackOutput(_ endpoint: AudioEndpoint) -> Bool {
        guard endpoint.loopback, endpoint.inputs == 2, endpoint.outputs == 2, endpoint.uid != systemInput.uid else {
            return false
        }
        return endpoint.uid == twoTrackOutput.uid
            || (endpoint.uid.hasPrefix("SonicanvasVA_") && endpoint.name == twoTrackOutput.name)
    }

    static var driverID: AudioObjectID? {
        HAL.objectIDs(HAL.system, kAudioHardwarePropertyPlugInList).first {
            HAL.string($0, kAudioPlugInPropertyBundleID) == bundleID
        }
    }

    static func openInstaller() -> Bool {
        guard let url = Bundle.main.url(forResource: "Separatit Virtual Audio", withExtension: "pkg") else { return false }
        return NSWorkspace.shared.open(url)
    }

    func create() throws -> AudioEndpoint {
        if let existing = AudioEndpoint.available().first(where: { $0.uid == uid }) {
            guard existing.inputs == channels && existing.outputs == channels else { throw RouteError.virtualOutput }
            return existing
        }
        guard let driverID = Self.driverID else { throw RouteError.virtualOutput }
        try Self.configure(driverID: driverID, command: ["action": "add", "uid": uid, "name": name, "channels": channels])
        for _ in 0..<40 {
            if let endpoint = AudioEndpoint.available().first(where: { $0.uid == uid && $0.inputs == channels && $0.outputs == channels }) {
                return endpoint
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        throw RouteError.virtualOutput
    }

    private static func configure(driverID: AudioObjectID, command: [String: Any]) throws {
        var address = HAL.address(configuration)
        var data = command as CFDictionary
        let status = withUnsafePointer(to: &data) {
            AudioObjectSetPropertyData(driverID, &address, 0, nil, UInt32(MemoryLayout<CFDictionary>.size), $0)
        }
        guard status == noErr else {
            NSLog("Separatit virtual output: %d", status)
            throw RouteError.virtualOutput
        }
    }
}

/// Early Sonoma can route playback to a loopback device as the system's default output.
/// The aggregate monitors its input and sends the mix to the person's original output.
final class LegacySystemOutput {
    private static let recoveryKey = "legacySystemAudioOutput"
    private let capture: AudioEndpoint
    private let originalID: AudioDeviceID
    private let originalUID: String
    private var ownsOutput = false

    init(capture: AudioEndpoint) throws {
        guard let originalID = AudioEndpoint.defaultOutputID,
              let originalUID = HAL.string(originalID, kAudioDevicePropertyDeviceUID),
              originalUID != capture.uid else { throw RouteError.systemAudioUnavailable }
        self.capture = capture
        self.originalID = originalID
        self.originalUID = originalUID
    }

    func start() throws {
        guard AudioEndpoint.defaultOutputID == originalID else { throw RouteError.systemOutputChanged }
        UserDefaults.standard.set(["uid": originalUID, "pid": getpid()], forKey: Self.recoveryKey)
        ownsOutput = true
        guard Self.setDefaultOutput(capture.id) else { throw RouteError.systemAudioUnavailable }
    }

    func stop() {
        guard ownsOutput else { return }
        Self.restore()
        ownsOutput = false
    }

    static func isCaptureDevice(_ id: AudioDeviceID?) -> Bool {
        guard let id else { return false }
        return HAL.string(id, kAudioDevicePropertyDeviceUID) == VirtualAudioDevice.systemInput.uid
    }

    static func monitorOutputID(_ defaultID: AudioDeviceID?, devices: [AudioEndpoint]) -> AudioDeviceID? {
        isCaptureDevice(defaultID) ? restorationDevice(in: devices)?.id : defaultID
    }

    static func recoverAfterExit() {
        guard let recovery = UserDefaults.standard.dictionary(forKey: recoveryKey) else { return }
        if let pid = recovery["pid"] as? NSNumber, pid.int32Value != getpid(),
           let app = NSRunningApplication(processIdentifier: pid.int32Value),
           app.bundleIdentifier == Bundle.main.bundleIdentifier { return }
        restore()
    }

    private static func restore() {
        // Keep a new output selected in System Settings while separation was running.
        if isCaptureDevice(AudioEndpoint.defaultOutputID) {
            guard let target = restorationDevice(in: AudioEndpoint.available()), setDefaultOutput(target.id) else { return }
        }
        UserDefaults.standard.removeObject(forKey: recoveryKey)
    }

    private static func restorationDevice(in devices: [AudioEndpoint]) -> AudioEndpoint? {
        let uid = UserDefaults.standard.dictionary(forKey: recoveryKey)?["uid"] as? String
        let outputs = devices.filter { $0.outputs > 0 && $0.uid != VirtualAudioDevice.systemInput.uid }
        let systemID = HAL.read(HAL.system, kAudioHardwarePropertyDefaultSystemOutputDevice, initial: AudioDeviceID(0))
        return outputs.first { $0.uid == uid } ?? outputs.first { $0.id == systemID }
            ?? outputs.first { !$0.loopback } ?? outputs.first
    }

    private static func setDefaultOutput(_ id: AudioDeviceID) -> Bool {
        var address = HAL.address(kAudioHardwarePropertyDefaultOutputDevice)
        var device = id
        let status = AudioObjectSetPropertyData(HAL.system, &address, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &device)
        if status != noErr { NSLog("Separatit default audio output: %d", status) }
        return status == noErr
    }
}
