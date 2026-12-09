import Combine
import SwiftUI

/// Keeps the mixer within reach after closing its window or minimizing to the menu bar.
/// Clicking the icon opens a panel with the start button and the tracks. Right-clicking it opens a menu.
@MainActor final class MenuBar: NSObject, NSPopoverDelegate {
    static let key = "showInMenuBar"

    static var isEnabled: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
    }

    /// True while the main window is tucked into the menu bar.
    private(set) var holdsWindow = false

    private let mixer: MixerModel
    private weak var window: NSWindow?
    private var windowClosed = false
    private var reopenMixer: (() -> Void)?
    private var item: NSStatusItem?
    private var runningDot: RunningDot?
    private var quitting = false
    private var activity: NSObjectProtocol?
    private var subscriptions: Set<AnyCancellable> = []
    /// Watch for a click or key that closes the panel, while it is open.
    private var monitors: [Any] = []
    private lazy var panel: NSPopover = {
        let panel = NSPopover()
        // The panel closes itself (see watchForDismissal), because a transient popover only closes on clicks
        // while the app is active, and a click on the icon would both close it and open it again.
        panel.behavior = .applicationDefined
        // Always dark grey and translucent, in light mode too. The panel's colors resolve to their dark variants.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self
        let content = NSHostingController(rootView: MenuBarPanel(model: mixer) { [weak self] in self?.openWindow() })
        // The panel grows and shrinks with its content, such as the Jam Track.
        content.sizingOptions = .preferredContentSize
        panel.contentViewController = content
        return panel
    }()

    init(mixer: MixerModel) {
        self.mixer = mixer
        super.init()
        // Without a visible window, App Nap could slow the mix down.
        mixer.$enabled.combineLatest(mixer.$practiceEnabled, mixer.$recordingState)
            .map { separates, jams, recording in separates || jams || recording.capturesAudio }
            .removeDuplicates()
            .sink { [weak self] in self?.keepAwake($0) }
            .store(in: &subscriptions)
        mixer.$separationRunning.combineLatest(mixer.$recordingState)
            .sink { [weak self] running, recording in
                self?.updateIndicator(running, recording: recording.capturesAudio)
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification).sink { [weak self] in
            // Double-clicking the title bar can minimize without using the button.
            guard let self, let window, $0.object as? NSWindow === window, item != nil else { return }
            hide()
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification).sink { [weak self] _ in
            self?.closePanel()
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification).sink { [weak self] in
            guard let self, let window, $0.object as? NSWindow === window, !quitting else { return }
            // SwiftUI can reuse this same NSWindow when the scene is reopened.
            self.windowClosed = true
            self.enterMenuBar(leaving: window)
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification).sink { [weak self] in
            guard let self, let window, $0.object as? NSWindow === window else { return }
            self.mixer.setPlaybackMeterVisible(!self.windowClosed && window.occlusionState.contains(.visible))
        }.store(in: &subscriptions)
    }

    /// Takes over the minimize button, which ⌘M also uses.
    func attach(_ window: NSWindow, reopen: @escaping () -> Void) {
        self.window = window
        reopenMixer = reopen
        mixer.setPlaybackMeterVisible(window.occlusionState.contains(.visible))
        let button = window.standardWindowButton(.miniaturizeButton)
        button?.target = self
        button?.action = #selector(minimize)
    }

    func setVisible(_ visible: Bool) {
        if !visible && !holdsWindow {
            closePanel()
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            runningDot = nil
        } else if item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = Self.icon
            item.button?.setAccessibilityLabel("Separatit")
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            self.item = item
            if let button = item.button {
                let dot = RunningDot()
                dot.translatesAutoresizingMaskIntoConstraints = false
                button.addSubview(dot)
                NSLayoutConstraint.activate([
                    dot.widthAnchor.constraint(equalToConstant: 5),
                    dot.heightAnchor.constraint(equalToConstant: 5),
                    dot.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: -8),
                    dot.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: 6)
                ])
                runningDot = dot
                updateIndicator(mixer.separationRunning, recording: mixer.recordingState.capturesAudio)
            }
        }
    }

    private func updateIndicator(_ running: Bool, recording: Bool) {
        runningDot?.isHidden = !running && !recording
        runningDot?.isRecording = recording
        let language = AppLanguage.saved
        let status = recording ? language.practiceText("recordingStatus") : running ? language.strings.separating : ""
        item?.button?.setAccessibilityValue(status)
        item?.button?.toolTip = status.isEmpty ? "Separatit" : "Separatit · " + status
    }

    func prepareToQuit() { quitting = true }

    @objc func show() {
        holdsWindow = false
        NSApp.setActivationPolicy(.regular)
        if let window, !windowClosed {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            windowClosed = false
            reopenMixer?()
        }
        NSApp.activate()
        setVisible(Self.isEnabled)
    }

    private func hide() {
        guard let window else { return }
        enterMenuBar(leaving: window)
        window.orderOut(nil)
    }

    private func enterMenuBar(leaving window: NSWindow) {
        holdsWindow = true
        mixer.setPlaybackMeterVisible(false)
        setVisible(true)
        mixer.closeAuxiliaryWindows()
        for other in NSApp.windows where other !== window && other.isVisible && other.styleMask.contains(.titled) {
            other.close()
        }
        NSApp.setActivationPolicy(.accessory)
    }

    @objc private func minimize(_ sender: Any?) {
        if item == nil { window?.miniaturize(sender) } else { hide() }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            closePanel()
            showMenu()
        } else if panel.isShown {
            closePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let button = item?.button else { return }
        // The panel takes keys, and closes on a click elsewhere, only while the app is active.
        NSApp.activate()
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.highlight(true)
        watchForDismissal()
    }

    private func closePanel() {
        stopWatching()
        guard panel.isShown else { return }
        panel.close()
        item?.button?.highlight(false)
    }

    /// A click anywhere but the panel closes it, in another app or in this one, and so does Esc.
    /// A click on the icon is left to clicked(), which closes the panel.
    private func watchForDismissal() {
        stopWatching()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.closePanel() }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown), handler: { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event } // Esc
                closePanel()
                return nil
            }
            let window = event.window
            if window !== panel.contentViewController?.view.window, window !== item?.button?.window { closePanel() }
            return event
        }) {
            monitors.append(monitor)
        }
    }

    private func stopWatching() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func openWindow() {
        closePanel()
        show()
    }

    func popoverDidClose(_ notification: Notification) {
        stopWatching()
        item?.button?.highlight(false)
    }

    private func showMenu() {
        item?.menu = makeMenu()
        item?.button?.performClick(nil)
        // With a menu set, a plain click would open it too.
        item?.menu = nil
    }

    private func makeMenu() -> NSMenu {
        let strings = AppLanguage.saved.strings
        let menu = NSMenu()
        menu.addItem(withTitle: strings.openMixer, action: #selector(show), keyEquivalent: "").target = self
        menu.addItem(withTitle: mixer.enabled ? strings.stop : strings.start, action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: strings.quit, action: #selector(NSApplication.terminate), keyEquivalent: "").target = NSApp
        return menu
    }

    @objc private func toggle() { mixer.toggle() }

    private func keepAwake(_ enabled: Bool) {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = enabled
            ? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Processing live audio")
            : nil
    }

    /// The app icon's mark, as a template that macOS colors to suit the menu bar.
    private static let icon: NSImage? = {
        guard let url = Bundle.main.url(forResource: "MenuBarWave", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 19, height: 7.2)
        image.isTemplate = true
        return image
    }()
}

/// Keep the waveform templated for both menu-bar appearances and draw the dot in color.
private final class RunningDot: NSView {
    var isRecording = false { didSet { needsDisplay = true } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        (isRecording ? NSColor.systemRed : .systemGreen).setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}

/// Configures the AppKit window that hosts the SwiftUI mixer.
struct WindowReader: NSViewRepresentable {
    let level: NSWindow.Level
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> Reader { Reader(level: level, found: found) }

    func updateNSView(_ view: Reader, context: Context) { view.level = level }

    final class Reader: NSView {
        var level: NSWindow.Level {
            didSet { applyLevel() }
        }
        private let found: (NSWindow) -> Void

        init(level: NSWindow.Level, found: @escaping (NSWindow) -> Void) {
            self.level = level
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyLevel()
            if let window { found(window) }
        }

        private func applyLevel() {
            guard let window, window.level != level else { return }
            window.level = level
        }
    }
}
