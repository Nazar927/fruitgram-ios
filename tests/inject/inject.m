// Adds the crash report from patches/main.m to any app in the simulator
// (DYLD_INSERT_LIBRARIES), so older builds can be examined too.
#define main fruitgramUnusedMain
#include "../../patches/main.m"
#undef main

__attribute__((constructor)) static void fruitgramInject(void) {
    @autoreleasepool {
        const char *path = getenv("FG_REPORT");
        if (path != NULL) {
            fgInstallBlackBox([NSString stringWithUTF8String:path]);
        }
    }
}
