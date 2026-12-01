import AppKit
import AVFoundation
import Combine
import CoreAudio
import Synchronization

struct AudioApplication: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    var processes: [AudioObjectID] = []
    var playing = false

    @MainActor static func available() -> [AudioApplication] {
        let ownPID = getpid()
        let running = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != ownPID && $0.activationPolicy == .regular }
        let apps = Dictionary(running.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        var sources = apps.compactMapValues { app -> AudioApplication? in
            guard let name = app.localizedName else { return nil }
            return AudioApplication(id: app.processIdentifier, name: name, icon: app.icon)
        }
        for process in HAL.objectIDs(HAL.system, kAudioHardwarePropertyProcessObjectList) {
            guard let pid = HAL.read(process, kAudioProcessPropertyPID, initial: pid_t(0)), pid > 0, pid != ownPID else { continue }
            let playing = HAL.read(process, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) == 1
            let app = apps[pid] ?? apps[responsiblePID(pid)]
            let direct = playing && app == nil ? NSRunningApplication(processIdentifier: pid) : nil
            guard let owner = app ?? direct, owner.processIdentifier != ownPID, let name = owner.localizedName else { continue }
            let ownerPID = owner.processIdentifier
            if sources[ownerPID] == nil {
                sources[ownerPID] = AudioApplication(id: ownerPID, name: name, icon: owner.icon)
            }
            sources[ownerPID]?.processes.append(process)
            if playing { sources[ownerPID]?.playing = true }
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

private final class RouteWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.sonicanvas.stemmixer.audio", qos: .userInitiated)
    private let generation = Atomic<UInt64>(0)
    private let controls: MixControls
    private let meters: MixMeters
    private var route: AudioRoute?

    init(controls: MixControls, meters: MixMeters) {
        self.controls = controls
        self.meters = meters
    }

    func change(to request: RouteRequest?, completion: @escaping @MainActor (Result<Int, Error>) -> Void) {
        let revision = generation.wrappingAdd(1, ordering: .relaxed).newValue
        queue.async {
            guard self.generation.load(ordering: .relaxed) == revision else { return }
            self.route = nil
            guard let request else { return }
            let result = Result {
                let route = try AudioRoute(request: request, controls: self.controls, meters: self.meters)
                guard self.generation.load(ordering: .relaxed) == revision else { return 0 }
                self.route = route
                return route.latency
            }
            DispatchQueue.main.async {
                guard self.generation.load(ordering: .relaxed) == revision else { return }
                completion(result)
            }
        }
    }

    func progress(_ completion: @escaping @MainActor (RouteProgress) -> Void) {
        let revision = generation.load(ordering: .relaxed)
        queue.async {
            guard let route = self.route else { return }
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
    @Published private(set) var virtualStatus: VirtualStatus = .idle
    @Published private(set) var levels = Array(repeating: StemLevel(), count: Stem.allCases.count)
    @Published private(set) var enabled = false

    private let controls = MixControls()
    private let meters = MixMeters()
    private lazy var worker = RouteWorker(controls: controls, meters: meters)
    private var shuttingDown = false
    private var activeRequest: RouteRequest?
    private var lastCallbacks: UInt64 = 0
    private var lastHeartbeat = ContinuousClock.now
    private var requestingInputPermission = false

    enum PracticeIssue: String {
        case inputLost, inputPermission, loopback
    }

    enum VirtualStatus: String {
        case idle, installing, creating, failed
    }

    var canReset: Bool { levels.contains { $0 != StemLevel() } }
    var outputs: [AudioEndpoint] { endpoints.filter { $0.outputs > 0 } }
    var practiceAudioInputs: [AudioEndpoint] { endpoints.filter { $0.inputs > 0 } }
    var monitoringInstrument: Bool { enabled && activeRequest?.practice != nil }

    func selectOutput(_ uid: String?) {
        guard outputUID != uid else { return }
        outputUID = uid
        UserDefaults.standard.set(uid, forKey: "outputDeviceUID")
        refresh()
    }

    func setPractice(_ on: Bool) {
        guard practiceEnabled != on else { return }
        practiceEnabled = on
        if on && practiceSelection != nil {
            start()
        } else {
            refresh()
        }
    }

    func selectPracticeInput(_ selection: PracticeSelection?) {
        guard practiceSelection != selection else { return }
        practiceSelection = selection
        if practiceEnabled && selection != nil { start() } else { refresh() }
    }

    func addVirtualOutput() {
        guard virtualStatus != .creating else { return }
        if VirtualOutput.driverID == nil {
            guard let installer = Bundle.main.url(forResource: "Stem Mixer Virtual Audio", withExtension: "pkg"),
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
        start()
    }

    func toggle() { enabled ? stop() : start() }

    func refresh() {
        guard !shuttingDown else { return }
        let devices = AudioEndpoint.available()
        if endpoints != devices { endpoints = devices }
        let defaultOutput = AudioEndpoint.defaultOutputID
        let currentOutput = outputs.first {
            if let outputUID { return $0.uid == outputUID }
            return $0.id == defaultOutput
        }
        if output != currentOutput { output = currentOutput }
        let detectedMIDI = MIDIEndpoint.available()
        if midiSources != detectedMIDI { midiSources = detectedMIDI }
        if virtualStatus == .installing && VirtualOutput.driverID != nil { addVirtualOutput() }

        let availableApps = AudioApplication.available()
        if !apps.elementsEqual(availableApps, by: {
            $0.id == $1.id && $0.name == $1.name && $0.playing == $1.playing && $0.processes == $1.processes
        }) { apps = availableApps }

        let practice = resolvePracticeInput()
        guard enabled else { return }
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

    func resetMix() {
        levels = Array(repeating: StemLevel(), count: Stem.allCases.count)
        publishGains()
    }

    func shutdown(_ completion: @escaping @MainActor () -> Void) {
        shuttingDown = true
        worker.shutdown(completion)
    }

    private func publishGains() {
        controls.set(levels.map { $0.muted ? 0 : $0.volume })
    }

    private func start() {
        guard !shuttingDown else { return }
        enabled = true
        refresh()
    }

    private func stop() {
        closeRoute()
        phase = .idle
    }

    private func closeRoute() {
        enabled = false
        activeRequest = nil
        worker.change(to: nil) { _ in }
    }

    private func fail(_ error: RouteError) {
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
            if authorization == .notDetermined && enabled && !requestingInputPermission {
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
            return .midi(endpoint)
        }
    }

    private func reconcile(practice: PracticeInput?) {
        guard let output else {
            fail(.noOutput)
            return
        }

        let source: CaptureSource
        if let sourceID {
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

        let request = RouteRequest(source: source, output: output, practice: practice)
        guard request != activeRequest else { return }
        activeRequest = request
        phase = .starting
        worker.change(to: request) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let latency):
                self.lastCallbacks = 0
                self.lastHeartbeat = .now
                self.phase = .waiting(latency)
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
