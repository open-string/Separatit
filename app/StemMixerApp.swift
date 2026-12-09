import CoreMIDI
import SwiftUI

@MainActor final class MixerAppDelegate: NSObject, NSApplicationDelegate {
    let mixer = MixerModel()
    private(set) lazy var menuBar = MenuBar(mixer: mixer)
    private var midiCatalog: MIDIClientRef = 0

    // Runs before the first window appears, so it never flashes in the wrong appearance.
    func applicationWillFinishLaunching(_ notification: Notification) { AppAppearance.saved.apply() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        SeparationTier.migrateSelection()
        mixer.preloadModel()
        // CoreMIDI delivers device changes on its first client's run loop. The device poll runs off-main.
        MIDIClientCreate("Separatit MIDI Devices" as CFString, nil, nil, &midiCatalog)
        LegacySystemOutput.recoverAfterExit()
        menuBar.setVisible(MenuBar.isEnabled)
        // Asked now, so that the first start separates at once.
        if CaptureSource.supportsProcessTaps { AudioCapturePermission.requestIfUndetermined() }
        // Not tied to the window, so the mixer keeps up with changes while it is hidden.
        Task {
            while !Task.isCancelled {
                await mixer.poll()
                try? await Task.sleep(for: .milliseconds(800))
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        if midiCatalog != 0 { MIDIClientDispose(midiCatalog) }
    }

    // Opening the app again also brings the window back, in case the menu bar has no room for the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard menuBar.holdsWindow else { return true }
        menuBar.show()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        mixer.shutdown { allowed in
            if allowed { self.menuBar.prepareToQuit() }
            sender.reply(toApplicationShouldTerminate: allowed)
        }
        return .terminateLater
    }
}

@main struct StemMixerApp: App {
    @NSApplicationDelegateAdaptor(MixerAppDelegate.self) private var delegate
    @Environment(\.openWindow) private var openWindow
    @AppStorage("keepMixerOnTop") private var isPinned = false

    init() { AppLanguage.saved.applyToSystemMenus() }

    var body: some Scene {
        Window("Separatit", id: "mixer") {
            MixerView(model: delegate.mixer, isPinned: $isPinned)
                .background(WindowReader(level: isPinned ? .floating : .normal) { window in
                    delegate.menuBar.attach(window) { openWindow(id: "mixer") }
                })
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            MixerCommands(model: delegate.mixer) {
                delegate.menuBar.show()
                UserDefaults.standard.set(false, forKey: TourStep.finishedKey)
            }
        }
        Settings {
            SettingsView(setMenuBarVisible: delegate.menuBar.setVisible,
                         applyTier: delegate.mixer.performanceChanged, diagnostics: delegate.mixer.diagnostics)
        }
    }
}

private struct MixerCommands: Commands {
    @ObservedObject var model: MixerModel
    let showTour: () -> Void
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    var body: some Commands {
        let strings = language.strings
        CommandMenu(strings.mixMenu) {
            Button(model.enabled ? strings.stop : strings.start, action: model.toggle)
                .keyboardShortcut(.return, modifiers: [.command])
            Button(language.practiceText("musicalTyping"), action: model.openMusicalTyping)
                .keyboardShortcut("k", modifiers: [.command])
            Button(language.practiceText(model.recordingState.actionKey), action: model.toggleRecording)
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!model.canToggleRecording)
            Divider()
            ForEach(Stem.allCases) { stem in
                let name = strings.name(stem)
                let muted = model.levels[stem.rawValue].muted
                Button(muted ? strings.unmute(name) : strings.mute(name)) { model.toggleMute(stem) }
                    .keyboardShortcut(KeyEquivalent(stem.shortcut), modifiers: [.command])
            }
            if model.practiceEnabled {
                let name = language.practiceText("practice")
                Button(model.jamLevel.muted ? strings.unmute(name) : strings.mute(name), action: model.toggleJamMute)
                    .keyboardShortcut("5", modifiers: [.command])
            }
            Divider()
            Button(strings.reset, action: model.resetMix)
                .disabled(!model.canReset)
                .keyboardShortcut("0", modifiers: [.command])
        }
        // There is no help book, so the Help menu offers the guide instead.
        CommandGroup(replacing: .help) {
            Button(language.practiceText("tour.show"), action: showTour)
        }
    }
}
