import AudioToolbox
import Foundation

struct RecordingTake: Sendable {
    let url: URL
    let name: String
    let interrupted: Bool

    func save(to destination: URL) throws {
        let manager = FileManager.default
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".StemMixer-\(UUID().uuidString).wav")
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(at: url, to: staging)
        // Publish the finished copy in one operation, including when the user approved replacement.
        guard rename(staging.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        discard()
    }

    func discard() { try? FileManager.default.removeItem(at: url) }
}

/// A single take at the output device's native sample rate and channel count.
final class OutputRecording: @unchecked Sendable {
    enum Failure: Error { case unavailable, file(OSStatus) }

    private static let capacity = 4096
    private let url: URL
    private let channels: Int
    private let hasBacking: Bool
    private let started: Date
    private let samples: UnsafeMutablePointer<Float>
    private var file: ExtAudioFileRef?
    private var framesWritten: Int64 = 0
    private var muted: UInt8 = 0b1111
    private var handedOff = false
    private(set) var failed = false

    init(rate: Double, stereo: Bool, hasBacking: Bool, started: Date = .now) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("StemMixer-\(UUID().uuidString).wav")
        channels = stereo ? 2 : 1
        self.hasBacking = hasBacking
        self.started = started
        samples = .allocate(capacity: Self.capacity * channels)
        samples.initialize(repeating: 0, count: Self.capacity * channels)
        var format = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked,
            mBytesPerPacket: UInt32(channels * 4), mFramesPerPacket: 1, mBytesPerFrame: UInt32(channels * 4),
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0
        )
        try Self.check(ExtAudioFileCreateWithURL(url as CFURL, kAudioFileWAVEType, &format, nil, 0, &file))
        guard let file else { throw Failure.unavailable }
        try Self.check(ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat,
                                               UInt32(MemoryLayout.size(ofValue: format)), &format))
        // Set up the asynchronous writer before handing it to the audio callback.
        try Self.check(ExtAudioFileWriteAsync(file, 0, nil))
    }

    deinit { dispose() }

    func append(_ left: AudioChannel, _ right: AudioChannel?, mutedStems: UInt8) {
        guard let file, !failed else { return }
        let frames = min(left.frames, right?.frames ?? left.frames)
        var offset = 0
        while offset < frames {
            let count = min(Self.capacity, frames - offset)
            if let right {
                for frame in 0..<count {
                    samples[frame * 2] = left[offset + frame]
                    samples[frame * 2 + 1] = right[offset + frame]
                }
            } else {
                for frame in 0..<count { samples[frame] = left[offset + frame] }
            }
            let buffer = AudioBuffer(mNumberChannels: UInt32(channels), mDataByteSize: UInt32(count * channels * 4), mData: samples)
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: buffer)
            guard ExtAudioFileWriteAsync(file, UInt32(count), &list) == noErr else {
                failed = true
                return
            }
            framesWritten += Int64(count)
            muted &= mutedStems
            offset += count
        }
    }

    func finish() -> RecordingTake? {
        guard let file else { return nil }
        self.file = nil
        let status = ExtAudioFileDispose(file)
        guard framesWritten > 0, status == noErr else { return nil }
        handedOff = true
        return RecordingTake(url: url, name: Self.filename(started: started, muted: muted, hasBacking: hasBacking),
                             interrupted: failed)
    }

    static func filename(started: Date, muted: UInt8, hasBacking: Bool) -> String {
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let names = ["Vocals", "Bass", "Drums", "Other"]
        let removed = names.enumerated().compactMap { index, name in muted & (1 << index) == 0 ? nil : name }
        let mix = hasBacking ? (removed.isEmpty ? "Full Mix" : "No " + removed.joined(separator: " + ")) : "Jam"
        return "\(date.string(from: started)) - \(mix).wav"
    }

    private func dispose() {
        if let file { ExtAudioFileDispose(file) }
        samples.deinitialize(count: Self.capacity * channels)
        samples.deallocate()
        if !handedOff { try? FileManager.default.removeItem(at: url) }
    }

    private static func check(_ status: OSStatus) throws {
        if status != noErr { throw Failure.file(status) }
    }
}
