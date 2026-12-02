import Combine
import SwiftUI

/// Keeps the mixer within reach in the menu bar. Minimizing hides the window there instead of in the Dock.
/// Clicking the icon opens a panel with the start button and the tracks. Right-clicking it opens a menu.
@MainActor final class MenuBar: NSObject, NSPopoverDelegate {
    static let key = "showInMenuBar"

    static var isEnabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// True while the window is hidden in the menu bar. Hiding it counts as closing the last window.
    private(set) var holdsWindow = false

    private let mixer: MixerModel
    private weak var window: NSWindow?
    private var item: NSStatusItem?
    private var activity: NSObjectProtocol?
    private var subscriptions: Set<AnyCancellable> = []
    private lazy var panel: NSPopover = {
        let panel = NSPopover()
        panel.behavior = .transient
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
        NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification).sink { [weak self] in
            // Double-clicking the title bar can minimize without using the button.
            guard let self, let window, $0.object as? NSWindow === window, item != nil else { return }
            hide()
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification).sink { [weak self] in
            guard let self, let window, $0.object as? NSWindow === window else { return }
            self.mixer.closeAuxiliaryWindows()
        }.store(in: &subscriptions)
    }

    /// Takes over the minimize button, which ⌘M also uses.
    func attach(_ window: NSWindow) {
        self.window = window
        let button = window.standardWindowButton(.miniaturizeButton)
        button?.target = self
        button?.action = #selector(minimize)
    }

    func setVisible(_ visible: Bool) {
        if !visible {
            closePanel()
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            // Without the icon, there would be no way back to a hidden window.
            if holdsWindow { show() }
        } else if item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = Self.icon
            item.button?.toolTip = "Separatit"
            item.button?.setAccessibilityLabel("Separatit")
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            self.item = item
        }
    }

    @objc func show() {
        holdsWindow = false
        NSApp.setActivationPolicy(.regular)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func hide() {
        holdsWindow = true
        for other in NSApp.windows where other !== window && other.isVisible && other.styleMask.contains(.titled) {
            other.close()
        }
        window?.orderOut(nil)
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
    }

    private func closePanel() {
        guard panel.isShown else { return }
        panel.close()
        item?.button?.highlight(false)
    }

    private func openWindow() {
        closePanel()
        show()
    }

    /// A click on the icon closes the panel in clicked(). Closing it here as well would open it again on the same click.
    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDown || event.type == .rightMouseDown else { return true }
        return event.window !== item?.button?.window
    }

    func popoverDidClose(_ notification: Notification) { item?.button?.highlight(false) }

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
            ? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Playing or recording audio")
            : nil
    }

    /// The app icon's mark, as a template that macOS colors to suit the menu bar.
    private static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { bounds in
            NSColor.black.setFill()
            NSBezierPath(cgPath: SplitMark(lineWidth: 1.5).path(in: bounds).cgPath).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// Hands over the window that a SwiftUI view ends up in.
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Reader(found: found) }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class Reader: NSView {
        private let found: (NSWindow) -> Void

        init(found: @escaping (NSWindow) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { found(window) }
        }
    }
}
