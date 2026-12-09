#pragma once

#include "AudioAtomics.h"
#import <CoreAudio/AudioHardware.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

OSStatus SeparatitCreateProcessTap(NSArray<NSNumber *> *processes, BOOL excludeProcesses, BOOL mutePlayback,
                                   AudioObjectID *tap, NSString * _Nullable * _Nonnull uid);

NS_ASSUME_NONNULL_END
