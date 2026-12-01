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
            return AudioEndpoint(id: id, uid: uid, name: name, rate: rate, inputs: inputs, outputs: outputs,
                                 loopback: transport == kAudioDeviceTransportTypeVirtual)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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

enum VirtualOutput {
    static let uid = "SonicanvasVA_StemMixerMono_UID"
    static let name = "Stem Mixer Mono"
    private static let bundleID = "audio.sonicanvas.virtualaudio"
    private static let configuration: AudioObjectPropertySelector = 0x77766367 // wvcg

    static var driverID: AudioObjectID? {
        HAL.objectIDs(HAL.system, kAudioHardwarePropertyPlugInList).first {
            HAL.string($0, kAudioPlugInPropertyBundleID) == bundleID
        }
    }

    static func create() throws {
        if let existing = AudioEndpoint.available().first(where: { $0.uid == uid }) {
            guard existing.inputs == 1 && existing.outputs == 1 else { throw RouteError.virtualOutput }
            return
        }
        guard let driverID else { throw RouteError.virtualOutput }
        try configure(driverID: driverID, command: ["action": "add", "uid": uid, "name": name, "channels": 1])
        for _ in 0..<40 {
            if AudioEndpoint.available().contains(where: { $0.uid == uid && $0.inputs == 1 && $0.outputs == 1 }) { return }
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
            NSLog("Stem Mixer virtual output: %d", status)
            throw RouteError.virtualOutput
        }
    }
}
