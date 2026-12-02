import SwiftUI

/// What the menu bar icon opens: a switch for separation and the tracks, drawn as the window draws them,
/// on a grey translucent panel whatever the app's appearance.
struct MenuBarPanel: View {
    @ObservedObject var model: MixerModel
    let openWindow: () -> Void

    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    private var strings: Strings { language.strings }

    /// Leaves the slider 166 points, a width that its meter's segments fill exactly, as in the window.
    static let width = Inset.leading + Column.name + 166 + Column.volume + Column.mute + Inset.trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(spacing: 0) {
                ForEach(Stem.allCases) { stem in
                    TrackRow(stem: stem, model: model, strings: strings)
                }
                if model.practiceEnabled { TrackRow(jamOf: model, language: language) }
            }
            .padding(.top, 10)
            footer
                .padding(.top, 6)
        }
        .padding(EdgeInsets(top: 16, leading: Inset.leading, bottom: 10, trailing: Inset.trailing))
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color(Palette.ink))
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "Separatit")
                    .font(.system(size: 15, weight: .semibold))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Circle()
                        .fill(Color(model.enabled ? .systemGreen : Palette.track))
                        .frame(width: 7, height: 7)
                        // Centered on the lowercase letters of the first line
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 3.5 }
                    Text(status)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 12))
                .foregroundStyle(Color(Palette.secondary))
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 12)
            // A switch reads as on and off at a glance, where the window's mark button needs learning.
            Toggle(isOn: Binding(get: { model.enabled }, set: { _ in model.toggle() })) {
                Text(verbatim: "Separatit")
            }
            .toggleStyle(GreenSwitchStyle())
            .help("\(model.enabled ? strings.stopHelp : strings.startHelp) (⌘↩)")
            // Its right edge lines up with the mute buttons' circles.
            .padding(.trailing, 6)
        }
    }

    /// A short status names the source too. Waiting and errors are sentences, and stand alone.
    private var status: String {
        let status = model.separationStatus(strings), source = model.sourceName ?? strings.systemAudio
        guard model.enabled else { return "\(status) · \(source)" }
        return switch model.phase {
        case .idle, .starting, .mixing: "\(status) · \(source)"
        case .waitingForApplication, .waiting, .failed: status
        }
    }

    private var footer: some View {
        HStack(spacing: 0) {
            Button(strings.openMixer, action: openWindow)
                .buttonStyle(TextButtonStyle())
            Spacer(minLength: 16)
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(IconButtonStyle())
                .help(strings.quit)
                .accessibilityLabel(strings.quit)
                .frame(width: Column.mute)
        }
    }

    private enum Inset {
        static let leading: CGFloat = 20
        static let trailing: CGFloat = 12
    }
}

/// A switch in the app icon's green. The system switch turns grey whenever its window is not key,
/// which a menu bar panel often is not, so it could look off while separation runs.
private struct GreenSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(Color(configuration.isOn ? Palette.accent : Palette.track))
                .frame(width: 46, height: 26)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                        .padding(2.5)
                }
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isToggle)
        .accessibilityLabel(Text(verbatim: "Separatit"))
        .accessibilityValue(Text(verbatim: configuration.isOn ? "1" : "0"))
    }
}

/// Quiet text, like the window's output picker, that turns to ink under the pointer.
private struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration)
    }

    private struct Label: View {
        let configuration: Configuration

        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12))
                .foregroundStyle(Color(hovering ? Palette.ink : Palette.secondary))
                .frame(height: 28)
                .contentShape(.rect)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .onHover { hovering = $0 }
        }
    }
}
