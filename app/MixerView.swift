import SwiftUI

struct MixerView: View {
    @ObservedObject var model: MixerModel
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    @AppStorage("answeredSystemAudioDriverPrompt") private var answeredSystemAudioDriverPrompt = false
    @AppStorage(TourStep.finishedKey) private var finishedTour = false
    @State private var showsSystemAudioDriverPrompt = false
    @State private var showsInstrumentPicker = false
    @State private var instrumentQuery = ""
    @FocusState private var focusesInstrumentSearch: Bool

    private var strings: Strings { language.strings }

    var body: some View {
        Group {
            if #available(macOS 15.0, *) {
                mixerContent.containerBackground(Color(Palette.ground), for: .window)
            } else {
                mixerContent.background(Color(Palette.ground).ignoresSafeArea())
            }
        }
        .onAppear {
            if !answeredSystemAudioDriverPrompt && model.needsSystemAudioDriver {
                showsSystemAudioDriverPrompt = true
            }
        }
        .alert(language.practiceText("systemAudioDriver.title"), isPresented: $showsSystemAudioDriverPrompt) {
            Button(language.practiceText("systemAudioDriver.install")) {
                answeredSystemAudioDriverPrompt = true
                model.installSystemAudioDriver()
            }
            .keyboardShortcut(.defaultAction)
            Button(language.practiceText("systemAudioDriver.later"), role: .cancel) {
                answeredSystemAudioDriverPrompt = true
            }
        } message: {
            Text(language.practiceText("systemAudioDriver.message"))
        }
        .sheet(isPresented: $model.showsHeadphonePrompt) {
            VStack(spacing: 14) {
                Image(systemName: "headphones")
                    .font(.system(size: 28, weight: .medium))
                    .accessibilityHidden(true)
                Text(language.practiceText("useHeadphones"))
                    .font(.system(size: 15, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(language.practiceText("headphonesConnected"), action: model.confirmHeadphones)
                    .buttonStyle(PillButtonStyle(active: false))
                    .keyboardShortcut(.defaultAction)
            }
            .foregroundStyle(Color(Palette.ink))
            .padding(24)
            .frame(width: 270)
            .background(Color(Palette.ground))
            .interactiveDismissDisabled()
        }
    }

    private var mixerContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(spacing: 0) {
                ForEach(Stem.allCases) { stem in
                    stemRow(stem)
                }
                if model.practiceEnabled { jamRow }
            }
            .padding(.top, 16)
            footer
                .padding(.top, 16)
            if model.virtualStatus != .idle {
                Text(language.practiceText("virtual." + model.virtualStatus.rawValue))
                    .font(.footnote)
                    .foregroundStyle(Color(Palette.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            if model.practiceEnabled {
                practiceControls
                    .padding(.top, 4)
            }
            if model.practiceEnabled || model.recordingState != .idle || model.recordingIssue != nil {
                RecordingControls(model: model, language: language)
                    .padding(.top, 6)
            }
        }
        .padding(EdgeInsets(top: 12, leading: 36, bottom: 18, trailing: 24))
        .frame(width: 488)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color(Palette.ink))
        .overlayPreferenceValue(TourTargets.self) { targets in
            ZStack {
                if !finishedTour {
                    Tour(model: model, language: language, targets: targets) { finishedTour = true }
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: finishedTour)
        }
    }

    // The switch sits above the mute column, with its name beside it.
    private var header: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 9) {
                    if CaptureSource.supportsProcessTaps {
                        sourceMenu
                    } else {
                        RouteLabel(name: strings.systemAudio, direction: .input, hasMenu: false)
                    }
                    separationIndicator
                }
                .tourTarget(.source)
                sourceDetails
            }
            Spacer(minLength: 16)
            SeparationSwitch(model: model, strings: strings, width: Column.mute, showsName: true)
                .tourTarget(.separate)
                .frame(height: 40)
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
            RouteLabel(name: model.sourceName ?? strings.systemAudio, direction: .input)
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

    private var sourceDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            if CaptureSource.supportsProcessTaps {
                Text(strings.source).accessibilityHidden(true)
            } else {
                Text(language.practiceText("systemAudioOnly"))
            }
            if model.systemAudioInstallStatus != .idle {
                Text(language.practiceText("systemAudioDriver." + model.systemAudioInstallStatus.rawValue))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .failed(let error) = model.phase {
                Text(strings.message(error))
                    .fixedSize(horizontal: false, vertical: true)
                if CaptureSource.supportsProcessTaps && error.suggestsPermission {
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
        }
        .font(.system(size: 12))
        .foregroundStyle(Color(Palette.secondary))
    }

    private var separationIndicator: some View {
        let active = model.enabled
        let status = strings.status(model.separationStatus(strings))
        let help = switch model.phase {
        case .mixing(let latency) where active: "\(status) · \(strings.latency(latency))"
        default: status
        }
        return Circle()
            .fill(Color(active ? .systemGreen : Palette.track))
            .frame(width: 7, height: 7)
            .help(help)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status)
    }

    private func stemRow(_ stem: Stem) -> some View {
        TrackRow(stem: stem, model: model, strings: strings)
    }

    private var jamRow: some View {
        TrackRow(jamOf: model, language: language)
    }

    private var footer: some View {
        HStack(spacing: 0) {
            outputMenu
            Spacer(minLength: 16)
            Toggle(language.practiceText("practice"), isOn: Binding(
                get: { model.practiceEnabled }, set: model.setPractice
            ))
            .toggleStyle(.button)
            .buttonStyle(PillButtonStyle(active: model.practiceEnabled))
            .fixedSize(horizontal: true, vertical: false)
            .tourTarget(.jam)
            SettingsLink { Image(systemName: "gearshape") }
                .buttonStyle(IconButtonStyle())
                .help("\(strings.settings) (⌘,)")
                .accessibilityLabel(strings.settings)
                .frame(width: Column.mute)
        }
    }

    private var outputMenu: some View {
        let name = VirtualAudioDevice.twoTrackOutput.name
        let output = model.output.map { VirtualAudioDevice.isTwoTrackOutput($0) ? name : $0.name } ?? strings.defaultOutput
        return Menu {
            deviceChoice(strings.defaultOutput, symbol: "speaker.wave.2", selected: model.selectedOutputUID == nil) {
                model.selectOutput(nil)
            }
            Divider()
            ForEach(model.outputs.filter { !VirtualAudioDevice.isTwoTrackOutput($0) }) { endpoint in
                deviceChoice(endpoint.name, symbol: outputSymbol(endpoint), selected: model.selectedOutputUID == endpoint.uid) {
                    model.selectOutput(endpoint.uid)
                }
            }
            if let virtualOutput = model.virtualOutput {
                deviceChoice(name, symbol: "cable.connector", selected: model.selectedOutputUID == virtualOutput.uid,
                             choose: model.selectVirtualOutput)
            } else {
                Button(action: model.selectVirtualOutput) { Label(name, systemImage: "cable.connector") }
                    .disabled(model.virtualStatus == .creating)
            }
        } label: {
            RouteLabel(name: output, direction: .output)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(language.practiceText("chooseOutput"))
        .accessibilityLabel(language.practiceText("chooseOutput"))
        .accessibilityValue(output)
    }

    // One row: the input and its on-screen keyboard, then the MIDI instrument and its editor.
    private var practiceControls: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                inputMenu
                if model.practiceSelection == .keyboard {
                    Button(action: model.openMusicalTyping) { Image(systemName: "keyboard.badge.eye") }
                        .buttonStyle(IconButtonStyle())
                        .help("\(language.practiceText("musicalTyping")) (⌘K)")
                        .accessibilityLabel(language.practiceText("musicalTyping"))
                }
                if model.practiceSelection?.usesMIDI == true {
                    midiInstrumentControls
                        .padding(.leading, 12)
                }
            }
            if let issue = model.practiceIssue {
                if issue == .inputPermission {
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label(language.practiceText(issue.rawValue), systemImage: "exclamationmark.triangle")
                            .underline()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color(Palette.ink))
                } else {
                    Label(language.practiceText(issue.rawValue), systemImage: "exclamationmark.triangle")
                }
            }
            if model.practiceSelection?.usesMIDI == true, let issue = model.instrumentIssue {
                Label(language.practiceText(issue.rawValue), systemImage: "exclamationmark.triangle")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Color(Palette.secondary))
    }

    private var inputMenu: some View {
        Menu {
            deviceChoice(language.practiceText("noInput"), symbol: "minus.circle", selected: model.practiceSelection == nil) {
                model.selectPracticeInput(nil)
            }
            if !model.practiceAudioInputs.isEmpty {
                Section(language.practiceText("audioInputs")) {
                    ForEach(model.practiceAudioInputs) { endpoint in
                        if endpoint.inputs == 1 {
                            inputChoice(.audio(endpoint.uid, 0), name: endpoint.name, symbol: "music.mic")
                        } else {
                            Menu {
                                ForEach(0..<endpoint.inputs, id: \.self) { channel in
                                    inputChoice(.audio(endpoint.uid, channel), name: inputName(channel), symbol: channelSymbol(channel))
                                }
                            } label: {
                                Label(endpoint.name, systemImage: "music.mic")
                            }
                        }
                    }
                }
            }
            Section("MIDI") {
                inputChoice(.keyboard, name: language.practiceText("computerKeyboard"), symbol: "keyboard")
                ForEach(model.midiSources) { device in
                    inputChoice(.midi(device.id), name: device.name, symbol: "pianokeys")
                }
            }
        } label: {
            practiceInputLabel
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(language.practiceText("chooseInput"))
        .accessibilityLabel(language.practiceText("chooseInput"))
        .accessibilityValue(practiceInputName)
    }

    private var midiInstrumentControls: some View {
        HStack(spacing: 2) {
            Button {
                instrumentQuery = ""
                showsInstrumentPicker = true
            } label: {
                PickerLabel(symbol: "music.note", name: instrumentName(model.midiInstrument, includeFormat: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.practiceText("choosePlugin"))
            .accessibilityValue(instrumentName(model.midiInstrument, includeFormat: true))
            .help(language.practiceText("choosePlugin"))
            .popover(isPresented: $showsInstrumentPicker, arrowEdge: .bottom) { instrumentPicker }

            if model.midiInstrument.isPlugin {
                Button(action: model.editMIDIInstrument) { Image(systemName: "slider.horizontal.3") }
                    .buttonStyle(IconButtonStyle())
                    .keyboardShortcut("e", modifiers: [.command, .option])
                    .disabled(!model.instrumentReady)
                    .help("\(language.practiceText("editPlugin")) (⌥⌘E)")
                    .accessibilityLabel(language.practiceText("editPlugin"))
            }
            if model.instrumentScan == .manual {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 28, height: 28)
                    .help(language.practiceText("scanningPlugins"))
                    .accessibilityLabel(language.practiceText("scanningPlugins"))
            }
        }
    }

    private var instrumentPicker: some View {
        let query = instrumentQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let instruments = model.midiInstruments.filter {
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
                Text(language.practiceText(model.instrumentScan == .manual ? "scanningPlugins" : "noPluginsFound"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(.secondary)
            } else {
                List(instruments) { instrumentChoice($0) }
                    .listStyle(.plain)
            }
            HStack {
                Spacer()
                Button(language.practiceText(model.instrumentScan == .manual ? "scanningPlugins" : "scanPlugins"), action: model.rescanInstruments)
                    .disabled(model.instrumentScan == .manual)
            }
        }
        .padding(12)
        .frame(width: 360, height: 310)
        .onAppear {
            focusesInstrumentSearch = true
            model.loadInstrumentListIfNeeded()
        }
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
        if instrument == .piano { return language.practiceText("builtInPiano") }
        if instrument == .synthDrums { return language.practiceText("builtInSynthDrums") }
        return includeFormat ? "\(instrument.name) · \(instrument.format)" : instrument.name
    }

    private var practiceInputLabel: some View {
        switch model.practiceSelection {
        case .audio(let uid, let channel):
            if let device = model.practiceAudioInputs.first(where: { $0.uid == uid }) {
                return PickerLabel(symbol: "music.mic", name: device.name,
                                   detail: device.inputs > 1 ? channelSymbol(channel) : nil)
            }
        case .midi(let id):
            if let device = model.midiSources.first(where: { $0.id == id }) {
                return PickerLabel(symbol: "pianokeys", name: device.name)
            }
        case .keyboard:
            return PickerLabel(symbol: "keyboard", name: practiceInputName)
        case nil:
            break
        }
        return PickerLabel(symbol: "music.mic", name: practiceInputName)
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

    private func inputChoice(_ selection: PracticeSelection, name: String, symbol: String) -> some View {
        deviceChoice(name, symbol: symbol, selected: model.practiceSelection == selection) {
            model.selectPracticeInput(selection)
        }
    }

    /// As a toggle, a selected choice gets the menu's own checkmark and keeps its icon.
    private func deviceChoice(_ name: String, symbol: String, selected: Bool, choose: @escaping () -> Void) -> some View {
        Toggle(isOn: Binding(get: { selected }, set: { _ in choose() })) {
            Label(name, systemImage: symbol)
        }
    }

    private func outputSymbol(_ endpoint: AudioEndpoint) -> String { endpoint.loopback ? "cable.connector" : "hifispeaker" }

    /// Numbered symbols stop at 50.
    private func channelSymbol(_ index: Int) -> String { index < 50 ? "\(index + 1).circle" : "number.circle" }
}

struct RecordingControls: View {
    @ObservedObject var model: MixerModel
    let language: AppLanguage

    var body: some View {
        let state = model.recordingState
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Button(action: model.toggleRecording) {
                    Label {
                        Text(language.practiceText(state.actionKey))
                    } icon: {
                        Image(systemName: state.capturesAudio ? "stop.fill" : state == .idle ? "record.circle" : "arrow.down.to.line")
                            .foregroundStyle(state.capturesAudio ? Color.red : Color(Palette.secondary))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!model.canToggleRecording)
                .help(language.practiceText(state == .idle && !model.canToggleRecording ? "recordingUnavailable" : state.actionKey))
                if state.capturesAudio, let started = model.recordingStarted {
                    TimelineView(.periodic(from: started, by: 1)) { timeline in
                        let seconds = max(0, Int(timeline.date.timeIntervalSince(started)))
                        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                            .monospacedDigit()
                            .foregroundStyle(.red)
                            .accessibilityLabel(language.practiceText("recordingStatus"))
                    }
                }
                if state == .unsaved {
                    Button(language.practiceText("discardRecording"), action: model.discardRecording)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            if let notice = model.recordingIssue?.rawValue ?? (state == .unsaved ? "unsavedRecording" : nil) {
                Text(language.practiceText(notice))
                    .foregroundStyle(Color(Palette.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 12))
    }
}

/// A track's name, volume slider over its level meter, volume and mute button. The window and the menu bar panel share it.
struct TrackRow: View {
    let name: String
    let level: StemLevel
    let shortcut: Character
    let running: Bool
    let strings: Strings
    let setVolume: (Double) -> Void
    let toggleMute: () -> Void
    let takePeak: () -> Float
    /// The step of the guide that points at this track's mute button.
    var tourStep: TourStep?

    var body: some View {
        HStack(spacing: 0) {
            Text(name)
                .lineLimit(1)
                .font(.system(size: 13))
                .foregroundStyle(Color(level.muted ? Palette.secondary : Palette.ink))
                .frame(width: Column.name, alignment: .leading)
                .accessibilityHidden(true)
            StemSlider(label: strings.volume(name), level: level, setVolume: setVolume)
            .frame(height: 24)
            .help(strings.sliderHelp)
            .overlay(alignment: .bottom) {
                LevelMeter(running: running, takePeak: takePeak)
                    .frame(height: 4)
                    .offset(y: 5)
                    .accessibilityHidden(true)
            }
            Text("\(level.volume)%")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Color(Palette.secondary))
                // Lines up the percent signs across tracks.
                .frame(width: 34, alignment: .trailing)
                .frame(width: Column.volume)
                .accessibilityHidden(true)
            Button(action: toggleMute) {
                Image(systemName: level.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(IconButtonStyle(emphasized: level.muted))
            .help("\(level.muted ? strings.unmute(name) : strings.mute(name)) (⌘\(String(shortcut)))")
            .accessibilityRepresentation {
                Toggle(strings.mute(name), isOn: Binding(get: { level.muted }, set: { _ in toggleMute() }))
            }
            .tourTarget(tourStep)
            .frame(width: Column.mute)
        }
        .frame(height: 50)
    }
}

extension TrackRow {
    init(stem: Stem, model: MixerModel, strings: Strings) {
        self.init(
            name: strings.name(stem), level: model.levels[stem.rawValue], shortcut: stem.shortcut, running: model.enabled,
            strings: strings, setVolume: { model.setVolume($0, for: stem) }, toggleMute: { model.toggleMute(stem) },
            takePeak: { model.takePeak(stem) }, tourStep: TourStep(muting: stem)
        )
    }

    init(jamOf model: MixerModel, language: AppLanguage) {
        self.init(
            name: language.practiceText("practice"), level: model.jamLevel, shortcut: "5", running: model.monitoringInstrument,
            strings: language.strings, setVolume: model.setJamVolume, toggleMute: model.toggleJamMute, takePeak: model.takeJamPeak
        )
    }
}

/// Starts and stops separation, in the window and the menu bar panel. A switch reads as on or off at a glance.
struct SeparationSwitch: View {
    @ObservedObject var model: MixerModel
    let strings: Strings
    var width: CGFloat = 46
    /// Shows "Separatit" to the left of the switch. Clicking the name flips the switch too.
    var showsName = false

    var body: some View {
        Toggle(isOn: Binding(get: { model.enabled }, set: { _ in model.toggle() })) {
            Text(verbatim: "Separatit")
        }
        .toggleStyle(GreenSwitchStyle(width: width, showsName: showsName))
        .help("\(model.enabled ? strings.stopHelp : strings.startHelp) (⌘↩)")
    }
}

/// A switch in the app icon's green. The system switch turns grey whenever its window is not key,
/// which a menu bar panel often is not, so it could look off while separation runs.
private struct GreenSwitchStyle: ToggleStyle {
    let width: CGFloat
    let showsName: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                if showsName {
                    configuration.label
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(Palette.ink))
                }
                track(configuration)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isToggle)
        .accessibilityLabel(Text(verbatim: "Separatit"))
        .accessibilityValue(Text(verbatim: configuration.isOn ? "1" : "0"))
    }

    private func track(_ configuration: Configuration) -> some View {
        Capsule()
            .fill(Color(configuration.isOn ? Palette.accent : Palette.track))
            .frame(width: width, height: (width * 0.565).rounded())
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                    .padding(2.5)
            }
            .animation(.easeOut(duration: 0.15), value: configuration.isOn)
    }
}

extension MixerModel {
    /// What separation is doing, in words.
    func separationStatus(_ strings: Strings) -> String {
        guard enabled else { return strings.stopped }
        return switch phase {
        case .idle, .starting: strings.connecting
        case .waitingForApplication, .waiting: strings.waiting
        case .mixing: strings.separating
        case .failed(let error): strings.message(error)
        }
    }
}

/// Give the input title and the compact output selector their own text hierarchy.
private struct RouteLabel: View {
    let name: String
    let direction: Direction
    var hasMenu = true

    var body: some View {
        let compact = direction == .output
        HStack(spacing: compact ? 5 : 6) {
            Text(name)
                .font(compact ? .system(size: 12) : .system(size: 18, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            if hasMenu {
                Image(systemName: "chevron.down")
                    .font(.system(size: compact ? 8 : 10, weight: .semibold))
                    .foregroundStyle(Color(Palette.secondary))
            }
        }
        .foregroundStyle(Color(compact ? Palette.secondary : Palette.ink))
        .contentShape(.rect)
    }
}

private enum Direction {
    case input, output
}

/// Jam's input and instrument pickers: an icon for what is chosen, its name and a chevron.
private struct PickerLabel: View {
    let symbol: String
    let name: String
    var detail: String?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .frame(width: 18)
            Text(name)
                .lineLimit(1)
                .truncationMode(.middle)
            if let detail { Image(systemName: detail) }
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .semibold))
        }
        .font(.system(size: 12))
        .foregroundStyle(Color(Palette.secondary))
        .frame(height: 28)
        .contentShape(.rect)
    }
}

enum Column {
    // Fits the longest name, and leaves the slider a width that its meter's segments fill exactly.
    static let name: CGFloat = 86
    static let volume: CGFloat = 56
    static let mute: CGFloat = 40
}

struct IconButtonStyle: ButtonStyle {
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

/// The Sing/Jam button. Like the start button, it turns to ink with a green label while it is on.
private struct PillButtonStyle: ButtonStyle {
    let active: Bool

    func makeBody(configuration: Configuration) -> some View {
        Pill(configuration: configuration, active: active)
    }

    private struct Pill: View {
        let configuration: Configuration
        let active: Bool

        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(active ? Palette.active : Palette.ink))
                .padding(.horizontal, 14)
                .frame(height: 24)
                .background(Color(Palette.ink).opacity(active ? 1 : hovering ? 0.12 : 0.07), in: .capsule)
                .contentShape([.interaction, .focusEffect], .capsule)
                .opacity(configuration.isPressed ? 0.75 : 1)
                .onHover { hovering = $0 }
        }
    }
}
