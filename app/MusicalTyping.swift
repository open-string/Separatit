import AppKit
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

    struct Pad: Identifiable {
        let code: UInt16
        let key: String
        let sound: String
        let note: UInt8
        var id: UInt8 { note }
        // Mouse and keyboard presses on the same pad have independent key-up events.
        var pointerCode: UInt16 { 256 + UInt16(note) }
    }

    static let pads = [
        Pad(code: 12, key: "Q", sound: "lowTom", note: 45),
        Pad(code: 13, key: "W", sound: "midTom", note: 47),
        Pad(code: 14, key: "E", sound: "highTom", note: 50),
        Pad(code: 15, key: "R", sound: "crash", note: 49),
        Pad(code: 17, key: "T", sound: "kick", note: 36),
        Pad(code: 0, key: "A", sound: "ride", note: 51),
        Pad(code: 1, key: "S", sound: "openHat", note: 46),
        Pad(code: 2, key: "D", sound: "closedHat", note: 42),
        Pad(code: 3, key: "F", sound: "snare", note: 38),
        Pad(code: 5, key: "G", sound: "clap", note: 39)
    ]

    let notes = MIDINotes()
    @Published private(set) var drumKit = false
    @Published private(set) var base = 60
    @Published private(set) var velocity = 96
    @Published private(set) var sustain = false
    @Published private(set) var pressed: [UInt16: UInt8] = [:]
    private var bend: UInt16?
    private var modulation: UInt8 = 0
    private var ready = false
    private var window: NSPanel?
    private var keyboardEvents: Any?

    deinit {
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
        guard keyboardEvents == nil else { return }
        // Use the app's own key events, even when its piano panel is closed.
        keyboardEvents = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.handleLocal(event)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(releaseForegroundKeys),
                                               name: NSApplication.didResignActiveNotification, object: NSApp)
    }

    func disable() {
        setReady(false)
        if let keyboardEvents { NSEvent.removeMonitor(keyboardEvents) }
        keyboardEvents = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.didResignActiveNotification, object: NSApp)
        close()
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
        // A played key goes no further, or a window with no use for it would beep, at every key repeat too.
        return handled ? nil : event
    }

    func setReady(_ on: Bool) {
        if ready && !on { releaseKeys() }
        ready = on
    }

    func setDrumKit(_ on: Bool) {
        guard drumKit != on else { return }
        releaseKeys()
        drumKit = on
    }

    func playPad(_ pad: Pad, down: Bool) {
        guard drumKit else { return }
        if down { pressNote(pad.note, code: pad.pointerCode, repeating: false) }
        else { _ = releaseNote(code: pad.pointerCode) }
    }

    @objc private func releaseForegroundKeys(_ notification: Notification) {
        releaseKeys()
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
            if releaseNote(code: code) { return true }
            if bend == code { resetBend(); return true }
            return false
        }
        guard ready, !modified else { return false }
        let pitch: UInt8?
        if drumKit {
            pitch = Self.pads.first { $0.code == code }?.note
            if pitch == nil && code != 8 && code != 9 { return false }
        } else {
            pitch = Self.keys[code].map { UInt8(base + $0.semitone) }
        }
        if let pitch {
            pressNote(pitch, code: code, repeating: repeating)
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

    private func pressNote(_ pitch: UInt8, code: UInt16, repeating: Bool) {
        guard ready, !repeating, pressed[code] == nil else { return }
        pressed[code] = pitch
        notes.send(0x90, pitch, UInt8(velocity))
    }

    private func releaseNote(code: UInt16) -> Bool {
        guard let pitch = pressed.removeValue(forKey: code) else { return false }
        if !pressed.values.contains(pitch) { notes.send(0x80, pitch, 0) }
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

private struct MusicalTypingView: View {
    @ObservedObject var keyboard: MusicalTyping
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    private let keyWidth = 34.0

    var body: some View {
        Group {
            if keyboard.drumKit {
                VStack(spacing: 6) {
                    HStack(spacing: 5) { ForEach(MusicalTyping.pads.prefix(5)) { pad($0) } }
                    HStack(spacing: 5) { ForEach(MusicalTyping.pads.suffix(5)) { pad($0) } }
                    Text("C/V · " + String(format: language.practiceText("typingVelocity"), keyboard.velocity))
                        .font(.system(size: 11, design: .monospaced))
                        .padding(.top, 4)
                }
            } else {
                piano
            }
        }
        .padding(16)
        .fixedSize()
    }

    private func pad(_ pad: MusicalTyping.Pad) -> some View {
        let active = keyboard.pressed.values.contains(pad.note)
        let title = language.practiceText("drum." + pad.sound)
        return VStack(spacing: 3) {
            Text(pad.key).font(.system(size: 13, weight: .semibold, design: .monospaced))
            Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(width: 64, height: 47)
        .foregroundStyle(active ? Color.black : .primary)
        .background(active ? Color(Palette.accent) : Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in keyboard.playPad(pad, down: true) }
            .onEnded { _ in keyboard.playPad(pad, down: false) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) (\(pad.key))")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { keyboard.playPad(pad, down: true); keyboard.playPad(pad, down: false) }
    }

    private var piano: some View {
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
    }

    private func note(_ key: MusicalTyping.Key, width: Double, height: Double, accidental: Bool) -> some View {
        let active = keyboard.pressed[key.code] != nil
        return RoundedRectangle(cornerRadius: 4)
            .fill(active ? Color(Palette.accent) : Color(white: accidental ? 0.15 : 0.92))
            .overlay(alignment: .bottom) {
                Text(key.label)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(accidental && !active ? .white : .black)
                    .padding(.bottom, 8)
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}
