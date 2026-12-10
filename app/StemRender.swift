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

/// The input and each track's highest level since its meter last looked.
final class MixMeters: Sendable {
    private let input = AtomicUInt64()
    private let playback = AtomicUInt64()
    private let playbackActivity = AtomicFlag()
    private let vocals = AtomicUInt64()
    private let bass = AtomicUInt64()
    private let drums = AtomicUInt64()
    private let other = AtomicUInt64()
    private let jam = AtomicUInt64()

    func recordInput(_ peak: Float) { input.formMaximum(Self.bits(peak)) }

    func takeInputPeak() -> Float { Float(bitPattern: UInt32(input.exchange(0))) }

    func clearInput() { input.store(0) }

    func recordPlayback(_ peak: Float) { playback.formMaximum(Self.bits(peak)) }

    func takePlaybackPeak() -> Float {
        let peak = Float(bitPattern: UInt32(playback.exchange(0)))
        // Without a PCM tap, the HAL can only indicate whether playback is active.
        return playbackActivity.load() ? max(peak, 0.04) : peak
    }

    func setPlaybackActivity(_ active: Bool) { playbackActivity.store(active) }

    func clearPlayback() {
        playback.store(0)
        playbackActivity.store(false)
    }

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
}

struct StereoRateConverter {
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

/// Carries the finished mix from the callback that separates to the callback that plays it.
/// It has one writer and one reader. When those are two device callbacks, the reader keeps
/// a short cushion, so that the callbacks never have to run in step.
final class MixBridge {
    static let capacity = 1 << 15
    static let mask = UInt64(capacity - 1)

    let frames: UnsafeMutablePointer<SIMD2<Float>>
    private let written = AtomicUInt64()
    private let consumed = AtomicUInt64()
    private let writerBlock = AtomicUInt64()
    private let cushion: Int
    private let window: Int
    private(set) var writeCursor: UInt64
    private(set) var readCursor: UInt64 = 0
    private var primed = false
    private var lowest = Int.max
    private var elapsed = 0

    /// `lead` silent frames are queued first. Without a cushion, the reader takes whatever has been written.
    init(lead: Int, cushion: Int, window: Int) {
        frames = .allocate(capacity: Self.capacity)
        frames.initialize(repeating: .zero, count: Self.capacity)
        self.cushion = cushion
        self.window = window
        writeCursor = UInt64(lead)
        written.store(writeCursor)
    }

    deinit { frames.deallocate() }

    /// Writer: the cursor it must stop at, so that it never replaces a frame the reader has yet to take.
    var writeLimit: UInt64 { consumed.loadAcquire() &+ UInt64(Self.capacity) }

    /// Writer: offers the frames before `cursor` to the reader. `block` is how many frames its callback handles.
    func publish(_ cursor: UInt64, block: Int) {
        writeCursor = cursor
        writerBlock.store(UInt64(block))
        written.storeRelease(cursor)
    }

    /// Reader: how many of `count` frames are ready at `readCursor`. Follow it with `finishReading`.
    func beginReading(_ count: Int) -> Int {
        var available = Int(written.loadAcquire() &- readCursor)
        guard cushion > 0 else { return min(count, available) }
        if !primed {
            // Start with one block from each callback and the cushion waiting. Older audio would only add delay.
            let block = Int(writerBlock.load())
            let target = block + count + cushion
            guard block > 0, available >= target else { return 0 }
            readCursor &+= UInt64(available - target)
            available = target
            primed = true
            lowest = .max
            elapsed = 0
        }
        lowest = min(lowest, available - count)
        elapsed += count
        if elapsed >= window {
            // A callback that was skipped leaves its audio waiting. Drop what is clearly more than the cushion.
            let extra = lowest - cushion - count
            if extra > cushion {
                readCursor &+= UInt64(extra)
                available -= extra
            }
            lowest = .max
            elapsed = 0
        }
        // After running dry, wait for the cushion again.
        if available < count { primed = false }
        return min(count, available)
    }

    /// Reader: the frames before `cursor` have been copied out.
    func finishReading(_ cursor: UInt64) {
        readCursor = cursor
        consumed.storeRelease(cursor)
    }
}

/// Only the converters, scratch buffers and mix state depend on the live route.
final class StemRender {
    private static let stemTrim: Float = pow(10, -2.0 / 20.0)
    private static let modelRate = 48_000
    private static let chunk = 256

    private let model: SeparationEngine
    private var engine: OpaquePointer { model.handle }
    private let controls: MixControls
    private let meters: MixMeters
    private let left: UnsafeMutablePointer<Float>
    private let right: UnsafeMutablePointer<Float>
    private let stems: UnsafeMutablePointer<Float>
    private let cue: OpaquePointer?
    private let cueOutput: UnsafeMutablePointer<Float>
    private var cueRunning: Bool
    private let bridge: MixBridge
    private var toModel: StereoRateConverter
    private var fromModel: StereoRateConverter
    private var bassLowPass = StereoLowPass(cutoff: 700, sampleRate: modelRate)
    private var currentGain: SIMD4<Float>
    private let ramp: Float

    let hasSignal = AtomicFlag()
    let latencyMilliseconds: Int

    /// `playsOnAnotherCallback` is for a route that captures system audio and plays the mix on two devices.
    init(rate: Int, model: SeparationEngine, controls: MixControls, meters: MixMeters, monitorTransition: Bool,
         playConnectionCue: Bool = true, playsOnAnotherCallback: Bool = false) {
        self.model = model
        self.controls = controls
        self.meters = meters
        currentGain = controls.target
        ramp = 1 / (0.004 * Float(Self.modelRate))
        let delay = srf_stream_delay_samples(model.handle)
        latencyMilliseconds = Int(delay) * 1000 / Self.modelRate
        cue = monitorTransition && playConnectionCue ? srf_connection_cue_open(delay) : nil
        cueRunning = cue != nil
        toModel = StereoRateConverter(from: rate, to: Self.modelRate)
        fromModel = StereoRateConverter(from: Self.modelRate, to: rate)
        let capacity = (Self.chunk * Self.modelRate + rate - 1) / rate + 1
        left = .allocate(capacity: capacity)
        right = .allocate(capacity: capacity)
        stems = .allocate(capacity: capacity * 8)
        cueOutput = .allocate(capacity: capacity * 2)
        // Whole-frame rounding between the two converters can temporarily borrow output frames.
        bridge = MixBridge(lead: rate == Self.modelRate ? 0 : (rate + Self.modelRate - 1) / Self.modelRate + 1,
                           cushion: playsOnAnotherCallback ? rate * 5 / 1000 : 0, window: rate)
    }

    deinit {
        // HAL has stopped. Discard this source's audio and network state before the next route.
        srf_stream_reset(model.handle)
        meters.clearInput()
        left.deallocate()
        right.deallocate()
        stems.deallocate()
        cueOutput.deallocate()
        srf_connection_cue_close(cue)
    }

    var workerFailed: Bool { srf_stream_error(engine) != nil }
    var missedFrames: Int64 { Int64(srf_stream_starved(engine)) }
    var stepP95: Double { srf_stream_step_ms_p95(engine) }
    var stepBudget: Double { srf_stream_step_audio_ms(engine) }

    /// Separates and plays in one device callback.
    func render(inputL: AudioChannel?, inputR: AudioChannel?, outputL: AudioChannel, outputR: AudioChannel?,
                monitorTransition: Bool) {
        capture(inputL: inputL, inputR: inputR, frames: min(outputL.frames, outputR?.frames ?? outputL.frames),
                monitorTransition: monitorTransition)
        play(outputL: outputL, outputR: outputR)
    }

    /// Separates one callback's system audio and queues the mix for `play`.
    func capture(inputL: AudioChannel?, inputR: AudioChannel?, frames: Int, monitorTransition: Bool) {
        guard frames > 0 else { return }

        // A short or absent input buffer must not interrupt the delayed audio already queued for playback.
        let inputLeftFrames = inputL?.frames ?? 0
        let inputRightFrames = inputR?.frames ?? 0
        let left = self.left
        let right = self.right
        let queue = bridge.frames
        let target = controls.target
        var inputPeak: Float = 0
        var peaks = SIMD4<Float>.zero
        var offset = 0

        while offset < frames {
            let count = min(Self.chunk, frames - offset)
            var modelFrames = 0
            for frame in offset..<(offset + count) {
                let l = frame < inputLeftFrames ? inputL?[frame] ?? 0 : 0
                let r = frame < inputRightFrames ? inputR?[frame] ?? 0 : 0
                inputPeak = max(max(inputPeak, abs(l)), abs(r))
                toModel.push(SIMD2(l, r)) { sample in
                    left[modelFrames] = sample.x
                    right[modelFrames] = sample.y
                    modelFrames += 1
                }
            }
            if modelFrames > 0 {
                guard srf_stream_process(engine, left, right, Int32(modelFrames), stems) == 0 else { return }
                var useCue = false
                if cueRunning {
                    let result = srf_connection_cue_render(cue, Int32(modelFrames), monitorTransition ? 1 : 0, cueOutput)
                    useCue = result > 0
                    cueRunning = result >= 0
                }
                let limit = bridge.writeLimit
                var next = bridge.writeCursor
                for frame in 0..<modelFrames {
                    currentGain += ((target - currentGain).clamped(lowerBound: SIMD4(repeating: -ramp), upperBound: SIMD4(repeating: ramp)))
                    let gains = currentGain * Self.stemTrim
                    var sample = SIMD2<Float>.zero
                    for stem in 0..<4 {
                        let plane = stem * 2 * modelFrames + frame
                        let stereo = SIMD2(stems[plane], stems[plane + modelFrames])
                        // Run before gain so muting does not leave a filter tail in the mix.
                        let track = stem == Stem.bass.rawValue ? bassLowPass.process(stereo) : stereo
                        let mixed = track * gains[stem]
                        sample += mixed
                        // Nested on purpose: max with three arguments is variadic and can allocate.
                        peaks[stem] = max(peaks[stem], max(abs(mixed.x), abs(mixed.y)))
                    }
                    if useCue {
                        sample = sample * cueOutput[frame] + SIMD2(repeating: cueOutput[modelFrames + frame])
                    }
                    fromModel.push(sample) {
                        // A reader that has stopped loses the newest audio.
                        guard next != limit else { return }
                        queue[Int(next & MixBridge.mask)] = $0
                        next &+= 1
                    }
                }
                bridge.publish(next, block: frames)
            }
            offset += count
        }
        meters.recordInput(inputPeak)
        meters.record(peaks)
        if inputPeak > 0.00001 && !hasSignal.load() { hasSignal.store(true) }
    }

    /// Plays the mix that `capture` queued. Frames that are not ready stay as they are, which is silent.
    func play(outputL: AudioChannel, outputR: AudioChannel?) {
        let frames = min(outputL.frames, outputR?.frames ?? outputL.frames)
        guard frames > 0 else { return }
        let queue = bridge.frames
        let count = bridge.beginReading(frames)
        var cursor = bridge.readCursor
        for frame in 0..<count {
            let sample = queue[Int(cursor & MixBridge.mask)]
            cursor &+= 1
            if let outputR {
                outputL[frame] = Self.limit(sample.x)
                outputR[frame] = Self.limit(sample.y)
            } else {
                outputL[frame] = Self.limit((sample.x + sample.y) * 0.5)
            }
        }
        bridge.finishReading(cursor)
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
