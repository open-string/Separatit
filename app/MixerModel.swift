import AppKit
import AVFoundation
import Combine
import CoreAudio
import UniformTypeIdentifiers

struct AudioApplication: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    var processes: [AudioObjectID] = []
    var playing = false

    /// Groups the processes Core Audio lists under the apps the person sees.
    @MainActor static func available(processes: [AudioProcess], previous: [AudioApplication]) -> [AudioApplication] {
        let ownPID = getpid()
        let running = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != ownPID && $0.activationPolicy == .regular }
        let apps = Dictionary(running.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        let previousApps = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
        func source(for app: NSRunningApplication, name: String) -> AudioApplication {
            let id = app.processIdentifier
            let known = previousApps[id]
            return AudioApplication(id: id, name: name, icon: known?.name == name ? known?.icon : app.icon)
        }
        var sources = apps.compactMapValues { app -> AudioApplication? in
            guard let name = app.localizedName else { return nil }
            return source(for: app, name: name)
        }
        for process in processes where process.pid != ownPID {
            let app = apps[process.pid] ?? apps[responsiblePID(process.pid)]
            let direct = process.playing && app == nil ? NSRunningApplication(processIdentifier: process.pid) : nil
            guard let owner = app ?? direct, owner.processIdentifier != ownPID, let name = owner.localizedName else { continue }
            let ownerPID = owner.processIdentifier
            if sources[ownerPID] == nil {
                sources[ownerPID] = source(for: owner, name: name)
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
        guard CaptureSource.supportsProcessTaps else { return [] }
        return HAL.objectIDs(HAL.system, kAudioHardwarePropertyProcessObjectList).compactMap { process in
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
    let separating: Bool
    let instrumentLoadFailed: Bool
}

private final class RouteWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.sonicanvas.stemmixer.audio", qos: .userInitiated)
    private let generation = AtomicUInt64()
    private let controls: MixControls
    private let meters: MixMeters
    private let keyboardNotes: MIDINotes
    let models = SeparationModelCache()
    private var route: AudioRoute?
    private var recordingFinished: (@MainActor (Result<RecordingTake?, Error>) -> Void)?
    private var reportedMissedFrames: Int64 = 0
    private var lastDropoutReport = ContinuousClock.now

    init(controls: MixControls, meters: MixMeters, keyboardNotes: MIDINotes) {
        self.controls = controls
        self.meters = meters
        self.keyboardNotes = keyboardNotes
    }

    func change(to request: RouteRequest?, completion: @escaping @MainActor (Result<RouteStart, Error>) -> Void) {
        let revision = generation.wrappingIncrement()
        queue.async {
            guard self.generation.load() == revision else { return }
            self.finishRecording(interrupted: true)
            self.route = nil
            self.reportedMissedFrames = 0
            self.lastDropoutReport = .now
            let result = request.map { request in
                Result {
                    let route = try AudioRoute(request: request, controls: self.controls, meters: self.meters,
                                               keyboardNotes: self.keyboardNotes, models: self.models,
                                               stillCurrent: { self.generation.load() == revision })
                    if self.generation.load() == revision { self.route = route }
                    return RouteStart(latency: route.latency, separating: route.isSeparating,
                                      instrumentLoadFailed: route.instrumentLoadFailed)
                }
            }
            guard self.generation.load() == revision else { return }
            guard let result else { return }
            DispatchQueue.main.async {
                guard self.generation.load() == revision else { return }
                completion(result)
            }
        }
    }

    func startRecording(started: @escaping @MainActor (Result<Void, Error>) -> Void,
                        finished: @escaping @MainActor (Result<RecordingTake?, Error>) -> Void) {
        let revision = generation.load()
        queue.async {
            let result = Result {
                guard self.generation.load() == revision, self.recordingFinished == nil, let route = self.route else {
                    throw OutputRecording.Failure.unavailable
                }
                try route.startRecording()
                self.recordingFinished = finished
            }
            DispatchQueue.main.async { started(result) }
        }
    }

    func stopRecording() { queue.async { self.finishRecording(interrupted: false) } }

    private func finishRecording(interrupted: Bool) {
        guard let completion = recordingFinished else { return }
        recordingFinished = nil
        let result = Result { try route?.finishRecording(interrupted: interrupted) }
        DispatchQueue.main.async { completion(result) }
    }

    func editInstrument(_ completion: @escaping @MainActor (MIDIPracticeMonitor) -> Void) {
        let revision = generation.load()
        queue.async {
            guard let monitor = self.route?.midiMonitor, monitor.hasEditor else { return }
            DispatchQueue.main.async {
                guard self.generation.load() == revision else { return }
                completion(monitor)
            }
        }
    }

    func progress(_ completion: @escaping @MainActor (RouteProgress) -> Void) {
        let revision = generation.load()
        queue.async {
            guard let route = self.route else { return }
            if route.recordingFailed { self.finishRecording(interrupted: true) }
            let missed = route.missedFrames
            if missed > self.reportedMissedFrames, self.lastDropoutReport.duration(to: .now) >= .seconds(5) {
                NSLog("Separatit: %lld separated frames missed their playback deadline (48 kHz, %d ms delay)",
                      missed - self.reportedMissedFrames, route.latency)
                self.reportedMissedFrames = missed
                self.lastDropoutReport = .now
            }
            let progress = RouteProgress(callbacks: route.callbackCount, hasSignal: route.hasSignal, failed: route.hasFailed)
            DispatchQueue.main.async {
                guard self.generation.load() == revision else { return }
                completion(progress)
            }
        }
    }

    func shutdown(_ completion: @escaping @MainActor () -> Void) {
        generation.wrappingIncrement()
        queue.async {
            self.finishRecording(interrupted: true)
            self.route = nil
            self.models.close()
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
    @Published var showsHeadphonePrompt = false
    @Published private(set) var midiInstruments = MIDIInstrument.builtIns
    @Published private(set) var midiInstrumentID = UserDefaults.standard.string(forKey: "jamMIDIInstrument") ?? MIDIInstrument.synthDrums.id
    @Published private(set) var instrumentScan = InstrumentScan.idle
    @Published private(set) var instrumentIssue: InstrumentIssue?
    @Published private(set) var instrumentReady = false
    @Published private(set) var virtualStatus: VirtualStatus = .idle
    @Published private(set) var systemAudioInstallStatus: SystemAudioInstallStatus = .idle
    @Published private(set) var levels = Array(repeating: StemLevel(), count: Stem.allCases.count)
    @Published private(set) var jamLevel = StemLevel()
    @Published private(set) var enabled = false
    @Published private(set) var separationRunning = false
    @Published private(set) var recordingState: RecordingState = .idle
    @Published private(set) var recordingIssue: RecordingIssue?
    private(set) var recordingStarted: Date?

    private let controls = MixControls()
    private let meters = MixMeters()
    private let instrumentEditor = InstrumentEditor()
    private let musicalTyping = MusicalTyping()
    private lazy var worker = RouteWorker(controls: controls, meters: meters, keyboardNotes: musicalTyping.notes)
    private var shuttingDown = false
    private var detectedHeadphonesUID: String?
    private var microphoneUID: String?
    private var automaticOutputUID: String?
    private var activeRequest: RouteRequest?
    private var failedRequest: RouteRequest?
    private var lastCallbacks: UInt64 = 0
    private var lastHeartbeat = ContinuousClock.now
    private var audioProcesses: [AudioProcess] = []
    private var deviceScans = 0
    private var hasDeviceInventory = false
    private var requestingInputPermission = false
    private var didScanInstruments = false
    private var recordingTake: RecordingTake?
    private var quitAfterRecording: (@MainActor (Bool) -> Void)?

    enum RecordingState {
        case idle, starting, recording, stopping, unsaved, saving

        var capturesAudio: Bool { self == .starting || self == .recording || self == .stopping }

        var actionKey: String {
            switch self {
            case .idle, .starting: "recordOutput"
            case .recording, .stopping: "stopRecording"
            case .unsaved, .saving: "saveRecording"
            }
        }
    }

    enum RecordingIssue: String { case recordFailed, recordingInterrupted, saveFailed, discardFailed }

    enum PracticeIssue: String {
        case inputLost, inputPermission
    }

    enum InstrumentIssue: String {
        case pluginLoadFailed, pluginNoEditor
    }

    enum InstrumentScan { case idle, automatic, manual }

    enum VirtualStatus: String {
        case idle, installing, creating, failed
    }

    enum SystemAudioInstallStatus: String {
        case idle, installing, failed
    }

    var canReset: Bool { jamLevel != StemLevel() || levels.contains { $0 != StemLevel() } }
    var needsSystemAudioDriver: Bool { !CaptureSource.supportsProcessTaps && VirtualAudioDevice.driverID == nil }
    var outputs: [AudioEndpoint] { endpoints.filter { $0.outputs > 0 && $0.uid != VirtualAudioDevice.systemInput.uid } }
    var selectedOutputUID: String? { automaticOutputUID ?? outputUID }
    var virtualOutput: AudioEndpoint? {
        let candidates = outputs.filter(VirtualAudioDevice.isTwoTrackOutput)
        return candidates.first { $0.uid == outputUID }
            ?? candidates.first { $0.name == VirtualAudioDevice.twoTrackOutput.name }
            ?? candidates.first
    }
    var practiceAudioInputs: [AudioEndpoint] { endpoints.filter { $0.inputs > 0 && !$0.loopback } }
    var monitoringInstrument: Bool { activeRequest?.practice != nil }
    var midiInstrument: MIDIInstrument { midiInstruments.first(where: { $0.id == midiInstrumentID }) ?? .synthDrums }

    var canToggleRecording: Bool {
        switch recordingState {
        case .idle: practiceEnabled && separationRunning && monitoringInstrument
        case .recording, .unsaved: true
        case .starting, .stopping, .saving: false
        }
    }

    func confirmHeadphones() {
        showsHeadphonePrompt = false
        // The user may have just plugged in headphones. Resolve the output before opening the mic.
        refreshDevices()
    }

    func selectOutput(_ uid: String?) {
        if virtualStatus == .installing || virtualStatus == .failed { virtualStatus = .idle }
        guard outputUID != uid || automaticOutputUID != nil else { return }
        automaticOutputUID = nil
        outputUID = uid
        UserDefaults.standard.set(uid, forKey: "outputDeviceUID")
        refresh()
    }

    func setPractice(_ on: Bool) {
        guard practiceEnabled != on else { return }
        if on && (practiceSelection == .keyboard || (practiceSelection == nil &&
            (hasDeviceInventory ? midiSources.isEmpty : MIDIEndpoint.available().isEmpty))) {
            openMusicalTyping()
            return
        }
        practiceEnabled = on
        if !on { musicalTyping.disable() }
        restoreMIDIInstrumentIfNeeded()
        if on { failedRequest = nil }
        refresh()
    }

    func selectPracticeInput(_ selection: PracticeSelection?) {
        if selection == .keyboard { openMusicalTyping(); return }
        guard practiceSelection != selection else { return }
        musicalTyping.disable()
        practiceSelection = selection
        restoreMIDIInstrumentIfNeeded()
        failedRequest = nil
        refresh()
    }

    func openMusicalTyping() {
        guard !shuttingDown else { return }
        if !practiceEnabled || practiceSelection != .keyboard || !monitoringInstrument {
            if !practiceEnabled { practiceEnabled = true }
            if practiceSelection != .keyboard { practiceSelection = .keyboard }
            restoreMIDIInstrumentIfNeeded()
            failedRequest = nil
            refresh()
        }
        musicalTyping.setDrumKit(midiInstrument == .synthDrums)
        musicalTyping.show()
        musicalTyping.enable()
    }

    func selectMIDIInstrument(_ instrument: MIDIInstrument) {
        guard midiInstrumentID != instrument.id else { return }
        midiInstrumentID = instrument.id
        musicalTyping.setDrumKit(instrument == .synthDrums)
        UserDefaults.standard.set(instrument.id, forKey: "jamMIDIInstrument")
        if practiceEnabled { refresh() }
    }

    func loadInstrumentListIfNeeded() {
        if !didScanInstruments { scanInstruments(manual: false) }
    }

    func rescanInstruments() { scanInstruments(manual: true) }

    private func scanInstruments(manual: Bool) {
        guard instrumentScan == .idle else {
            if manual && instrumentScan == .automatic { instrumentScan = .manual }
            return
        }
        instrumentScan = manual ? .manual : .automatic
        DispatchQueue.global(qos: .utility).async {
            let instruments = MIDIInstrument.available()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.midiInstruments = MIDIInstrument.builtIns + instruments
                self.didScanInstruments = true
                self.instrumentScan = .idle
                self.musicalTyping.setDrumKit(self.midiInstrument == .synthDrums)
                self.refresh()
            }
        }
    }

    private func restoreMIDIInstrumentIfNeeded() {
        guard practiceEnabled, practiceSelection?.usesMIDI == true,
              !MIDIInstrument.builtIns.contains(where: { $0.id == midiInstrumentID }) else { return }
        loadInstrumentListIfNeeded()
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

    func installSystemAudioDriver() {
        guard !shuttingDown, needsSystemAudioDriver else { return }
        systemAudioInstallStatus = VirtualAudioDevice.openInstaller() ? .installing : .failed
    }

    func selectVirtualOutput() {
        guard !shuttingDown, virtualStatus != .creating else { return }
        if let virtualOutput {
            selectOutput(virtualOutput.uid)
            return
        }
        if VirtualAudioDevice.driverID == nil {
            virtualStatus = VirtualAudioDevice.openInstaller() ? .installing : .failed
            return
        }

        let previousOutput = outputUID
        virtualStatus = .creating
        DispatchQueue.global(qos: .userInitiated).async {
            let endpoint = try? VirtualAudioDevice.twoTrackOutput.create()
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.shuttingDown else { return }
                self.virtualStatus = endpoint == nil ? .failed : .idle
                if let endpoint, self.outputUID == previousOutput { self.selectOutput(endpoint.uid) }
            }
        }
    }

    func select(_ app: AudioApplication?) {
        guard CaptureSource.supportsProcessTaps, sourceID != app?.id else { return }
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
            recordingStarted = .now
            recordingState = .starting
            worker.startRecording { [weak self] result in
                guard let self else { return }
                switch result {
                case .success:
                    if self.recordingState == .starting { self.recordingState = .recording }
                case .failure(let error):
                    self.recordingFailed(error)
                }
            } finished: { [weak self] result in
                guard let self else {
                    if case .success(let take) = result { try? take?.discard() }
                    return
                }
                self.finishRecording(result)
            }
        case .recording: stopRecording()
        case .unsaved: saveRecording()
        case .starting, .stopping, .saving: break
        }
    }

    private func stopRecording() {
        recordingState = .stopping
        worker.stopRecording()
    }

    private func finishRecording(_ result: Result<RecordingTake?, Error>) {
        recordingStarted = nil
        switch result {
        case .success(let take?):
            recordingTake = take
            recordingIssue = take.interrupted ? .recordingInterrupted : nil
            recordingState = .unsaved
            if quitAfterRecording != nil { confirmQuitWithRecording() }
            else if !take.interrupted { saveRecording() }
        case .success(nil):
            recordingState = .idle
            recordingIssue = .recordFailed
            resolveRecordingQuit(proceed: true)
        case .failure(let error):
            recordingFailed(error)
        }
    }

    private func recordingFailed(_ error: Error) {
        NSLog("Separatit practice recording: %@", String(describing: error))
        recordingStarted = nil
        recordingState = .idle
        recordingIssue = .recordFailed
        resolveRecordingQuit(proceed: false)
    }

    private func saveRecording() {
        guard recordingState == .unsaved, let take = recordingTake else { return }
        recordingState = .saving
        let panel = NSSavePanel()
        panel.title = AppLanguage.saved.practiceText("saveRecording")
        panel.directoryURL = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
        panel.allowedContentTypes = [.wav]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = ""
        NSApp.activate()
        panel.begin { [weak self] response in
            guard let self else { return }
            guard response == .OK, let destination = panel.url else {
                self.recordingState = .unsaved
                self.resolveRecordingQuit(proceed: false)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try take.save(to: destination) }
                DispatchQueue.main.async {
                    switch result {
                    case .success:
                        self.clearRecording()
                        self.resolveRecordingQuit(proceed: true)
                    case .failure(let error):
                        NSLog("Separatit save recording: %@", error.localizedDescription)
                        self.recordingState = .unsaved
                        self.recordingIssue = .saveFailed
                        self.resolveRecordingQuit(proceed: false)
                    }
                }
            }
        }
    }

    func discardRecording() {
        guard recordingState == .unsaved else { return }
        let language = AppLanguage.saved
        let alert = NSAlert()
        alert.messageText = language.practiceText("discardRecordingQuestion")
        alert.addButton(withTitle: language.practiceText("keepRecording")).keyEquivalent = "\r"
        alert.addButton(withTitle: language.practiceText("discardRecording"))
        NSApp.activate()
        if alert.runModal() == .alertSecondButtonReturn { _ = deleteRecording() }
    }

    private func deleteRecording() -> Bool {
        do {
            try recordingTake?.discard()
            clearRecording()
            return true
        } catch {
            NSLog("Separatit discard recording: %@", error.localizedDescription)
            recordingIssue = .discardFailed
            return false
        }
    }

    private func clearRecording() {
        recordingTake = nil
        recordingIssue = nil
        recordingState = .idle
    }

    func preloadModel() { worker.models.preload(.saved) }

    func performanceChanged() {
        preloadModel()
        refresh()
    }

    /// Use the inventory already scanned at launch. A newly created output needs a fresh scan.
    func refresh() {
        if hasDeviceInventory, outputUID == nil || endpoints.contains(where: { $0.uid == outputUID }) {
            update(devices: endpoints, midi: midiSources)
            return
        }
        refreshDevices()
    }

    private func refreshDevices() {
        deviceScans += 1
        let scan = deviceScans
        Task {
            let (devices, midi) = await Task.detached(priority: .userInitiated) {
                (AudioEndpoint.available(), MIDIEndpoint.available())
            }.value
            guard scan == deviceScans else { return }
            update(devices: devices, midi: midi)
        }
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
        if deviceScans == scan { update(devices: devices, midi: midi) }
    }

    private func update(devices: [AudioEndpoint], midi detectedMIDI: [MIDIEndpoint]) {
        guard !shuttingDown else { return }
        hasDeviceInventory = true
        if endpoints != devices { endpoints = devices }
        let systemOutput = AudioEndpoint.defaultOutputID
        let defaultOutput = LegacySystemOutput.monitorOutputID(systemOutput, devices: devices)
        let selectedMic: String?
        if practiceEnabled, case .audio(let uid, _) = practiceSelection,
           practiceAudioInputs.contains(where: { $0.uid == uid }) {
            selectedMic = uid
        } else {
            selectedMic = nil
        }
        if microphoneUID != selectedMic {
            microphoneUID = selectedMic
            showsHeadphonePrompt = selectedMic != nil
        }
        let headphones = selectedMic == nil ? [] : outputs.filter(\.headphones)
        let detected = headphones.first { $0.id == defaultOutput }
            ?? headphones.first { $0.uid == detectedHeadphonesUID }
            ?? headphones.first
        // Keep the user's regular output preference and honor manual switches
        // until a different pair of headphones is detected.
        if detected?.uid != detectedHeadphonesUID {
            detectedHeadphonesUID = detected?.uid
            automaticOutputUID = detected?.uid
        }
        let currentOutput = outputs.first {
            if let selectedOutputUID { return $0.uid == selectedOutputUID }
            return $0.id == defaultOutput
        }
        if output != currentOutput { output = currentOutput }
        if midiSources != detectedMIDI { midiSources = detectedMIDI }
        if virtualStatus == .installing && VirtualAudioDevice.driverID != nil { selectVirtualOutput() }
        if systemAudioInstallStatus != .idle && !needsSystemAudioDriver { systemAudioInstallStatus = .idle }

        if CaptureSource.supportsProcessTaps {
            let availableApps = AudioApplication.available(processes: audioProcesses, previous: apps)
            if !apps.elementsEqual(availableApps, by: {
                $0.id == $1.id && $0.name == $1.name && $0.playing == $1.playing && $0.processes == $1.processes
            }) { apps = availableApps }
        } else if activeRequest?.source == .legacySystem {
            switch phase {
            case .waiting, .mixing:
                guard LegacySystemOutput.isCaptureDevice(systemOutput) else {
                    fail(.systemOutputChanged)
                    return
                }
            default: break
            }
        }

        let practice = resolvePracticeInput()
        guard enabled || practice != nil else {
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
        let volume = Int(value.rounded())
        guard levels[stem.rawValue].volume != volume else { return }
        levels[stem.rawValue].volume = volume
        publishGains()
    }

    func toggleMute(_ stem: Stem) {
        levels[stem.rawValue].muted.toggle()
        publishGains()
    }

    func takePeak(_ stem: Stem) -> Float { meters.takePeak(stem) }

    func setJamVolume(_ value: Double) {
        let volume = Int(value.rounded())
        guard jamLevel.volume != volume else { return }
        jamLevel.volume = volume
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
        guard !shuttingDown, quitAfterRecording == nil else { return }
        if recordingState == .idle { finishShutdown(completion); return }
        quitAfterRecording = completion
        switch recordingState {
        case .starting, .recording: stopRecording()
        case .unsaved: DispatchQueue.main.async { self.confirmQuitWithRecording() }
        case .idle, .stopping, .saving: break
        }
    }

    private func confirmQuitWithRecording() {
        let language = AppLanguage.saved
        let alert = NSAlert()
        alert.messageText = language.practiceText("quitUnsavedQuestion")
        alert.informativeText = language.practiceText("quitUnsavedNote")
        alert.addButton(withTitle: language.practiceText("saveRecording")).keyEquivalent = "\r"
        alert.addButton(withTitle: language.practiceText("cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: language.practiceText("dontSave"))
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn: saveRecording()
        case .alertThirdButtonReturn: resolveRecordingQuit(proceed: deleteRecording())
        default: resolveRecordingQuit(proceed: false)
        }
    }

    private func resolveRecordingQuit(proceed: Bool) {
        guard let completion = quitAfterRecording else { return }
        quitAfterRecording = nil
        if proceed { finishShutdown(completion) } else { completion(false) }
    }

    private func finishShutdown(_ completion: @escaping @MainActor (Bool) -> Void) {
        shuttingDown = true
        separationRunning = false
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
        if needsSystemAudioDriver {
            installSystemAudioDriver()
            return
        }
        failedRequest = nil
        enabled = true
        refresh()
    }

    private func stop() {
        enabled = false
        refresh()
    }

    private func closeRoute() {
        separationRunning = false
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
            guard !showsHeadphonePrompt else { return nil }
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
        if !enabled {
            source = .monitorOnly
        } else if let sourceID {
            let app = apps.first(where: { $0.id == sourceID })
            if let app, !app.processes.isEmpty {
                source = .application(app.processes)
            } else if practice != nil {
                source = .monitorOnly
            } else if app == nil {
                fail(.sourceLost)
                return
            } else {
                if activeRequest != nil {
                    closeRoute()
                }
                if case .waitingForApplication = phase { return }
                phase = .waitingForApplication
                return
            }
        } else {
            source = CaptureSource.supportsProcessTaps ? .system : .legacySystem
        }

        let request = RouteRequest(source: source, output: output, practice: practice, tier: .saved)
        guard request != activeRequest, request != failedRequest else { return }
        resetInstrumentEditor()
        activeRequest = request
        separationRunning = false
        phase = .starting
        worker.change(to: request) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let state):
                self.separationRunning = state.separating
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
            fail(.noAudio(suggestsPermission: CaptureSource.supportsProcessTaps && lastCallbacks == 0))
            return
        }
        if case .waiting = phase, progress.hasSignal { phase = .mixing(latency) }
    }
}
