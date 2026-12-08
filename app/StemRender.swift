import CFeedbackCanceller
import CoreAudio
import CSprime
import Foundation

/// Gains are published together so the audio callback never locks or sees a partial mix update.
final class MixControls: Sendable {
    private let gains = AtomicUInt64(0x64646464)
    private let jam = AtomicUInt64(100)

    func set(_ values: [Int]) {
        var packed: UInt32 = 0
        for (index, value) in values.enumerated() {
            packed |= UInt32(value) << (index * 8)
        }
        gains.store(UInt64(packed))
    }

    var target: SIMD4<Float> {
        let packed = gains.load()
        return SIMD4(
            Float(packed & 255), Float((packed >> 8) & 255),
            Float((packed >> 16) & 255), Float(packed >> 24)
        ) * 0.01
    }

    func setJam(_ volume: Int) { jam.store(UInt64(bitPattern: Int64(volume))) }

    var jamTarget: Float { Float(Int64(bitPattern: jam.load())) * 0.01 }
}

/// Each stem's highest level since its meter last looked, after volume and mute.
/// Each update is a single atomic operation per stem, so the audio callback never waits.
final class MixMeters: Sendable {
    private let vocals = AtomicUInt64()
    private let bass = AtomicUInt64()
    private let drums = AtomicUInt64()
    private let other = AtomicUInt64()
    private let jam = AtomicUInt64()

    func record(_ peaks: SIMD4<Float>) {
        vocals.formMaximum(Self.bits(peaks[Stem.vocals.rawValue]))
        bass.formMaximum(Self.bits(peaks[Stem.bass.rawValue]))
        drums.formMaximum(Self.bits(peaks[Stem.drums.rawValue]))
        other.formMaximum(Self.bits(peaks[Stem.other.rawValue]))
    }

    func takePeak(_ stem: Stem) -> Float {
        let bits = switch stem {
        case .vocals: vocals.exchange(0)
        case .bass: bass.exchange(0)
        case .drums: drums.exchange(0)
        case .other: other.exchange(0)
        }
        return Float(bitPattern: UInt32(bits))
    }

    func recordJam(_ peak: Float) { jam.formMaximum(Self.bits(peak)) }

    func takeJamPeak() -> Float { Float(bitPattern: UInt32(jam.exchange(0))) }

    /// Finite, non-negative floats sort in the same order as their bit patterns.
    private static func bits(_ peak: Float) -> UInt64 { peak.isFinite ? UInt64(peak.bitPattern) : 0 }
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

    mutating func mixMicrophone(_ input: AudioChannel?, into left: AudioChannel,
                               right: AudioChannel?, afc: OpaquePointer) -> Float {
        let frames = min(left.frames, right?.frames ?? left.frames)
        return sm_afc_mix(afc, input?.samples, Int32(input?.frames ?? 0), Int32(input?.stride ?? 0),
                          left.samples, Int32(left.stride), right?.samples, Int32(right?.stride ?? 0),
                          Int32(frames), &current, target)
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
        case .powerSaving: 577
        }
    }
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

    let hasSignal = AtomicFlag()
    let latencyMilliseconds: Int

    init(rate: Int, tier: SeparationTier, controls: MixControls, meters: MixMeters) throws {
        guard let weights = Bundle.main.url(forResource: "sprime_k13000ema_f16", withExtension: "gguf", subdirectory: "models") else {
            throw RouteError.missingModel
        }
        var error = [CChar](repeating: 0, count: 256)
        guard let engine = srf_stream_open_sprime_tier(weights.path, Int32(tier.rawValue), nil, &error, error.count) else {
            NSLog("Separatit model: %@", String(cString: error))
            throw RouteError.modelFailed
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
    var missedFrames: Int64 { Int64(srf_stream_starved(engine)) }

    func render(inputL: AudioChannel?, inputR: AudioChannel?, outputL: AudioChannel, outputR: AudioChannel?) {
        let frames = min(outputL.frames, outputR?.frames ?? outputL.frames)
        guard frames > 0 else { return }

        // A short or absent input buffer must not interrupt the delayed audio already queued for playback.
        let inputLeftFrames = inputL?.frames ?? 0
        let inputRightFrames = inputR?.frames ?? 0
        let left = self.left
        let right = self.right
        let fifo = self.fifo
        let target = controls.target
        let detectsSignal = !hasSignal.load()
        var sawSignal = false
        var peaks = SIMD4<Float>.zero
        var offset = 0

        while offset < frames {
            let count = min(Self.chunk, frames - offset)
            var modelFrames = 0
            for frame in offset..<(offset + count) {
                let l = frame < inputLeftFrames ? inputL?[frame] ?? 0 : 0
                let r = frame < inputRightFrames ? inputR?[frame] ?? 0 : 0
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
        if sawSignal { hasSignal.store(true) }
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
