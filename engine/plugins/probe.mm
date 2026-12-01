#import <AppKit/AppKit.h>
#include "stem_plugins.h"

int main(int argc, const char** argv) {
    if (argc != 3) return 2;
    @autoreleasepool {
        [NSApplication sharedApplication];
        return sm_vst_probe(argv[1], argv[2]);
    }
}
