import AudioToolbox
import Foundation

struct RecordingTake: Sendable {
    let url: URL
    let interrupted: Bool

    func save(to destination: URL) throws {
        let manager = FileManager.default
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".Separatit-\(UUID()).wav")
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(at: url, to: staging)
        // The save panel confirms replacements. Publish only the complete copy.
        guard rename(staging.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        try? discard()
    }

    func discard() throws { try FileManager.default.removeItem(at: url) }
}

/// One take at its starting format, even as the mixer changes output devices.
final class OutputRecording: @unchecked Sendable {
    enum Failure: Error { case unavailable, file(OSStatus) }

    private static let capacity = 4096
    private let url: URL
    private let channels: Int
    let sampleRate: Double
    private let samples: UnsafeMutablePointer<Float>
    private var rateConverter: StereoRateConverter
    private var file: ExtAudioFileRef?
    private var wroteAudio = false
    private var handedOff = false
    private(set) var writeError: OSStatus = noErr

    init(rate: Double, stereo: Bool) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Separatit-\(UUID()).wav")
        let channels = stereo ? 2 : 1
        var format = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked,
            mBytesPerPacket: UInt32(channels * 4), mFramesPerPacket: 1, mBytesPerFrame: UInt32(channels * 4),
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0
        )
        var opened: ExtAudioFileRef?
        do {
            try Self.check(ExtAudioFileCreateWithURL(url as CFURL, kAudioFileWAVEType, &format, nil, 0, &opened))
            guard let opened else { throw Failure.unavailable }
            try Self.check(ExtAudioFileSetProperty(opened, kExtAudioFileProperty_ClientDataFormat,
                                                   UInt32(MemoryLayout.size(ofValue: format)), &format))
            // Prime the asynchronous writer outside the audio callback.
            try Self.check(ExtAudioFileWriteAsync(opened, 0, nil))
        } catch {
            if let opened { ExtAudioFileDispose(opened) }
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        self.url = url
        self.channels = channels
        sampleRate = rate
        let fileRate = Int(rate.rounded())
        rateConverter = StereoRateConverter(from: fileRate, to: fileRate)
        file = opened
        samples = .allocate(capacity: Self.capacity * channels)
        samples.initialize(repeating: 0, count: Self.capacity * channels)
    }

    deinit {
        if let file { ExtAudioFileDispose(file) }
        samples.deinitialize(count: Self.capacity * channels)
        samples.deallocate()
        if !handedOff { try? FileManager.default.removeItem(at: url) }
    }

    // The route worker switches sources between callbacks.
    func setSourceRate(_ rate: Double) {
        rateConverter = StereoRateConverter(from: Int(rate.rounded()), to: Int(sampleRate.rounded()))
    }

    func append(_ left: AudioChannel, _ right: AudioChannel?, splitVirtualTracks: Bool) {
        guard writeError == noErr else { return }
        let frames = min(left.frames, right?.frames ?? left.frames)
        var count = 0
        func appendFrame(_ frame: SIMD2<Float>) {
            guard writeError == noErr else { return }
            if channels == 2 {
                samples[count * 2] = frame.x
                samples[count * 2 + 1] = frame.y
            } else {
                samples[count] = (frame.x + frame.y) * 0.5
            }
            count += 1
            if count == Self.capacity {
                _ = write(count)
                count = 0
            }
        }

        var converter = rateConverter
        for frame in 0..<frames {
            let l = left[frame]
            let r = right?[frame] ?? l
            // A virtual output may carry the backing and microphone on separate channels.
            let mix = splitVirtualTracks && right != nil ? SIMD2<Float>(repeating: monitorSum(l, r)) : SIMD2(l, r)
            converter.push(mix, emit: appendFrame)
            if writeError != noErr { return }
        }
        rateConverter = converter
        if count > 0 { _ = write(count) }
    }

    // No audio route is needed to record silence at the selected output format.
    func appendSilence(_ frames: Int) {
        samples.update(repeating: 0, count: min(Self.capacity, frames) * channels)
        var remaining = frames
        while remaining > 0 {
            let count = min(Self.capacity, remaining)
            guard write(count) else { return }
            remaining -= count
        }
    }

    private func write(_ count: Int) -> Bool {
        guard let file, writeError == noErr else { return false }
        let buffer = AudioBuffer(mNumberChannels: UInt32(channels), mDataByteSize: UInt32(count * channels * 4),
                                 mData: samples)
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers: buffer)
        writeError = ExtAudioFileWriteAsync(file, UInt32(count), &list)
        if writeError == noErr { wroteAudio = true }
        return writeError == noErr
    }

    func finish(interrupted: Bool) throws -> RecordingTake? {
        guard let file else { return nil }
        self.file = nil
        try Self.check(ExtAudioFileDispose(file))
        if !wroteAudio { try Self.check(writeError); return nil }
        handedOff = true
        return RecordingTake(url: url, interrupted: interrupted || writeError != noErr)
    }

    private static func check(_ status: OSStatus) throws {
        if status != noErr { throw Failure.file(status) }
    }
}
