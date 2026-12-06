#import "AudioBridge.h"
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreAudio/CATapDescription.h>

OSStatus SeparatitCreateProcessTap(NSArray<NSNumber *> *processes, BOOL excludeProcesses,
                                   AudioObjectID *tap, NSString * _Nullable * _Nonnull uid) {
    if (@available(macOS 14.4, *)) {
        // Resolve the class at runtime and avoid the Swift overlay initializers on early Sonoma.
        Class tapClass = NSClassFromString(@"CATapDescription");
        CATapDescription *description = excludeProcesses
            ? [[tapClass alloc] initStereoGlobalTapButExcludeProcesses:processes]
            : [[tapClass alloc] initStereoMixdownOfProcesses:processes];
        if (!description) { return kAudioHardwareUnsupportedOperationError; }
        description.name = @"Separatit";
        description.privateTap = YES;
        description.muteBehavior = CATapMutedWhenTapped;
        *uid = description.UUID.UUIDString;
        return AudioHardwareCreateProcessTap(description, tap);
    }
    return kAudioHardwareUnsupportedOperationError;
}
