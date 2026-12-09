import Foundation

/// The permission to record system audio. macOS asks for it the first time a process tap runs, which would be the
/// first time separation starts. Core Audio has no public call to ask sooner, so this uses TCC's own calls.
/// If a later macOS drops them, nothing happens here, and macOS asks when separation first starts, as before.
enum AudioCapturePermission {
    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
    private typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    private static let service = "kTCCServiceAudioCapture" as CFString
    private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)
    private static let preflight: Preflight? = {
        guard let tcc, let symbol = dlsym(tcc, "TCCAccessPreflight") else { return nil }
        return unsafeBitCast(symbol, to: Preflight.self)
    }()

    static var isGranted: Bool { preflight?(service, nil) == 0 }

    /// Shows the system prompt at launch, unless it has already been answered.
    static func requestIfUndetermined() {
        guard let tcc, let preflight, let request = dlsym(tcc, "TCCAccessRequest") else { return }
        // 0 is allowed and 1 is denied. Anything else means that macOS has not asked yet.
        let status = preflight(service, nil)
        guard status != 0, status != 1 else { return }
        unsafeBitCast(request, to: Request.self)(service, nil) { _ in }
    }
}
