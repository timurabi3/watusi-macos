#import <UIKit/UIKit.h>
#import "WTConfirmationHooks.h"
#import "WTManager.h"
#import "WTSettingsUI.h"

// This class only records simulated calls. Its signature matches the audited Mac client.
@interface WACallingExperience : NSObject
@property (nonatomic, copy) void (^recordCall)(id recipient, BOOL video, int source);
- (void)makeOutgoingCallToJIDIfPossible:(id)recipient video:(BOOL)video callUISource:(int)source;
@end

@implementation WACallingExperience
- (void)makeOutgoingCallToJIDIfPossible:(id)recipient video:(BOOL)video callUISource:(int)source {
    self.recordCall(recipient, video, source);
}
@end

@interface WTCallTestViewController : UIViewController
@property (nonatomic, strong) WACallingExperience *experience;
@property (nonatomic, strong) UILabel *result;
@property (nonatomic) NSUInteger forwardedCalls;
@end

@implementation WTCallTestViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Call Confirmation Test";
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    [WTManager sharedManager].callConfirmation = YES;
    [WTConfirmationHooks installHooks];
    self.experience = [[WACallingExperience alloc] init];
    self.result = [[UILabel alloc] init];
    self.result.numberOfLines = 0;
    self.result.text = [WTConfirmationHooks isAvailable] ? @"No simulated calls forwarded." : @"Call hook not installed.";
    __weak WTCallTestViewController *weakSelf = self;
    self.experience.recordCall = ^(id recipient, BOOL video, int source) {
        WTCallTestViewController *test = weakSelf;
        test.forwardedCalls++;
        test.result.text = [NSString stringWithFormat:@"Forwarded %lu: %@ to %@, source %d.",
                            (unsigned long)test.forwardedCalls, video ? @"video" : @"voice", recipient, source];
    };

    UISwitch *confirmation = [[UISwitch alloc] init];
    confirmation.on = YES;
    confirmation.accessibilityLabel = @"Ask Before Calling";
    [confirmation addTarget:self action:@selector(changeConfirmation:) forControlEvents:UIControlEventValueChanged];
    UILabel *label = [[UILabel alloc] init];
    label.text = @"Ask Before Calling";
    UIStackView *toggleRow = [[UIStackView alloc] initWithArrangedSubviews:@[label, confirmation]];
    toggleRow.alignment = UIStackViewAlignmentCenter;
    toggleRow.spacing = 12;

    UIButton *voice = [UIButton buttonWithType:UIButtonTypeSystem];
    [voice setTitle:@"Simulate Voice Call" forState:UIControlStateNormal];
    [voice addTarget:self action:@selector(simulateVoice) forControlEvents:UIControlEventTouchUpInside];
    UIButton *video = [UIButton buttonWithType:UIButtonTypeSystem];
    [video setTitle:@"Simulate Video Call" forState:UIControlStateNormal];
    [video addTarget:self action:@selector(simulateVideo) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *form = [[UIStackView alloc] initWithArrangedSubviews:@[toggleRow, voice, video, self.result]];
    form.axis = UILayoutConstraintAxisVertical;
    form.spacing = 12;
    form.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:form];
    [NSLayoutConstraint activateConstraints:@[
        [form.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [form.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [form.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-32]
    ]];
}

- (void)changeConfirmation:(UISwitch *)sender {
    [WTManager sharedManager].callConfirmation = sender.on;
}

- (void)simulateVoice {
    [self.experience makeOutgoingCallToJIDIfPossible:@"voice-fixture" video:NO callUISource:17];
}

- (void)simulateVideo {
    [self.experience makeOutgoingCallToJIDIfPossible:@"video-fixture" video:YES callUISource:-8];
}

@end

@interface WTStatusTestAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation WTStatusTestAppDelegate
@end

@interface WTStatusTestSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation WTStatusTestSceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:UIWindowScene.class]) {
        return;
    }

    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
    UIViewController *root;
    if ([arguments containsObject:@"--test-menu"]) {
        root = [[UIViewController alloc] init];
        root.title = @"Watusi Menu Test";
        root.view.backgroundColor = UIColor.systemBackgroundColor;
    } else if ([arguments containsObject:@"--test-sidebar"]) {
        root = [[NSClassFromString(@"WATabSidebarController") alloc] init];
        self.window.rootViewController = root;
        [self.window makeKeyAndVisible];
        return;
    } else if ([arguments containsObject:@"--test-settings-row"]) {
        root = [[NSClassFromString(@"WASettingsViewController") alloc] initWithStyle:UITableViewStyleInsetGrouped];
    } else if ([arguments containsObject:@"--test-calls"]) {
        root = [[WTCallTestViewController alloc] init];
    } else {
        root = [[WTSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    }
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:root];
    [self.window makeKeyAndVisible];
}

@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if ([NSProcessInfo.processInfo.arguments containsObject:@"--test-settings-row"] ||
            [NSProcessInfo.processInfo.arguments containsObject:@"--test-sidebar"]) {
            [WTManager sharedManager];
            [WTSettingsUI installUIHooks];
        } else if ([NSProcessInfo.processInfo.arguments containsObject:@"--test-menu"]) {
            [WTManager sharedManager];
            [WTSettingsUI installMenuEntry];
        }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(WTStatusTestAppDelegate.class));
    }
}
