#import "WTInterfaceHooks.h"
#import "WTManager.h"
#import "WTLinkViewer.h"
#import "WTAutomationEngine.h"
#import "../include/Watusi.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <string.h>

static const NSInteger kWTOnlineDotTag = 0x57544F4E;
static const NSInteger kWTPrivacyBlurOverlayTag = 0x5754424C;
static char kWTAvatarHiddenByWatusiKey;
static char kWTNotifProcessedAssocKey;

typedef NSString * (*WTMessageDateStringIMP)(id self, SEL _cmd, NSDate *date);
typedef BOOL (*WTShouldRenderLargeEmojiIMP)(id self, SEL _cmd, int messageType, NSUInteger paymentType);
typedef void (*WTChatBarDidAppearIMP)(id self, SEL _cmd, id viewController);
typedef BOOL (*WTShowMessagePreviewIMP)(id self, SEL _cmd);
typedef void (*WTPlayOutgoingSoundIMP)(id self, SEL _cmd, id message);
typedef void (*WTVoidNoArgIMP)(id self, SEL _cmd);
typedef void (*WTVoidObjArgIMP)(id self, SEL _cmd, id obj);
typedef BOOL (*WTBoolNoArgIMP)(id self, SEL _cmd);
typedef void (*WTAOpenURLIMP)(id self, SEL _cmd, NSURL *url, NSDictionary *options, void (^completion)(BOOL));

typedef id (*WTChatListPreviewIMP)(id self, SEL _cmd, id chatSession);
typedef void (*WTConfigureChatCellIMP)(id self, SEL _cmd, id cell, id chatSession);
typedef id (*WTChatPredicateIMP)(id self, SEL _cmd);
typedef id (*WTChatFilterPredicateIMP)(id self, SEL _cmd, id filter);
typedef id (*WTChatActionsIMP)(id self, SEL _cmd, id chatSession, id sourceView);
typedef id (*WTNameForObjIMP)(id self, SEL _cmd, id arg);

typedef void (*WTPresentNotif4IMP)(id self, SEL _cmd, id message, BOOL isAddOn, BOOL isEdit, NSUInteger status);
typedef void (*WTPresentNotif5IMP)(id self, SEL _cmd, id message, BOOL isAddOn, BOOL isEdit, NSUInteger status, id stickerParent);

typedef UIColor * (*WTColorClassIMP)(id self, SEL _cmd);
typedef double (*WTBubbleRadiusIMP)(id self, SEL _cmd);

static WTMessageDateStringIMP WTOrigMessageDateString = NULL;
static WTShouldRenderLargeEmojiIMP WTOrigShouldRenderLargeEmoji = NULL;
static WTChatBarDidAppearIMP WTOrigChatBarDidAppear = NULL;
static WTShowMessagePreviewIMP WTOrigShowMessagePreview = NULL;
static WTPlayOutgoingSoundIMP WTOrigPlayOutgoingSound = NULL;
static WTVoidNoArgIMP WTOrigPlayIncomingSound = NULL;
static WTVoidNoArgIMP WTOrigPlayIncomingSoundShort = NULL;
static WTVoidObjArgIMP WTOrigPlayIncomingVoiceSound = NULL;
static WTAOpenURLIMP WTOrigAppOpenURL = NULL;

// Meta AI
static WTBoolNoArgIMP WTOrigHidesMetaAIFAB = NULL;
static WTBoolNoArgIMP WTOrigHidesMuseFAB = NULL;
static WTBoolNoArgIMP WTOrigShouldShowMetaAIFilter = NULL;
static WTBoolNoArgIMP WTOrigCannotShareMetaAI = NULL;
static WTBoolNoArgIMP WTOrigSelectMetaAITab = NULL;

// Chat List & Archive & Spoofing
static WTChatListPreviewIMP WTOrigChatPreview = NULL;
static WTConfigureChatCellIMP WTOrigConfigureChatCell = NULL;
static WTBoolNoArgIMP WTOrigShouldShowArchivedRow = NULL;
static WTVoidNoArgIMP WTOrigShowAllArchived = NULL;
static WTVoidNoArgIMP WTOrigInboxTapArchived = NULL;
static WTChatPredicateIMP WTOrigPredicateForFetch = NULL;
static WTChatFilterPredicateIMP WTOrigFilterProvidedPredicate = NULL;
static WTChatActionsIMP WTOrigChatActions = NULL;
static WTNameForObjIMP WTOrigFullNameForJID = NULL;
static WTNameForObjIMP WTOrigDisplayNameOrDefault = NULL;
static WTNameForObjIMP WTOrigDisplayName = NULL;

// Notifications
static WTPresentNotif4IMP WTOrigPresentNotif4 = NULL;
static WTPresentNotif5IMP WTOrigPresentNotif5 = NULL;

// Theme & Bubble Radius
static WTColorClassIMP WTOrigTintColor = NULL;
static WTColorClassIMP WTOrigAccentColor = NULL;
static WTColorClassIMP WTOrigIncomingBubbleColor = NULL;
static WTColorClassIMP WTOrigOutgoingBubbleColor = NULL;
static WTColorClassIMP WTOrigBackgroundColor = NULL;
static WTColorClassIMP WTOrigGroupBgColor = NULL;
static WTColorClassIMP WTOrigInputBgColor = NULL;
static WTBubbleRadiusIMP WTOrigBubbleCornerRadius = NULL;

static BOOL WTAppLockAuthenticatedThisLaunch = NO;

static BOOL WTClassMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls || !selector || !expectedEncoding) return NO;
    Class meta = object_getClass((id)cls);
    Method method = class_getInstanceMethod(meta, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(meta), selector);
    const char *encoding = method ? method_getTypeEncoding(method) : NULL;
    if (!encoding || method == inherited || strcmp(encoding, expectedEncoding) != 0) {
        return NO;
    }
    if (outMethod) *outMethod = method;
    return YES;
}

static BOOL WTInstanceMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls || !selector || !expectedEncoding) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(cls), selector);
    const char *encoding = method ? method_getTypeEncoding(method) : NULL;
    if (!encoding || method == inherited || strcmp(encoding, expectedEncoding) != 0) {
        return NO;
    }
    if (outMethod) *outMethod = method;
    return YES;
}

#pragma mark - Theme Palette

static UIColor *WTRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a];
}

static UIColor *WTDynamicRGB(UIColor *light, UIColor *dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
    }];
}

static NSDictionary *WTActiveThemeDescriptor(void) {
    NSString *themeID = [WTManager sharedManager].activeThemeID ?: @"stock";
    for (NSDictionary *entry in [WTInterfaceHooks availableThemes]) {
        if ([entry[@"id"] isEqualToString:themeID]) {
            return entry;
        }
    }
    return nil;
}

static UIColor *WTThemeColorForKey(NSString *key) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.activeThemeID || [mgr.activeThemeID isEqualToString:@"stock"]) {
        return nil;
    }
    NSDictionary *theme = WTActiveThemeDescriptor();
    id color = theme[key];
    return [color isKindOfClass:[UIColor class]] ? (UIColor *)color : nil;
}

#pragma mark - Hook Trampolines

static NSString *WTHookMessageDateString(id self, SEL _cmd, NSDate *date) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.showTimestampSeconds && [date isKindOfClass:[NSDate class]]) {
        static NSDateFormatter *secondsFormatter = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            secondsFormatter = [[NSDateFormatter alloc] init];
            secondsFormatter.dateStyle = NSDateFormatterNoStyle;
            secondsFormatter.timeStyle = NSDateFormatterMediumStyle;
        });
        return [secondsFormatter stringFromDate:date];
    }
    return WTOrigMessageDateString(self, _cmd, date);
}

static BOOL WTHookShouldRenderLargeEmoji(id self, SEL _cmd, int messageType, NSUInteger paymentType) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.disableLargeEmoji) {
        return NO;
    }
    return WTOrigShouldRenderLargeEmoji(self, _cmd, messageType, paymentType);
}

static void WTApplyHiddenIfView(id maybeView, BOOL hidden) {
    if ([maybeView isKindOfClass:[UIView class]]) {
        ((UIView *)maybeView).hidden = hidden;
    }
}

static void WTHookChatBarDidAppear(id self, SEL _cmd, id viewController) {
    WTOrigChatBarDidAppear(self, _cmd, viewController);

    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode) return;

    if (mgr.hideComposerCamera && [self respondsToSelector:sel_registerName("cameraButton")]) {
        id camBtn = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("cameraButton"));
        WTApplyHiddenIfView(camBtn, YES);
    }
    if (mgr.hideComposerStickers && [self respondsToSelector:sel_registerName("gimmickButton")]) {
        id stickerBtn = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("gimmickButton"));
        WTApplyHiddenIfView(stickerBtn, YES);
    }
    if (mgr.hideComposerMic && [self respondsToSelector:sel_registerName("composerView")]) {
        id composer = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("composerView"));
        if ([composer respondsToSelector:sel_registerName("pushRecordingButton")]) {
            id micBtn = ((id (*)(id, SEL))objc_msgSend)(composer, sel_registerName("pushRecordingButton"));
            WTApplyHiddenIfView(micBtn, YES);
        }
    }
    if (mgr.hideMetaAI && [self respondsToSelector:sel_registerName("metaAIComposerShadowWrapper")]) {
        id wrapper = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("metaAIComposerShadowWrapper"));
        WTApplyHiddenIfView(wrapper, YES);
    }
}

static BOOL WTHookShowMessagePreview(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.redactNotificationPreviews) {
        return NO;
    }
    return WTOrigShowMessagePreview(self, _cmd);
}

static void WTHookPlayOutgoingSound(id self, SEL _cmd, id message) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.muteOutgoingSendSound) {
        WTLOG("Muted outgoing message send sound.");
        return;
    }
    WTOrigPlayOutgoingSound(self, _cmd, message);
}

static void WTHookPlayIncomingSound(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.muteIncomingSounds) return;
    WTOrigPlayIncomingSound(self, _cmd);
}

static void WTHookPlayIncomingSoundShort(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.muteIncomingSounds) return;
    WTOrigPlayIncomingSoundShort(self, _cmd);
}

static void WTHookPlayIncomingVoiceSound(id self, SEL _cmd, id obj) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.muteIncomingSounds) return;
    WTOrigPlayIncomingVoiceSound(self, _cmd, obj);
}

static BOOL WTHandleIncomingNotifMessage(id message, BOOL isAddOn, BOOL isEdit) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !message) return NO;

    if (![objc_getAssociatedObject(message, &kWTNotifProcessedAssocKey) boolValue]) {
        objc_setAssociatedObject(message, &kWTNotifProcessedAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSString *jid = WTExtractJIDString(message);
        if (![mgr isChatHiddenForJID:jid]) {
            NSString *sender = [mgr spoofedNameForJID:jid] ?: WTExtractMessageSenderName(message);
            NSString *text = WTExtractMessageText(message);
            NSString *preview = mgr.redactNotificationPreviews ? @"[Redacted Preview]" : (text ?: @"[Media]");
            [mgr recordNotificationForChatJID:jid sender:sender preview:preview onDate:nil];
        }
        [[WTAutomationEngine sharedEngine] handleIncomingMessage:message isAddOn:isAddOn isEdit:isEdit];
    }

    NSString *jid = WTExtractJIDString(message);
    if ([mgr isChatHiddenForJID:jid]) {
        WTLOG("Hide Chats: suppressed notification for hidden chat %{public}@.", jid);
        return YES;
    }
    return NO;
}

static void WTHookPresentNotif4(id self, SEL _cmd, id message, BOOL isAddOn, BOOL isEdit, NSUInteger status) {
    if (WTHandleIncomingNotifMessage(message, isAddOn, isEdit)) {
        return;
    }
    WTOrigPresentNotif4(self, _cmd, message, isAddOn, isEdit, status);
}

static void WTHookPresentNotif5(id self, SEL _cmd, id message, BOOL isAddOn, BOOL isEdit, NSUInteger status, id stickerParent) {
    if (WTHandleIncomingNotifMessage(message, isAddOn, isEdit)) {
        return;
    }
    WTOrigPresentNotif5(self, _cmd, message, isAddOn, isEdit, status, stickerParent);
}

static void WTHookAppOpenURL(id self, SEL _cmd, NSURL *url, NSDictionary *options, void (^completion)(BOOL)) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.openLinksInApp && [WTLinkViewer shouldOpenInAppViewer:url]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIWindow *window = WTKeyWindow();
            UIViewController *presenter = window.rootViewController;
            while (presenter.presentedViewController) {
                presenter = presenter.presentedViewController;
            }
            if (!presenter.viewIfLoaded.window || presenter.isBeingDismissed ||
                [presenter isKindOfClass:[UIAlertController class]]) {
                WTOrigAppOpenURL(self, _cmd, url, options, completion);
                return;
            }
            WTLinkViewer *viewer = [[WTLinkViewer alloc] initWithInitialURL:url];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:viewer];
            [presenter presentViewController:nav animated:YES completion:^{
                if (completion) {
                    completion(YES);
                }
            }];
        });
        return;
    }
    WTOrigAppOpenURL(self, _cmd, url, options, completion);
}

#pragma mark - Meta AI Trampolines

static BOOL WTHookHidesMetaAIFAB(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideMetaAI) return YES;
    return WTOrigHidesMetaAIFAB(self, _cmd);
}

static BOOL WTHookHidesMuseFAB(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideMetaAI) return YES;
    return WTOrigHidesMuseFAB(self, _cmd);
}

static BOOL WTHookShouldShowMetaAIFilter(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideMetaAI) return NO;
    return WTOrigShouldShowMetaAIFilter(self, _cmd);
}

static BOOL WTHookCannotShareMetaAI(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideMetaAI) return YES;
    return WTOrigCannotShareMetaAI(self, _cmd);
}

static BOOL WTHookSelectMetaAITab(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideMetaAI) return NO;
    return WTOrigSelectMetaAITab(self, _cmd);
}

#pragma mark - Chat List, Hide Chats, Archive Lock, Online Dots, Context Menu & Spoofing

static id WTHookChatPreview(id self, SEL _cmd, id chatSession) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        NSString *jid = WTExtractJIDString(chatSession);
        if (mgr.hideChatListLastMessage || [mgr shouldRequireAuthForChatJID:jid] || [mgr isChatHiddenForJID:jid]) {
            return nil;
        }
    }
    return WTOrigChatPreview(self, _cmd, chatSession);
}

static void WTHookConfigureChatCell(id self, SEL _cmd, id cell, id chatSession) {
    WTOrigConfigureChatCell(self, _cmd, cell, chatSession);
    if (![cell isKindOfClass:[UITableViewCell class]]) return;

    WTManager *mgr = [WTManager sharedManager];
    UITableViewCell *tvCell = (UITableViewCell *)cell;
    UIView *contentView = tvCell.contentView;
    UIView *existingDot = [contentView viewWithTag:kWTOnlineDotTag];

    UIView *avatarView = nil;
    if ([cell respondsToSelector:sel_registerName("imageViewContactPicture")]) {
        id av = ((id (*)(id, SEL))objc_msgSend)(cell, sel_registerName("imageViewContactPicture"));
        if ([av isKindOfClass:[UIView class]]) {
            avatarView = (UIView *)av;
        }
    }

    if (mgr.safeMode) {
        if (avatarView && [objc_getAssociatedObject(avatarView, &kWTAvatarHiddenByWatusiKey) boolValue]) {
            avatarView.hidden = NO;
            objc_setAssociatedObject(avatarView, &kWTAvatarHiddenByWatusiKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        existingDot.hidden = YES;
        return;
    }

    if (avatarView) {
        if (mgr.hideChatListAvatars) {
            avatarView.hidden = YES;
            objc_setAssociatedObject(avatarView, &kWTAvatarHiddenByWatusiKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if ([objc_getAssociatedObject(avatarView, &kWTAvatarHiddenByWatusiKey) boolValue]) {
            avatarView.hidden = NO;
            objc_setAssociatedObject(avatarView, &kWTAvatarHiddenByWatusiKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    NSString *jid = WTExtractJIDString(chatSession);
    if (!mgr.hideWatusiIndicators && mgr.showOnlineIndicatorDot && [mgr isJIDOnlineNow:jid]) {
        UIView *dot = existingDot;
        if (!dot) {
            dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
            dot.tag = kWTOnlineDotTag;
            dot.backgroundColor = UIColor.systemGreenColor;
            dot.layer.cornerRadius = 5.0;
            dot.layer.borderColor = UIColor.systemBackgroundColor.CGColor;
            dot.layer.borderWidth = 1.5;
            dot.accessibilityIdentifier = @"WTOnlineDot";
            [contentView addSubview:dot];
        }
        if (avatarView && !avatarView.hidden && !CGRectIsEmpty(avatarView.frame)) {
            CGRect avRect = [contentView convertRect:avatarView.bounds fromView:avatarView];
            dot.frame = CGRectMake(CGRectGetMaxX(avRect) - 10.0, CGRectGetMaxY(avRect) - 10.0, 10.0, 10.0);
        } else {
            dot.frame = CGRectMake(6.0, MAX(4.0, CGRectGetMidY(contentView.bounds) - 5.0), 10.0, 10.0);
        }
        dot.hidden = NO;
        [contentView bringSubviewToFront:dot];
    } else {
        existingDot.hidden = YES;
    }
}

static BOOL WTHookShouldShowArchivedRow(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideArchivedRow) return NO;
    return WTOrigShouldShowArchivedRow(self, _cmd);
}

static void WTRunWithArchiveLock(dispatch_block_t action) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.archiveLock) {
        action();
        return;
    }
    LAContext *ctx = [[LAContext alloc] init];
    NSError *err = nil;
    if ([ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&err]) {
        [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication
            localizedReason:@"Unlock Archived WhatsApp Chats"
                      reply:^(BOOL success, NSError * _Nullable error) {
            if (success) {
                dispatch_async(dispatch_get_main_queue(), action);
            }
        }];
    } else {
        action();
    }
}

static void WTHookShowAllArchived(id self, SEL _cmd) {
    WTRunWithArchiveLock(^{
        WTOrigShowAllArchived(self, _cmd);
    });
}

static void WTHookInboxTapArchived(id self, SEL _cmd) {
    WTRunWithArchiveLock(^{
        WTOrigInboxTapArchived(self, _cmd);
    });
}

static NSPredicate *WTWrapPredicateWithHiddenChats(NSPredicate *orig) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || mgr.hiddenChatJIDs.count == 0) {
        return orig;
    }
    NSPredicate *hidePred = [NSPredicate predicateWithFormat:@"NOT (contactJID IN %@)", [mgr.hiddenChatJIDs allObjects]];
    if ([orig isKindOfClass:[NSPredicate class]]) {
        return [NSCompoundPredicate andPredicateWithSubpredicates:@[orig, hidePred]];
    }
    return hidePred;
}

static id WTHookPredicateForFetch(id self, SEL _cmd) {
    id orig = WTOrigPredicateForFetch(self, _cmd);
    return WTWrapPredicateWithHiddenChats(orig);
}

static id WTHookFilterProvidedPredicate(id self, SEL _cmd, id filter) {
    id orig = WTOrigFilterProvidedPredicate(self, _cmd, filter);
    return WTWrapPredicateWithHiddenChats(orig);
}

static void WTPresentQuickControlsForSession(id chatSession) {
    NSString *jid = WTExtractJIDString(chatSession);
    if (jid.length == 0) return;
    NSString *name = nil;
    if ([chatSession respondsToSelector:sel_registerName("partnerName")]) {
        name = ((id (*)(id, SEL))objc_msgSend)(chatSession, sel_registerName("partnerName"));
    }
    Class qcClass = NSClassFromString(@"WTQuickControlsViewController");
    if (!qcClass) return;
    SEL initSel = sel_registerName("initWithChatJID:displayName:");
    UIViewController *vc = [qcClass alloc];
    if (![vc respondsToSelector:initSel]) return;
    vc = ((id (*)(id, SEL, NSString *, NSString *))objc_msgSend)(vc, initSel, jid, name ?: jid);
    UIViewController *presenter = WTKeyWindow().rootViewController;
    while (presenter.presentedViewController) presenter = presenter.presentedViewController;
    if (presenter.viewIfLoaded.window && ![presenter isKindOfClass:UIAlertController.class]) {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [presenter presentViewController:nav animated:YES completion:nil];
    }
}

static id WTHookChatActions(id self, SEL _cmd, id chatSession, id sourceView) {
    id orig = WTOrigChatActions(self, _cmd, chatSession, sourceView);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || mgr.hideWatusiIndicators || ![orig isKindOfClass:[NSArray class]]) {
        return orig;
    }
    NSArray *origArr = (NSArray *)orig;
    if (WTExtractJIDString(chatSession).length == 0) {
        return origArr;
    }

    id first = origArr.firstObject;
    if (first && [first isKindOfClass:[UIContextualAction class]]) {
        UIContextualAction *ctxAction = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                                title:@"Watusi"
                                                                              handler:^(UIContextualAction *action, UIView *sv, void (^done)(BOOL)) {
            WTPresentQuickControlsForSession(chatSession);
            if (done) done(YES);
        }];
        ctxAction.image = [UIImage systemImageNamed:@"slider.horizontal.3"];
        ctxAction.backgroundColor = [UIColor systemIndigoColor];
        return [origArr arrayByAddingObject:ctxAction];
    }

    UIAction *qcAction = [UIAction actionWithTitle:@"Watusi Quick Controls"
                                             image:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                        identifier:@"com.watusi.mac.quickControls"
                                           handler:^(__kindof UIAction *action) {
        WTPresentQuickControlsForSession(chatSession);
    }];
    return [origArr arrayByAddingObject:qcAction];
}

static id WTHookFullNameForJID(id self, SEL _cmd, id jid) {
    NSString *spoofed = [[WTManager sharedManager] spoofedNameForJID:WTExtractJIDString(jid)];
    if (spoofed.length > 0) return spoofed;
    return WTOrigFullNameForJID(self, _cmd, jid);
}

static id WTHookDisplayNameOrDefault(id self, SEL _cmd, id chatSession) {
    NSString *spoofed = [[WTManager sharedManager] spoofedNameForJID:WTExtractJIDString(chatSession)];
    if (spoofed.length > 0) return spoofed;
    return WTOrigDisplayNameOrDefault(self, _cmd, chatSession);
}

static id WTHookDisplayName(id self, SEL _cmd, id chatSession) {
    NSString *spoofed = [[WTManager sharedManager] spoofedNameForJID:WTExtractJIDString(chatSession)];
    if (spoofed.length > 0) return spoofed;
    return WTOrigDisplayName(self, _cmd, chatSession);
}

#pragma mark - Theme & Bubble Radius Trampolines

static UIColor *WTHookTintColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"tint") ?: WTOrigTintColor(self, _cmd);
}

static UIColor *WTHookAccentColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"accent") ?: WTOrigAccentColor(self, _cmd);
}

static UIColor *WTHookIncomingBubbleColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"incoming") ?: WTOrigIncomingBubbleColor(self, _cmd);
}

static UIColor *WTHookOutgoingBubbleColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"outgoing") ?: WTOrigOutgoingBubbleColor(self, _cmd);
}

static UIColor *WTHookBackgroundColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"bg") ?: WTOrigBackgroundColor(self, _cmd);
}

static UIColor *WTHookGroupBgColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"groupBg") ?: WTOrigGroupBgColor(self, _cmd);
}

static UIColor *WTHookInputBgColor(id self, SEL _cmd) {
    return WTThemeColorForKey(@"inputBg") ?: WTOrigInputBgColor(self, _cmd);
}

static double WTHookBubbleCornerRadius(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.bubbleCornerRadius >= 0.0) {
        return mgr.bubbleCornerRadius;
    }
    return WTOrigBubbleCornerRadius(self, _cmd);
}

#pragma mark - Privacy Blur & App Lock Helper

@interface WTPrivacyOverlayHelper : NSObject
+ (void)promptBiometricUnlock;
@end

@implementation WTPrivacyOverlayHelper

+ (void)promptBiometricUnlock {
    LAContext *ctx = [[LAContext alloc] init];
    NSError *err = nil;
    if ([ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&err]) {
        [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication
            localizedReason:@"Unlock WhatsApp Watusi"
                      reply:^(BOOL success, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (success) {
                    WTAppLockAuthenticatedThisLaunch = YES;
                    [WTInterfaceHooks refreshPrivacyOverlayForActiveState:YES];
                }
            });
        }];
    } else {
        WTAppLockAuthenticatedThisLaunch = YES;
        [WTInterfaceHooks refreshPrivacyOverlayForActiveState:YES];
    }
}

@end

@implementation WTInterfaceHooks

+ (void)installHooks {
    Method method = NULL;

    // 1. Timestamp Seconds on WADataFormatters
    Class formatters = objc_getClass("WADataFormatters");
    if (!WTOrigMessageDateString &&
        WTClassMethodOwned(formatters, sel_registerName("messageDateStringFromDate:"), "@24@0:8@16", &method)) {
        WTOrigMessageDateString = (WTMessageDateStringIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookMessageDateString);
        WTLOG("Installed timestamp seconds hook on WADataFormatters.");
    }

    // 2. Disable Large Emoji on WAEmojiValidator
    Class emojiValidator = objc_getClass("WAEmojiValidator");
    if (!WTOrigShouldRenderLargeEmoji &&
        WTClassMethodOwned(emojiValidator,
                           sel_registerName("shouldRenderLargeEmojiForMessageType:paymentType:"),
                           "B28@0:8i16Q20", &method)) {
        WTOrigShouldRenderLargeEmoji = (WTShouldRenderLargeEmojiIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShouldRenderLargeEmoji);
        WTLOG("Installed large emoji control hook on WAEmojiValidator.");
    }

    // 3. Composer Button + Meta AI Wrapper Hiding on WAChatBar
    Class chatBar = objc_getClass("WAChatBar");
    if (!WTOrigChatBarDidAppear &&
        WTInstanceMethodOwned(chatBar, sel_registerName("didAppearInViewController:"), "v24@0:8@16", &method)) {
        WTOrigChatBarDidAppear = (WTChatBarDidAppearIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookChatBarDidAppear);
        WTLOG("Installed composer button customization hook on WAChatBar.");
    }

    // 4. Notification Preview Redaction, Sounds, History, Hidden Chat Block & Auto-Reply Trigger
    Class notifCenter = objc_getClass("WAMessageNotificationCenter");
    if (!WTOrigShowMessagePreview &&
        WTInstanceMethodOwned(notifCenter, sel_registerName("showMessagePreview"), "B16@0:8", &method)) {
        WTOrigShowMessagePreview = (WTShowMessagePreviewIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShowMessagePreview);
    }
    if (!WTOrigPlayOutgoingSound &&
        WTInstanceMethodOwned(notifCenter,
                              sel_registerName("playOutgoingSoundEffectIfAllowedForMessage:"),
                              "v24@0:8@16", &method)) {
        WTOrigPlayOutgoingSound = (WTPlayOutgoingSoundIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPlayOutgoingSound);
    }
    if (!WTOrigPlayIncomingSound &&
        WTInstanceMethodOwned(notifCenter, sel_registerName("playIncomingSoundEffect"), "v16@0:8", &method)) {
        WTOrigPlayIncomingSound = (WTVoidNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPlayIncomingSound);
    }
    if (!WTOrigPlayIncomingSoundShort &&
        WTInstanceMethodOwned(notifCenter, sel_registerName("playIncomingSoundEffectShort"), "v16@0:8", &method)) {
        WTOrigPlayIncomingSoundShort = (WTVoidNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPlayIncomingSoundShort);
    }
    if (!WTOrigPlayIncomingVoiceSound &&
        WTInstanceMethodOwned(notifCenter, sel_registerName("playIncomingSoundEffectForVoiceChatNotification:"), "v24@0:8@16", &method)) {
        WTOrigPlayIncomingVoiceSound = (WTVoidObjArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPlayIncomingVoiceSound);
    }
    if (!WTOrigPresentNotif4 &&
        WTInstanceMethodOwned(notifCenter,
                              sel_registerName("presentNotificationForMessage:isAddOnUpdate:isMessageEdit:notificationDisplayStatus:"),
                              "v40@0:8@16B24B28Q32", &method)) {
        WTOrigPresentNotif4 = (WTPresentNotif4IMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPresentNotif4);
    }
    if (!WTOrigPresentNotif5 &&
        WTInstanceMethodOwned(notifCenter,
                              sel_registerName("presentNotificationForMessage:isAddOnUpdate:isMessageEdit:notificationDisplayStatus:stickerAnnotationParent:"),
                              "v48@0:8@16B24B28Q32@40", &method)) {
        WTOrigPresentNotif5 = (WTPresentNotif5IMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPresentNotif5);
    }

    // 5. Open External HTTPS Chat Links in WTLinkViewer via WAApplication
    Class waApp = objc_getClass("WAApplication");
    if (!WTOrigAppOpenURL &&
        WTInstanceMethodOwned(waApp,
                              sel_registerName("openURL:options:completionHandler:"),
                              "v40@0:8@16@24@?32", &method)) {
        WTOrigAppOpenURL = (WTAOpenURLIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookAppOpenURL);
    }

    // 6. Chat List, Meta AI, Hide Chats, Archive Lock, Online Dots & Quick Controls Menu
    Class chatList = objc_getClass("WAChatListViewController");
    if (!WTOrigHidesMetaAIFAB &&
        WTInstanceMethodOwned(chatList, sel_registerName("hidesMetaAIFAB"), "B16@0:8", &method)) {
        WTOrigHidesMetaAIFAB = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookHidesMetaAIFAB);
    }
    if (!WTOrigHidesMuseFAB &&
        WTInstanceMethodOwned(chatList, sel_registerName("hidesMuseFAB"), "B16@0:8", &method)) {
        WTOrigHidesMuseFAB = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookHidesMuseFAB);
    }
    if (!WTOrigChatPreview &&
        WTInstanceMethodOwned(chatList, sel_registerName("previewMessageForChatSession:"), "@24@0:8@16", &method)) {
        WTOrigChatPreview = (WTChatListPreviewIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookChatPreview);
    }
    if (!WTOrigConfigureChatCell &&
        WTInstanceMethodOwned(chatList, sel_registerName("configureCell:forChatSession:"), "v32@0:8@16@24", &method)) {
        WTOrigConfigureChatCell = (WTConfigureChatCellIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookConfigureChatCell);
    }
    if (!WTOrigShouldShowArchivedRow &&
        WTInstanceMethodOwned(chatList, sel_registerName("shouldShowArchivedChatsRow"), "B16@0:8", &method)) {
        WTOrigShouldShowArchivedRow = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShouldShowArchivedRow);
    }
    if (!WTOrigShowAllArchived &&
        WTInstanceMethodOwned(chatList, sel_registerName("showAllArchivedChats"), "v16@0:8", &method)) {
        WTOrigShowAllArchived = (WTVoidNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShowAllArchived);
    }
    if (!WTOrigInboxTapArchived &&
        WTInstanceMethodOwned(chatList, sel_registerName("inboxFiltersDidTapArchivedChats"), "v16@0:8", &method)) {
        WTOrigInboxTapArchived = (WTVoidNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookInboxTapArchived);
    }
    if (!WTOrigPredicateForFetch &&
        WTInstanceMethodOwned(chatList, sel_registerName("predicateForFetchRequest"), "@16@0:8", &method)) {
        WTOrigPredicateForFetch = (WTChatPredicateIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPredicateForFetch);
    }
    if (!WTOrigFilterProvidedPredicate &&
        WTInstanceMethodOwned(chatList, sel_registerName("filterProvidedPredicate:"), "@24@0:8@16", &method)) {
        WTOrigFilterProvidedPredicate = (WTChatFilterPredicateIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookFilterProvidedPredicate);
    }
    if (!WTOrigChatActions &&
        WTInstanceMethodOwned(chatList, sel_registerName("actionsForChatSession:sourceView:"), "@32@0:8@16@24", &method)) {
        WTOrigChatActions = (WTChatActionsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookChatActions);
    }

    Class metaInbox = objc_getClass("WAMetaAIChatsInboxManager");
    if (!WTOrigShouldShowMetaAIFilter &&
        WTInstanceMethodOwned(metaInbox, sel_registerName("shouldShowMetaAIFilter"), "B16@0:8", &method)) {
        WTOrigShouldShowMetaAIFilter = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShouldShowMetaAIFilter);
    }
    Class metaForward = objc_getClass("WAForwardPickerViewControllerMetaAI");
    if (!WTOrigCannotShareMetaAI &&
        WTInstanceMethodOwned(metaForward, sel_registerName("cannotShareToMetaAI"), "B16@0:8", &method)) {
        WTOrigCannotShareMetaAI = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCannotShareMetaAI);
    }
    Class sidebar = objc_getClass("WATabSidebarController");
    if (!WTOrigSelectMetaAITab &&
        WTInstanceMethodOwned(sidebar, sel_registerName("selectMetaAITab"), "B16@0:8", &method)) {
        WTOrigSelectMetaAITab = (WTBoolNoArgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSelectMetaAITab);
    }

    // 7. Contacts Spoofing
    Class nameDir = objc_getClass("WANameDirectory");
    if (!WTOrigFullNameForJID &&
        WTInstanceMethodOwned(nameDir, sel_registerName("fullNameForJID:"), "@24@0:8@16", &method)) {
        WTOrigFullNameForJID = (WTNameForObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookFullNameForJID);
    }
    Class sessionExt = objc_getClass("WAChatSessionExtension");
    if (!WTOrigDisplayNameOrDefault &&
        WTInstanceMethodOwned(sessionExt, sel_registerName("displayNameOrDefaultForChatSession:"), "@24@0:8@16", &method)) {
        WTOrigDisplayNameOrDefault = (WTNameForObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookDisplayNameOrDefault);
    }
    if (!WTOrigDisplayName &&
        WTInstanceMethodOwned(sessionExt, sel_registerName("displayNameForChatSession:"), "@24@0:8@16", &method)) {
        WTOrigDisplayName = (WTNameForObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookDisplayName);
    }

    // 8. Live Theme Engine & Bubble Corner Radius
    Class waColor = objc_getClass("WAColor");
    if (!WTOrigTintColor && WTClassMethodOwned(waColor, sel_registerName("tintColor"), "@16@0:8", &method)) {
        WTOrigTintColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookTintColor);
    }
    if (!WTOrigAccentColor && WTClassMethodOwned(waColor, sel_registerName("accentColor"), "@16@0:8", &method)) {
        WTOrigAccentColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookAccentColor);
    }
    if (!WTOrigIncomingBubbleColor && WTClassMethodOwned(waColor, sel_registerName("incomingBubbleColor"), "@16@0:8", &method)) {
        WTOrigIncomingBubbleColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookIncomingBubbleColor);
    }
    if (!WTOrigOutgoingBubbleColor && WTClassMethodOwned(waColor, sel_registerName("outgoingBubbleColor"), "@16@0:8", &method)) {
        WTOrigOutgoingBubbleColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookOutgoingBubbleColor);
    }
    if (!WTOrigBackgroundColor && WTClassMethodOwned(waColor, sel_registerName("backgroundColor"), "@16@0:8", &method)) {
        WTOrigBackgroundColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookBackgroundColor);
    }
    if (!WTOrigGroupBgColor && WTClassMethodOwned(waColor, sel_registerName("groupTableViewBackgroundColor"), "@16@0:8", &method)) {
        WTOrigGroupBgColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookGroupBgColor);
    }
    if (!WTOrigInputBgColor && WTClassMethodOwned(waColor, sel_registerName("inputBackgroundColor"), "@16@0:8", &method)) {
        WTOrigInputBgColor = (WTColorClassIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookInputBgColor);
    }

    Class containerView = objc_getClass("WAMessageContainerView");
    if (!WTOrigBubbleCornerRadius &&
        WTInstanceMethodOwned(containerView, sel_registerName("backgroundBubbleViewCornerRadius"), "d16@0:8", &method)) {
        WTOrigBubbleCornerRadius = (WTBubbleRadiusIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookBubbleCornerRadius);
    }

    // 9. App-Switcher Privacy Blur & App Lock Lifecycle Observers
    static dispatch_once_t blurOnce;
    dispatch_once(&blurOnce, ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
            WTAppLockAuthenticatedThisLaunch = NO;
            [WTInterfaceHooks refreshPrivacyOverlayForActiveState:NO];
        }];
        [nc addObserverForName:UISceneWillDeactivateNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
            [WTInterfaceHooks refreshPrivacyOverlayForActiveState:NO];
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
            [WTInterfaceHooks refreshPrivacyOverlayForActiveState:YES];
        }];
        [nc addObserverForName:UISceneDidActivateNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) {
            [WTInterfaceHooks refreshPrivacyOverlayForActiveState:YES];
        }];
    });
}

+ (NSArray<NSDictionary *> *)availableThemes {
    static NSArray<NSDictionary *> *themes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        themes = @[
            @{ @"id": @"stock", @"name": @"WhatsApp Stock", @"subtitle": @"Default light & dark appearance",
               @"tint": WTRGB(0, 168, 132, 1), @"accent": WTRGB(0, 168, 132, 1) },
            @{ @"id": @"pure_black", @"name": @"Pure Black OLED", @"subtitle": @"True black backgrounds with emerald bubbles",
               @"tint": WTRGB(16, 185, 129, 1), @"accent": WTRGB(16, 185, 129, 1),
               @"incoming": WTDynamicRGB(WTRGB(238, 240, 244, 1), WTRGB(24, 24, 28, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(210, 248, 226, 1), WTRGB(4, 58, 43, 1)),
               @"bg": WTDynamicRGB(UIColor.systemBackgroundColor, UIColor.blackColor),
               @"groupBg": WTDynamicRGB(UIColor.systemGroupedBackgroundColor, UIColor.blackColor),
               @"inputBg": WTDynamicRGB(WTRGB(244, 245, 247, 1), WTRGB(14, 14, 16, 1)) },
            @{ @"id": @"synthwave", @"name": @"Synthwave Neon", @"subtitle": @"Hot pink to violet dark palette",
               @"tint": WTRGB(244, 63, 94, 1), @"accent": WTRGB(236, 72, 153, 1),
               @"incoming": WTDynamicRGB(WTRGB(243, 232, 255, 1), WTRGB(42, 24, 68, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(252, 231, 243, 1), WTRGB(112, 26, 78, 1)),
               @"bg": WTDynamicRGB(WTRGB(252, 247, 255, 1), WTRGB(18, 11, 31, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(246, 238, 255, 1), WTRGB(13, 8, 24, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(240, 232, 250, 1), WTRGB(29, 18, 49, 1)) },
            @{ @"id": @"aurora", @"name": @"Aurora", @"subtitle": @"Northern teal & midnight slate",
               @"tint": WTRGB(45, 212, 191, 1), @"accent": WTRGB(56, 189, 248, 1),
               @"incoming": WTDynamicRGB(WTRGB(224, 242, 254, 1), WTRGB(19, 41, 56, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(204, 251, 241, 1), WTRGB(15, 76, 72, 1)),
               @"bg": WTDynamicRGB(WTRGB(244, 251, 252, 1), WTRGB(10, 20, 28, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(236, 247, 250, 1), WTRGB(8, 16, 22, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(230, 244, 247, 1), WTRGB(16, 30, 41, 1)) },
            @{ @"id": @"sakura", @"name": @"Sakura", @"subtitle": @"Soft cherry blossom pink",
               @"tint": WTRGB(219, 39, 119, 1), @"accent": WTRGB(244, 114, 182, 1),
               @"incoming": WTDynamicRGB(WTRGB(253, 242, 248, 1), WTRGB(54, 25, 42, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(251, 207, 232, 1), WTRGB(118, 30, 76, 1)),
               @"bg": WTDynamicRGB(WTRGB(255, 249, 252, 1), WTRGB(28, 14, 23, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(253, 240, 247, 1), WTRGB(22, 11, 18, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(250, 232, 242, 1), WTRGB(42, 20, 34, 1)) },
            @{ @"id": @"noir_gold", @"name": @"Noir & Gold", @"subtitle": @"Obsidian dark with warm gold accents",
               @"tint": WTRGB(234, 179, 8, 1), @"accent": WTRGB(245, 158, 11, 1),
               @"incoming": WTDynamicRGB(WTRGB(245, 243, 238, 1), WTRGB(34, 32, 28, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(254, 243, 199, 1), WTRGB(78, 56, 14, 1)),
               @"bg": WTDynamicRGB(WTRGB(252, 250, 245, 1), WTRGB(15, 14, 12, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(247, 243, 235, 1), WTRGB(10, 10, 9, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(240, 236, 227, 1), WTRGB(26, 24, 20, 1)) },
            @{ @"id": @"matcha", @"name": @"Matcha", @"subtitle": @"Calm botanical sage green",
               @"tint": WTRGB(101, 163, 13, 1), @"accent": WTRGB(132, 204, 22, 1),
               @"incoming": WTDynamicRGB(WTRGB(244, 247, 238, 1), WTRGB(32, 42, 24, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(220, 242, 184, 1), WTRGB(54, 79, 22, 1)),
               @"bg": WTDynamicRGB(WTRGB(249, 251, 244, 1), WTRGB(16, 22, 13, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(241, 246, 233, 1), WTRGB(12, 17, 10, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(234, 241, 223, 1), WTRGB(25, 34, 20, 1)) },
            @{ @"id": @"glacier", @"name": @"Glacier", @"subtitle": @"Crisp Arctic ice blue",
               @"tint": WTRGB(2, 132, 199, 1), @"accent": WTRGB(56, 189, 248, 1),
               @"incoming": WTDynamicRGB(WTRGB(240, 247, 255, 1), WTRGB(24, 38, 56, 1)),
               @"outgoing": WTDynamicRGB(WTRGB(186, 230, 253, 1), WTRGB(14, 65, 106, 1)),
               @"bg": WTDynamicRGB(WTRGB(248, 251, 255, 1), WTRGB(12, 19, 29, 1)),
               @"groupBg": WTDynamicRGB(WTRGB(239, 246, 255, 1), WTRGB(9, 15, 24, 1)),
               @"inputBg": WTDynamicRGB(WTRGB(232, 241, 252, 1), WTRGB(19, 30, 46, 1)) },
        ];
    });
    return themes;
}

+ (void)applyActiveThemeImmediately {
    Class waColor = objc_getClass("WAColor");
    if (waColor) {
        SEL resetSel = sel_registerName("resetCachedColors");
        if ([waColor respondsToSelector:resetSel]) {
            ((void (*)(id, SEL))objc_msgSend)(waColor, resetSel);
        }
    }
    UIColor *tint = WTThemeColorForKey(@"tint");
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *win in ((UIWindowScene *)scene).windows) {
            win.tintColor = tint;
            if (waColor && [waColor respondsToSelector:sel_registerName("reloadTintColorInWindow:")]) {
                ((void (*)(id, SEL, UIWindow *))objc_msgSend)(waColor, sel_registerName("reloadTintColorInWindow:"), win);
            }
        }
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:WTThemeDidChangeNotification object:nil];
}

+ (void)refreshPrivacyOverlayForActiveState:(BOOL)active {
    WTManager *mgr = [WTManager sharedManager];
    UIWindow *win = WTKeyWindow();
    if (!win) return;

    UIView *existing = [win viewWithTag:kWTPrivacyBlurOverlayTag];
    BOOL needsOverlay = !mgr.safeMode && (
        (!active && mgr.appSwitcherBlur) ||
        (mgr.appLockTouchID && !WTAppLockAuthenticatedThisLaunch)
    );

    if (!needsOverlay) {
        [existing removeFromSuperview];
        return;
    }

    if (!existing) {
        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        UIVisualEffectView *overlay = [[UIVisualEffectView alloc] initWithEffect:blur];
        overlay.tag = kWTPrivacyBlurOverlayTag;
        overlay.frame = win.bounds;
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        overlay.accessibilityIdentifier = @"WTPrivacyBlurOverlay";

        if (mgr.appLockTouchID) {
            UIButton *unlockBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
            cfg.title = @"Unlock with Touch ID";
            cfg.image = [UIImage systemImageNamed:@"touchid"];
            cfg.imagePadding = 8.0;
            unlockBtn.configuration = cfg;
            unlockBtn.translatesAutoresizingMaskIntoConstraints = NO;
            [unlockBtn addTarget:WTPrivacyOverlayHelper.class action:@selector(promptBiometricUnlock) forControlEvents:UIControlEventPrimaryActionTriggered];
            [overlay.contentView addSubview:unlockBtn];
            [NSLayoutConstraint activateConstraints:@[
                [unlockBtn.centerXAnchor constraintEqualToAnchor:overlay.contentView.centerXAnchor],
                [unlockBtn.centerYAnchor constraintEqualToAnchor:overlay.contentView.centerYAnchor]
            ]];
        }
        [win addSubview:overlay];
        [win bringSubviewToFront:overlay];
    }

    if (active && mgr.appLockTouchID && !WTAppLockAuthenticatedThisLaunch) {
        [WTPrivacyOverlayHelper promptBiometricUnlock];
    }
}

+ (BOOL)isTimestampSecondsAvailable { return WTOrigMessageDateString != NULL; }
+ (BOOL)isLargeEmojiControlAvailable { return WTOrigShouldRenderLargeEmoji != NULL; }
+ (BOOL)isComposerCustomizationAvailable { return WTOrigChatBarDidAppear != NULL; }
+ (BOOL)isNotificationPreviewControlAvailable { return WTOrigShowMessagePreview != NULL; }
+ (BOOL)isOutgoingSoundControlAvailable { return WTOrigPlayOutgoingSound != NULL; }
+ (BOOL)isIncomingSoundControlAvailable { return WTOrigPlayIncomingSound != NULL || WTOrigPlayIncomingSoundShort != NULL; }
+ (BOOL)isInAppLinkRoutingAvailable { return WTOrigAppOpenURL != NULL; }
+ (BOOL)isHideMetaAIAvailable { return WTOrigHidesMetaAIFAB != NULL || WTOrigShouldShowMetaAIFilter != NULL || WTOrigChatBarDidAppear != NULL; }
+ (BOOL)isChatListPrivacyAvailable { return WTOrigChatPreview != NULL || WTOrigConfigureChatCell != NULL || WTOrigShouldShowArchivedRow != NULL; }
+ (BOOL)isHideChatsAvailable { return WTOrigPredicateForFetch != NULL || WTOrigFilterProvidedPredicate != NULL; }
+ (BOOL)isArchiveLockAvailable { return WTOrigShowAllArchived != NULL || WTOrigInboxTapArchived != NULL; }
+ (BOOL)isQuickControlsMenuAvailable { return WTOrigChatActions != NULL; }
+ (BOOL)isContactsSpoofingAvailable { return WTOrigFullNameForJID != NULL || WTOrigDisplayNameOrDefault != NULL || WTOrigDisplayName != NULL; }
+ (BOOL)isThemeEngineAvailable { return WTOrigTintColor != NULL || WTOrigOutgoingBubbleColor != NULL || WTOrigBubbleCornerRadius != NULL; }
+ (BOOL)isNotificationAutomationHookAvailable { return WTOrigPresentNotif4 != NULL || WTOrigPresentNotif5 != NULL; }
+ (NSInteger)onlineDotTag { return kWTOnlineDotTag; }
+ (NSInteger)privacyBlurOverlayTag { return kWTPrivacyBlurOverlayTag; }

@end
