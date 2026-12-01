import AppKit
import CoreGraphics
import SwiftUI

@MainActor final class MusicalTyping: NSObject, ObservableObject, NSWindowDelegate {
    struct Key: Identifiable {
        let code: UInt16
        let label: String
        let semitone: Int
        // Black keys sit between two white keys.
        let position: Double
        var id: UInt16 { code }
    }

    static let white = [
        Key(code: 0, label: "A", semitone: 0, position: 0),
        Key(code: 1, label: "S", semitone: 2, position: 1),
        Key(code: 2, label: "D", semitone: 4, position: 2),
        Key(code: 3, label: "F", semitone: 5, position: 3),
        Key(code: 5, label: "G", semitone: 7, position: 4),
        Key(code: 4, label: "H", semitone: 9, position: 5),
        Key(code: 38, label: "J", semitone: 11, position: 6),
        Key(code: 40, label: "K", semitone: 12, position: 7),
        Key(code: 37, label: "L", semitone: 14, position: 8),
        Key(code: 41, label: ";", semitone: 16, position: 9),
    ]
    static let black = [
        Key(code: 13, label: "W", semitone: 1, position: 1),
        Key(code: 14, label: "E", semitone: 3, position: 2),
        Key(code: 17, label: "T", semitone: 6, position: 4),
        Key(code: 16, label: "Y", semitone: 8, position: 5),
        Key(code: 32, label: "U", semitone: 10, position: 6),
        Key(code: 31, label: "O", semitone: 13, position: 8),
        Key(code: 35, label: "P", semitone: 15, position: 9),
    ]
    private static let keys = Dictionary(uniqueKeysWithValues: (white + black).map { ($0.code, $0) })

    let notes = MIDINotes()
    @Published private(set) var base = 60
    @Published private(set) var velocity = 96
    @Published private(set) var sustain = false
    @Published private(set) var pressed: [UInt16: UInt8] = [:]
    @Published private(set) var backgroundAvailable = false
    private var bend: UInt16?
    private var modulation: UInt8 = 0
    private var ready = false
    private var window: NSPanel?
    private var keyboardEvents: Any?
    private var backgroundTap: CFMachPort?
    private var backgroundSource: CFRunLoopSource?
    private var requestedBackgroundAccess = false

    deinit {
        if let backgroundTap { CFMachPortInvalidate(backgroundTap) }
        if let keyboardEvents { NSEvent.removeMonitor(keyboardEvents) }
    }

    func show() {
        if let window { window.makeKeyAndOrderFront(nil); return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 376, height: 187),
                            styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = AppLanguage.saved.practiceText("musicalTyping")
        panel.contentViewController = NSHostingController(rootView: MusicalTypingView(keyboard: self))
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.center()
        window = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }

    func enable() {
        if keyboardEvents == nil {
            keyboardEvents = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                guard let self else { return event }
                return self.handleLocal(event)
            }
            NotificationCenter.default.addObserver(self, selector: #selector(releaseForegroundKeys),
                                                   name: NSApplication.didResignActiveNotification, object: NSApp)
        }
        if !requestedBackgroundAccess && !CGPreflightListenEventAccess() {
            requestedBackgroundAccess = true
            _ = CGRequestListenEventAccess()
        }
        refreshBackgroundAccess()
    }

    func disable() {
        setReady(false)
        if let keyboardEvents { NSEvent.removeMonitor(keyboardEvents) }
        keyboardEvents = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.didResignActiveNotification, object: NSApp)
        stopBackgroundMonitoring()
        close()
    }

    func refreshBackgroundAccess() {
        guard keyboardEvents != nil else { return }
        if let backgroundTap, CFMachPortIsValid(backgroundTap), CGEvent.tapIsEnabled(tap: backgroundTap) { return }
        stopBackgroundMonitoring()
        guard CGPreflightListenEventAccess() else { return }

        let events = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                         eventsOfInterest: events, callback: { _, type, event, context in
            if let context {
                MainActor.assumeIsolated {
                    Unmanaged<MusicalTyping>.fromOpaque(context).takeUnretainedValue().handleBackground(type, event)
                }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }
        backgroundTap = tap
        backgroundSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        backgroundAvailable = true
    }

    func openBackgroundSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func stopBackgroundMonitoring() {
        if let backgroundSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), backgroundSource, .commonModes) }
        if let backgroundTap { CFMachPortInvalidate(backgroundTap) }
        backgroundSource = nil
        backgroundTap = nil
        if backgroundAvailable {
            releaseKeys()
            backgroundAvailable = false
        }
    }

    private func handleBackground(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            releaseKeys()
            if let backgroundTap, CGPreflightListenEventAccess() {
                CGEvent.tapEnable(tap: backgroundTap, enable: true)
            } else {
                stopBackgroundMonitoring()
            }
            return
        }
        // AppKit already delivers these events to the local monitor while this app is active.
        guard !NSApp.isActive, type == .keyDown || type == .keyUp else { return }
        _ = handleKey(UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
                      down: type == .keyDown, repeating: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                      modified: !event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty)
    }

    private func handleLocal(_ event: NSEvent) -> NSEvent? {
        let panelFocused = window?.isKeyWindow == true
        let down = event.type == .keyDown
        if down && !panelFocused {
            // Keep text fields and save dialogs usable while the keyboard is selected.
            guard NSApp.modalWindow == nil, let keyWindow = NSApp.keyWindow, keyWindow.sheetParent == nil,
                  !(keyWindow.firstResponder is NSTextView) else { return event }
        }
        if down && panelFocused && event.keyCode == 53 { close(); return nil }
        let handled = handleKey(event.keyCode, down: down, repeating: down && event.isARepeat,
                                modified: !event.modifierFlags.intersection([.command, .control, .option]).isEmpty)
        return panelFocused && handled ? nil : event
    }

    func setReady(_ on: Bool) {
        if ready && !on { releaseKeys() }
        ready = on
    }

    @objc private func releaseForegroundKeys(_ notification: Notification) {
        if !backgroundAvailable { releaseKeys() }
    }

    func windowWillClose(_ notification: Notification) { window = nil }

    func octave(_ step: Int) { base = min(108, max(0, base + step * 12)) }
    func changeVelocity(_ step: Int) { velocity = min(127, max(16, velocity + step * 16)) }

    func toggleSustain() {
        guard ready else { return }
        sustain.toggle()
        notes.send(0xB0, 64, sustain ? 127 : 0)
    }

    // Note-offs use the pitch captured at key-down, including after an octave change.
    private func handleKey(_ code: UInt16, down: Bool, repeating: Bool, modified: Bool) -> Bool {
        if !down {
            if let pitch = pressed.removeValue(forKey: code) { notes.send(0x80, pitch, 0); return true }
            if bend == code { resetBend(); return true }
            return false
        }
        guard ready, !modified else { return false }
        if let key = Self.keys[code] {
            if !repeating && pressed[code] == nil {
                let pitch = UInt8(base + key.semitone)
                pressed[code] = pitch
                notes.send(0x90, pitch, UInt8(velocity))
            }
            return true
        }
        switch code {
        case 6: if !repeating { octave(-1) }
        case 7: if !repeating { octave(1) }
        case 8: if !repeating { changeVelocity(-1) }
        case 9: if !repeating { changeVelocity(1) }
        case 48: if !repeating { toggleSustain() }
        case 18, 19:
            if !repeating {
                bend = code
                let value: UInt8 = code == 18 ? 0 : 127
                notes.send(0xE0, value, value)
            }
        case 20, 21, 23, 22, 26, 28:
            if !repeating, let index = [20, 21, 23, 22, 26, 28].firstIndex(of: code) {
                modulation = UInt8(index * 127 / 5)
                notes.send(0xB0, 1, modulation)
            }
        default: return false
        }
        return true
    }

    private func resetBend() {
        guard bend != nil else { return }
        bend = nil
        notes.send(0xE0, 0, 64)
    }

    private func releaseKeys() {
        for pitch in pressed.values { notes.send(0x80, pitch, 0) }
        pressed.removeAll()
        if sustain {
            sustain = false
            notes.send(0xB0, 64, 0)
        }
        if modulation != 0 {
            modulation = 0
            notes.send(0xB0, 1, 0)
        }
        resetBend()
    }
}

struct BackgroundKeyboardPermission: View {
    @ObservedObject var keyboard: MusicalTyping
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    var body: some View {
        if !keyboard.backgroundAvailable {
            Button(action: keyboard.openBackgroundSettings) {
                Text(language.practiceText("allowBackgroundKeyboard"))
                    .underline()
            }
            .buttonStyle(.plain)
        }
    }
}

private struct MusicalTypingView: View {
    @ObservedObject var keyboard: MusicalTyping
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    private let keyWidth = 34.0

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(MusicalTyping.white) { key in
                        note(key, width: keyWidth - 2, height: 92, accidental: false)
                            .frame(width: keyWidth)
                    }
                }
                ForEach(MusicalTyping.black) { key in
                    note(key, width: 23, height: 53, accidental: true)
                        .offset(x: key.position * keyWidth - 11.5)
                }
            }
            .accessibilityLabel(language.practiceText("musicalTyping"))
            HStack(spacing: 16) {
                Text(String(format: language.practiceText("typingOctave"), keyboard.base / 12 - 1))
                Text(String(format: language.practiceText("typingVelocity"), keyboard.velocity))
                Toggle("Tab", isOn: Binding(get: { keyboard.sustain }, set: { _ in keyboard.toggleSustain() }))
                    .toggleStyle(.checkbox)
                    .help(language.practiceText("typingSustain"))
                    .accessibilityLabel(language.practiceText("typingSustain"))
            }
            .font(.system(size: 11, design: .monospaced))
            Text(language.practiceText("typingControls"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .fixedSize()
    }

    private func note(_ key: MusicalTyping.Key, width: Double, height: Double, accidental: Bool) -> some View {
        let active = keyboard.pressed[key.code] != nil
        return RoundedRectangle(cornerRadius: 4)
            .fill(active ? Color.accentColor : accidental ? Color.black.opacity(0.83) : Color(white: 0.92))
            .overlay(alignment: .bottom) {
                Text(key.label)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(active || accidental ? .white : .black)
                    .padding(.bottom, 8)
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}
