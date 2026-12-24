// Tiny stand-in for the real app: checks patches/main.m in seconds.
// Launch arguments: -crash signal | exception | abort | thread
#import <UIKit/UIKit.h>

@interface Application : UIApplication
@end
@implementation Application
@end

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if (![[UIApplication sharedApplication].delegate isKindOfClass:NSClassFromString(@"AppDelegate")]) {
        return;
    }
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *controller = [[UIViewController alloc] init];
    controller.view.backgroundColor = [UIColor systemGreenColor];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20.0, 120.0, 350.0, 200.0)];
    label.numberOfLines = 0;
    label.text = [NSString stringWithFormat:@"control app works\n%@\nLiveContainer: %s", [NSBundle mainBundle].bundleIdentifier, getenv("LC_HOME_PATH") != NULL ? "yes" : "no"];
    [controller.view addSubview:label];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    NSLog(@"control app window is on screen");
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSString *kind = nil;
    NSArray *arguments = [NSProcessInfo processInfo].arguments;
    NSUInteger index = [arguments indexOfObject:@"-crash"];
    if (index != NSNotFound && index + 1 < arguments.count) {
        kind = arguments[index + 1];
    }
    if ([kind isEqualToString:@"signal"]) {
        *(volatile int *)16 = 1;
    } else if ([kind isEqualToString:@"exception"]) {
        [(id)@"text" performSelector:NSSelectorFromString(@"fruitgramMissingMethod")];
    } else if ([kind isEqualToString:@"abort"]) {
        abort();
    } else if ([kind isEqualToString:@"thread"]) {
        dispatch_async(dispatch_get_global_queue(0, 0), ^{ __builtin_trap(); });
    }
    return YES;
}
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:@"Default Configuration" sessionRole:session.role];
    configuration.delegateClass = [SceneDelegate class];
    return configuration;
}
@end
