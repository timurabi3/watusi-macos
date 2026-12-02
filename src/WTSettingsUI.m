#import "WTSettingsUI.h"
#import "WTSwizzle.h"
#import "WTManager.h"
#import "WTPrivacyHooks.h"
#import "WTAntiRevokeHooks.h"
#import "WTMediaHooks.h"
#import "WTConfirmationHooks.h"
#import "WTInterfaceHooks.h"
#import "WTClickToChat.h"
#import "WTLinkViewer.h"
#import "WTStatusVideoViewController.h"
#import "WTFeatureViewControllers.h"
#import "../include/Watusi.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <objc/message.h>
#include <string.h>

@implementation WTSettingsUI

+ (void)installUIHooks {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [self hookSettingsViewController];
        [self hookSidebarController];
        [self hookChatListLock];
        [self installMenuEntry];
    });
}

#pragma mark - Hook Settings Tab

static BOOL WTSettingsMethodMatches(Class cls, SEL selector, const char *encoding) {
    Method method = class_getInstanceMethod(cls, selector);
    return method && strcmp(method_getTypeEncoding(method), encoding) == 0;
}

+ (void)hookSettingsViewController {
    Class settings = objc_getClass("WASettingsViewController");
    Class section = objc_getClass("WATableSection");
    Class row = objc_getClass("WATableRow");
    if (!WTCanSwizzleInstanceMethod(settings, @selector(setUpTableView), @selector(wt_setUpSettingsTable)) ||
        !WTSettingsMethodMatches(settings, @selector(sections), "@16@0:8") ||
        !WTSettingsMethodMatches(settings, @selector(addSection:), "@24@0:8@16") ||
        !WTSettingsMethodMatches(section, @selector(addRow:), "v24@0:8@16") ||
        !WTSettingsMethodMatches(row, @selector(initWithCell:), "@24@0:8@16") ||
        !WTSettingsMethodMatches(row, @selector(setSelectionStyle:), "v24@0:8q16")) {
        WTLOG("Skipped stock Settings integration because a required model method is unavailable.");
        return;
    }
    WTSwizzleInstanceMethod(settings, @selector(setUpTableView), @selector(wt_setUpSettingsTable));
}

#pragma mark - Sidebar

static NSString *const WTSidebarSettingsIdentifier = @"com.watusi.mac.settings";

+ (void)hookSidebarController {
    if (@available(macCatalyst 18.0, iOS 18.0, *)) {
        Class sidebar = objc_getClass("WATabSidebarController");
        SEL selectTab = @selector(tabBarController:shouldSelectTab:);
        SEL replacement = @selector(wt_tabBarController:shouldSelectTab:);
        if (WTCanSwizzleInstanceMethod(sidebar, @selector(setupTabs), @selector(wt_setupSidebarTabs)) &&
            WTCanSwizzleInstanceMethod(sidebar, selectTab, replacement)) {
            WTSwizzleInstanceMethod(sidebar, selectTab, replacement);
            WTSwizzleInstanceMethod(sidebar, @selector(setupTabs), @selector(wt_setupSidebarTabs));
            if (WTCanSwizzleInstanceMethod(sidebar, @selector(updateTabBarTitles), @selector(wt_updateSidebarTabTitles))) {
                WTSwizzleInstanceMethod(sidebar, @selector(updateTabBarTitles), @selector(wt_updateSidebarTabTitles));
            }
            if (WTCanSwizzleInstanceMethod(sidebar, @selector(setupTabTitles), @selector(wt_setupSidebarTabTitles))) {
                WTSwizzleInstanceMethod(sidebar, @selector(setupTabTitles), @selector(wt_setupSidebarTabTitles));
            }
            if (WTCanSwizzleInstanceMethod(sidebar, @selector(configureSidebarItem:), @selector(wt_configureSidebarItem:))) {
                WTSwizzleInstanceMethod(sidebar, @selector(configureSidebarItem:), @selector(wt_configureSidebarItem:));
            }
        }
    }
}

#pragma mark - Hook Chat Lock via Touch ID (Per-Chat JID Resolution)

static BOOL WTChatListLockHooked = NO;

+ (void)hookChatListLock {
    Class chatListClass = objc_getClass("WAChatListViewController");
    if (chatListClass &&
        WTCanSwizzleInstanceMethod(chatListClass,
                                   @selector(tableView:didSelectRowAtIndexPath:),
                                   @selector(wt_chatListTableView:didSelectRowAtIndexPath:))) {
        WTChatListLockHooked = WTSwizzleInstanceMethod(chatListClass,
                                                       @selector(tableView:didSelectRowAtIndexPath:),
                                                       @selector(wt_chatListTableView:didSelectRowAtIndexPath:));
    }
}

+ (BOOL)isChatLockAvailable {
    return WTChatListLockHooked;
}

#pragma mark - macOS Menu Bar Integration (Catalyst-safe Dynamic AppKit Bridge)

+ (void)installMenuEntry {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSNotificationCenter *notifications = NSNotificationCenter.defaultCenter;
        [notifications addObserver:self selector:@selector(wt_refreshMenuEntry:)
                               name:UISceneDidActivateNotification object:nil];
        [notifications addObserver:self selector:@selector(wt_refreshMenuEntry:)
                               name:UIWindowDidBecomeKeyNotification object:nil];
    });
    [self wt_refreshMenuEntry:nil];
}

+ (void)wt_refreshMenuEntry:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self wt_insertMenuItemIfNeeded];
    });
}

+ (void)wt_insertMenuItemIfNeeded {
    Class applicationClass = NSClassFromString(@"NSApplication");
    id application = ((id (*)(id, SEL))objc_msgSend)(applicationClass, sel_registerName("sharedApplication"));
    id mainMenu = ((id (*)(id, SEL))objc_msgSend)(application, sel_registerName("mainMenu"));
    NSInteger itemCount = ((NSInteger (*)(id, SEL))objc_msgSend)(mainMenu, sel_registerName("numberOfItems"));
    if (itemCount <= 0) {
        return;
    }

    id firstItem = ((id (*)(id, SEL, NSInteger))objc_msgSend)(mainMenu, sel_registerName("itemAtIndex:"), 0);
    id appMenu = ((id (*)(id, SEL))objc_msgSend)(firstItem, sel_registerName("submenu"));
    if (!appMenu) {
        return;
    }
    SEL action = @selector(wt_openWatusiPreferencesFromMenu:);
    NSInteger existing = ((NSInteger (*)(id, SEL, id, SEL))objc_msgSend)(
        appMenu, sel_registerName("indexOfItemWithTarget:andAction:"), self, action);
    if (existing >= 0) {
        return;
    }

    NSInteger menuCount = ((NSInteger (*)(id, SEL))objc_msgSend)(appMenu, sel_registerName("numberOfItems"));
    id item = ((id (*)(id, SEL, NSString *, SEL, NSString *, NSInteger))objc_msgSend)(
        appMenu, sel_registerName("insertItemWithTitle:action:keyEquivalent:atIndex:"),
        @"Watusi Settings…", action, @",", MIN(2, menuCount));
    // AppKit command and option modifier bits.
    ((void (*)(id, SEL, NSUInteger))objc_msgSend)(item, sel_registerName("setKeyEquivalentModifierMask:"),
                                                 (1UL << 20) | (1UL << 19));
    ((void (*)(id, SEL, id))objc_msgSend)(item, sel_registerName("setTarget:"), self);
    WTLOG("Added Watusi Settings to the macOS application menu.");
}

+ (void)wt_openWatusiPreferencesFromMenu:(id)sender {
    [self presentSettingsFromViewController:nil];
}

+ (void)presentSettingsFromViewController:(UIViewController *)preferredHost {
    UIViewController *presenter = (preferredHost && preferredHost.viewIfLoaded.window)
        ? preferredHost
        : WTKeyWindow().rootViewController;
    for (UIViewController *controller = presenter; controller; controller = controller.presentedViewController) {
        presenter = controller;
        NSArray<UIViewController *> *stack = [controller isKindOfClass:UINavigationController.class]
            ? ((UINavigationController *)controller).viewControllers : @[controller];
        for (UIViewController *viewController in stack) {
            if ([viewController isKindOfClass:WTSettingsViewController.class]) {
                return;
            }
        }
    }
    if (!presenter.viewIfLoaded.window || presenter.isBeingDismissed ||
        [presenter isKindOfClass:UIAlertController.class]) {
        return;
    }

    WTSettingsViewController *settings = [[WTSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

@end

#pragma mark - Settings View Controller & Chat List Swizzles

// These declarations describe only the ABI-checked settings model.
@interface WATableRow : NSObject
- (instancetype)initWithCell:(UITableViewCell *)cell;
- (void)setSelectionStyle:(UITableViewCellSelectionStyle)style;
@end

@interface WATableSection : NSObject
- (void)addRow:(WATableRow *)row;
@end

@interface WASettingsViewController : UIViewController
- (NSArray<WATableSection *> *)sections;
- (WATableSection *)addSection:(WATableSection *)section;
@end

@interface NSObject (WTSettingsCategory)
- (void)wt_setUpSettingsTable;
- (void)wt_setupSidebarTabs;
- (void)wt_updateSidebarTabTitles;
- (void)wt_setupSidebarTabTitles;
- (void)wt_configureSidebarItem:(id)item;
- (BOOL)wt_tabBarController:(UITabBarController *)controller shouldSelectTab:(UITab *)tab API_AVAILABLE(ios(18.0));
- (void)wt_chatListTableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
@end

@implementation NSObject (WTSettingsCategory)

- (void)wt_ensureWatusiSidebarEntry {
    if (@available(macCatalyst 18.0, iOS 18.0, *)) {
        if (![self isKindOfClass:UITabBarController.class]) {
            return;
        }

        UITabBarController *sidebar = (UITabBarController *)self;
        UITabGroup *moreIvarGroup = nil;
        Ivar moreIvar = class_getInstanceVariable([self class], "_moreGroup");
        if (moreIvar) {
            id ivarValue = object_getIvar(self, moreIvar);
            if ([ivarValue isKindOfClass:UITabGroup.class]) {
                moreIvarGroup = (UITabGroup *)ivarValue;
                if ([moreIvarGroup tabForIdentifier:WTSidebarSettingsIdentifier]) {
                    return;
                }
            }
        }

        for (UITab *existing in sidebar.tabs) {
            if ([existing.identifier isEqualToString:WTSidebarSettingsIdentifier]) {
                return;
            }
            if ([existing isKindOfClass:UITabGroup.class] &&
                [(UITabGroup *)existing tabForIdentifier:WTSidebarSettingsIdentifier]) {
                return;
            }
        }

        NSString *title = @"Watusi 3 Settings";
        NSString *moreTitle = [NSBundle.mainBundle localizedStringForKey:@"25A9Uq" value:@"More" table:nil];

        UITabGroup *targetGroup = nil;
        UITabGroup *fallbackGroup = nil;
        for (UITab *tab in sidebar.tabs) {
            if (![tab isKindOfClass:UITabGroup.class]) {
                continue;
            }
            UITabGroup *group = (UITabGroup *)tab;
            NSString *groupTitle = group.title ?: @"";
            NSString *groupID = group.identifier.lowercaseString ?: @"";
            if ([groupTitle isEqualToString:moreTitle] ||
                [groupTitle isEqualToString:@"More"] ||
                [groupTitle isEqualToString:@"Mehr"] ||
                [groupTitle isEqualToString:@"Daha fazla"] ||
                [groupID containsString:@"more"]) {
                targetGroup = group;
                break;
            }
            if (!fallbackGroup && ![groupID containsString:@"communit"]) {
                fallbackGroup = group;
            }
        }
        UITabGroup *destination = moreIvarGroup ?: (targetGroup ?: fallbackGroup);
        if (!destination) {
            return;
        }

        UITab *settings = [[UITab alloc] initWithTitle:title
                                                image:[UIImage systemImageNamed:@"gearshape"]
                                           identifier:WTSidebarSettingsIdentifier
                               viewControllerProvider:^UIViewController *(UITab *selectedTab) {
            WTSettingsViewController *panel = [[WTSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
            return [[UINavigationController alloc] initWithRootViewController:panel];
        }];
        destination.children = [destination.children arrayByAddingObject:settings];
        WTLOG("Injected '%{public}@' into sidebar group '%{public}@' (id=%{public}@).",
              title, destination.title ?: @"", destination.identifier ?: @"");
    }
}

- (void)wt_setupSidebarTabs {
    [self wt_setupSidebarTabs];
    [self wt_ensureWatusiSidebarEntry];
}

- (void)wt_updateSidebarTabTitles {
    [self wt_updateSidebarTabTitles];
    [self wt_ensureWatusiSidebarEntry];
}

- (void)wt_setupSidebarTabTitles {
    [self wt_setupSidebarTabTitles];
    [self wt_ensureWatusiSidebarEntry];
}

- (void)wt_configureSidebarItem:(id)item {
    [self wt_configureSidebarItem:item];
    if (@available(macCatalyst 18.0, iOS 18.0, *)) {
        if (![item isKindOfClass:UITabSidebarItem.class]) {
            return;
        }
        UITabSidebarItem *sidebarItem = (UITabSidebarItem *)item;
        if (![sidebarItem.tab.identifier isEqualToString:WTSidebarSettingsIdentifier]) {
            return;
        }
        UIListContentConfiguration *existingConfig = [sidebarItem.contentConfiguration isKindOfClass:UIListContentConfiguration.class]
            ? (UIListContentConfiguration *)sidebarItem.contentConfiguration
            : nil;
        if (existingConfig &&
            [existingConfig.text isEqualToString:@"Watusi 3 Settings"] &&
            existingConfig.image != nil) {
            return;
        }
        UIListContentConfiguration *config = existingConfig ?: [sidebarItem defaultContentConfiguration];
        config.text = @"Watusi 3 Settings";
        config.image = [UIImage systemImageNamed:@"gearshape"];
        sidebarItem.contentConfiguration = config;
    }
}

- (BOOL)wt_tabBarController:(UITabBarController *)controller shouldSelectTab:(UITab *)tab {
    if ([tab.identifier isEqualToString:WTSidebarSettingsIdentifier]) {
        [WTSettingsUI presentSettingsFromViewController:controller];
        return NO;
    }
    return [self wt_tabBarController:controller shouldSelectTab:tab];
}

- (void)wt_setUpSettingsTable {
    static char inSetupKey;
    if ([objc_getAssociatedObject(self, &inSetupKey) boolValue]) {
        [self wt_setUpSettingsTable];
        return;
    }

    objc_setAssociatedObject(self, &inSetupKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        [self wt_setUpSettingsTable];

        static char sectionKey;
        WASettingsViewController *settings = (WASettingsViewController *)self;
        WATableSection *previous = objc_getAssociatedObject(settings, &sectionKey);
        NSArray *sections = [settings sections];
        if (previous && sections && [sections indexOfObjectIdenticalTo:previous] != NSNotFound) {
            return;
        }

        Class rowClass = objc_getClass("WATableRow");
        Class sectionClass = objc_getClass("WATableSection");
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
        configuration.title = @"Watusi 3 Settings";
        configuration.image = [UIImage systemImageNamed:@"gearshape"];
        configuration.imagePlacement = NSDirectionalRectEdgeLeading;
        configuration.imagePadding = 10;
        button.configuration = configuration;
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        __weak UIViewController *presenter = settings;
        [button addAction:[UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *host = presenter;
            if (!host.viewIfLoaded.window) {
                return;
            }
            WTSettingsViewController *panel = [[WTSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
            UINavigationController *navigation = host.navigationController;
            if (navigation) {
                [navigation pushViewController:panel animated:YES];
            } else {
                [host presentViewController:[[UINavigationController alloc] initWithRootViewController:panel]
                                    animated:YES completion:nil];
            }
        }] forControlEvents:UIControlEventPrimaryActionTriggered];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
            [button.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
            [button.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
            [button.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor]
        ]];

        WATableRow *row = [[rowClass alloc] initWithCell:cell];
        WATableSection *section = [[sectionClass alloc] init];
        if (!row || !section) {
            return;
        }
        [row setSelectionStyle:UITableViewCellSelectionStyleNone];
        [section addRow:row];
        [settings addSection:section];
        objc_setAssociatedObject(settings, &sectionKey, section, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @finally {
        objc_setAssociatedObject(self, &inSetupKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

- (void)wt_chatListTableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.touchIDChatLock) {
        // Resolve the real WAChatSession for this row using the audited 26.46.74 selector.
        NSString *chatJID = nil;
        SEL sessionSel = sel_registerName("chatSessionForRowAtIndexPath:inTableView:");
        if ([self respondsToSelector:sessionSel]) {
            id session = ((id (*)(id, SEL, id, id))objc_msgSend)(self, sessionSel, indexPath, tableView);
            chatJID = WTExtractJIDString(session);
        }

        if ([mgr shouldRequireAuthForChatJID:chatJID]) {
            LAContext *context = [[LAContext alloc] init];
            NSError *error = nil;
            if ([context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
                [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
                        localizedReason:@"Unlock private WhatsApp conversation with Touch ID"
                                  reply:^(BOOL success, NSError * _Nullable authError) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (success) {
                            [self wt_chatListTableView:tableView didSelectRowAtIndexPath:indexPath];
                        } else {
                            [tableView deselectRowAtIndexPath:indexPath animated:YES];
                            WTLOG("Biometric authentication failed or was cancelled for chat %{public}@.", chatJID ?: @"<all>");
                        }
                    });
                }];
                return;
            }
        }
    }
    [self wt_chatListTableView:tableView didSelectRowAtIndexPath:indexPath];
}

@end

#pragma mark - WTSettingsViewController Implementation

static NSString *const WTAuthorGitHubURLString = @"https://github.com/timurabi3";
static NSString *const WTOriginalWatusiURLString = @"https://fouadraheb.com/apps/watusi";
static NSString *const WTStripeDonationURLPlaceholder = @"https://donate.stripe.com/cNifZibO34pb4hH2cs4Ja00";

static void WTOpenExternalBrowserURL(NSURL *url) {
    if (!url) return;
    Class workspaceClass = NSClassFromString(@"NSWorkspace");
    if (workspaceClass) {
        id workspace = ((id (*)(id, SEL))objc_msgSend)(workspaceClass, sel_registerName("sharedWorkspace"));
        if (workspace && [workspace respondsToSelector:sel_registerName("openURL:")]) {
            BOOL opened = ((BOOL (*)(id, SEL, NSURL *))objc_msgSend)(workspace, sel_registerName("openURL:"), url);
            if (opened) {
                return;
            }
        }
    }
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

typedef NS_ENUM(NSInteger, WTRowKind) {
    WTRowKindSwitch = 0,
    WTRowKindValueDisclosure = 1,
    WTRowKindAction = 2,
    WTRowKindCredit = 3
};

typedef NS_ENUM(NSInteger, WTToggleTag) {
    WTToggleSafeMode = 50,
    WTToggleHideWatusiIndicators = 51,
    WTToggleFreezeLastSeen = 100,
    WTToggleAlwaysOnline = 101,
    WTToggleHideTyping = 102,
    WTToggleHideRecording = 103,
    WTToggleAnonymousStatus = 104,
    WTToggleSendReceiptsOnTyping = 105,
    WTToggleHidePlayedReceipts = 106,
    WTToggleBlockInternetAccess = 107,
    WTToggleBlockIncomingCalls = 108,
    WTToggleCallBlockSendReject = 109,
    WTToggleTrackOnlineActivity = 110,
    WTToggleOnlineActivityAlerts = 111,
    WTToggleAntiRevokeMessages = 200,
    WTToggleAntiRevokeStatuses = 201,
    WTToggleKeepEditedHistory = 202,
    WTToggleKeepDisappearing = 203,
    WTToggleBypassRevokeLimit = 204,
    WTToggleUnlimitedViewOnce = 220,
    WTToggleAllowViewOnceScreenshots = 221,
    WTToggleAutoSaveViewOnceToVault = 222,
    WTToggleDisableStatusAutoAdvance = 223,
    WTToggleHideStatusAds = 224,
    WTToggleHideStatusTabBadges = 225,
    WTToggleConfirmStatusLike = 226,
    WTToggleHideStatusQuickReactions = 227,
    WTToggleAutoArchiveStatuses = 228,
    WTToggleFullResPhotos = 250,
    WTToggleUnlimitedFileSize = 251,
    WTToggleUnlimitedPhotoSelection = 252,
    WTToggleHideForwardedLabel = 270,
    WTToggleUnlimitedForwardLimit = 271,
    WTToggleHideFrequentlyContacted = 272,
    WTToggleDisableContinuousVoicePlayback = 273,
    WTToggleCallConfirmation = 300,
    WTToggleStickerConfirmation = 301,
    WTToggleOpenLinksInApp = 302,
    WTToggleUnlimitedPins = 303,
    WTToggleTimestampSeconds = 400,
    WTToggleDisableLargeEmoji = 401,
    WTToggleHideComposerCamera = 402,
    WTToggleHideComposerStickers = 403,
    WTToggleHideComposerMic = 404,
    WTToggleRedactNotifications = 405,
    WTToggleMuteSendSound = 406,
    WTToggleHideMetaAI = 407,
    WTToggleHideChatListAvatars = 408,
    WTToggleHideChatListLastMessage = 409,
    WTToggleShowOnlineDot = 410,
    WTToggleHideArchivedRow = 411,
    WTToggleMuteIncomingSounds = 412,
    WTToggleRecordNotificationHistory = 413,
    WTToggleTouchIDLock = 500,
    WTToggleAppLockTouchID = 501,
    WTToggleAppSwitcherBlur = 502,
    WTToggleArchiveLock = 503
};

@interface WTSettingsRowSpec : NSObject
@property (nonatomic, assign) WTRowKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy) NSString *keywords;
@property (nonatomic, assign) WTToggleTag toggleTag;
@property (nonatomic, copy, nullable) BOOL (^availableBlock)(void);
@property (nonatomic, copy, nullable) BOOL (^boolGetter)(WTManager *mgr);
@property (nonatomic, copy, nullable) void (^boolSetter)(WTManager *mgr, BOOL val);
@property (nonatomic, copy, nullable) NSString * _Nullable (^detailBlock)(WTManager *mgr);
@property (nonatomic, copy, nullable) void (^onSelect)(WTSettingsViewController *vc);
@property (nonatomic, copy, nullable) NSString *symbolName;
@property (nonatomic, strong, nullable) UIColor *symbolTint;
@end

@implementation WTSettingsRowSpec
@end

@interface WTSettingsSectionSpec : NSObject
@property (nonatomic, copy) NSString *header;
@property (nonatomic, copy, nullable) NSString *footer;
@property (nonatomic, strong) NSArray<WTSettingsRowSpec *> *rows;
@end

@implementation WTSettingsSectionSpec
@end

@interface WTSettingsViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<WTSettingsSectionSpec *> *allSections;
@property (nonatomic, strong, nullable) NSArray<WTSettingsSectionSpec *> *filteredSections;
@property (nonatomic, copy, nullable) NSString *activeSearchQuery;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation WTSettingsViewController

- (NSString *)labelForReceiptPolicy:(WTReceiptPolicy)policy {
    switch (policy) {
        case WTReceiptPolicyDisabled: return @"Hide Blue Ticks";
        case WTReceiptPolicySendOnReply: return @"Send on Reply";
        case WTReceiptPolicyManual: return @"Manual";
        case WTReceiptPolicyDefault:
        default: return @"Stock Default";
    }
}

- (NSString *)labelForCallBlockMode:(WTCallBlockMode)mode {
    switch (mode) {
        case WTCallBlockModeSelectedJIDs: return @"Selected Contacts";
        case WTCallBlockModeAll:
        default: return @"All Incoming Calls";
    }
}

- (NSString *)labelForVoiceSpeed:(double)speed {
    if (speed <= 0.1) return @"Off (Stock)";
    if (fabs(speed - 0.5) < 0.05) return @"0.5x";
    if (fabs(speed - 1.0) < 0.05) return @"1.0x";
    if (fabs(speed - 1.5) < 0.05) return @"1.5x";
    if (fabs(speed - 2.0) < 0.05) return @"2.0x";
    return [NSString stringWithFormat:@"%.1fx", speed];
}

- (NSString *)labelForBubbleRadius:(double)radius {
    if (radius < 0) return @"Stock Default";
    return [NSString stringWithFormat:@"%.0f pt", radius];
}

- (NSString *)activeThemeDisplayName {
    NSString *themeID = [WTManager sharedManager].activeThemeID ?: @"stock";
    for (NSDictionary *entry in [WTInterfaceHooks availableThemes]) {
        if ([entry[@"id"] isEqualToString:themeID]) {
            return entry[@"name"] ?: themeID;
        }
    }
    return themeID;
}

- (WTSettingsRowSpec *)switchRowTitle:(NSString *)title
                             subtitle:(NSString *)subtitle
                             keywords:(NSString *)keywords
                                  tag:(WTToggleTag)tag
                            available:(BOOL (^)(void))available
                               getter:(BOOL (^)(WTManager *mgr))getter
                               setter:(void (^)(WTManager *mgr, BOOL val))setter {
    WTSettingsRowSpec *row = [[WTSettingsRowSpec alloc] init];
    row.kind = WTRowKindSwitch;
    row.title = title;
    row.subtitle = subtitle;
    row.keywords = keywords ?: @"";
    row.toggleTag = tag;
    row.availableBlock = available;
    row.boolGetter = getter;
    row.boolSetter = setter;
    return row;
}

- (WTSettingsRowSpec *)valueRowTitle:(NSString *)title
                            keywords:(NSString *)keywords
                           available:(BOOL (^)(void))available
                         detailBlock:(NSString * _Nullable (^)(WTManager *mgr))detailBlock
                            onSelect:(void (^)(WTSettingsViewController *vc))onSelect {
    WTSettingsRowSpec *row = [[WTSettingsRowSpec alloc] init];
    row.kind = WTRowKindValueDisclosure;
    row.title = title;
    row.keywords = keywords ?: @"";
    row.availableBlock = available;
    row.detailBlock = detailBlock;
    row.onSelect = onSelect;
    return row;
}

- (WTSettingsRowSpec *)actionRowTitle:(NSString *)title
                             subtitle:(nullable NSString *)subtitle
                             keywords:(NSString *)keywords
                               symbol:(nullable NSString *)symbol
                          detailBlock:(NSString * _Nullable (^ _Nullable)(WTManager *mgr))detailBlock
                             onSelect:(void (^)(WTSettingsViewController *vc))onSelect {
    WTSettingsRowSpec *row = [[WTSettingsRowSpec alloc] init];
    row.kind = (detailBlock != nil) ? WTRowKindValueDisclosure : WTRowKindAction;
    row.title = title;
    row.subtitle = subtitle;
    row.keywords = keywords ?: @"";
    row.symbolName = symbol;
    row.detailBlock = detailBlock;
    row.onSelect = onSelect;
    return row;
}

- (WTSettingsSectionSpec *)sectionWithHeader:(NSString *)header
                                      footer:(nullable NSString *)footer
                                        rows:(NSArray<WTSettingsRowSpec *> *)rows {
    WTSettingsSectionSpec *sec = [[WTSettingsSectionSpec alloc] init];
    sec.header = header;
    sec.footer = footer;
    sec.rows = rows;
    return sec;
}

- (void)buildSectionsIfNeeded {
    if (self.allSections) return;

    __weak WTSettingsViewController *weakSelf = self;

    WTSettingsSectionSpec *master = [self sectionWithHeader:@"Master Control" footer:nil rows:@[
        [self switchRowTitle:@"Safe Mode (Bypass All Tweaks)"
                    subtitle:@"Temporarily disable all Watusi hooks and run stock behavior without losing settings"
                    keywords:@"safe mode disable bypass stock troubleshooting"
                         tag:WTToggleSafeMode
                   available:^BOOL { return YES; }
                      getter:^BOOL(WTManager *m) { return m.safeMode; }
                      setter:^(WTManager *m, BOOL v) { m.safeMode = v; }],
        [self switchRowTitle:@"Hide Watusi Indicators"
                    subtitle:@"Hide custom deleted/edited badges, status eye icons, and overlay indicators"
                    keywords:@"hide indicators clean badges icons eye trash"
                         tag:WTToggleHideWatusiIndicators
                   available:^BOOL { return YES; }
                      getter:^BOOL(WTManager *m) { return m.hideWatusiIndicators; }
                      setter:^(WTManager *m, BOOL v) { m.hideWatusiIndicators = v; }]
    ]];

    WTSettingsSectionSpec *privacy = [self sectionWithHeader:@"Privacy & Stealth" footer:nil rows:@[
        [self switchRowTitle:@"Freeze Last Seen"
                    subtitle:@"Suppress online presence broadcasts"
                    keywords:@"ghost offline freeze last seen presence invisible"
                         tag:WTToggleFreezeLastSeen
                   available:^BOOL { return [WTPrivacyHooks isFreezeLastSeenAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.freezeLastSeen; }
                      setter:^(WTManager *m, BOOL v) { m.freezeLastSeen = v; }],
        [self switchRowTitle:@"Always Online"
                    subtitle:@"Stay marked online whenever WhatsApp is connected"
                    keywords:@"always online active presence"
                         tag:WTToggleAlwaysOnline
                   available:^BOOL { return [WTPrivacyHooks isAlwaysOnlineAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.alwaysOnline; }
                      setter:^(WTManager *m, BOOL v) { m.alwaysOnline = v; }],
        [self valueRowTitle:@"Read Receipts Policy"
                   keywords:@"ghost blue ticks read receipts double check"
                  available:^BOOL { return [WTPrivacyHooks isReadReceiptsAvailable]; }
                detailBlock:^NSString *(WTManager *m) { return [weakSelf labelForReceiptPolicy:m.readReceiptPolicy]; }
                   onSelect:^(WTSettingsViewController *vc) { [vc promptForReceiptPolicy]; }],
        [self switchRowTitle:@"Send Receipts on Typing"
                    subtitle:@"Flush deferred read receipts immediately when you start typing a reply"
                    keywords:@"typing flush blue ticks send on reply"
                         tag:WTToggleSendReceiptsOnTyping
                   available:^BOOL { return [WTPrivacyHooks isReadReceiptsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.sendReceiptsOnTyping; }
                      setter:^(WTManager *m, BOOL v) { m.sendReceiptsOnTyping = v; }],
        [self switchRowTitle:@"Hide Audio Played Receipts"
                    subtitle:@"Play voice notes without sending the blue microphone played receipt"
                    keywords:@"ghost voice note ptt played blue mic audio"
                         tag:WTToggleHidePlayedReceipts
                   available:^BOOL { return [WTPrivacyHooks isReadReceiptsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hidePlayedReceipts; }
                      setter:^(WTManager *m, BOOL v) { m.hidePlayedReceipts = v; }],
        [self switchRowTitle:@"Hide Typing Indicator"
                    subtitle:@"Suppress composing chat-state broadcasts"
                    keywords:@"ghost typing composing"
                         tag:WTToggleHideTyping
                   available:^BOOL { return [WTPrivacyHooks isChatStateAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideTyping; }
                      setter:^(WTManager *m, BOOL v) { m.hideTyping = v; }],
        [self switchRowTitle:@"Hide Recording Indicator"
                    subtitle:@"Suppress audio-recording chat-state broadcasts"
                    keywords:@"ghost recording audio voice"
                         tag:WTToggleHideRecording
                   available:^BOOL { return [WTPrivacyHooks isChatStateAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideRecording; }
                      setter:^(WTManager *m, BOOL v) { m.hideRecording = v; }],
        [self switchRowTitle:@"Anonymous Status Viewing"
                    subtitle:@"Suppress status read receipts (use eye icon to mark seen)"
                    keywords:@"ghost status stories seen anonymous eye"
                         tag:WTToggleAnonymousStatus
                   available:^BOOL { return [WTPrivacyHooks isAnonymousStatusAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.anonymousStatusView; }
                      setter:^(WTManager *m, BOOL v) { m.anonymousStatusView = v; }],
        [self switchRowTitle:@"Block Internet Access"
                    subtitle:@"Keep WhatsApp disconnected from XMPP servers while reading history locally"
                    keywords:@"offline block internet disconnect airplane xmpp"
                         tag:WTToggleBlockInternetAccess
                   available:^BOOL { return [WTPrivacyHooks isInternetBlockAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.blockInternetAccess; }
                      setter:^(WTManager *m, BOOL v) {
                          m.blockInternetAccess = v;
                          [WTPrivacyHooks applyInternetBlockState:v];
                      }],
        [self switchRowTitle:@"Block Incoming Calls"
                    subtitle:@"Prevent incoming voice and video calls from ringing"
                    keywords:@"block calls incoming hangup reject"
                         tag:WTToggleBlockIncomingCalls
                   available:^BOOL { return [WTPrivacyHooks isCallBlockingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.blockIncomingCalls; }
                      setter:^(WTManager *m, BOOL v) { m.blockIncomingCalls = v; }],
        [self valueRowTitle:@"Incoming Call Block Mode"
                   keywords:@"call block mode selected contacts list"
                  available:^BOOL { return [WTPrivacyHooks isCallBlockingAvailable]; }
                detailBlock:^NSString *(WTManager *m) { return [weakSelf labelForCallBlockMode:m.callBlockMode]; }
                   onSelect:^(WTSettingsViewController *vc) { [vc promptForCallBlockMode]; }],
        [self switchRowTitle:@"Send Busy Reject Signal"
                    subtitle:@"Inform caller that line is busy instead of silent drop when blocking calls"
                    keywords:@"call block busy reject declined"
                         tag:WTToggleCallBlockSendReject
                   available:^BOOL { return [WTPrivacyHooks isCallBlockingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.callBlockSendReject; }
                      setter:^(WTManager *m, BOOL v) { m.callBlockSendReject = v; }],
        [self switchRowTitle:@"Track Online Activity"
                    subtitle:@"Record contact online/offline/typing events locally with CSV & JSON export"
                    keywords:@"online activity tracker log presence"
                         tag:WTToggleTrackOnlineActivity
                   available:^BOOL { return [WTPrivacyHooks isOnlineActivityTrackingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.trackOnlineActivity; }
                      setter:^(WTManager *m, BOOL v) { m.trackOnlineActivity = v; }],
        [self switchRowTitle:@"Online Activity Alerts"
                    subtitle:@"Show subtle in-app toast when tracked contacts come online or type"
                    keywords:@"online alert notification toast"
                         tag:WTToggleOnlineActivityAlerts
                   available:^BOOL { return [WTPrivacyHooks isOnlineActivityTrackingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.onlineActivityAlerts; }
                      setter:^(WTManager *m, BOOL v) { m.onlineActivityAlerts = v; }]
    ]];

    WTSettingsSectionSpec *antiRevoke = [self sectionWithHeader:@"Anti-Revoke & History" footer:nil rows:@[
        [self switchRowTitle:@"Keep Deleted Messages"
                    subtitle:@"Preserve remotely revoked messages with deleted badge & history log"
                    keywords:@"deleted revoke anti revoke trash history"
                         tag:WTToggleAntiRevokeMessages
                   available:^BOOL { return [WTAntiRevokeHooks isAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.antiRevokeMessages; }
                      setter:^(WTManager *m, BOOL v) { m.antiRevokeMessages = v; }],
        [self switchRowTitle:@"Keep Deleted Statuses"
                    subtitle:@"Preserve incoming status items locally even after the sender deletes them"
                    keywords:@"deleted status story anti revoke"
                         tag:WTToggleAntiRevokeStatuses
                   available:^BOOL { return [WTAntiRevokeHooks isStatusAntiRevokeAvailable] || [WTMediaHooks isStatusToolsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.antiRevokeStatuses; }
                      setter:^(WTManager *m, BOOL v) { m.antiRevokeStatuses = v; }],
        [self switchRowTitle:@"Keep Edited Messages History"
                    subtitle:@"Record every previous message revision with a tap-to-inspect badge"
                    keywords:@"edit edited history original text log"
                         tag:WTToggleKeepEditedHistory
                   available:^BOOL { return [WTAntiRevokeHooks isEditHistoryAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.keepEditedMessagesHistory; }
                      setter:^(WTManager *m, BOOL v) { m.keepEditedMessagesHistory = v; }],
        [self switchRowTitle:@"Keep Disappearing Messages"
                    subtitle:@"Block local ephemeral message expiry cleanup and mark kept messages"
                    keywords:@"disappearing ephemeral timer save keep"
                         tag:WTToggleKeepDisappearing
                   available:^BOOL { return [WTAntiRevokeHooks isKeepDisappearingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.keepDisappearingMessages; }
                      setter:^(WTManager *m, BOOL v) { m.keepDisappearingMessages = v; }],
        [self switchRowTitle:@"Bypass Revoke Time Limit"
                    subtitle:@"Enable Delete for Everyone regardless of message age (server window still applies)"
                    keywords:@"delete for everyone time limit bypass revoke"
                         tag:WTToggleBypassRevokeLimit
                   available:^BOOL { return [WTAntiRevokeHooks isBypassRevokeLimitAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.bypassRevokeTimeLimit; }
                      setter:^(WTManager *m, BOOL v) { m.bypassRevokeTimeLimit = v; }]
    ]];

    WTSettingsSectionSpec *viewOnceStatus = [self sectionWithHeader:@"View Once & Status" footer:nil rows:@[
        [self switchRowTitle:@"Unlimited View Once Viewing"
                    subtitle:@"Keep view-once photos and videos openable repeatedly without expiry"
                    keywords:@"view once unlimited reopen keep"
                         tag:WTToggleUnlimitedViewOnce
                   available:^BOOL { return [WTMediaHooks isViewOnceControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.unlimitedViewOnce; }
                      setter:^(WTManager *m, BOOL v) { m.unlimitedViewOnce = v; }],
        [self switchRowTitle:@"Allow View Once Screenshots"
                    subtitle:@"Bypass WhatsApp screenshot/capture blocking alerts on view-once media"
                    keywords:@"view once screenshot bypass capture"
                         tag:WTToggleAllowViewOnceScreenshots
                   available:^BOOL { return [WTMediaHooks isViewOnceControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.allowViewOnceScreenshots; }
                      setter:^(WTManager *m, BOOL v) { m.allowViewOnceScreenshots = v; }],
        [self switchRowTitle:@"Auto-Save View Once to Vault"
                    subtitle:@"Automatically copy opened view-once images and videos into Watusi Media Vault"
                    keywords:@"view once auto save vault backup"
                         tag:WTToggleAutoSaveViewOnceToVault
                   available:^BOOL { return [WTMediaHooks isViewOnceControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.autoSaveViewOnceToVault; }
                      setter:^(WTManager *m, BOOL v) { m.autoSaveViewOnceToVault = v; }],
        [self switchRowTitle:@"Disable Status Auto-Advance"
                    subtitle:@"Prevent status stories from automatically skipping to the next contact"
                    keywords:@"status stories auto advance next manual"
                         tag:WTToggleDisableStatusAutoAdvance
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.disableStatusAutoAdvance; }
                      setter:^(WTManager *m, BOOL v) { m.disableStatusAutoAdvance = v; }],
        [self switchRowTitle:@"Hide Status Ads"
                    subtitle:@"Disable sponsored ads inside the status viewer stream"
                    keywords:@"status ads sponsored hide"
                         tag:WTToggleHideStatusAds
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideStatusAds; }
                      setter:^(WTManager *m, BOOL v) { m.hideStatusAds = v; }],
        [self switchRowTitle:@"Hide Status Tab Badges"
                    subtitle:@"Suppress unread notification dots on the Updates/Status tab"
                    keywords:@"status badge updates dot hide"
                         tag:WTToggleHideStatusTabBadges
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideStatusTabBadges; }
                      setter:^(WTManager *m, BOOL v) { m.hideStatusTabBadges = v; }],
        [self switchRowTitle:@"Confirm Status Like"
                    subtitle:@"Show confirmation prompt before sending a heart reaction on a status"
                    keywords:@"status like heart confirm accidental"
                         tag:WTToggleConfirmStatusLike
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.confirmStatusLike; }
                      setter:^(WTManager *m, BOOL v) { m.confirmStatusLike = v; }],
        [self switchRowTitle:@"Hide Status Quick Reactions"
                    subtitle:@"Hide emoji quick-reaction strip on status replies"
                    keywords:@"status quick reactions emoji hide"
                         tag:WTToggleHideStatusQuickReactions
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideStatusQuickReactions; }
                      setter:^(WTManager *m, BOOL v) { m.hideStatusQuickReactions = v; }],
        [self switchRowTitle:@"Auto-Archive Muted Statuses"
                    subtitle:@"Hide muted status updates automatically inside the status list"
                    keywords:@"status mute archive hide"
                         tag:WTToggleAutoArchiveStatuses
                   available:^BOOL { return [WTMediaHooks isStatusEnhancementsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.autoArchiveStatuses; }
                      setter:^(WTManager *m, BOOL v) { m.autoArchiveStatuses = v; }]
    ]];

    // Preserve exact Row 0 & Row 1 titles and section header for tests/test_hooks.m
    WTSettingsSectionSpec *media = [self sectionWithHeader:@"Media & Uploads" footer:nil rows:@[
        [self switchRowTitle:@"Full-Resolution Photos"
                    subtitle:@"Send photos at full resolution with no quality throttling or compression"
                    keywords:@"full resolution hd photos quality upload"
                         tag:WTToggleFullResPhotos
                   available:^BOOL { return [WTMediaHooks isFullResolutionPhotosAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.fullResolutionPhotos; }
                      setter:^(WTManager *m, BOOL v) { m.fullResolutionPhotos = v; }],
        [self switchRowTitle:@"Unlimited File Send Size"
                    subtitle:@"Bypass client-side file size caps (WhatsApp servers still cap at ~2 GB)"
                    keywords:@"unlimited file size upload 2gb document video"
                         tag:WTToggleUnlimitedFileSize
                   available:^BOOL { return [WTMediaHooks isUnlimitedFileSizeAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.unlimitedFileSize; }
                      setter:^(WTManager *m, BOOL v) { m.unlimitedFileSize = v; }],
        [self switchRowTitle:@"Unlimited Photo Selection"
                    subtitle:@"Remove stock gallery multi-photo selection cap when attaching media"
                    keywords:@"unlimited photos picker gallery selection multi"
                         tag:WTToggleUnlimitedPhotoSelection
                   available:^BOOL { return [WTMediaHooks isUnlimitedPhotoSelectionAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.unlimitedPhotoSelection; }
                      setter:^(WTManager *m, BOOL v) { m.unlimitedPhotoSelection = v; }]
    ]];

    WTSettingsSectionSpec *forwardingVoice = [self sectionWithHeader:@"Forwarding & Voice Notes" footer:nil rows:@[
        [self switchRowTitle:@"Hide Forwarded Label"
                    subtitle:@"Strip forwarded metadata tags before sending or displaying forwarded messages"
                    keywords:@"forwarded label hide tag"
                         tag:WTToggleHideForwardedLabel
                   available:^BOOL { return [WTMediaHooks isForwardingControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideForwardedLabel; }
                      setter:^(WTManager *m, BOOL v) { m.hideForwardedLabel = v; }],
        [self switchRowTitle:@"Unlimited Forward Limit"
                    subtitle:@"Forward messages to more than 5 chats at once"
                    keywords:@"forward limit 5 unlimited chats"
                         tag:WTToggleUnlimitedForwardLimit
                   available:^BOOL { return [WTMediaHooks isForwardingControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.unlimitedForwardLimit; }
                      setter:^(WTManager *m, BOOL v) { m.unlimitedForwardLimit = v; }],
        [self switchRowTitle:@"Hide Frequently Contacted"
                    subtitle:@"Hide Frequently Contacted section inside the forward picker"
                    keywords:@"frequently contacted forward picker hide"
                         tag:WTToggleHideFrequentlyContacted
                   available:^BOOL { return [WTMediaHooks isForwardingControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideFrequentlyContacted; }
                      setter:^(WTManager *m, BOOL v) { m.hideFrequentlyContacted = v; }],
        [self switchRowTitle:@"Disable Continuous Voice Playback"
                    subtitle:@"Stop playing after a voice note ends instead of auto-playing the next one"
                    keywords:@"voice note ptt audio continuous playback stop"
                         tag:WTToggleDisableContinuousVoicePlayback
                   available:^BOOL { return [WTMediaHooks isVoiceNoteControlsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.disableContinuousVoicePlayback; }
                      setter:^(WTManager *m, BOOL v) { m.disableContinuousVoicePlayback = v; }],
        [self valueRowTitle:@"Default Voice Note Speed"
                   keywords:@"voice note ptt speed 0.5x 1.5x 2x playback"
                  available:^BOOL { return [WTMediaHooks isVoiceNoteControlsAvailable]; }
                detailBlock:^NSString *(WTManager *m) { return [weakSelf labelForVoiceSpeed:m.defaultVoiceNoteSpeed]; }
                   onSelect:^(WTSettingsViewController *vc) { [vc promptForVoiceSpeed]; }]
    ]];

    WTSettingsSectionSpec *confirmations = [self sectionWithHeader:@"Confirmations & Chats" footer:nil rows:@[
        [self switchRowTitle:@"Ask Before Calling"
                    subtitle:@"Show confirmation before outgoing voice and video calls"
                    keywords:@"call confirmation dialog"
                         tag:WTToggleCallConfirmation
                   available:^BOOL { return [WTConfirmationHooks isAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.callConfirmation; }
                      setter:^(WTManager *m, BOOL v) { m.callConfirmation = v; }],
        [self switchRowTitle:@"Ask Before Sending Sticker"
                    subtitle:@"Confirm before sending stickers in chats"
                    keywords:@"sticker confirmation dialog"
                         tag:WTToggleStickerConfirmation
                   available:^BOOL { return [WTConfirmationHooks isStickerConfirmationAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.stickerConfirmation; }
                      setter:^(WTManager *m, BOOL v) { m.stickerConfirmation = v; }],
        [self switchRowTitle:@"Open Chat Links In-App"
                    subtitle:@"Open external HTTPS links in the non-persistent link viewer"
                    keywords:@"links browser safari in app"
                         tag:WTToggleOpenLinksInApp
                   available:^BOOL { return [WTInterfaceHooks isInAppLinkRoutingAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.openLinksInApp; }
                      setter:^(WTManager *m, BOOL v) { m.openLinksInApp = v; }],
        [self switchRowTitle:@"Unlimited Local Pins"
                    subtitle:@"Avoid auto-unpinning older pinned chats locally"
                    keywords:@"pin chats unlimited 3"
                         tag:WTToggleUnlimitedPins
                   available:^BOOL { return [WTMediaHooks isUnlimitedPinsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.unlimitedPins; }
                      setter:^(WTManager *m, BOOL v) { m.unlimitedPins = v; }]
    ]];

    WTSettingsSectionSpec *interface = [self sectionWithHeader:@"Interface, Themes & Notifications" footer:nil rows:@[
        [self switchRowTitle:@"Hide Meta AI"
                    subtitle:@"Remove Meta AI entries, search circle, and inbox suggestions"
                    keywords:@"meta ai hide button circle remove"
                         tag:WTToggleHideMetaAI
                   available:^BOOL { return [WTInterfaceHooks isHideMetaAIAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideMetaAI; }
                      setter:^(WTManager *m, BOOL v) { m.hideMetaAI = v; }],
        [self switchRowTitle:@"Show Timestamp Seconds"
                    subtitle:@"Display seconds in message timestamps"
                    keywords:@"timestamp seconds time clock"
                         tag:WTToggleTimestampSeconds
                   available:^BOOL { return [WTInterfaceHooks isTimestampSecondsAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.showTimestampSeconds; }
                      setter:^(WTManager *m, BOOL v) { m.showTimestampSeconds = v; }],
        [self switchRowTitle:@"Disable Large Emojis"
                    subtitle:@"Keep single-emoji messages at normal text size"
                    keywords:@"emoji size small"
                         tag:WTToggleDisableLargeEmoji
                   available:^BOOL { return [WTInterfaceHooks isLargeEmojiControlAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.disableLargeEmoji; }
                      setter:^(WTManager *m, BOOL v) { m.disableLargeEmoji = v; }],
        [self switchRowTitle:@"Hide Composer Camera Button"
                    subtitle:@"Hide camera button in the chat composer bar"
                    keywords:@"composer camera hide"
                         tag:WTToggleHideComposerCamera
                   available:^BOOL { return [WTInterfaceHooks isComposerCustomizationAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideComposerCamera; }
                      setter:^(WTManager *m, BOOL v) { m.hideComposerCamera = v; }],
        [self switchRowTitle:@"Hide Composer Sticker Button"
                    subtitle:@"Hide sticker/gimmick button in the chat composer bar"
                    keywords:@"composer sticker hide"
                         tag:WTToggleHideComposerStickers
                   available:^BOOL { return [WTInterfaceHooks isComposerCustomizationAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideComposerStickers; }
                      setter:^(WTManager *m, BOOL v) { m.hideComposerStickers = v; }],
        [self switchRowTitle:@"Hide Composer Mic Button"
                    subtitle:@"Hide push-to-record mic button in the chat composer"
                    keywords:@"composer mic audio hide"
                         tag:WTToggleHideComposerMic
                   available:^BOOL { return [WTInterfaceHooks isComposerCustomizationAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideComposerMic; }
                      setter:^(WTManager *m, BOOL v) { m.hideComposerMic = v; }],
        [self switchRowTitle:@"Hide Chat List Avatars"
                    subtitle:@"Mask contact avatars in the chat list for screen privacy"
                    keywords:@"avatars profile picture hide chat list privacy"
                         tag:WTToggleHideChatListAvatars
                   available:^BOOL { return [WTInterfaceHooks isChatListPrivacyAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideChatListAvatars; }
                      setter:^(WTManager *m, BOOL v) { m.hideChatListAvatars = v; }],
        [self switchRowTitle:@"Hide Chat List Last Message"
                    subtitle:@"Replace message preview snippets in the chat list with a privacy placeholder"
                    keywords:@"chat list preview last message hide privacy"
                         tag:WTToggleHideChatListLastMessage
                   available:^BOOL { return [WTInterfaceHooks isChatListPrivacyAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideChatListLastMessage; }
                      setter:^(WTManager *m, BOOL v) { m.hideChatListLastMessage = v; }],
        [self switchRowTitle:@"Show Online Indicator Dot"
                    subtitle:@"Show a green indicator dot on chat list cells when contact presence is online"
                    keywords:@"online green dot indicator chat list"
                         tag:WTToggleShowOnlineDot
                   available:^BOOL { return [WTInterfaceHooks isChatListPrivacyAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.showOnlineIndicatorDot; }
                      setter:^(WTManager *m, BOOL v) { m.showOnlineIndicatorDot = v; }],
        [self switchRowTitle:@"Hide Archived Row"
                    subtitle:@"Hide the Archived row from the main chats list"
                    keywords:@"archive archived row hide"
                         tag:WTToggleHideArchivedRow
                   available:^BOOL { return [WTInterfaceHooks isChatListPrivacyAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.hideArchivedRow; }
                      setter:^(WTManager *m, BOOL v) { m.hideArchivedRow = v; }],
        [self switchRowTitle:@"Redact Notification Previews"
                    subtitle:@"Hide message preview text in desktop notifications"
                    keywords:@"notifications redact preview"
                         tag:WTToggleRedactNotifications
                   available:^BOOL { return [WTInterfaceHooks isNotificationPreviewControlAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.redactNotificationPreviews; }
                      setter:^(WTManager *m, BOOL v) { m.redactNotificationPreviews = v; }],
        [self switchRowTitle:@"Mute Outgoing Send Sound"
                    subtitle:@"Disable sound effect when sending messages"
                    keywords:@"sound outgoing mute"
                         tag:WTToggleMuteSendSound
                   available:^BOOL { return [WTInterfaceHooks isOutgoingSoundControlAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.muteOutgoingSendSound; }
                      setter:^(WTManager *m, BOOL v) { m.muteOutgoingSendSound = v; }],
        [self switchRowTitle:@"Mute Incoming Notification Sounds"
                    subtitle:@"Silence incoming message notification chimes"
                    keywords:@"sound incoming notifications mute"
                         tag:WTToggleMuteIncomingSounds
                   available:^BOOL { return [WTInterfaceHooks isIncomingSoundControlAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.muteIncomingSounds; }
                      setter:^(WTManager *m, BOOL v) { m.muteIncomingSounds = v; }],
        [self switchRowTitle:@"Record Notification History"
                    subtitle:@"Archive incoming notification sender and preview text locally"
                    keywords:@"notification history log archive"
                         tag:WTToggleRecordNotificationHistory
                   available:^BOOL { return [WTInterfaceHooks isNotificationAutomationHookAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.recordNotificationHistory; }
                      setter:^(WTManager *m, BOOL v) { m.recordNotificationHistory = v; }],
        [self valueRowTitle:@"Themes & Colors"
                   keywords:@"theme palette dark oled synthwave ocean forest sunset"
                  available:^BOOL { return [WTInterfaceHooks isThemeEngineAvailable]; }
                detailBlock:^NSString *(WTManager *m) { return [weakSelf activeThemeDisplayName]; }
                   onSelect:^(WTSettingsViewController *vc) {
                       [vc.navigationController pushViewController:[[WTThemePickerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                   }],
        [self valueRowTitle:@"Bubble Corner Radius"
                   keywords:@"bubble corner radius sharp rounded pill theme"
                  available:^BOOL { return [WTInterfaceHooks isThemeEngineAvailable]; }
                detailBlock:^NSString *(WTManager *m) { return [weakSelf labelForBubbleRadius:m.bubbleCornerRadius]; }
                   onSelect:^(WTSettingsViewController *vc) { [vc promptForBubbleRadius]; }]
    ]];

    WTSettingsSectionSpec *security = [self sectionWithHeader:@"Protection & Security" footer:nil rows:@[
        [self switchRowTitle:@"Touch ID Chat Lock"
                    subtitle:@"Require Touch ID or Mac password to open selected or all chats"
                    keywords:@"touch id chat lock biometric password"
                         tag:WTToggleTouchIDLock
                   available:^BOOL { return [WTSettingsUI isChatLockAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.touchIDChatLock; }
                      setter:^(WTManager *m, BOOL v) { m.touchIDChatLock = v; }],
        [self switchRowTitle:@"Touch ID App Lock"
                    subtitle:@"Lock WhatsApp with Touch ID / Mac password when launching or foregrounding"
                    keywords:@"app lock touch id password launch"
                         tag:WTToggleAppLockTouchID
                   available:^BOOL { return YES; }
                      getter:^BOOL(WTManager *m) { return m.appLockTouchID; }
                      setter:^(WTManager *m, BOOL v) {
                          m.appLockTouchID = v;
                          [WTInterfaceHooks refreshPrivacyOverlayForActiveState:!v];
                      }],
        [self switchRowTitle:@"App-Switcher Privacy Blur"
                    subtitle:@"Blur app window whenever WhatsApp resigns active focus or enters switcher"
                    keywords:@"blur app switcher privacy snapshot hide"
                         tag:WTToggleAppSwitcherBlur
                   available:^BOOL { return YES; }
                      getter:^BOOL(WTManager *m) { return m.appSwitcherBlur; }
                      setter:^(WTManager *m, BOOL v) {
                          m.appSwitcherBlur = v;
                          if (!v) [WTInterfaceHooks refreshPrivacyOverlayForActiveState:YES];
                      }],
        [self switchRowTitle:@"Archive Touch ID Lock"
                    subtitle:@"Require Touch ID or Mac password before opening Archived Chats"
                    keywords:@"archive lock touch id biometric"
                         tag:WTToggleArchiveLock
                   available:^BOOL { return [WTInterfaceHooks isArchiveLockAvailable]; }
                      getter:^BOOL(WTManager *m) { return m.archiveLock; }
                      setter:^(WTManager *m, BOOL v) { m.archiveLock = v; }]
    ]];

    WTSettingsSectionSpec *tools = [self sectionWithHeader:@"Watusi Power Tools" footer:nil rows:@[
        [self actionRowTitle:@"Message History (Deleted & Edited)"
                    subtitle:@"Inspect preserved revoked messages and message edit timelines"
                    keywords:@"deleted edited history log audit"
                      symbol:@"clock.arrow.circlepath"
                 detailBlock:^NSString *(WTManager *m) {
                     return [NSString stringWithFormat:@"%lu", (unsigned long)m.messageHistoryEntries.count];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTMessageHistoryViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Media Vault"
                    subtitle:@"Browse saved View Once captures and Status media"
                    keywords:@"vault saved view once status downloads media"
                      symbol:@"lock.rectangle.stack"
                 detailBlock:^NSString *(WTManager *m) {
                     return [NSString stringWithFormat:@"%lu", (unsigned long)[m vaultItemsForCategory:nil].count];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTMediaVaultViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Online Activity Log"
                    subtitle:@"View contact presence history and export CSV or JSON"
                    keywords:@"online activity tracker csv json export log"
                      symbol:@"waveform.path.ecg"
                 detailBlock:^NSString *(WTManager *m) {
                     return [NSString stringWithFormat:@"%lu", (unsigned long)m.onlineActivityEntries.count];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTOnlineActivityViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Auto Reply"
                    subtitle:@"Configure automatic template replies with cooldown & keyword filters"
                    keywords:@"auto reply away bot automation"
                      symbol:@"arrowshape.turn.up.left.2"
                 detailBlock:^NSString *(WTManager *m) { return m.autoReplyEnabled ? @"On" : @"Off"; }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTAutoReplyViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Scheduled Messages"
                    subtitle:@"Queue one-time, daily, or weekly messages"
                    keywords:@"schedule message timer queue automation"
                      symbol:@"calendar.badge.clock"
                 detailBlock:^NSString *(WTManager *m) {
                     return [NSString stringWithFormat:@"%lu", (unsigned long)m.scheduledMessages.count];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTSchedulerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Notification History"
                    subtitle:@"Browse locally archived incoming notification previews"
                    keywords:@"notification history log archive"
                      symbol:@"bell.badge"
                 detailBlock:^NSString *(WTManager *m) {
                     return [NSString stringWithFormat:@"%lu", (unsigned long)m.notificationHistoryEntries.count];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTNotificationHistoryViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Hidden Chats, Locks, Call Block & Spoofing"
                    subtitle:@"Manage per-JID hidden chats, Touch ID locks, blocked callers & spoofed names"
                    keywords:@"hidden hide chats lock blocked call spoof contact name"
                      symbol:@"person.crop.circle.badge.exclamationmark"
                 detailBlock:^NSString *(WTManager *m) {
                     NSUInteger total = m.hiddenChatJIDs.count + m.lockedChatJIDs.count + m.blockedCallJIDs.count + m.spoofedContactNames.count;
                     return [NSString stringWithFormat:@"%lu", (unsigned long)total];
                 }
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTHiddenChatsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Per-Chat Quick Controls"
                    subtitle:@"Inspect or edit privacy, lock, spoof name, and receipts for a specific JID"
                    keywords:@"quick controls per chat receipt override spoof"
                      symbol:@"slider.horizontal.3"
                 detailBlock:nil
                    onSelect:^(WTSettingsViewController *vc) { [vc promptForQuickControlsChat]; }],
        [self actionRowTitle:@"Local Storage & Backup Manager"
                    subtitle:@"Inspect Media Vault & database sizes, export JSON backup, or clear caches"
                    keywords:@"storage cache backup export reset clear"
                      symbol:@"internaldrive"
                 detailBlock:nil
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTStorageManagerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
                    }],
        [self actionRowTitle:@"Split Status Video"
                    subtitle:@"Split long videos into 30-second status clips"
                    keywords:@"split status video clip trim"
                      symbol:@"scissors"
                 detailBlock:nil
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTStatusVideoViewController alloc] init] animated:YES];
                    }],
        [self actionRowTitle:@"Start Chat by Number"
                    subtitle:@"Open WhatsApp chat without saving contact"
                    keywords:@"click to chat phone number unsaved"
                      symbol:@"phone.badge.plus"
                 detailBlock:nil
                    onSelect:^(WTSettingsViewController *vc) { [vc promptForChatNumber]; }],
        [self actionRowTitle:@"Open Link Viewer"
                    subtitle:@"Browse URLs in an ephemeral non-persistent viewer"
                    keywords:@"link viewer browser"
                      symbol:@"safari"
                 detailBlock:nil
                    onSelect:^(WTSettingsViewController *vc) {
                        [vc.navigationController pushViewController:[[WTLinkViewer alloc] initWithInitialURL:nil] animated:YES];
                    }]
    ]];

    // Preserve exact 3 rows & footer for tests/test_hooks.m
    WTSettingsRowSpec *ghRow = [[WTSettingsRowSpec alloc] init];
    ghRow.kind = WTRowKindCredit;
    ghRow.title = @"GitHub — timurabi3";
    ghRow.subtitle = WTAuthorGitHubURLString;
    ghRow.keywords = @"github source code timurabi3";
    ghRow.symbolName = @"chevron.left.forwardslash.chevron.right";
    ghRow.onSelect = ^(WTSettingsViewController *vc) {
        WTOpenExternalBrowserURL([NSURL URLWithString:WTAuthorGitHubURLString]);
    };

    WTSettingsRowSpec *origRow = [[WTSettingsRowSpec alloc] init];
    origRow.kind = WTRowKindCredit;
    origRow.title = @"Based on Watusi 3 by Fouad Raheb";
    origRow.subtitle = @"Original iOS Watusi 3 by Fouad Raheb — fouadraheb.com";
    origRow.keywords = @"fouad raheb credits original watusi";
    origRow.symbolName = @"sparkles";
    origRow.onSelect = ^(WTSettingsViewController *vc) {
        WTOpenExternalBrowserURL([NSURL URLWithString:WTOriginalWatusiURLString]);
    };

    WTSettingsRowSpec *coffeeRow = [[WTSettingsRowSpec alloc] init];
    coffeeRow.kind = WTRowKindCredit;
    coffeeRow.title = @"Buy Me a Coffee";
    coffeeRow.keywords = @"donate stripe support coffee";
    coffeeRow.symbolName = @"cup.and.saucer.fill";
    coffeeRow.symbolTint = UIColor.systemOrangeColor;
    coffeeRow.detailBlock = ^NSString *(WTManager *m) {
        NSString *configured = m.stripeDonationURL.length > 0 ? m.stripeDonationURL : WTStripeDonationURLPlaceholder;
        BOOL hasLive = (configured.length > 0 && ![configured containsString:@"YOUR_STRIPE_PAYMENT_LINK"]);
        return hasLive ? @"Donate via Stripe" : @"Support via Stripe (placeholder link — tap for setup)";
    };
    coffeeRow.onSelect = ^(WTSettingsViewController *vc) {
        WTManager *mgr = [WTManager sharedManager];
        NSString *rawURL = mgr.stripeDonationURL.length > 0 ? mgr.stripeDonationURL : WTStripeDonationURLPlaceholder;
        NSURL *stripeURL = [NSURL URLWithString:rawURL];
        if ([rawURL containsString:@"YOUR_STRIPE_PAYMENT_LINK"] ||
            ![stripeURL.scheme.lowercaseString isEqualToString:@"https"] ||
            stripeURL.host.length == 0) {
            UIAlertController *info = [UIAlertController alertControllerWithTitle:@"Configure Stripe Donation Link"
                message:@"Replace WTStripeDonationURLPlaceholder in src/WTSettingsUI.m (or set stripeDonationURL in watusi_config.plist) with your live Stripe Payment Link connected to your Revolut account."
                preferredStyle:UIAlertControllerStyleAlert];
            [info addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [vc presentViewController:info animated:YES completion:nil];
        } else {
            WTOpenExternalBrowserURL(stripeURL);
        }
    };

    WTSettingsSectionSpec *credits = [self sectionWithHeader:@"About & Support"
                                                      footer:@"Watusi 3 for macOS — based on the original Watusi 3 by Fouad Raheb."
                                                        rows:@[ghRow, origRow, coffeeRow]];

    self.allSections = @[master, privacy, antiRevoke, viewOnceStatus, media, forwardingVoice, confirmations, interface, security, tools, credits];
}

- (NSArray<WTSettingsSectionSpec *> *)activeSections {
    [self buildSectionsIfNeeded];
    return (self.activeSearchQuery.length > 0 && self.filteredSections != nil)
        ? self.filteredSections
        : self.allSections;
}

- (WTSettingsRowSpec *)findRowForToggleTag:(WTToggleTag)tag {
    [self buildSectionsIfNeeded];
    for (WTSettingsSectionSpec *sec in self.allSections) {
        for (WTSettingsRowSpec *row in sec.rows) {
            if (row.kind == WTRowKindSwitch && row.toggleTag == tag) {
                return row;
            }
        }
    }
    return nil;
}

- (BOOL)row:(WTSettingsRowSpec *)row matchesTokens:(NSArray<NSString *> *)tokens {
    NSString *haystack = [NSString stringWithFormat:@"%@ %@ %@",
                          row.title ?: @"",
                          row.subtitle ?: @"",
                          row.keywords ?: @""];
    for (NSString *token in tokens) {
        if ([haystack rangeOfString:token options:NSCaseInsensitiveSearch].location == NSNotFound) {
            return NO;
        }
    }
    return YES;
}

- (void)applySearchQuery:(nullable NSString *)query {
    [self buildSectionsIfNeeded];
    NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    self.activeSearchQuery = trimmed;

    if (trimmed.length == 0) {
        self.filteredSections = nil;
    } else {
        NSMutableArray<NSString *> *tokens = [NSMutableArray array];
        for (NSString *part in [trimmed componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
            if (part.length > 0) [tokens addObject:part];
        }
        NSMutableArray<WTSettingsSectionSpec *> *matchedSections = [NSMutableArray array];
        for (WTSettingsSectionSpec *sec in self.allSections) {
            NSMutableArray<WTSettingsRowSpec *> *matchedRows = [NSMutableArray array];
            for (WTSettingsRowSpec *row in sec.rows) {
                if ([self row:row matchesTokens:tokens]) {
                    [matchedRows addObject:row];
                }
            }
            if (matchedRows.count > 0) {
                [matchedSections addObject:[self sectionWithHeader:sec.header footer:sec.footer rows:matchedRows]];
            }
        }
        self.filteredSections = matchedSections;
    }

    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)filteredRowsForSearchQuery:(nullable NSString *)query {
    [self buildSectionsIfNeeded];
    NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSString *part in [trimmed componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (part.length > 0) [tokens addObject:part];
    }
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *results = [NSMutableArray array];
    for (WTSettingsSectionSpec *sec in self.allSections) {
        for (WTSettingsRowSpec *row in sec.rows) {
            if (tokens.count == 0 || [self row:row matchesTokens:tokens]) {
                [results addObject:@{
                    @"section": sec.header ?: @"",
                    @"title": row.title ?: @"",
                    @"subtitle": row.subtitle ?: @""
                }];
            }
        }
    }
    return results;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Watusi 3 (macOS)";
    [self buildSectionsIfNeeded];

    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.hidesNavigationBarDuringPresentation = NO;
    search.searchBar.placeholder = @"Search Watusi settings (e.g. ghost, view once, theme)…";
    self.searchController = search;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    BOOL isPresented = (self.presentingViewController != nil ||
                        self.navigationController.presentingViewController != nil);
    if (isPresented) {
        self.navigationItem.rightBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"Done"
                                             style:UIBarButtonItemStyleDone
                                            target:self
                                            action:@selector(dismissSelf)];
    } else {
        self.navigationItem.rightBarButtonItem = nil;
    }
    [self.tableView reloadData];
}

- (void)dismissSelf {
    UINavigationController *navigation = self.navigationController;
    if (navigation.viewControllers.firstObject == self && navigation.presentingViewController) {
        [navigation dismissViewControllerAnimated:YES completion:nil];
    } else {
        [navigation popViewControllerAnimated:YES];
    }
}

#pragma mark - UISearchResultsUpdating

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applySearchQuery:searchController.searchBar.text];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)[self activeSections].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSArray<WTSettingsSectionSpec *> *sections = [self activeSections];
    if (section < 0 || section >= (NSInteger)sections.count) return @"";
    return sections[(NSUInteger)section].header;
}

- (nullable NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSArray<WTSettingsSectionSpec *> *sections = [self activeSections];
    if (section < 0 || section >= (NSInteger)sections.count) return nil;
    return sections[(NSUInteger)section].footer;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSArray<WTSettingsSectionSpec *> *sections = [self activeSections];
    if (section < 0 || section >= (NSInteger)sections.count) return 0;
    return (NSInteger)sections[(NSUInteger)section].rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    WTSettingsRowSpec *row = [self activeSections][(NSUInteger)indexPath.section].rows[(NSUInteger)indexPath.row];

    switch (row.kind) {
        case WTRowKindSwitch: {
            BOOL avail = row.availableBlock ? row.availableBlock() : YES;
            BOOL isOn = row.boolGetter ? row.boolGetter(mgr) : NO;
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = row.title;
            cell.detailTextLabel.text = avail ? row.subtitle : @"Unavailable in this runtime host";
            cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;

            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.tag = row.toggleTag;
            toggle.enabled = avail;
            toggle.on = avail && isOn;
            [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }
        case WTRowKindValueDisclosure: {
            BOOL avail = row.availableBlock ? row.availableBlock() : YES;
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            cell.textLabel.text = row.title;
            if (row.symbolName.length > 0) {
                cell.imageView.image = [UIImage systemImageNamed:row.symbolName];
            }
            NSString *detail = row.detailBlock ? row.detailBlock(mgr) : @"";
            cell.detailTextLabel.text = avail ? detail : @"Unavailable";
            cell.accessoryType = avail ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
            cell.selectionStyle = avail ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
            return cell;
        }
        case WTRowKindAction: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.textLabel.text = row.title;
            cell.detailTextLabel.text = row.subtitle;
            cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
            if (row.symbolName.length > 0) {
                cell.imageView.image = [UIImage systemImageNamed:row.symbolName];
            }
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        case WTRowKindCredit: {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.textLabel.text = row.title;
            cell.detailTextLabel.text = row.detailBlock ? row.detailBlock(mgr) : row.subtitle;
            cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            if (row.symbolName.length > 0) {
                if (row.symbolTint) {
                    cell.imageView.image = [[UIImage systemImageNamed:row.symbolName]
                                            imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
                    cell.imageView.tintColor = row.symbolTint;
                } else {
                    cell.imageView.image = [UIImage systemImageNamed:row.symbolName];
                }
            }
            return cell;
        }
    }
    return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<WTSettingsSectionSpec *> *sections = [self activeSections];
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)sections.count) return;
    NSArray<WTSettingsRowSpec *> *rows = sections[(NSUInteger)indexPath.section].rows;
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)rows.count) return;

    WTSettingsRowSpec *row = rows[(NSUInteger)indexPath.row];
    BOOL avail = row.availableBlock ? row.availableBlock() : YES;
    if (!avail) return;
    if (row.onSelect) {
        row.onSelect(self);
    }
}

#pragma mark - Prompts & Action Sheets

- (void)presentActionSheet:(UIAlertController *)sheet {
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptForReceiptPolicy {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Read Receipts Policy"
                                                                   message:@"Choose how blue ticks and played receipts are handled."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak WTSettingsViewController *weakSelf = self;
    void (^selectPolicy)(WTReceiptPolicy) = ^(WTReceiptPolicy policy) {
        WTManager *mgr = [WTManager sharedManager];
        mgr.readReceiptPolicy = policy;
        [mgr saveSettings];
        [weakSelf.tableView reloadData];
    };

    [sheet addAction:[UIAlertAction actionWithTitle:@"Stock Default" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { selectPolicy(WTReceiptPolicyDefault); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hide Blue Ticks" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { selectPolicy(WTReceiptPolicyDisabled); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Send on Reply" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { selectPolicy(WTReceiptPolicySendOnReply); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentActionSheet:sheet];
}

- (void)promptForCallBlockMode {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Incoming Call Block Mode"
                                                                   message:@"Block all incoming calls or only JIDs listed in Hidden Chats / Blocked Calls."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak WTSettingsViewController *weakSelf = self;
    void (^selectMode)(WTCallBlockMode) = ^(WTCallBlockMode mode) {
        WTManager *mgr = [WTManager sharedManager];
        mgr.callBlockMode = mode;
        [mgr saveSettings];
        [weakSelf.tableView reloadData];
    };

    [sheet addAction:[UIAlertAction actionWithTitle:@"All Incoming Calls" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { selectMode(WTCallBlockModeAll); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Selected Contacts Only" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { selectMode(WTCallBlockModeSelectedJIDs); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Manage Blocked Call List…" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
        [weakSelf.navigationController pushViewController:[[WTHiddenChatsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentActionSheet:sheet];
}

- (void)promptForVoiceSpeed {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Default Voice Note Speed"
                                                                   message:@"Automatically apply preferred playback speed to incoming voice notes."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak WTSettingsViewController *weakSelf = self;
    void (^selectSpeed)(double) = ^(double speed) {
        WTManager *mgr = [WTManager sharedManager];
        mgr.defaultVoiceNoteSpeed = speed;
        [mgr saveSettings];
        [weakSelf.tableView reloadData];
    };

    [sheet addAction:[UIAlertAction actionWithTitle:@"Off (Stock)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectSpeed(0.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"0.5x" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectSpeed(0.5); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"1.0x" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectSpeed(1.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"1.5x" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectSpeed(1.5); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"2.0x" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectSpeed(2.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentActionSheet:sheet];
}

- (void)promptForBubbleRadius {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Bubble Corner Radius"
                                                                   message:@"Customize chat bubble corner roundness."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak WTSettingsViewController *weakSelf = self;
    void (^selectRadius)(double) = ^(double radius) {
        WTManager *mgr = [WTManager sharedManager];
        mgr.bubbleCornerRadius = radius;
        [mgr saveSettings];
        [WTInterfaceHooks applyActiveThemeImmediately];
        [weakSelf.tableView reloadData];
    };

    [sheet addAction:[UIAlertAction actionWithTitle:@"Stock Default" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectRadius(-1.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Sharp (4 pt)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectRadius(4.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Crisp (8 pt)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectRadius(8.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Rounded (14 pt)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectRadius(14.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Pill (22 pt)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { selectRadius(22.0); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentActionSheet:sheet];
}

- (void)promptForQuickControlsChat {
    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:@"Per-Chat Quick Controls"
        message:@"Enter a WhatsApp JID or phone number (e.g. 491701234567@s.whatsapp.net)."
        preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"491701234567@s.whatsapp.net";
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Optional display name";
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak UIAlertController *weakPrompt = prompt;
    __weak WTSettingsViewController *weakSelf = self;
    [prompt addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [prompt addAction:[UIAlertAction actionWithTitle:@"Open Controls" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *rawJID = [weakPrompt.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (rawJID.length == 0) return;
        NSString *jid = [rawJID containsString:@"@"] ? rawJID : [rawJID stringByAppendingString:@"@s.whatsapp.net"];
        NSString *name = weakPrompt.textFields.count > 1
            ? [weakPrompt.textFields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
            : nil;
        WTQuickControlsViewController *qc = [[WTQuickControlsViewController alloc] initWithChatJID:jid displayName:(name.length > 0 ? name : nil)];
        [weakSelf.navigationController pushViewController:qc animated:YES];
    }]];
    [self presentViewController:prompt animated:YES completion:nil];
}

- (void)promptForChatNumber {
    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:@"Start Chat by Number"
        message:@"Enter an international phone number with its country code, without the domestic dialing prefix."
        preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"International phone number";
        field.accessibilityLabel = field.placeholder;
        field.keyboardType = UIKeyboardTypePhonePad;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    __weak UIAlertController *weakPrompt = prompt;
    __weak WTSettingsViewController *weakSelf = self;
    UIAlertAction *openChat = [UIAlertAction actionWithTitle:@"Open WhatsApp Link" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) {
            NSURL *url = WTClickToChatURL(weakPrompt.textFields.firstObject.text);
            if (url) {
                [weakSelf openClickToChatURL:url];
            }
        }];
    openChat.enabled = NO;
    __weak UIAlertAction *weakOpenChat = openChat;
    [prompt.textFields.firstObject addAction:[UIAction actionWithHandler:^(UIAction *action) {
        UITextField *field = (UITextField *)action.sender;
        weakOpenChat.enabled = WTClickToChatURL(field.text) != nil;
    }] forControlEvents:UIControlEventEditingChanged];

    [prompt addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [prompt addAction:openChat];
    [self presentViewController:prompt animated:YES completion:nil];
}

- (void)openClickToChatURL:(NSURL *)url {
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL opened) {
        if (!opened && self.viewIfLoaded.window) {
            UIAlertController *error = [UIAlertController alertControllerWithTitle:@"Link Could Not Open"
                message:@"macOS could not open the WhatsApp link." preferredStyle:UIAlertControllerStyleAlert];
            [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:error animated:YES completion:nil];
        }
    }];
}

- (void)switchChanged:(UISwitch *)sender {
    WTManager *mgr = [WTManager sharedManager];
    WTSettingsRowSpec *row = [self findRowForToggleTag:(WTToggleTag)sender.tag];
    if (row && row.boolSetter) {
        row.boolSetter(mgr, sender.on);
        [mgr saveSettings];
    }
}

@end
