// Adds the crash report from patches/main.m to any app in the simulator
// (DYLD_INSERT_LIBRARIES), so older builds can be examined too.
#define main fruitgramUnusedMain
#include "../../patches/main.m"
#undef main

// FG_PRESS_START=1 presses the button on the first screen, so that the phone
// number screen (text field, keyboard) is checked as well.
static UIResponder *fgFindIntro(UIView *view) {
    if ([NSStringFromClass([view class]) isEqualToString:@"RMIntroPageView"]) {
        for (UIResponder *item = view; item != nil; item = item.nextResponder) {
            if ([item respondsToSelector:NSSelectorFromString(@"startButtonPress")]) {
                return item;
            }
        }
    }
    for (UIView *child in view.subviews) {
        UIResponder *found = fgFindIntro(child);
        if (found != nil) {
            return found;
        }
    }
    return nil;
}

static void fgPressStart(int attempt) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                UIResponder *intro = fgFindIntro(window);
                if (intro != nil) {
                    NSLog(@"fruitgram test: start button pressed");
                    ((void (*)(id, SEL))[(NSObject *)intro methodForSelector:NSSelectorFromString(@"startButtonPress")])(intro, NSSelectorFromString(@"startButtonPress"));
                    return;
                }
            }
        }
        if (attempt < 15) {
            fgPressStart(attempt + 1);
        } else {
            NSLog(@"fruitgram test: start button not found");
        }
    });
}

__attribute__((constructor)) static void fruitgramInject(void) {
    @autoreleasepool {
        const char *path = getenv("FG_REPORT");
        if (path != NULL) {
            fgInstallBlackBox([NSString stringWithUTF8String:path]);
        }
        if (getenv("FG_PRESS_START") != NULL) {
            fgPressStart(0);
        }
    }
}
