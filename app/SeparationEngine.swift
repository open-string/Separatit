import CSprime
import Foundation

/// Raw values are persisted in Settings. The three S′ modes also match the native SRF_TIER_* values.
enum SeparationTier: Int, CaseIterable, Identifiable {
    case lowLatency = 2
    case standard = 1
    case powerSaving = 0
    case originalBase = 5

    static let key = "separationTier"

    /// Power Saving by default: the lightest load, which suits any Mac. Low Latency needs nearly three times the work.
    static var saved: SeparationTier {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(SeparationTier.init) ?? .powerSaving
    }

    // Normalize selections from older builds when this build lacks that tier.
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
        case .powerSaving, .originalBase: 577
        }
    }
}

/// The 48 kHz model and warmed Metal graphs are independent of the audio devices.
final class SeparationEngine {
    let tier: SeparationTier
    let handle: OpaquePointer

    init(tier: SeparationTier) throws {
        let model = tier == .originalBase ? "subroformer-original-base-f16" : "sprime_v2_f16"
        guard let weights = Bundle.main.url(forResource: model, withExtension: "gguf", subdirectory: "models") else {
            throw RouteError.missingModel
        }
        let start = ProcessInfo.processInfo.systemUptime
        var error = [CChar](repeating: 0, count: 256)
        let opened = switch tier {
        case .originalBase:
            srf_stream_open_original_base(weights.path, "metal", &error, error.count)
        case .lowLatency, .standard, .powerSaving:
            srf_stream_open_sprime_tier(weights.path, Int32(tier.rawValue), nil, &error, error.count)
        }
        guard let handle = opened else {
            NSLog("Separatit model: %@", String(cString: error))
            throw RouteError.modelFailed
        }
        self.handle = handle
        self.tier = tier
        NSLog("Separatit model: tier %d ready in %.0f ms", tier.rawValue, (ProcessInfo.processInfo.systemUptime - start) * 1000)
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
