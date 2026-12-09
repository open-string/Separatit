import AppKit
import UniformTypeIdentifiers

/// Keeps recent app events only. Callers record fixed labels, hardware names and numeric counters
/// from the control queue or UI. Never pass captured audio, device IDs, paths or exception messages.
final class DiagnosticLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events = [String]()
    private let origin = ProcessInfo.processInfo.systemUptime

    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        return "\(version) (\(build))"
    }

    static let system: String = {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var processor = [CChar](repeating: 0, count: 128)
        var size = processor.count
        let cpu = sysctlbyname("machdep.cpu.brand_string", &processor, &size, nil, 0) == 0
            ? String(cString: processor) : "Apple Silicon"
        return "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) · \(cpu)"
    }()

    static var issueURL: URL {
        var url = URLComponents(string: "https://github.com/open-string/seperatit-downloads/issues/new")!
        url.queryItems = [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "version", value: version),
            URLQueryItem(name: "system", value: system)
        ]
        return url.url!
    }

    func record(_ event: String) {
        let seconds = Int(ProcessInfo.processInfo.systemUptime - origin)
        lock.lock()
        if events.count == 120 { events.removeFirst() }
        events.append("+\(seconds)s \(event)")
        lock.unlock()
    }

    func report() -> String {
        lock.lock()
        let recent = events.joined(separator: "\n")
        lock.unlock()
        return "Separatit \(Self.version)\n\(Self.system)\n\n\(recent)\n"
    }

    @MainActor func export(language: AppLanguage) {
        let text = report()
        let alert = NSAlert()
        alert.messageText = language.practiceText("diagnostics.export")
        alert.informativeText = language.practiceText("diagnostics.publicNotice")
        alert.addButton(withTitle: language.practiceText("diagnostics.save"))
        alert.addButton(withTitle: language.practiceText("cancel"))

        let preview = NSTextView(frame: NSRect(x: 0, y: 0, width: 460, height: 200))
        preview.string = text
        preview.isEditable = false
        preview.isVerticallyResizable = true
        preview.textContainer?.widthTracksTextView = true
        preview.autoresizingMask = [.width]
        preview.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        preview.textContainerInset = NSSize(width: 8, height: 8)
        let scroll = NSScrollView(frame: preview.frame)
        scroll.hasVerticalScroller = true
        scroll.documentView = preview
        alert.accessoryView = scroll

        func saveReport(_ response: NSApplication.ModalResponse) {
            guard response == .alertFirstButtonReturn else { return }
            let save = NSSavePanel()
            save.allowedContentTypes = [.plainText]
            save.nameFieldStringValue = "Separatit-diagnostics.txt"
            save.begin { choice in
                guard choice == .OK, let url = save.url else { return }
                do { try text.write(to: url, atomically: true, encoding: .utf8) }
                catch { NSAlert(error: error).runModal() }
            }
        }

        if let window = NSApp.keyWindow {
            alert.beginSheetModal(for: window, completionHandler: saveReport)
        } else {
            saveReport(alert.runModal())
        }
    }
}

/// A single stall is recoverable. Fail open after two consecutive intervals of sustained starvation.
struct SeparationHealth {
    private let start: ContinuousClock.Instant
    private var previous: (time: ContinuousClock.Instant, frames: Int64)?
    private var previousOverload = false

    init(start: ContinuousClock.Instant = .now) { self.start = start }

    mutating func overloaded(_ frames: Int64, now: ContinuousClock.Instant = .now) -> Bool {
        guard start.duration(to: now) >= .seconds(3) else { return false }
        guard let previous else {
            self.previous = (now, frames)
            return false
        }
        let elapsed = previous.time.duration(to: now)
        guard elapsed >= .seconds(1) else { return false }
        self.previous = (now, frames)
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let overloaded = seconds <= 3 && Double(frames - previous.frames) > 24_000 * seconds
        defer { previousOverload = overloaded }
        return overloaded && previousOverload
    }
}
