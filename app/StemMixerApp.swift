import SwiftUI

@MainActor final class MixerAppDelegate: NSObject, NSApplicationDelegate {
    let mixer = MixerModel()

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        mixer.shutdown { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}

@main struct StemMixerApp: App {
    @NSApplicationDelegateAdaptor(MixerAppDelegate.self) private var delegate

    init() { AppLanguage.saved.applyToSystemMenus() }

    var body: some Scene {
        Window("Stem Mixer", id: "mixer") {
            MixerView(model: delegate.mixer)
                .task {
                    while !Task.isCancelled {
                        delegate.mixer.refresh()
                        try? await Task.sleep(for: .milliseconds(800))
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            MixerCommands(model: delegate.mixer)
        }
        Settings {
            SettingsView()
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
            Divider()
            ForEach(Stem.allCases) { stem in
                let name = strings.name(stem)
                let muted = model.levels[stem.rawValue].muted
                Button(muted ? strings.unmute(name) : strings.mute(name)) { model.toggleMute(stem) }
                    .keyboardShortcut(KeyEquivalent(stem.shortcut), modifiers: [.command])
            }
            Divider()
            Button(strings.reset, action: model.resetMix)
                .disabled(!model.canReset)
                .keyboardShortcut("0", modifiers: [.command])
        }
    }
}
