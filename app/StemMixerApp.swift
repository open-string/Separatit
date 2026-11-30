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
        .defaultSize(width: 556, height: 418)
        .commands {
            MixerCommands(model: delegate.mixer)
        }
    }
}

private struct MixerCommands: Commands {
    @ObservedObject var model: MixerModel

    var body: some Commands {
        CommandMenu("混音") {
            Button(model.enabled ? "停止分离" : "开始分离", action: model.toggle)
                .keyboardShortcut(.return, modifiers: [.command])
            Divider()
            ForEach(Stem.allCases) { stem in
                let muted = model.levels[stem.rawValue].muted
                Button(muted ? "取消静音：\(stem.name)" : "静音：\(stem.name)") { model.toggleMute(stem) }
                    .keyboardShortcut(KeyEquivalent(stem.shortcut), modifiers: [.command])
            }
            Divider()
            Button("重置混音", action: model.resetMix)
                .disabled(!model.canReset)
                .keyboardShortcut("0", modifiers: [.command])
        }
    }
}

private struct MixerView: View {
    @ObservedObject var model: MixerModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                sourceControls
                stemControls
                footer
                if case .failed(let error) = model.phase { errorNotice(error) }
            }
            .padding(22)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 455, minHeight: 410)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "slider.vertical.3")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            Text("乐器分离")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            status
        }
    }

    private var sourceControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("音源").font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)
            HStack(spacing: 12) {
                Menu {
                    Button { model.select(nil) } label: {
                        sourceChoice("系统音频", selected: model.sourceID == nil, symbol: "speaker.wave.2")
                    }
                    Divider()
                    if model.apps.isEmpty {
                        Text("打开应用后，应用会出现在这里")
                    }
                    ForEach(model.apps) { app in
                        Button { model.select(app) } label: {
                            sourceChoice(app.name, selected: model.sourceID == app.id, image: app.icon)
                        }
                    }
                } label: {
                    Label(model.sourceName, systemImage: model.sourceID == nil ? "speaker.wave.2" : "app")
                        .lineLimit(1)
                }
                .accessibilityLabel("音源")
                .accessibilityValue(model.sourceName)
                Spacer(minLength: 0)
                Button(model.enabled ? "停止分离" : "开始分离", action: model.toggle)
                    .buttonStyle(.borderedProminent)
                    .help(model.enabled ? "停止分离并恢复原声" : "分离所选音源")
            }
            .controlSize(.large)
        }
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

    private var stemControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("分轨").font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("重置", action: model.resetMix)
                    .buttonStyle(.link)
                    .disabled(!model.canReset)
                    .help("将所有音量恢复到 100%，并取消静音")
            }
            VStack(spacing: 0) {
                ForEach(Stem.allCases) { stem in
                    if stem != .vocals { Divider() }
                    stemRow(stem)
                }
            }
            .padding(.horizontal, 12)
            .background(.quaternary.opacity(0.36), in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                RoundedRectangle(cornerRadius: 11).strokeBorder(Color(nsColor: .separatorColor).opacity(0.55))
            }
        }
    }

    private func stemRow(_ stem: Stem) -> some View {
        let level = model.levels[stem.rawValue]
        return HStack(spacing: 10) {
            Image(systemName: stem.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(stem.name)
                .frame(width: 64, alignment: .leading)
                .foregroundStyle(level.muted ? .secondary : .primary)
                .accessibilityHidden(true)
            Slider(value: Binding(
                get: { Double(model.levels[stem.rawValue].volume) },
                set: { model.setVolume($0, for: stem) }
            ), in: 0...150)
            .labelsHidden()
            .accessibilityLabel("\(stem.name)音量")
            .accessibilityValue("\(level.volume)%")
            .tint(level.muted ? .gray : .accentColor)
            Text("\(level.volume)%")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
                .accessibilityHidden(true)
            Toggle(isOn: Binding(
                get: { model.levels[stem.rawValue].muted },
                set: { _ in model.toggleMute(stem) }
            )) {
                Label("静音", systemImage: level.muted ? "speaker.slash.fill" : "speaker.slash")
                    .labelStyle(.titleAndIcon)
                    .fixedSize()
                    .frame(minWidth: 55)
            }
            .toggleStyle(.button)
            .accessibilityLabel("静音\(stem.name)")
            .help(level.muted ? "取消静音\(stem.name)" : "静音\(stem.name)")
        }
        .frame(minHeight: 43)
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Image(systemName: "speaker.wave.2")
                .accessibilityHidden(true)
            Text("输出到")
            Text(model.output?.name ?? "系统默认输出")
                .fontWeight(.medium)
                .lineLimit(1)
            Spacer(minLength: 8)
            switch model.phase {
            case .waitingForApplication, .waiting:
                Text("请播放所选音源")
            default:
                EmptyView()
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }

    private var status: some View {
        let text: String
        let color: Color
        switch model.phase {
        case .idle:
            (text, color) = ("已停止", .secondary)
        case .starting:
            (text, color) = ("正在连接", .accentColor)
        case .waitingForApplication, .waiting:
            (text, color) = ("等待声音", .accentColor)
        case .mixing:
            (text, color) = ("分离中", .green)
        case .failed:
            (text, color) = ("连接中断", .orange)
        }
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(text).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(color.opacity(0.09), in: Capsule())
        .accessibilityLabel("状态：\(text)")
        .help(statusHelp)
    }

    private var statusHelp: String {
        if case .mixing(let latency) = model.phase { return "模型处理延迟约 \(latency) 毫秒" }
        return ""
    }

    private func errorNotice(_ error: RouteError) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(error.localizedDescription, systemImage: "exclamationmark.circle")
                .fixedSize(horizontal: false, vertical: true)
            if error.suggestsPermission {
                Button("打开录制权限设置") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.link)
            }
        }
        .font(.callout)
        .foregroundStyle(.primary)
    }
}
