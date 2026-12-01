import SwiftUI

struct MixerView: View {
    @ObservedObject var model: MixerModel
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    private var strings: Strings { language.strings }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(spacing: 0) {
                ForEach(Stem.allCases) { stem in
                    stemRow(stem)
                }
            }
            .padding(.top, 20)
            footer
                .padding(.top, 14)
        }
        .padding(EdgeInsets(top: 12, leading: 28, bottom: 16, trailing: 24))
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color(Palette.ink))
        .containerBackground(Color(Palette.ground), for: .window)
    }

    // The two header buttons sit above the volume and mute columns.
    private var header: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                sourceMenu
                status
            }
            Spacer(minLength: 16)
            Button(action: model.resetMix) { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(IconButtonStyle())
                .disabled(!model.canReset)
                .help("\(strings.resetHelp) (⌘0)")
                .accessibilityLabel(strings.reset)
                .frame(width: Column.volume, height: 40)
            Button(action: model.toggle) {
                Image(systemName: model.enabled ? "stop.fill" : "play.fill")
                    .font(.system(size: 14))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PrimaryButtonStyle(running: model.enabled))
            .help("\(model.enabled ? strings.stopHelp : strings.startHelp) (⌘↩)")
            .accessibilityLabel(model.enabled ? strings.stop : strings.start)
            .frame(width: Column.mute)
        }
    }

    private var sourceMenu: some View {
        Menu {
            Button { model.select(nil) } label: {
                sourceChoice(strings.systemAudio, selected: model.sourceID == nil, symbol: "speaker.wave.2")
            }
            Divider()
            if model.apps.isEmpty {
                Text(strings.noApps)
            }
            ForEach(model.apps) { app in
                Button { model.select(app) } label: {
                    sourceChoice(app.name, selected: model.sourceID == app.id, image: app.icon)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(model.sourceName ?? strings.systemAudio)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(Palette.secondary))
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(strings.chooseSource)
        .accessibilityLabel(strings.source)
        .accessibilityValue(model.sourceName ?? strings.systemAudio)
    }

    @ViewBuilder private func sourceChoice(_ name: String, selected: Bool, image: NSImage? = nil, symbol: String = "app") -> some View {
        if selected {
            Label(name, systemImage: "checkmark")
        } else if let image {
            Label { Text(name) } icon: {
                Image(nsImage: image).resizable().frame(width: 16, height: 16)
            }
        } else {
            Label(name, systemImage: symbol)
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(statusText)
                .fixedSize(horizontal: false, vertical: true)
                .help(statusHelp)
                .accessibilityLabel(strings.status(statusText))
            if case .failed(let error) = model.phase, error.suggestsPermission {
                Button(strings.openPermissions) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.plain)
                .underline()
                .foregroundStyle(Color(Palette.ink))
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Color(Palette.secondary))
    }

    private var statusText: String {
        switch model.phase {
        case .idle: strings.stopped
        case .starting: strings.connecting
        case .waitingForApplication, .waiting: strings.waiting
        case .mixing: strings.separating
        case .failed(let error): strings.message(error)
        }
    }

    private var statusHelp: String {
        if case .mixing(let latency) = model.phase { return strings.latency(latency) }
        return ""
    }

    private func stemRow(_ stem: Stem) -> some View {
        let level = model.levels[stem.rawValue]
        let name = strings.name(stem)
        return HStack(spacing: 0) {
            Text(name)
                .lineLimit(1)
                .font(.system(size: 13))
                .foregroundStyle(Color(level.muted ? Palette.secondary : Palette.ink))
                .frame(width: 80, alignment: .leading)
                .accessibilityHidden(true)
            StemSlider(label: strings.volume(name), level: level) {
                model.setVolume($0, for: stem)
            }
            .frame(height: 24)
            .help(strings.sliderHelp)
            .overlay(alignment: .bottom) {
                LevelMeter(running: model.enabled) { model.takePeak(stem) }
                    .frame(height: 4)
                    .offset(y: 5)
                    .accessibilityHidden(true)
            }
            Text("\(level.volume)%")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Color(Palette.secondary))
                .frame(width: Column.volume)
                .accessibilityHidden(true)
            Button { model.toggleMute(stem) } label: {
                Image(systemName: level.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(IconButtonStyle(emphasized: level.muted))
            .help("\(level.muted ? strings.unmute(name) : strings.mute(name)) (⌘\(String(stem.shortcut)))")
            .accessibilityRepresentation {
                Toggle(strings.mute(name), isOn: Binding(get: { level.muted }, set: { _ in model.toggleMute(stem) }))
            }
            .frame(width: Column.mute)
        }
        .frame(height: 50)
    }

    private var footer: some View {
        let output = model.output?.name ?? strings.defaultOutput
        return HStack(spacing: 0) {
            Label(output, systemImage: "hifispeaker")
                .font(.system(size: 11))
                .foregroundStyle(Color(Palette.secondary))
                .lineLimit(1)
                .help(strings.outputHelp)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(strings.output(output))
            Spacer(minLength: 16)
            SettingsLink { Image(systemName: "gearshape") }
                .buttonStyle(IconButtonStyle())
                .help("\(strings.settings) (⌘,)")
                .accessibilityLabel(strings.settings)
                .frame(width: Column.mute)
        }
    }
}

private enum Column {
    static let volume: CGFloat = 56
    static let mute: CGFloat = 40
}

private struct IconButtonStyle: ButtonStyle {
    var emphasized = false

    func makeBody(configuration: Configuration) -> some View {
        Icon(configuration: configuration, emphasized: emphasized)
    }

    private struct Icon: View {
        let configuration: Configuration
        let emphasized: Bool

        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let highlighted = hovering && isEnabled
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(emphasized || highlighted ? Palette.ink : Palette.secondary))
                .frame(width: 28, height: 28)
                .background(Color(Palette.ink).opacity(highlighted ? 0.08 : 0), in: .circle)
                .contentShape([.interaction, .focusEffect], .circle)
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
                .onHover { hovering = $0 }
        }
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    let running: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(running ? .white : Color(Palette.ground))
            .frame(width: 40, height: 40)
            .background(Color(running ? Palette.accent : Palette.ink), in: .circle)
            .contentShape([.interaction, .focusEffect], .circle)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
