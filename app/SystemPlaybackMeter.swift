import Accelerate
import CoreAudio
import Foundation

/// A private input-only tap. Its callback keeps only the maximum magnitude.
final class SystemPlaybackMeter {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    @available(macOS 14.4, *)
    init?(meters: MixMeters) {
        guard let ownProcess = HAL.processID(for: getpid()) else { return nil }
        var uid: NSString?
        guard SeparatitCreateProcessTap([NSNumber(value: ownProcess)], true, false, &tap, &uid) == noErr,
              let uid,
              let format = HAL.read(tap, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription()),
              format.mFormatID == kAudioFormatLinearPCM, format.mBitsPerChannel == 32,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { return nil }
        let properties: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Separatit Playback Meter",
            kAudioAggregateDeviceUIDKey: "app.sonicanvas.stemmixer.meter.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: uid]]
        ]
        guard AudioHardwareCreateAggregateDevice(properties as CFDictionary, &aggregate) == noErr else { return nil }
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil) { _, input, _, _, _ in
            var peak: Float = 0
            for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
                guard let data = buffer.mData, buffer.mDataByteSize >= MemoryLayout<Float>.stride else { continue }
                var magnitude: Float = 0
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride
                vDSP_maxmgv(data.assumingMemoryBound(to: Float.self), 1, &magnitude, vDSP_Length(count))
                peak = max(peak, magnitude)
            }
            meters.recordPlayback(peak)
        }
        guard status == noErr, let proc, AudioDeviceStart(aggregate, proc) == noErr else { return nil }
    }

    deinit {
        if let proc {
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
        }
        if aggregate != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregate) }
        if #available(macOS 14.4, *), tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
        }
    }
}

/// Coarse activity for systems that cannot open a playback tap.
func hasSystemPlaybackActivity() -> Bool {
    if #available(macOS 14.4, *) {
        let own = HAL.processID(for: getpid())
        let processes = HAL.objectIDs(HAL.system, kAudioHardwarePropertyProcessObjectList)
        return processes.contains { process in
            process != own && HAL.read(process, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0)) == 1
        }
    }
    guard let output = AudioEndpoint.defaultOutputID else { return false }
    return HAL.read(output, kAudioDevicePropertyDeviceIsRunningSomewhere, initial: UInt32(0)) == 1
}
