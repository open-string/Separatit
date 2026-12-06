import CoreAudio
import CSprime
import Foundation
import Synchronization

/// Gains are published together so the audio callback never locks or sees a partial mix update.
final class MixControls: Sendable {
    private let gains = Atomic<UInt32>(0x64646464)
    private let jam = Atomic<Int>(100)

    func set(_ values: [Int]) {
        var packed: UInt32 = 0
        for (index, value) in values.enumerated() {
            packed |= UInt32(value) << (index * 8)
        }
        gains.store(packed, ordering: .relaxed)
    }

    var target: SIMD4<Float> {
        let packed = gains.load(ordering: .relaxed)
        return SIMD4(
            Float(packed & 255), Float((packed >> 8) & 255),
            Float((packed >> 16) & 255), Float(packed >> 24)
        ) * 0.01
    }

    var mutedStems: UInt8 {
        let packed = gains.load(ordering: .relaxed)
        var mask: UInt8 = 0
        for stem in 0..<4 where (packed >> (stem * 8)) & 255 == 0 { mask |= 1 << stem }
        return mask
    }

    func setJam(_ volume: Int) { jam.store(volume, ordering: .relaxed) }

    var jamTarget: Float { Float(jam.load(ordering: .relaxed)) * 0.01 }
}

/// Each stem's highest level since its meter last looked, after volume and mute.
/// Recording is a single atomic operation per stem, so the audio callback never waits.
final class MixMeters: Sendable {
    private let vocals = Atomic<UInt32>(0)
    private let bass = Atomic<UInt32>(0)
    private let drums = Atomic<UInt32>(0)
    private let other = Atomic<UInt32>(0)
    private let jam = Atomic<UInt32>(0)

    func record(_ peaks: SIMD4<Float>) {
        vocals.max(Self.bits(peaks[Stem.vocals.rawValue]), ordering: .relaxed)
        bass.max(Self.bits(peaks[Stem.bass.rawValue]), ordering: .relaxed)
        drums.max(Self.bits(peaks[Stem.drums.rawValue]), ordering: .relaxed)
        other.max(Self.bits(peaks[Stem.other.rawValue]), ordering: .relaxed)
    }

    func takePeak(_ stem: Stem) -> Float {
        let bits = switch stem {
        case .vocals: vocals.exchange(0, ordering: .relaxed)
        case .bass: bass.exchange(0, ordering: .relaxed)
        case .drums: drums.exchange(0, ordering: .relaxed)
        case .other: other.exchange(0, ordering: .relaxed)
        }
        return Float(bitPattern: bits)
    }

    func recordJam(_ peak: Float) { jam.max(Self.bits(peak), ordering: .relaxed) }

    func takeJamPeak() -> Float { Float(bitPattern: jam.exchange(0, ordering: .relaxed)) }

    /// Finite, non-negative floats sort in the same order as their bit patterns.
    private static func bits(_ peak: Float) -> UInt32 { peak.isFinite ? peak.bitPattern : 0 }
}

/// Smooth live track changes on the device clock, without adding latency.
struct JamGain {
    var target: Float
    private var current: Float
    private let step: Float

    init(level: Float, rate: Double) {
        current = level
        target = level
        step = 1 / (0.004 * Float(rate))
    }

    mutating func next() -> Float {
        current += min(step, max(-step, target - current))
        return current
    }
}

private struct StereoRateConverter {
    let inputRate: Int
    let outputRate: Int
    private var phase = 0
    private var previous = SIMD2<Float>.zero

    init(from inputRate: Int, to outputRate: Int) {
        self.inputRate = inputRate
        self.outputRate = outputRate
    }

    mutating func push(_ sample: SIMD2<Float>, emit: (SIMD2<Float>) -> Void) {
        if inputRate == outputRate {
            emit(sample)
            return
        }
        phase += outputRate
        while phase >= inputRate {
            phase -= inputRate
            let fraction = 1 - Float(phase) / Float(outputRate)
            emit(previous + (sample - previous) * fraction)
        }
        previous = sample
    }
}

/// Stereo, second-order Butterworth low-pass with independent delay state per channel.
private struct StereoLowPass {
    private let b0: Float
    private let b1: Float
    private let a1: Float
    private let a2: Float
    private var z1 = SIMD2<Float>.zero
    private var z2 = SIMD2<Float>.zero

    init(cutoff: Double, sampleRate: Int) {
        // Audio EQ Cookbook low-pass with Q = 1 / sqrt(2).
        let omega = 2 * Double.pi * cutoff / Double(sampleRate)
        let alpha = sin(omega) / sqrt(2.0)
        let cosine = cos(omega)
        let a0 = 1 + alpha
        b0 = Float((1 - cosine) / (2 * a0))
        b1 = 2 * b0
        a1 = Float(-2 * cosine / a0)
        a2 = Float((1 - alpha) / a0)
    }

    mutating func process(_ sample: SIMD2<Float>) -> SIMD2<Float> {
        let input = SIMD2(sample.x.isFinite ? sample.x : 0, sample.y.isFinite ? sample.y : 0)
        let output = input * b0 + z1
        z1 = input * b1 + z2 - output * a1
        z2 = input * b0 - output * a2
        return output
    }
}

/// How much latency separation trades for less work. The raw values are the engine's SRF_TIER_* values.
enum SeparationTier: Int, CaseIterable, Identifiable {
    case lowLatency = 2
    case standard = 1
    case powerSaving = 0
    case lightweight = 3

    static let key = "separationTier"

    /// Power Saving by default: the lightest load, which suits any Mac. Low Latency needs nearly three times the work.
    static var saved: SeparationTier {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(SeparationTier.init) ?? .powerSaving
    }

    var id: Self { self }

    /// The engine's latency at this tier (srf_stream.h), for Settings. The window reports the running engine's own.
    var milliseconds: Int {
        switch self {
        case .lowLatency: 337
        case .standard: 417
        case .powerSaving: 497
        case .lightweight:
            #if os(macOS)
            1157    // plain SCNet Sechet: 906 ms algorithmic + 250 ms margin + resamplers
            #else
            314     // band-split model (Windows keeps it)
            #endif
        }
    }

    /// Lightweight runs a different model, not S': the plain-SCNet Sechet engine on macOS
    /// (scnet_plain_t80_f32), the 2.4 M band-split network on Windows.
    var usesLightweightModel: Bool { self == .lightweight }
}

/// All scratch storage is allocated before HAL starts. The model runs on its own streaming worker.
final class StemRender {
    private static let modelRate = 48_000
    private static let chunk = 256
    private static let fifoSize = 512

    private let engine: OpaquePointer
    private let controls: MixControls
    private let meters: MixMeters
    private let left: UnsafeMutablePointer<Float>
    private let right: UnsafeMutablePointer<Float>
    private let stems: UnsafeMutablePointer<Float>
    private let fifo: UnsafeMutablePointer<SIMD2<Float>>
    private var writeIndex = 0
    private var readIndex = 0
    private var toModel: StereoRateConverter
    private var fromModel: StereoRateConverter
    private var bassLowPass = StereoLowPass(cutoff: 700, sampleRate: modelRate)
    private var currentGain: SIMD4<Float>
    private let ramp: Float

    let hasSignal = Atomic<Bool>(false)
    let latencyMilliseconds: Int

    init(rate: Int, tier: SeparationTier, controls: MixControls, meters: MixMeters) throws {
        var error = [CChar](repeating: 0, count: 256)
        let engine: OpaquePointer
        if tier.usesLightweightModel {
            #if os(macOS)
            guard let weights = Bundle.main.url(forResource: "scnet_plain_t80_f32", withExtension: "gguf", subdirectory: "models") else {
                throw RouteError.missingModel
            }
            guard let opened = srf_stream_open_scnet(weights.path, 0, &error, error.count) else {
                NSLog("Separatit scnet model: %@", String(cString: error))
                throw RouteError.modelFailed
            }
            #else
            guard let weights = Bundle.main.url(forResource: "band_soup_v4_f32", withExtension: "gguf", subdirectory: "models") else {
                throw RouteError.missingModel
            }
            guard let opened = srf_stream_open_band(weights.path, 0, &error, error.count) else {
                NSLog("Separatit band model: %@", String(cString: error))
                throw RouteError.modelFailed
            }
            #endif
            engine = opened
        } else {
            guard let weights = Bundle.main.url(forResource: "sprime_k13000ema_f16", withExtension: "gguf", subdirectory: "models") else {
                throw RouteError.missingModel
            }
            guard let opened = srf_stream_open_sprime_tier(weights.path, Int32(tier.rawValue), nil, &error, error.count) else {
                NSLog("Separatit model: %@", String(cString: error))
                throw RouteError.modelFailed
            }
            engine = opened
        }

        self.engine = engine
        self.controls = controls
        self.meters = meters
        currentGain = controls.target
        ramp = 1 / (0.004 * Float(Self.modelRate))
        latencyMilliseconds = Int(srf_stream_delay_samples(engine)) * 1000 / Self.modelRate
        toModel = StereoRateConverter(from: rate, to: Self.modelRate)
        fromModel = StereoRateConverter(from: Self.modelRate, to: rate)
        let capacity = (Self.chunk * Self.modelRate + rate - 1) / rate + 1
        left = .allocate(capacity: capacity)
        right = .allocate(capacity: capacity)
        stems = .allocate(capacity: capacity * 8)
        fifo = .allocate(capacity: Self.fifoSize)
        // Whole-frame rounding between the two converters can temporarily borrow output frames.
        writeIndex = rate == Self.modelRate ? 0 : (rate + Self.modelRate - 1) / Self.modelRate + 1
        fifo.initialize(repeating: .zero, count: writeIndex)
    }

    deinit {
        srf_stream_close(engine)
        left.deallocate()
        right.deallocate()
        stems.deallocate()
        fifo.deallocate()
    }

    var workerFailed: Bool { srf_stream_error(engine) != nil }

    func render(inputL: AudioChannel, inputR: AudioChannel, outputL: AudioChannel, outputR: AudioChannel?) {
        let frames = min(inputL.frames, inputR.frames, outputL.frames, outputR?.frames ?? outputL.frames)
        guard frames > 0 else { return }

        let left = self.left
        let right = self.right
        let fifo = self.fifo
        let target = controls.target
        let detectsSignal = !hasSignal.load(ordering: .relaxed)
        var sawSignal = false
        var peaks = SIMD4<Float>.zero
        var offset = 0

        while offset < frames {
            let count = min(Self.chunk, frames - offset)
            var modelFrames = 0
            for frame in offset..<(offset + count) {
                let l = inputL[frame]
                let r = inputR[frame]
                if detectsSignal && (abs(l) > 0.00001 || abs(r) > 0.00001) { sawSignal = true }
                toModel.push(SIMD2(l, r)) { sample in
                    left[modelFrames] = sample.x
                    right[modelFrames] = sample.y
                    modelFrames += 1
                }
            }
            if modelFrames > 0 {
                guard srf_stream_process(engine, left, right, Int32(modelFrames), stems) == 0 else { return }
                var nextWrite = writeIndex
                for frame in 0..<modelFrames {
                    currentGain += ((target - currentGain).clamped(lowerBound: SIMD4(repeating: -ramp), upperBound: SIMD4(repeating: ramp)))
                    var sample = SIMD2<Float>.zero
                    for stem in 0..<4 {
                        let plane = stem * 2 * modelFrames + frame
                        let stereo = SIMD2(stems[plane], stems[plane + modelFrames])
                        // Run before gain so muting does not leave a filter tail in the mix.
                        let track = stem == Stem.bass.rawValue ? bassLowPass.process(stereo) : stereo
                        let mixed = track * currentGain[stem]
                        sample += mixed
                        // Nested on purpose: max with three arguments is variadic and can allocate.
                        peaks[stem] = max(peaks[stem], max(abs(mixed.x), abs(mixed.y)))
                    }
                    fromModel.push(sample) {
                        fifo[nextWrite] = $0
                        nextWrite = (nextWrite + 1) % Self.fifoSize
                    }
                }
                writeIndex = nextWrite
            }
            for frame in offset..<(offset + count) {
                guard readIndex != writeIndex else { break }
                let sample = fifo[readIndex]
                readIndex = (readIndex + 1) % Self.fifoSize
                if let outputR {
                    outputL[frame] = Self.limit(sample.x)
                    outputR[frame] = Self.limit(sample.y)
                } else {
                    outputL[frame] = Self.limit((sample.x + sample.y) * 0.5)
                }
            }
            offset += count
        }
        meters.record(peaks)
        if sawSignal { hasSignal.store(true, ordering: .relaxed) }
    }

    private static func limit(_ sample: Float) -> Float {
        sample.isFinite ? min(1, max(-1, sample)) : 0
    }
}

struct AudioChannel {
    let samples: UnsafeMutablePointer<Float>
    let stride: Int
    let frames: Int

    subscript(frame: Int) -> Float {
        get { samples[frame * stride] }
        nonmutating set { samples[frame * stride] = newValue }
    }

    static func find(_ index: Int, in buffers: UnsafeMutableAudioBufferListPointer) -> AudioChannel? {
        var channel = index
        for buffer in buffers {
            let count = Int(buffer.mNumberChannels)
            if channel >= count {
                channel -= count
            } else {
                guard let data = buffer.mData else { return nil }
                return AudioChannel(
                    samples: data.assumingMemoryBound(to: Float.self).advanced(by: channel),
                    stride: count, frames: Int(buffer.mDataByteSize) / (4 * count)
                )
            }
        }
        return nil
    }
}
