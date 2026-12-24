// Fruitgram entry point.
//
// Replaces Telegram/Telegram-iOS/main.m. Starts the app as usual and keeps a
// small "black box": when the app crashes, the reason is written to
// Documents/Fruitgram-crash.txt, and the next launch shows it on screen before
// anything else runs. This works in AltStore, SideStore, Sideloadly and
// LiveContainer alike, without a computer.

#import <UIKit/UIKit.h>

#include <dlfcn.h>
#include <execinfo.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
#include <objc/message.h>
#include <objc/objc-exception.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <signal.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/ucontext.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

#pragma mark - Black box

static char fgReportPath[1024];
static char fgHeader[1024];
static time_t fgStartTime;
static volatile sig_atomic_t fgCrashed;
static objc_uncaught_exception_handler fgPreviousExceptionHandler;
static struct sigaction fgPreviousActions[32];

static const int fgSignals[] = { SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE, SIGSYS };

static void fgWrite(int fd, const char *text) {
    if (text != NULL) {
        (void)!write(fd, text, strlen(text));
    }
}

static void fgWriteHex(int fd, uint64_t value) {
    char buffer[19] = "0x";
    int length = 2;
    bool started = false;
    for (int shift = 60; shift >= 0; shift -= 4) {
        int digit = (int)((value >> shift) & 0xf);
        if (digit != 0 || started || shift == 0) {
            started = true;
            buffer[length++] = "0123456789abcdef"[digit];
        }
    }
    (void)!write(fd, buffer, (size_t)length);
}

static void fgWriteNumber(int fd, long value) {
    char buffer[24];
    int position = (int)sizeof(buffer);
    bool negative = value < 0;
    unsigned long rest = negative ? (unsigned long)-value : (unsigned long)value;
    do {
        buffer[--position] = (char)('0' + rest % 10);
        rest /= 10;
    } while (rest != 0);
    if (negative) {
        buffer[--position] = '-';
    }
    (void)!write(fd, buffer + position, sizeof(buffer) - (size_t)position);
}

// System libraries leave the reason of a deliberate stop (Swift "Fatal error",
// abort() messages) in this section, the same place Apple's reports read.
typedef struct {
    uint64_t version;
    uint64_t message;
    uint64_t signature;
    uint64_t backtrace;
    uint64_t message2;
} FGCrashAnnotations;

static void fgWriteAnnotations(int fd) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (header == NULL) {
            continue;
        }
        unsigned long size = 0;
        const char *segments[] = { "__DATA", "__DATA_DIRTY" };
        for (int s = 0; s < 2; s++) {
            uint8_t *section = getsectiondata(header, segments[s], "__crash_info", &size);
            if (section == NULL || size < sizeof(FGCrashAnnotations)) {
                continue;
            }
            const FGCrashAnnotations *annotations = (const FGCrashAnnotations *)section;
            if (annotations->message != 0) {
                fgWrite(fd, "message: ");
                fgWrite(fd, (const char *)annotations->message);
                fgWrite(fd, "\n");
            }
            if (annotations->message2 != 0) {
                fgWrite(fd, "message: ");
                fgWrite(fd, (const char *)annotations->message2);
                fgWrite(fd, "\n");
            }
        }
    }
}

static const char *fgLastComponent(const char *path) {
    const char *slash = path == NULL ? NULL : strrchr(path, '/');
    return slash == NULL ? path : slash + 1;
}

static void fgWriteFrame(int fd, int index, uint64_t address) {
    fgWriteNumber(fd, index);
    fgWrite(fd, "  ");
    Dl_info info;
    if (address != 0 && dladdr((const void *)address, &info) != 0 && info.dli_fname != NULL) {
        fgWrite(fd, fgLastComponent(info.dli_fname));
        fgWrite(fd, " +");
        fgWriteHex(fd, address - (uint64_t)info.dli_fbase);
        if (info.dli_sname != NULL) {
            fgWrite(fd, "  ");
            fgWrite(fd, info.dli_sname);
        }
    } else {
        fgWriteHex(fd, address);
    }
    fgWrite(fd, "\n");
}

static int fgOpenReport(void) {
    int fd = open(fgReportPath, O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd >= 0) {
        fgWrite(fd, fgHeader);
        fgWrite(fd, "worked for, seconds: ");
        fgWriteNumber(fd, (long)(time(NULL) - fgStartTime));
        fgWrite(fd, "\n");
    }
    return fd;
}

static void fgHandleSignal(int number, siginfo_t *info, void *context) {
    if (fgCrashed == 0) {
        fgCrashed = 1;
        int fd = fgOpenReport();
        if (fd >= 0) {
            fgWrite(fd, "signal: ");
            fgWriteNumber(fd, number);
            fgWrite(fd, " code ");
            fgWriteNumber(fd, info == NULL ? 0 : info->si_code);
            fgWrite(fd, " address ");
            fgWriteHex(fd, info == NULL ? 0 : (uint64_t)info->si_addr);
            fgWrite(fd, "\nmain thread: ");
            fgWrite(fd, pthread_main_np() != 0 ? "yes\n" : "no\n");
            fgWriteAnnotations(fd);
            fgWrite(fd, "stack:\n");
            int index = 0;
#if defined(__arm64__)
            ucontext_t *machine = (ucontext_t *)context;
            if (machine != NULL && machine->uc_mcontext != NULL) {
                fgWriteFrame(fd, index++, (uint64_t)__darwin_arm_thread_state64_get_pc(machine->uc_mcontext->__ss));
                fgWriteFrame(fd, index++, (uint64_t)__darwin_arm_thread_state64_get_lr(machine->uc_mcontext->__ss));
            }
#endif
            void *frames[64];
            int frameCount = backtrace(frames, 64);
            for (int i = 0; i < frameCount; i++) {
                fgWriteFrame(fd, index++, (uint64_t)frames[i]);
            }
            close(fd);
        }
    }
    // Hand over to whoever was there before (the system report, LiveContainer).
    struct sigaction *previous = number < 32 ? &fgPreviousActions[number] : NULL;
    if (previous != NULL && previous->sa_handler != SIG_DFL && previous->sa_handler != SIG_IGN) {
        sigaction(number, previous, NULL);
    } else {
        signal(number, SIG_DFL);
    }
    raise(number);
}

static void fgHandleException(id object) {
    if (fgCrashed == 0) {
        fgCrashed = 1;
        int fd = fgOpenReport();
        if (fd >= 0) {
            fgWrite(fd, "exception: ");
            if ([object isKindOfClass:[NSException class]]) {
                NSException *exception = (NSException *)object;
                fgWrite(fd, exception.name.UTF8String);
                fgWrite(fd, "\nreason: ");
                fgWrite(fd, exception.reason.UTF8String);
                fgWrite(fd, "\nstack:\n");
                int index = 0;
                for (NSNumber *address in exception.callStackReturnAddresses) {
                    fgWriteFrame(fd, index++, address.unsignedLongLongValue);
                }
            } else {
                fgWrite(fd, object_getClassName(object));
                fgWrite(fd, "\n");
            }
            close(fd);
        }
    }
    if (fgPreviousExceptionHandler != NULL) {
        fgPreviousExceptionHandler(object);
    }
}

static NSString *fgDocumentsPath(void) {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

static NSString *fgEnvironmentName(void) {
    if (getenv("LC_HOME_PATH") != NULL) {
        return @"LiveContainer";
    }
    NSDictionary *info = [NSBundle mainBundle].infoDictionary;
    if (info[@"ALTAppGroups"] != nil || info[@"ALTDeviceID"] != nil) {
        return @"AltStore/SideStore";
    }
    return @"standalone";
}

static void fgInstallBlackBox(NSString *reportPath) {
    fgStartTime = time(NULL);
    strlcpy(fgReportPath, reportPath.fileSystemRepresentation, sizeof(fgReportPath));

    struct utsname device;
    uname(&device);
    NSDictionary *info = [NSBundle mainBundle].infoDictionary;
    NSString *header = [NSString stringWithFormat:
        @"Fruitgram %@ (%@)\nsystem: %@, %s\nenvironment: %@\nstarted: %@\n",
        info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"],
        [NSProcessInfo processInfo].operatingSystemVersionString, device.machine,
        fgEnvironmentName(), [NSDate date]];
    strlcpy(fgHeader, header.UTF8String, sizeof(fgHeader));

    // Room for the handler itself when the stack is what ran out.
    static uint8_t alternateStack[128 * 1024];
    stack_t stack = { .ss_sp = alternateStack, .ss_size = sizeof(alternateStack), .ss_flags = 0 };
    sigaltstack(&stack, NULL);

    for (size_t i = 0; i < sizeof(fgSignals) / sizeof(fgSignals[0]); i++) {
        struct sigaction action;
        memset(&action, 0, sizeof(action));
        action.sa_sigaction = fgHandleSignal;
        action.sa_flags = SA_SIGINFO | SA_ONSTACK;
        sigemptyset(&action.sa_mask);
        sigaction(fgSignals[i], &action, &fgPreviousActions[fgSignals[i]]);
    }
    fgPreviousExceptionHandler = objc_setUncaughtExceptionHandler(fgHandleException);
}

static NSInteger fgWorkedSeconds(NSString *report) {
    NSRange label = [report rangeOfString:@"worked for, seconds: "];
    return label.location == NSNotFound ? 0 : [report substringFromIndex:NSMaxRange(label)].integerValue;
}

#pragma mark - Report screen

static NSString *fgPendingReport;

@interface FGReportController : UIViewController
@end

@implementation FGReportController

- (UIButton *)buttonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    return button;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"Fruitgram закрылся с ошибкой";
    title.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
    title.numberOfLines = 0;

    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"Скопируйте отчёт и отправьте его разработчику. В нём нет переписки, номера и паролей. Чтобы открыть Fruitgram ещё раз, нажмите «Продолжить».";
    hint.font = [UIFont systemFontOfSize:15.0];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.numberOfLines = 0;

    // Plain labels in a scroll view: a text view pulls in dictation and other
    // services, too much for a screen that must open when something is broken.
    // Several short ones: a single label with a long report stays empty on iOS 27.
    UIStackView *text = [[UIStackView alloc] init];
    text.axis = UILayoutConstraintAxisVertical;
    text.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray<NSString *> *lines = [fgPendingReport componentsSeparatedByString:@"\n"];
    const NSUInteger linesInLabel = 8;
    for (NSUInteger start = 0; start < lines.count; start += linesInLabel) {
        UILabel *part = [[UILabel alloc] init];
        NSRange range = NSMakeRange(start, MIN(linesInLabel, lines.count - start));
        part.text = [[lines subarrayWithRange:range] componentsJoinedByString:@"\n"];
        part.numberOfLines = 0;
        part.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightRegular];
        [text addArrangedSubview:part];
    }
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.backgroundColor = [UIColor secondarySystemBackgroundColor];
    scroll.layer.cornerRadius = 10.0;
    scroll.alwaysBounceVertical = YES;
    [scroll setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
    [scroll addSubview:text];
    [NSLayoutConstraint activateConstraints:@[
        [text.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:10.0],
        [text.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-10.0],
        [text.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:10.0],
        [text.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-10.0],
        [text.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-20.0],
    ]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, hint, scroll,
        [self buttonWithTitle:@"Скопировать отчёт" action:@selector(copyPressed:)],
        [self buttonWithTitle:@"Продолжить" action:@selector(continuePressed:)],
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:guide.topAnchor constant:20.0],
        [stack.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-12.0],
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:20.0],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-20.0],
    ]];
}

- (void)copyPressed:(UIButton *)button {
    [UIPasteboard generalPasteboard].string = fgPendingReport;
    [button setTitle:@"Скопировано" forState:UIControlStateNormal];
}

- (void)continuePressed:(UIButton *)button {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Откройте Fruitgram ещё раз"
        message:@"Сейчас он закроется. Следующий запуск будет обычным." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Закрыть" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        exit(0);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

// iOS remembers the window of the last launch together with its delegate class,
// so the report cannot count on getting a scene of its own. It takes whichever
// scene appears, and never registers another delegate: the next normal launch
// must find everything as the app itself left it.
@interface FGReportAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *reportWindow;
@end

@implementation FGReportAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sceneAppeared:) name:UISceneWillConnectNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sceneAppeared:) name:UISceneDidActivateNotification object:nil];
    return YES;
}

- (void)sceneAppeared:(NSNotification *)notification {
    UIWindowScene *scene = (UIWindowScene *)notification.object;
    if (self.reportWindow != nil || ![scene isKindOfClass:[UIWindowScene class]]
        || ![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) {
        return;
    }
    self.reportWindow = [[UIWindow alloc] initWithWindowScene:scene];
    self.reportWindow.windowLevel = UIWindowLevelAlert;
    self.reportWindow.rootViewController = [[FGReportController alloc] init];
    [self.reportWindow makeKeyAndVisible];
}

- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    // Same name and class as in AppDelegate.swift.
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:@"Default Configuration" sessionRole:session.role];
    configuration.delegateClass = NSClassFromString(@"SceneDelegate");
    return configuration;
}

@end

#pragma mark - Start

// Work that Telegram does in +load methods, while the app is still being loaded.
// Inside LiveContainer waiting for another thread at that moment hangs the app,
// so apply_fruitgram.py renames those methods and they run from here.
static void fgRunLoadWork(void) {
    SEL selector = NSSelectorFromString(@"fruitgramLoad");
    for (NSString *name in @[@"ASDisplayNode", @"NotificationCenterUtils", @"NSString", @"UILabel", @"UIBarButtonItem",
                             @"UINavigationItem", @"UITabBarItem", @"UIViewController", @"UIWindow"]) {
        Class type = NSClassFromString(name);
        if ([type respondsToSelector:selector]) {
            ((void (*)(id, SEL))objc_msgSend)(type, selector);
        } else {
            NSLog(@"Fruitgram: %@ has no start work", name);
        }
    }
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSString *documents = fgDocumentsPath();
        [[NSFileManager defaultManager] createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *reportPath = [documents stringByAppendingPathComponent:@"Fruitgram-crash.txt"];
        NSString *seenPath = [documents stringByAppendingPathComponent:@"Fruitgram-crash-previous.txt"];

        NSString *report = [NSString stringWithContentsOfFile:reportPath encoding:NSUTF8StringEncoding error:nil];
        if (report.length != 0) {
            // Shown once: the file is moved away first, so even a failure here
            // cannot keep the app from starting normally next time.
            [[NSFileManager defaultManager] removeItemAtPath:seenPath error:nil];
            bool moved = [[NSFileManager defaultManager] moveItemAtPath:reportPath toPath:seenPath error:nil];
            // A crash after a minute of normal work is only kept in the file.
            if (moved && fgWorkedSeconds(report) <= 60) {
                fgPendingReport = report;
                // A separate file: a problem on this screen must not bring it back.
                fgInstallBlackBox([documents stringByAppendingPathComponent:@"Fruitgram-crash-screen.txt"]);
                return UIApplicationMain(argc, argv, nil, @"FGReportAppDelegate");
            }
        }
        fgInstallBlackBox(reportPath);
        fgRunLoadWork();
        return UIApplicationMain(argc, argv, @"Application", @"AppDelegate");
    }
}
