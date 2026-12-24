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
        if (attempt < 90) {
            fgPressStart(attempt + 1);
        } else {
            NSLog(@"fruitgram test: start button not found");
        }
    });
}

// FG_KEY="<api id>:<api hash>" checks that the app reads this key from fg.dat.
static void fgCheckKey(NSString *expected, NSString *resultPath) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        Class type = NSClassFromString(@"BuildConfig");
        id config = ((id (*)(id, SEL, id))objc_msgSend)([type alloc], NSSelectorFromString(@"initWithBaseAppBundleId:"), @"test");
        int32_t apiId = ((int32_t (*)(id, SEL))objc_msgSend)(config, NSSelectorFromString(@"apiId"));
        NSString *apiHash = ((NSString *(*)(id, SEL))objc_msgSend)(config, NSSelectorFromString(@"apiHash"));
        NSString *found = [NSString stringWithFormat:@"%d:%@", apiId, apiHash];
        NSString *result = [found isEqualToString:expected] ? @"KEY RESULT: OK\n" : [NSString stringWithFormat:@"KEY RESULT: WRONG, got %@\n", found];
        [result writeToFile:resultPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

// The replaced UIKit methods must point into the app, or its screens misbehave.
static void fgCheckLoadWork(NSString *resultPath) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSDictionary<NSString *, NSString *> *replaced = @{
            @"UIViewController": @"viewWillAppear:", @"UINavigationItem": @"setTitle:", @"UITabBarItem": @"setBadgeValue:",
            @"UIBarButtonItem": @"setEnabled:", @"UILabel": @"drawTextInRect:", @"NSString": @"sizeWithAttributes:",
            @"NSNotificationCenter": @"postNotificationName:object:userInfo:",
        };
        NSMutableString *problems = [NSMutableString string];
        for (NSString *name in replaced) {
            Method method = class_getInstanceMethod(NSClassFromString(name), NSSelectorFromString(replaced[name]));
            Dl_info info = { 0 };
            if (method == NULL || dladdr((const void *)method_getImplementation(method), &info) == 0
                || strstr(info.dli_fname, "TelegramUIFramework") == NULL) {
                [problems appendFormat:@" %@", name];
            }
        }
        NSString *result = problems.length == 0 ? @"LOAD RESULT: OK\n" : [NSString stringWithFormat:@"LOAD RESULT: MISSING%@\n", problems];
        [result writeToFile:resultPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

// FG_PREWARM=photos,view does this work before LiveContainer loads the app: if
// the app opens then, the same work inside its loading is what hangs.
static void fgPrewarm(NSString *what) {
    if ([what containsString:@"photos"]) {
        dlopen("/System/Library/Frameworks/Photos.framework/Photos", RTLD_NOW);
        NSInteger status = ((NSInteger (*)(id, SEL))objc_msgSend)(NSClassFromString(@"PHPhotoLibrary"), NSSelectorFromString(@"authorizationStatus"));
        NSLog(@"fruitgram test: photos status %ld", (long)status);
    }
    if ([what containsString:@"view"]) {
        NSLog(@"fruitgram test: view %@", [[UIView alloc] init]);
    }
}

__attribute__((constructor)) static void fruitgramInject(void) {
    @autoreleasepool {
        const char *path = getenv("FG_REPORT");
        if (path != NULL) {
            fgInstallBlackBox([NSString stringWithUTF8String:path]);
        }
        if (path != NULL) {
            fgCheckLoadWork([[NSString stringWithUTF8String:path] stringByAppendingString:@".load"]);
        }
        if (getenv("FG_PREWARM") != NULL) {
            fgPrewarm([NSString stringWithUTF8String:getenv("FG_PREWARM")]);
        }
        if (path != NULL && getenv("FG_KEY") != NULL) {
            fgCheckKey([NSString stringWithUTF8String:getenv("FG_KEY")], [[NSString stringWithUTF8String:path] stringByAppendingString:@".key"]);
        }
        if (getenv("FG_PRESS_START") != NULL) {
            fgPressStart(0);
        }
    }
}
