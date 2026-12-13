import CSprime
import Foundation

/// Raw values are persisted in Settings. The three S′ modes also match the native SRF_TIER_* values.
enum SeparationTier: Int, CaseIterable, Identifiable {
    case lowLatency = 2
    case standard = 1
    case powerSaving = 0

    static let key = "separationTier"

    /// Power Saving by default: the lightest load, which suits any Mac. Low Latency needs nearly three times the work.
    static var saved: SeparationTier {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(SeparationTier.init) ?? .powerSaving
    }

    // The full-model build also persisted tiers 3–5. Normalize those before Settings opens.
    static func migrateSelection() {
        if let stored = UserDefaults.standard.object(forKey: key) as? Int, Self(rawValue: stored) == nil {
            UserDefaults.standard.set(Self.powerSaving.rawValue, forKey: key)
        }
    }

    var id: Self { self }

    /// The engine's latency at this tier (srf_stream.h), for Settings. The window reports the running engine's own.
    var milliseconds: Int {
        switch self {
        case .lowLatency: 337
        case .standard: 417
        case .powerSaving: 577
        }
    }
}

/// The 48 kHz model and warmed Metal graphs are independent of the audio devices.
final class SeparationEngine {
    let tier: SeparationTier
    let handle: OpaquePointer

    init(tier: SeparationTier) throws {
        guard let weights = Bundle.main.url(forResource: "sprime_v2_f16", withExtension: "gguf", subdirectory: "models") else {
            throw RouteError.missingModel
        }
        let start = ProcessInfo.processInfo.systemUptime
        var error = [CChar](repeating: 0, count: 256)
        // Probe Metal and the discrete Vulkan device with the engine's calibration
        // run (it rejects invalid audio) and keep the faster one. Metal wins on
        // Apple Silicon; the Vulkan path wins on GPUs whose Metal kernels answer
        // with invalid or slow audio.
        var handle: OpaquePointer?
        var bestMs = Double.infinity
        var bestName = "metal"
        for name in [nil, "dev:Vulkan0"] as [String?] {
            let label = name ?? "metal"
            var measured = 0.0
            let probe: OpaquePointer?
            if let name {
                probe = name.withCString {
                    srf_stream_open_sprime_profiled(weights.path, Int32(tier.rawValue), $0, &measured, &error, error.count)
                }
            } else {
                probe = srf_stream_open_sprime_profiled(weights.path, Int32(tier.rawValue), nil, &measured, &error, error.count)
            }
            guard let probe else { continue }
            if measured < bestMs {
                if let handle { srf_stream_close(handle) }
                handle = probe
                bestMs = measured
                bestName = label
            } else {
                srf_stream_close(probe)
            }
        }
        guard let handle else {
            NSLog("Separatit model: %@", String(cString: error))
            throw RouteError.modelFailed
        }
        self.handle = handle
        self.tier = tier
        NSLog("Separatit model: tier %d on %@ ready in %.0f ms (step p95 %.0f ms)",
              tier.rawValue, bestName, (ProcessInfo.processInfo.systemUptime - start) * 1000, bestMs)
    }

    deinit { srf_stream_close(handle) }
}

/// Serializes speculative loads and route requests. Mic-only routes never wait on this queue.
final class SeparationModelCache: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.sonicanvas.stemmixer.model", qos: .userInitiated)
    private let revision = AtomicUInt64()
    private var cached: SeparationEngine?

    func preload(_ tier: SeparationTier) {
        let requested = revision.wrappingIncrement()
        queue.async {
            guard self.revision.load() == requested else { return }
            // A failed preload can be retried when the user starts separation.
            _ = try? self.load(tier)
        }
    }

    func acquire(_ tier: SeparationTier) throws -> SeparationEngine {
        let start = ProcessInfo.processInfo.systemUptime
        let model = try queue.sync { try load(tier) }
        NSLog("Separatit model: route acquired tier %d in %.1f ms", tier.rawValue, (ProcessInfo.processInfo.systemUptime - start) * 1000)
        return model
    }

    private func load(_ tier: SeparationTier) throws -> SeparationEngine {
        if let cached, cached.tier == tier, srf_stream_error(cached.handle) == nil { return cached }
        cached = nil
        let model = try SeparationEngine(tier: tier)
        cached = model
        return model
    }

    func close() {
        revision.wrappingIncrement()
        queue.sync { cached = nil }
    }
}
