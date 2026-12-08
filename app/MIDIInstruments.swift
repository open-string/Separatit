import AppKit
import AudioToolbox
import AVFoundation
import CoreAudioKit

struct MIDIInstrument: Equatable, Identifiable {
    enum Source: Equatable {
        case piano
        case synthDrums
        case audioUnit(type: UInt32, subtype: UInt32, manufacturer: UInt32)
        case vst(path: String, classID: String)
    }

    let id: String
    let name: String
    let source: Source

    static let piano = Self(id: "piano", name: "Piano", source: .piano)
    static let synthDrums = Self(id: "synth-drums", name: "Synth Drum Kit", source: .synthDrums)
    static let builtIns = [synthDrums, piano]

    var format: String {
        switch source {
        case .piano, .synthDrums: ""
        case .audioUnit: "AU"
        case .vst(let path, _): path.lowercased().hasSuffix(".vst3") ? "VST3" : "VST2"
        }
    }

    var isPlugin: Bool { !format.isEmpty }

    static func available() -> [Self] {
        (audioUnits() + vstInstruments()).sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            if order != .orderedSame { return order == .orderedAscending }
            if $0.format != $1.format { return $0.format < $1.format }
            return $0.id < $1.id
        }
    }

    private static func audioUnits() -> [Self] {
        var found: [Self] = []
        var filter = AudioComponentDescription()
        filter.componentType = kAudioUnitType_MusicDevice
        var current: AudioComponent?
        while let component = AudioComponentFindNext(current, &filter) {
            current = component
            var description = AudioComponentDescription()
            var name: Unmanaged<CFString>?
            guard AudioComponentGetDescription(component, &description) == noErr,
                  description.componentSubType != kAudioUnitSubType_DLSSynth || description.componentManufacturer != kAudioUnitManufacturer_Apple,
                  AudioComponentCopyName(component, &name) == noErr, let name else { continue }
            let title = name.takeRetainedValue() as String
            let type = description.componentType
            let subtype = description.componentSubType
            let manufacturer = description.componentManufacturer
            found.append(Self(id: "au:\(type):\(subtype):\(manufacturer)", name: title,
                              source: .audioUnit(type: type, subtype: subtype, manufacturer: manufacturer)))
        }
        return found
    }

    private struct VSTClass: Decodable {
        let id: String
        let name: String
    }

    private static func vstInstruments() -> [Self] {
        let manager = FileManager.default
        let probe = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/StemMixerPluginProbe")
        guard manager.isExecutableFile(atPath: probe.path) else { return [] }

        let roots = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Audio/Plug-Ins"),
            URL(fileURLWithPath: "/Library/Audio/Plug-Ins")
        ]
        var bundles: Set<URL> = []
        for root in roots {
            for format in ["VST3", "VST"] {
                guard let entries = manager.enumerator(at: root.appendingPathComponent(format), includingPropertiesForKeys: nil,
                                                       options: [.skipsHiddenFiles]) else { continue }
                for case let entry as URL in entries where entry.pathExtension.caseInsensitiveCompare(format) == .orderedSame {
                    entries.skipDescendants()
                    bundles.insert(entry.resolvingSymlinksInPath())
                }
            }
        }

        // Each bundle has its own worker so a broken or stalled factory does not
        // keep other instruments out of the list or crash the running mixer.
        let scanDir = manager.temporaryDirectory.appendingPathComponent("StemMixerPlugins-\(UUID().uuidString)")
        guard (try? manager.createDirectory(at: scanDir, withIntermediateDirectories: false)) != nil else { return [] }
        defer { try? manager.removeItem(at: scanDir) }
        return bundles.sorted(by: { $0.path < $1.path }).enumerated().flatMap { index, bundle -> [Self] in
            let resultURL = scanDir.appendingPathComponent("\(index).json")
            let process = Process()
            process.executableURL = probe
            process.arguments = [bundle.path, resultURL.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let finished = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in finished.signal() }
            do { try process.run() } catch { return [] }
            if finished.wait(timeout: .now() + 8) == .timedOut {
                if process.isRunning { process.terminate() }
                if finished.wait(timeout: .now() + 1) == .timedOut && process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
                return []
            }
            guard process.terminationStatus == 0,
                  let data = try? Data(contentsOf: resultURL),
                  let classes = try? JSONDecoder().decode([VSTClass].self, from: data) else { return [] }
            return classes.map { item in
                Self(id: "vst:\(bundle.path)#\(item.id)", name: item.name,
                     source: .vst(path: bundle.path, classID: item.id))
            }
        }
    }
}

@MainActor final class InstrumentEditor: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var monitor: MIDIPracticeMonitor?
    private var request = UUID()

    func show(_ instrument: MIDIPracticeMonitor, name: String, unavailable: @escaping () -> Void) {
        if monitor === instrument, let window {
            window.makeKeyAndOrderFront(nil)
            return
        }

        close()
        let id = request
        monitor = instrument
        instrument.requestEditor { [weak self] controller in
            guard let self, self.request == id else { return }
            guard let controller else {
                self.close()
                unavailable()
                return
            }

            let view = controller.view
            let size = controller.preferredContentSize
            let width = size.width > 0 ? size.width : max(340, view.frame.width)
            let height = size.height > 0 ? size.height : max(200, view.frame.height)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = name
            window.contentViewController = controller
            window.setContentSize(NSSize(width: width, height: height))
            window.delegate = self
            self.window = window
            window.center()
            window.makeKeyAndOrderFront(nil)
        }
    }

    func close() {
        request = UUID()
        if let window {
            window.close()
        } else {
            monitor?.removeEditor()
            monitor = nil
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        request = UUID()
        monitor?.removeEditor()
        window.contentViewController = nil
        self.window = nil
        monitor = nil
    }
}
