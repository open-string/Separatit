import SwiftUI

struct MixerView: View {
    @ObservedObject var model: MixerModel
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    @State private var showsInstrumentPicker = false
    @State private var instrumentQuery = ""
    @FocusState private var focusesInstrumentSearch: Bool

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
            if model.recordingIssue != nil || model.recordingState == .unsaved {
                recordingNotice
                    .padding(.top, 6)
            }
            if model.practiceEnabled {
                practiceControls
                    .padding(.top, 8)
            }
            if model.virtualStatus != .idle {
                Text(language.practiceText("virtual." + model.virtualStatus.rawValue))
                    .font(.footnote)
                    .foregroundStyle(Color(Palette.secondary))
                    .padding(.top, 5)
            }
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
        case .waitingForApplication, .waiting:
            model.monitoringInstrument ? language.practiceText("monitoring") : strings.waiting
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
        HStack(spacing: 12) {
            outputMenu
            Spacer(minLength: 4)
            Button(action: model.toggleRecording) {
                Label(language.practiceText(model.recordingActionKey), systemImage: recordingSymbol)
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(model.recordingState == .recording ? Color.red : Color.primary)
                    .fixedSize()
            }
            .disabled(!model.canToggleRecording)
            .help("\(language.practiceText(model.recordingActionKey)) (⇧⌘R)")
            Toggle(language.practiceText("practice"), isOn: Binding(
                get: { model.practiceEnabled }, set: model.setPractice
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .fixedSize()
            .accessibilityLabel(language.practiceText("practice"))
            SettingsLink { Image(systemName: "gearshape") }
                .buttonStyle(IconButtonStyle())
                .help("\(strings.settings) (⌘,)")
                .accessibilityLabel(strings.settings)
        }
        .font(.system(size: 11))
    }

    private var recordingSymbol: String {
        switch model.recordingState {
        case .idle, .starting: "record.circle"
        case .recording, .stopping: "stop.circle.fill"
        case .unsaved, .saving: "square.and.arrow.down"
        }
    }

    private var recordingNotice: some View {
        HStack(spacing: 10) {
            if let issue = model.recordingIssue {
                Text(language.practiceText(issue.rawValue))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(language.practiceText("unsavedRecording"))
            }
            if model.recordingState == .unsaved {
                Button(language.practiceText("discardRecording"), action: model.discardRecording)
                    .buttonStyle(.link)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var outputMenu: some View {
        let output = model.output?.name ?? strings.defaultOutput
        return Menu {
            Button { model.selectOutput(nil) } label: {
                sourceChoice(strings.defaultOutput, selected: model.outputUID == nil, symbol: "speaker.wave.2")
            }
            Divider()
            ForEach(model.outputs) { endpoint in
                Button { model.selectOutput(endpoint.uid) } label: {
                    sourceChoice(endpoint.name, selected: model.outputUID == endpoint.uid, symbol: "speaker.wave.2")
                }
            }
            if !model.outputs.contains(where: { $0.uid == VirtualOutput.uid }) {
                Divider()
                Button(language.practiceText("addVirtual"), action: model.addVirtualOutput)
                    .disabled(model.virtualStatus == .creating)
            }
        } label: {
            HStack(spacing: 5) {
                Label(output, systemImage: "hifispeaker")
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8))
            }
            .foregroundStyle(Color(Palette.secondary))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(language.practiceText("chooseOutput"))
        .accessibilityLabel(language.practiceText("chooseOutput"))
        .accessibilityValue(output)
    }

    private var practiceControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Menu {
                Button { model.selectPracticeInput(nil) } label: {
                    sourceChoice(language.practiceText("noInput"), selected: model.practiceSelection == nil, symbol: "minus.circle")
                }
                if !model.practiceAudioInputs.isEmpty {
                    Section(language.practiceText("audioInputs")) {
                        ForEach(model.practiceAudioInputs) { endpoint in
                            if endpoint.inputs == 1 {
                                practiceInputButton(endpoint, channel: 0, name: endpoint.name)
                            } else {
                                Menu(endpoint.name) {
                                    ForEach(0..<endpoint.inputs, id: \.self) { channel in
                                        practiceInputButton(endpoint, channel: channel, name: inputName(channel))
                                    }
                                }
                            }
                        }
                    }
                }
                Section("MIDI") {
                    Button { model.selectPracticeInput(.keyboard) } label: {
                        sourceChoice(language.practiceText("computerKeyboard"), selected: model.practiceSelection == .keyboard, symbol: "keyboard")
                    }
                    ForEach(model.midiSources) { device in
                        let selection = PracticeSelection.midi(device.id)
                        Button { model.selectPracticeInput(selection) } label: {
                            sourceChoice(device.name, selected: model.practiceSelection == selection, symbol: "pianokeys")
                        }
                    }
                }
            } label: {
                Label(practiceInputName, systemImage: "music.mic")
                    .lineLimit(1)
            }
            .accessibilityLabel(language.practiceText("chooseInput"))
            .accessibilityValue(practiceInputName)
            .help(language.practiceText("chooseInput"))

            if let issue = model.practiceIssue {
                if issue == .inputPermission {
                    Button(language.practiceText(issue.rawValue)) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.link)
                } else {
                    Text(language.practiceText(issue.rawValue))
                }
            }
            if model.practiceSelection?.usesMIDI == true {
                midiInstrumentControls
            }
            if model.practiceSelection == .keyboard {
                Button(action: model.openMusicalTyping) {
                    Label(language.practiceText("musicalTyping"), systemImage: "keyboard")
                }
                .help("\(language.practiceText("musicalTyping")) (⌘K)")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Color(Palette.secondary))
    }

    private var midiInstrumentControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Button {
                    instrumentQuery = ""
                    showsInstrumentPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Label(instrumentName(model.midiInstrument, includeFormat: true), systemImage: "pianokeys")
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                    }
                }
                .accessibilityLabel(language.practiceText("choosePlugin"))
                .accessibilityValue(instrumentName(model.midiInstrument, includeFormat: true))
                .help(language.practiceText("choosePlugin"))
                .popover(isPresented: $showsInstrumentPicker, arrowEdge: .bottom) { instrumentPicker }

                if model.midiInstrument.isPlugin {
                    Button(action: model.editMIDIInstrument) {
                        Label(language.practiceText("editPlugin"), systemImage: "slider.horizontal.3")
                            .fixedSize()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .option])
                    .disabled(!model.instrumentReady)
                }
            }
            if let issue = model.instrumentIssue {
                Text(language.practiceText(issue.rawValue))
            } else if model.instrumentScanRunning {
                Text(language.practiceText("scanningPlugins"))
            }
        }
    }

    private var instrumentPicker: some View {
        let query = instrumentQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let instruments = ([.piano] + model.midiInstruments).filter {
            query.isEmpty || instrumentName($0, includeFormat: true).localizedStandardContains(query)
        }
        return VStack(alignment: .leading, spacing: 8) {
            TextField(language.practiceText("findPlugin"), text: $instrumentQuery)
                .textFieldStyle(.roundedBorder)
                .focused($focusesInstrumentSearch)
                .onSubmit {
                    if let match = instruments.first { chooseInstrument(match) }
                }
            if instruments.isEmpty {
                Text(language.practiceText(model.instrumentScanRunning ? "scanningPlugins" : "noPluginsFound"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(.secondary)
            } else {
                List(instruments) { instrumentChoice($0) }
                    .listStyle(.plain)
            }
            HStack {
                Spacer()
                Button(language.practiceText(model.instrumentScanRunning ? "scanningPlugins" : "scanPlugins"), action: model.scanInstruments)
                    .disabled(model.instrumentScanRunning)
            }
        }
        .padding(12)
        .frame(width: 360, height: 310)
        .onAppear { focusesInstrumentSearch = true }
        .onExitCommand { showsInstrumentPicker = false }
    }

    private func instrumentChoice(_ instrument: MIDIInstrument) -> some View {
        Button { chooseInstrument(instrument) } label: {
            HStack {
                Text(instrumentName(instrument))
                    .lineLimit(1)
                Spacer()
                Text(instrument.format)
                    .foregroundStyle(.secondary)
                if model.midiInstrument.id == instrument.id { Image(systemName: "checkmark") }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func chooseInstrument(_ instrument: MIDIInstrument) {
        model.selectMIDIInstrument(instrument)
        showsInstrumentPicker = false
    }

    private func instrumentName(_ instrument: MIDIInstrument, includeFormat: Bool = false) -> String {
        if !instrument.isPlugin { return language.practiceText("builtInPiano") }
        return includeFormat ? "\(instrument.name) · \(instrument.format)" : instrument.name
    }

    private var practiceInputName: String {
        switch model.practiceSelection {
        case .audio(let uid, let channel):
            if let device = model.practiceAudioInputs.first(where: { $0.uid == uid }) {
                return device.inputs > 1 ? "\(device.name) · \(inputName(channel))" : device.name
            }
        case .midi(let id):
            if let device = model.midiSources.first(where: { $0.id == id }) {
                return "MIDI · \(device.name)"
            }
        case .keyboard:
            return language.practiceText("computerKeyboard")
        case nil:
            break
        }
        return language.practiceText("chooseInput")
    }

    private func inputName(_ index: Int) -> String {
        String(format: language.practiceText("channel"), index + 1)
    }

    private func practiceInputButton(_ endpoint: AudioEndpoint, channel: Int, name: String) -> some View {
        let selection = PracticeSelection.audio(endpoint.uid, channel)
        return Button { model.selectPracticeInput(selection) } label: {
            sourceChoice(name, selected: model.practiceSelection == selection, symbol: "music.mic")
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
