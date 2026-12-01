import Combine
import SwiftUI

/// Keeps the mixer within reach in the menu bar. Minimizing hides the window there instead of in the Dock.
@MainActor final class MenuBar: NSObject {
    static let key = "showInMenuBar"

    static var isEnabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// True while the window is hidden in the menu bar. Hiding it counts as closing the last window.
    private(set) var holdsWindow = false

    private let mixer: MixerModel
    private weak var window: NSWindow?
    private var item: NSStatusItem?
    private var activity: NSObjectProtocol?
    private var subscriptions: Set<AnyCancellable> = []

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
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            // Without the icon, there would be no way back to a hidden window.
            if holdsWindow { show() }
        } else if item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = Self.icon
            item.button?.toolTip = "Stem Mixer"
            item.button?.setAccessibilityLabel("Stem Mixer")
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
            showMenu()
        } else if NSApp.isActive, window?.isVisible == true {
            hide()
        } else {
            show()
        }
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
            ? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Playing or recording audio")
            : nil
    }

    /// The app icon's four faders, as a template that macOS colors to suit the menu bar.
    private static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { bounds in
            let dot: CGFloat = 4, line: CGFloat = 1, gap: CGFloat = 1
            for (index, level) in [0.42, 0.42, 0.82, 0.42].enumerated() {
                let x = CGFloat(index) * 5
                let y = (level * (bounds.height - dot)).rounded()
                let top = y + dot + gap
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: dot, height: dot)).fill()
                NSRect(x: x + (dot - line) / 2, y: 0, width: line, height: max(0, y - gap)).fill()
                NSColor.black.withAlphaComponent(0.4).setFill()
                NSRect(x: x + (dot - line) / 2, y: top, width: line, height: max(0, bounds.height - top)).fill(using: .sourceOver)
            }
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
