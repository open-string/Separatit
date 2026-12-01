import CoreAudio
import CSprime
import Foundation
import Synchronization

/// Gains are published together so the audio callback never locks or sees a partial mix update.
final class MixControls: Sendable {
    private let gains = Atomic<UInt32>(0x64646464)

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

/// All scratch storage is allocated before HAL starts. The model runs on its own streaming worker.
final class StemRender {
    private static let modelRate = 48_000
    private static let chunk = 256
    private static let fifoSize = 512

    private let engine: OpaquePointer
    private let controls: MixControls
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

    init(rate: Int, controls: MixControls) throws {
        guard let weights = Bundle.main.url(forResource: "sprime_k13000ema_f16", withExtension: "gguf", subdirectory: "models") else {
            throw RouteError("找不到分离模型，请重新安装 Stem Mixer。")
        }
        var error = [CChar](repeating: 0, count: 256)
        // Same S' balanced stream configuration as the Sonicanvas separator node.
        guard let engine = srf_stream_open(weights.path, 2, 1, 7, 50, 12, 62, 16, "metal", 0, &error, error.count) else {
            NSLog("Stem Mixer model: %@", String(cString: error))
            throw RouteError("无法载入分离模型，请重新打开 Stem Mixer。")
        }

        self.engine = engine
        self.controls = controls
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
                        sample += track * currentGain[stem]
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
