import AppKit
import AVFoundation
import Combine
import CoreAudio
import Synchronization
import UniformTypeIdentifiers

struct AudioApplication: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    var processes: [AudioObjectID] = []
    var playing = false

    /// Groups the processes Core Audio lists under the apps the person sees.
    @MainActor static func available(processes: [AudioProcess]) -> [AudioApplication] {
        let ownPID = getpid()
        let running = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != ownPID && $0.activationPolicy == .regular }
        let apps = Dictionary(running.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        var sources = apps.compactMapValues { app -> AudioApplication? in
            guard let name = app.localizedName else { return nil }
            return AudioApplication(id: app.processIdentifier, name: name, icon: app.icon)
        }
        for process in processes where process.pid != ownPID {
            let app = apps[process.pid] ?? apps[responsiblePID(process.pid)]
            let direct = process.playing && app == nil ? NSRunningApplication(processIdentifier: process.pid) : nil
            guard let owner = app ?? direct, owner.processIdentifier != ownPID, let name = owner.localizedName else { continue }
            let ownerPID = owner.processIdentifier
            if sources[ownerPID] == nil {
                sources[ownerPID] = AudioApplication(id: ownerPID, name: name, icon: owner.icon)
            }
            sources[ownerPID]?.processes.append(process.object)
            if process.playing { sources[ownerPID]?.playing = true }
        }
        return sources.values.map { source in
            var source = source
            source.processes.sort()
            return source
        }.sorted {
            if $0.playing != $1.playing { return $0.playing }
            if $0.name == $1.name { return $0.id < $1.id }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

/// A process that Core Audio knows, and whether it is playing.
struct AudioProcess {
    let object: AudioObjectID
    let pid: pid_t
    let playing: Bool

    /// Core Audio answers for each process in turn, which takes tens of milliseconds in all. Call it off the main thread.
    static func all() -> [AudioProcess] {
        HAL.objectIDs(HAL.system, kAudioHardwarePropertyProcessObjectList).compactMap { process in
            guard let pid = HAL.read(process, kAudioProcessPropertyPID, initial: pid_t(0)), pid > 0 else { return nil }
            let playing = HAL.read(process, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) == 1
            return AudioProcess(object: process, pid: pid, playing: playing)
        }
    }
}

// Sonicanvas uses process responsibility to group browser audio helpers under the app the user sees.
private func responsiblePID(_ pid: pid_t) -> pid_t {
    typealias Resolve = @convention(c) (pid_t) -> pid_t
    guard let resolveResponsibility else { return pid }
    return unsafeBitCast(resolveResponsibility, to: Resolve.self)(pid)
}

private let resolveResponsibility = dlsym(dlopen(nil, RTLD_LAZY), "responsibility_get_pid_responsible_for_pid")

enum Stem: Int, CaseIterable, Identifiable {
    case vocals, bass, drums, other

    var id: Self { self }

    var shortcut: Character { Character(String(rawValue + 1)) }
}

struct StemLevel: Equatable {
    var volume = 100
    var muted = false
}

enum MixerPhase {
    case idle
    case starting
    case waitingForApplication
    case waiting(Int)
    case mixing(Int)
    case failed(RouteError)
}

private struct RouteProgress {
    let callbacks: UInt64
    let hasSignal: Bool
    let failed: Bool
}

private struct RouteStart {
    let latency: Int
    let instrumentLoadFailed: Bool
}

private final class RouteWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.sonicanvas.stemmixer.audio", qos: .userInitiated)
    private let generation = Atomic<UInt64>(0)
    private let controls: MixControls
    private let meters: MixMeters
    private let keyboardNotes: MIDINotes
    private var route: AudioRoute?
    private var settledRevision: UInt64 = 0
    private var recording: OutputRecording?
    private var pendingRecording: (started: @MainActor (Bool) -> Void, finished: @MainActor (RecordingTake?) -> Void)?
    private var onRecordingFinished: (@MainActor (RecordingTake?) -> Void)?

    init(controls: MixControls, meters: MixMeters, keyboardNotes: MIDINotes) {
        self.controls = controls
        self.meters = meters
        self.keyboardNotes = keyboardNotes
    }

    func change(to request: RouteRequest?, completion: @escaping @MainActor (Result<RouteStart, Error>) -> Void) {
        let revision = generation.wrappingAdd(1, ordering: .relaxed).newValue
        queue.async {
            guard self.generation.load(ordering: .relaxed) == revision else { return }
            self.route?.detachRecording()
            self.route = nil
            let result = request.map { request in
                Result {
                    let route = try AudioRoute(request: request, controls: self.controls, meters: self.meters, keyboardNotes: self.keyboardNotes)
                    if self.generation.load(ordering: .relaxed) == revision { self.route = route }
                    return RouteStart(latency: route.latency, instrumentLoadFailed: route.instrumentLoadFailed)
                }
            }
            guard self.generation.load(ordering: .relaxed) == revision else { return }
            self.settledRevision = revision
            if let recording = self.recording, self.route?.attachRecording(recording) != true {
                self.finishRecording()
            }
            self.startPendingRecording()
            guard let result else { return }
            DispatchQueue.main.async {
                guard self.generation.load(ordering: .relaxed) == revision else { return }
                completion(result)
            }
        }
    }

    func startRecording(started: @escaping @MainActor (Bool) -> Void, finished: @escaping @MainActor (RecordingTake?) -> Void) {
        queue.async {
            self.pendingRecording = (started, finished)
            self.startPendingRecording()
        }
    }

    private func startPendingRecording() {
        guard settledRevision == generation.load(ordering: .relaxed), let pending = pendingRecording else { return }
        pendingRecording = nil
        do {
            guard let route else { throw OutputRecording.Failure.unavailable }
            recording = try route.startRecording()
            onRecordingFinished = pending.finished
            DispatchQueue.main.async { pending.started(true) }
        } catch {
            NSLog("Separatit recording: %@", String(describing: error))
            DispatchQueue.main.async { pending.started(false) }
        }
    }

    func stopRecording() { queue.async { self.finishRecording() } }

    private func finishRecording() {
        if let pending = pendingRecording {
            pendingRecording = nil
            DispatchQueue.main.async { pending.started(false) }
        }
        guard let finished = onRecordingFinished else { return }
        onRecordingFinished = nil
        route?.detachRecording()
        let take = recording?.finish()
        recording = nil
        DispatchQueue.main.async { finished(take) }
    }

    func editInstrument(_ completion: @escaping @MainActor (MIDIPracticeMonitor) -> Void) {
        let revision = generation.load(ordering: .relaxed)
        queue.async {
            guard let monitor = self.route?.midiMonitor, monitor.hasEditor else { return }
            DispatchQueue.main.async {
                guard self.generation.load(ordering: .relaxed) == revision else { return }
                completion(monitor)
            }
        }
    }

    func progress(_ completion: @escaping @MainActor (RouteProgress) -> Void) {
        let revision = generation.load(ordering: .relaxed)
        queue.async {
            guard let route = self.route else { return }
            if route.recordingFailed { self.finishRecording() }
            let progress = RouteProgress(callbacks: route.callbackCount, hasSignal: route.hasSignal, failed: route.hasFailed)
            DispatchQueue.main.async {
                guard self.generation.load(ordering: .relaxed) == revision else { return }
                completion(progress)
            }
        }
    }

    func shutdown(_ completion: @escaping @MainActor () -> Void) {
        generation.wrappingAdd(1, ordering: .relaxed)
        queue.async {
            self.finishRecording()
            self.route = nil
            DispatchQueue.main.async { completion() }
        }
    }
}

@MainActor final class MixerModel: ObservableObject {
    @Published private(set) var phase: MixerPhase = .idle
    /// The chosen app's name, or nil for all system audio.
    @Published private(set) var sourceName: String?
    @Published private(set) var sourceID: pid_t?
    @Published private(set) var apps: [AudioApplication] = []
    @Published private(set) var output: AudioEndpoint?
    @Published private(set) var endpoints: [AudioEndpoint] = []
    @Published private(set) var midiSources: [MIDIEndpoint] = []
    @Published private(set) var outputUID = UserDefaults.standard.string(forKey: "outputDeviceUID")
    @Published private(set) var practiceEnabled = false
    @Published private(set) var practiceSelection: PracticeSelection?
    @Published private(set) var practiceIssue: PracticeIssue?
    @Published private(set) var midiInstruments: [MIDIInstrument] = []
    @Published private(set) var midiInstrumentID = UserDefaults.standard.string(forKey: "jamMIDIInstrument") ?? MIDIInstrument.piano.id
    @Published private(set) var instrumentScanRunning = false
    @Published private(set) var instrumentIssue: InstrumentIssue?
    @Published private(set) var instrumentReady = false
    @Published private(set) var virtualStatus: VirtualStatus = .idle
    @Published private(set) var levels = Array(repeating: StemLevel(), count: Stem.allCases.count)
    @Published private(set) var jamLevel = StemLevel()
    @Published private(set) var enabled = false
    @Published private(set) var recordingState: RecordingState = .idle
    @Published private(set) var recordingIssue: RecordingIssue?

    private let controls = MixControls()
    private let meters = MixMeters()
    private let instrumentEditor = InstrumentEditor()
    private let musicalTyping = MusicalTyping()
    private lazy var worker = RouteWorker(controls: controls, meters: meters, keyboardNotes: musicalTyping.notes)
    private var shuttingDown = false
    private var activeRequest: RouteRequest?
    private var failedRequest: RouteRequest?
    private var lastCallbacks: UInt64 = 0
    private var lastHeartbeat = ContinuousClock.now
    private var audioProcesses: [AudioProcess] = []
    private var deviceScans = 0
    private var requestingInputPermission = false
    private var didScanInstruments = false
    private var recordingTake: RecordingTake?
    private var quitAfterRecording: (@MainActor (Bool) -> Void)?

    enum RecordingState: Equatable {
        case idle, starting, recording, stopping, unsaved, saving

        var capturesAudio: Bool { self == .starting || self == .recording || self == .stopping }
    }

    enum RecordingIssue: String { case recordFailed, recordingInterrupted, saveFailed }

    enum PracticeIssue: String {
        case inputLost, inputPermission, loopback
    }

    enum InstrumentIssue: String {
        case pluginLoadFailed, pluginNoEditor
    }

    enum VirtualStatus: String {
        case idle, installing, creating, failed
    }

    var canReset: Bool { jamLevel != StemLevel() || levels.contains { $0 != StemLevel() } }
    var outputs: [AudioEndpoint] { endpoints.filter { $0.outputs > 0 } }
    var practiceAudioInputs: [AudioEndpoint] { endpoints.filter { $0.inputs > 0 } }
    var monitoringInstrument: Bool { activeRequest?.practice != nil }
    var midiInstrument: MIDIInstrument { midiInstruments.first(where: { $0.id == midiInstrumentID }) ?? .piano }

    var canToggleRecording: Bool {
        switch recordingState {
        case .idle, .recording, .unsaved: true
        default: false
        }
    }

    var recordingActionKey: String {
        switch recordingState {
        case .idle, .starting: "recordOutput"
        case .recording, .stopping: "stopRecording"
        case .unsaved, .saving: "saveRecording"
        }
    }

    func selectOutput(_ uid: String?) {
        guard outputUID != uid else { return }
        outputUID = uid
        UserDefaults.standard.set(uid, forKey: "outputDeviceUID")
        refresh()
    }

    func setPractice(_ on: Bool) {
        guard practiceEnabled != on else { return }
        if on && (practiceSelection == .keyboard || (practiceSelection == nil && MIDIEndpoint.available().isEmpty)) {
            openMusicalTyping()
            return
        }
        practiceEnabled = on
        if !on { musicalTyping.disable() }
        scanForMIDIInput()
        if on { failedRequest = nil }
        refresh()
    }

    func selectPracticeInput(_ selection: PracticeSelection?) {
        if selection == .keyboard { openMusicalTyping(); return }
        guard practiceSelection != selection else { return }
        musicalTyping.disable()
        practiceSelection = selection
        scanForMIDIInput()
        failedRequest = nil
        refresh()
    }

    func openMusicalTyping() {
        guard !shuttingDown else { return }
        if !practiceEnabled || practiceSelection != .keyboard || !monitoringInstrument {
            if !practiceEnabled { practiceEnabled = true }
            if practiceSelection != .keyboard { practiceSelection = .keyboard }
            scanForMIDIInput()
            failedRequest = nil
            refresh()
        }
        musicalTyping.show()
        musicalTyping.enable()
    }

    func selectMIDIInstrument(_ instrument: MIDIInstrument) {
        guard midiInstrumentID != instrument.id else { return }
        midiInstrumentID = instrument.id
        UserDefaults.standard.set(instrument.id, forKey: "jamMIDIInstrument")
        if practiceEnabled { refresh() }
    }

    func scanInstruments() {
        guard !instrumentScanRunning else { return }
        instrumentScanRunning = true
        DispatchQueue.global(qos: .utility).async {
            let instruments = MIDIInstrument.available()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.midiInstruments = instruments
                self.didScanInstruments = true
                self.instrumentScanRunning = false
                self.refresh()
            }
        }
    }

    private func scanForMIDIInput() {
        if practiceEnabled, practiceSelection?.usesMIDI == true, !didScanInstruments { scanInstruments() }
    }

    func editMIDIInstrument() {
        guard instrumentReady else { return }
        let name = midiInstrument.name
        worker.editInstrument { [weak self] monitor in
            self?.instrumentEditor.show(monitor, name: name) { [weak self] in
                self?.instrumentIssue = .pluginNoEditor
            }
        }
    }

    func closeAuxiliaryWindows() {
        instrumentEditor.close()
        musicalTyping.close()
    }

    func addVirtualOutput() {
        guard virtualStatus != .creating else { return }
        if VirtualOutput.driverID == nil {
            guard let installer = Bundle.main.url(forResource: "Separatit Virtual Audio", withExtension: "pkg"),
                  NSWorkspace.shared.open(installer) else {
                virtualStatus = .failed
                return
            }
            virtualStatus = .installing
            return
        }

        virtualStatus = .creating
        DispatchQueue.global(qos: .userInitiated).async {
            let success = (try? VirtualOutput.create()) != nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.virtualStatus = success ? .idle : .failed
                if success { self.selectOutput(VirtualOutput.uid) }
            }
        }
    }

    func select(_ app: AudioApplication?) {
        guard sourceID != app?.id else { return }
        sourceID = app?.id
        sourceName = app?.name
        refresh()
    }

    func toggle() { enabled ? stop() : start() }

    func toggleRecording() {
        guard canToggleRecording else { return }
        switch recordingState {
        case .idle:
            recordingIssue = nil
            recordingState = .starting
            failedRequest = nil
            refresh()
            worker.startRecording { [weak self] started in
                guard let self else { return }
                if started {
                    if self.recordingState == .starting { self.recordingState = .recording }
                } else {
                    self.recordingState = .idle
                    self.recordingIssue = .recordFailed
                    self.refresh()
                    self.resolveRecordingQuit(saved: false)
                }
            } finished: { [weak self] take in
                guard let self else { take?.discard(); return }
                guard let take else {
                    self.recordingState = .idle
                    self.recordingIssue = .recordFailed
                    self.refresh()
                    self.resolveRecordingQuit(saved: false)
                    return
                }
                self.recordingTake = take
                self.recordingIssue = take.interrupted ? .recordingInterrupted : nil
                if self.quitAfterRecording != nil { self.confirmQuitWithRecording() } else { self.saveRecording() }
            }
        case .recording: stopRecording()
        case .unsaved: saveRecording()
        default: break
        }
    }

    private func stopRecording() {
        recordingState = .stopping
        worker.stopRecording()
    }

    private func saveRecording() {
        guard let take = recordingTake else { return }
        recordingState = .saving
        refresh()
        let panel = NSSavePanel()
        panel.title = AppLanguage.saved.practiceText("saveRecording")
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.nameFieldStringValue = take.name
        panel.allowedContentTypes = [.wav]
        panel.canCreateDirectories = true
        NSApp.activate()
        panel.begin { [weak self] response in
            guard let self else { return }
            guard response == .OK, let destination = panel.url else {
                self.recordingState = .unsaved
                self.resolveRecordingQuit(saved: false)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let saved: Bool
                do {
                    try take.save(to: destination)
                    saved = true
                } catch {
                    NSLog("Separatit save recording: %@", error.localizedDescription)
                    saved = false
                }
                DispatchQueue.main.async {
                    if saved {
                        self.recordingTake = nil
                        self.recordingState = .idle
                        self.recordingIssue = take.interrupted ? .recordingInterrupted : nil
                    } else {
                        self.recordingState = .unsaved
                        self.recordingIssue = .saveFailed
                    }
                    self.resolveRecordingQuit(saved: saved)
                }
            }
        }
    }

    func discardRecording() {
        guard recordingState == .unsaved, let take = recordingTake else { return }
        let language = AppLanguage.saved
        let alert = NSAlert()
        alert.messageText = language.practiceText("discardRecordingQuestion")
        alert.addButton(withTitle: language.practiceText("keepRecording")).keyEquivalent = "\r"
        alert.addButton(withTitle: language.practiceText("discardRecording"))
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        take.discard()
        recordingTake = nil
        recordingState = .idle
        recordingIssue = nil
    }

    private func resolveRecordingQuit(saved: Bool) {
        guard let completion = quitAfterRecording else { return }
        quitAfterRecording = nil
        if saved { finishShutdown(completion) } else { completion(false) }
    }

    /// Brings the mixer up to date at once, after a change the person made. Devices are scanned again;
    /// apps keep the audio processes from the last poll.
    func refresh() {
        deviceScans += 1
        update(devices: AudioEndpoint.available(), midi: MIDIEndpoint.available())
    }

    /// The regular check for devices, apps and what they play. The scan runs off the main thread: Core Audio's
    /// answers about every process take tens of milliseconds, which would hold up notes played on the keyboard.
    func poll() async {
        let scan = deviceScans
        let (devices, midi, processes) = await Task.detached(priority: .userInitiated) {
            (AudioEndpoint.available(), MIDIEndpoint.available(), AudioProcess.all())
        }.value
        audioProcesses = processes
        // A refresh during the scan has newer devices.
        if deviceScans == scan { update(devices: devices, midi: midi) } else { update(devices: endpoints, midi: midiSources) }
    }

    private func update(devices: [AudioEndpoint], midi detectedMIDI: [MIDIEndpoint]) {
        guard !shuttingDown else { return }
        if endpoints != devices { endpoints = devices }
        let defaultOutput = AudioEndpoint.defaultOutputID
        let currentOutput = outputs.first {
            if let outputUID { return $0.uid == outputUID }
            return $0.id == defaultOutput
        }
        if output != currentOutput { output = currentOutput }
        if midiSources != detectedMIDI { midiSources = detectedMIDI }
        if virtualStatus == .installing && VirtualOutput.driverID != nil { addVirtualOutput() }

        let availableApps = AudioApplication.available(processes: audioProcesses)
        if !apps.elementsEqual(availableApps, by: {
            $0.id == $1.id && $0.name == $1.name && $0.playing == $1.playing && $0.processes == $1.processes
        }) { apps = availableApps }

        let practice = resolvePracticeInput()
        guard enabled || recordingState.capturesAudio || practice != nil else {
            if activeRequest != nil { closeRoute() }
            if case .failed = phase { return }
            if case .idle = phase { return }
            phase = .idle
            return
        }
        reconcile(practice: practice)
        switch phase {
        case .waiting(let latency), .mixing(let latency):
            worker.progress { [weak self] progress in self?.updateProgress(progress, latency: latency) }
        default:
            break
        }
    }

    func setVolume(_ value: Double, for stem: Stem) {
        levels[stem.rawValue].volume = Int(value.rounded())
        publishGains()
    }

    func toggleMute(_ stem: Stem) {
        levels[stem.rawValue].muted.toggle()
        publishGains()
    }

    func takePeak(_ stem: Stem) -> Float { meters.takePeak(stem) }

    func setJamVolume(_ value: Double) {
        jamLevel.volume = Int(value.rounded())
        publishJamGain()
    }

    func toggleJamMute() {
        jamLevel.muted.toggle()
        publishJamGain()
    }

    func takeJamPeak() -> Float { meters.takeJamPeak() }

    func resetMix() {
        levels = Array(repeating: StemLevel(), count: Stem.allCases.count)
        jamLevel = StemLevel()
        publishGains()
        publishJamGain()
    }

    func shutdown(_ completion: @escaping @MainActor (Bool) -> Void) {
        guard !shuttingDown else { return }
        if recordingState == .idle { finishShutdown(completion); return }
        quitAfterRecording = completion
        switch recordingState {
        case .starting, .recording: stopRecording()
        // After the app has answered that it will reply later, so the reply never comes first
        case .unsaved: DispatchQueue.main.async { self.confirmQuitWithRecording() }
        default: break
        }
    }

    /// Quitting with a recording that is not saved: save it, quit without it, or stay.
    /// Cancelling the save panel that Save opens also keeps the app open, with the recording.
    private func confirmQuitWithRecording() {
        guard let take = recordingTake else { resolveRecordingQuit(saved: true); return }
        recordingState = .unsaved
        let language = AppLanguage.saved
        let alert = NSAlert()
        alert.messageText = language.practiceText("quitUnsavedQuestion")
        alert.informativeText = language.practiceText("quitUnsavedNote")
        alert.addButton(withTitle: language.practiceText("saveRecording")).keyEquivalent = "\r"
        alert.addButton(withTitle: language.practiceText("cancel")).keyEquivalent = "\u{1b}"
        let quitWithout = alert.addButton(withTitle: language.practiceText("dontSave"))
        quitWithout.keyEquivalent = "d"
        quitWithout.keyEquivalentModifierMask = .command
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveRecording()
        case .alertThirdButtonReturn:
            take.discard()
            recordingTake = nil
            recordingState = .idle
            recordingIssue = nil
            resolveRecordingQuit(saved: true)
        default:
            resolveRecordingQuit(saved: false)
        }
    }

    private func finishShutdown(_ completion: @escaping @MainActor (Bool) -> Void) {
        shuttingDown = true
        instrumentEditor.close()
        musicalTyping.disable()
        worker.shutdown { completion(true) }
    }

    private func publishGains() {
        controls.set(levels.map { $0.muted ? 0 : $0.volume })
    }

    private func publishJamGain() { controls.setJam(jamLevel.muted ? 0 : jamLevel.volume) }

    private func start() {
        guard !shuttingDown else { return }
        failedRequest = nil
        enabled = true
        refresh()
    }

    private func stop() {
        enabled = false
        refresh()
    }

    private func closeRoute() {
        resetInstrumentEditor()
        activeRequest = nil
        worker.change(to: nil) { _ in }
    }

    private func resetInstrumentEditor() {
        instrumentEditor.close()
        musicalTyping.setReady(false)
        instrumentReady = false
        instrumentIssue = nil
    }

    private func fail(_ error: RouteError) {
        enabled = false
        failedRequest = activeRequest
        closeRoute()
        phase = .failed(error)
    }

    private func resolvePracticeInput() -> PracticeInput? {
        var issue: PracticeIssue?
        defer { if practiceIssue != issue { practiceIssue = issue } }
        guard practiceEnabled, let practiceSelection else { return nil }

        switch practiceSelection {
        case .audio(let uid, let channel):
            guard let input = practiceAudioInputs.first(where: { $0.uid == uid }),
                  (0..<input.inputs).contains(channel) else {
                issue = .inputLost
                return nil
            }
            guard input.uid != output?.uid || !input.loopback else {
                issue = .loopback
                return nil
            }
            let authorization = AVCaptureDevice.authorizationStatus(for: .audio)
            if authorization == .notDetermined && !requestingInputPermission {
                requestingInputPermission = true
                AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                    DispatchQueue.main.async {
                        self?.requestingInputPermission = false
                        self?.refresh()
                    }
                }
            }
            guard authorization == .authorized else {
                if authorization != .notDetermined { issue = .inputPermission }
                return nil
            }
            return .audio(input, channel)
        case .midi(let id):
            guard let endpoint = midiSources.first(where: { $0.id == id }) else {
                issue = .inputLost
                return nil
            }
            return .midi(endpoint, midiInstrument)
        case .keyboard:
            return .keyboard(midiInstrument)
        }
    }

    private func reconcile(practice: PracticeInput?) {
        guard let output else {
            fail(.noOutput)
            return
        }

        let source: CaptureSource
        if !enabled && !recordingState.capturesAudio {
            source = .monitorOnly
        } else if let sourceID {
            let app = apps.first(where: { $0.id == sourceID })
            if let app, !app.processes.isEmpty {
                source = .application(app.processes)
            } else if practice != nil || recordingState.capturesAudio {
                source = .monitorOnly
            } else if app == nil {
                fail(.sourceLost)
                return
            } else {
                if activeRequest != nil {
                    resetInstrumentEditor()
                    activeRequest = nil
                    worker.change(to: nil) { _ in }
                }
                if case .waitingForApplication = phase { return }
                phase = .waitingForApplication
                return
            }
        } else {
            source = .system
        }

        let request = RouteRequest(source: source, output: output, practice: practice,
                                   separate: enabled && source != .monitorOnly, tier: .saved)
        guard request != activeRequest, request != failedRequest else { return }
        resetInstrumentEditor()
        activeRequest = request
        phase = .starting
        worker.change(to: request) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let state):
                self.lastCallbacks = 0
                self.lastHeartbeat = .now
                self.phase = .waiting(state.latency)
                if state.instrumentLoadFailed {
                    self.instrumentIssue = .pluginLoadFailed
                } else if let instrument = request.practice?.midiInstrument {
                    self.instrumentReady = instrument.isPlugin
                }
                if case .keyboard = request.practice { self.musicalTyping.setReady(true) }
            case .failure(let error):
                self.fail(error as? RouteError ?? .interrupted)
            }
        }
    }

    private func updateProgress(_ progress: RouteProgress, latency: Int) {
        if progress.failed {
            fail(.interrupted)
            return
        }
        if progress.callbacks != lastCallbacks {
            lastCallbacks = progress.callbacks
            lastHeartbeat = .now
        } else if lastHeartbeat.duration(to: .now) > .seconds(lastCallbacks == 0 ? 12 : 4) {
            fail(.noAudio(suggestsPermission: lastCallbacks == 0))
            return
        }
        if case .waiting = phase, progress.hasSignal { phase = .mixing(latency) }
    }
}
