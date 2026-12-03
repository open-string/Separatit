import SwiftUI

@MainActor final class MixerAppDelegate: NSObject, NSApplicationDelegate {
    let mixer = MixerModel()
    private(set) lazy var menuBar = MenuBar(mixer: mixer)

    // Runs before the first window appears, so it never flashes in the wrong appearance.
    func applicationWillFinishLaunching(_ notification: Notification) { AppAppearance.saved.apply() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar.setVisible(MenuBar.isEnabled)
        // Asked now, so that the first start separates at once.
        AudioCapturePermission.requestIfUndetermined()
        // Not tied to the window, so the mixer keeps up with changes while it is hidden.
        Task {
            while !Task.isCancelled {
                await mixer.poll()
                try? await Task.sleep(for: .milliseconds(800))
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !menuBar.holdsWindow }

    // Opening the app again also brings the window back, in case the menu bar has no room for the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard menuBar.holdsWindow else { return true }
        menuBar.show()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        mixer.shutdown { sender.reply(toApplicationShouldTerminate: $0) }
        return .terminateLater
    }
}

@main struct StemMixerApp: App {
    @NSApplicationDelegateAdaptor(MixerAppDelegate.self) private var delegate

    init() { AppLanguage.saved.applyToSystemMenus() }

    var body: some Scene {
        Window("Separatit", id: "mixer") {
            MixerView(model: delegate.mixer)
                .background(WindowReader { delegate.menuBar.attach($0) })
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            MixerCommands(model: delegate.mixer)
        }
        Settings {
            SettingsView(setMenuBarVisible: delegate.menuBar.setVisible, applyTier: delegate.mixer.refresh)
        }
    }
}

private struct MixerCommands: Commands {
    @ObservedObject var model: MixerModel
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    var body: some Commands {
        let strings = language.strings
        CommandMenu(strings.mixMenu) {
            Button(model.enabled ? strings.stop : strings.start, action: model.toggle)
                .keyboardShortcut(.return, modifiers: [.command])
            Button(language.practiceText(model.recordingActionKey), action: model.toggleRecording)
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!model.canToggleRecording)
            Button(language.practiceText("musicalTyping"), action: model.openMusicalTyping)
                .keyboardShortcut("k", modifiers: [.command])
            Divider()
            ForEach(Stem.allCases) { stem in
                let name = strings.name(stem)
                let muted = model.levels[stem.rawValue].muted
                Button(muted ? strings.unmute(name) : strings.mute(name)) { model.toggleMute(stem) }
                    .keyboardShortcut(KeyEquivalent(stem.shortcut), modifiers: [.command])
            }
            if model.practiceEnabled {
                let name = language.practiceText("jamTrack")
                Button(model.jamLevel.muted ? strings.unmute(name) : strings.mute(name), action: model.toggleJamMute)
                    .keyboardShortcut("5", modifiers: [.command])
            }
            Divider()
            Button(strings.reset, action: model.resetMix)
                .disabled(!model.canReset)
                .keyboardShortcut("0", modifiers: [.command])
        }
    }
}
