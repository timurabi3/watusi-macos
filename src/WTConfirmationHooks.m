#import "WTConfirmationHooks.h"
#import "WTManager.h"
#import "../include/Watusi.h"
#include <string.h>

typedef void (*WTOutgoingCallIMP)(id experience, SEL selector, id recipient, BOOL video, int source);
typedef void (*WTScheduleOutgoingCallIMP)(id experience, SEL selector, id recipient, BOOL video, int source, BOOL siriInitiated);
typedef void (*WTSendStickerIMP)(id sender, SEL selector, id sticker, id attachments, int origin, id chatSessions, id fromVC, id beforeSendCallback, id completion);
typedef void (*WTSendStickerPremiumIMP)(id sender, SEL selector, id sticker, id attachments, int origin, id chatSessions, id fromVC, BOOL isPremium, id beforeSendCallback, id completion);

static WTOutgoingCallIMP WTOriginalOutgoingCall = NULL;
static WTScheduleOutgoingCallIMP WTOriginalScheduleOutgoingCall = NULL;
static WTSendStickerIMP WTOriginalSendSticker = NULL;
static WTSendStickerPremiumIMP WTOriginalSendStickerPremium = NULL;

static BOOL WTConfirmMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls || !selector || !expectedEncoding) {
        return NO;
    }
    Method method = class_getInstanceMethod(cls, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(cls), selector);
    const char *encoding = method ? method_getTypeEncoding(method) : NULL;
    if (!encoding || method == inherited || strcmp(encoding, expectedEncoding) != 0) {
        return NO;
    }
    if (outMethod) {
        *outMethod = method;
    }
    return YES;
}

static void WTPresentConfirmationAlert(NSString *title, NSString *confirmTitle, dispatch_block_t onConfirm) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = WTKeyWindow();
        UIViewController *presenter = window.rootViewController;
        while (presenter.presentedViewController) {
            presenter = presenter.presentedViewController;
        }

        // If a confirmation cannot be shown, keep the action blocked safely.
        if (!window.isKeyWindow || !presenter.viewIfLoaded.window ||
            presenter.isBeingDismissed || [presenter isKindOfClass:UIAlertController.class]) {
            WTLOG("Skipped action '%{public}@' because confirmation alert could not be presented.", title);
            return;
        }

        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:nil
                                                                preferredStyle:UIAlertControllerStyleAlert];
        UIAlertAction *cancel = [UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil];
        UIAlertAction *confirm = [UIAlertAction actionWithTitle:confirmTitle style:UIAlertActionStyleDefault
                                                        handler:^(UIAlertAction *action) {
            if (onConfirm) {
                onConfirm();
            }
        }];
        [alert addAction:cancel];
        [alert addAction:confirm];
        alert.preferredAction = cancel;
        [presenter presentViewController:alert animated:YES completion:nil];
    });
}

#pragma mark - Outgoing Call Confirmation

static void WTConfirmOutgoingCall(id experience, SEL selector, id recipient, BOOL video, int source) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.callConfirmation) {
        WTOriginalOutgoingCall(experience, selector, recipient, video, source);
        return;
    }
    NSString *title = video ? @"Start a video call?" : @"Start a voice call?";
    WTPresentConfirmationAlert(title, @"Call", ^{
        WTOriginalOutgoingCall(experience, selector, recipient, video, source);
    });
}

static void WTConfirmScheduleOutgoingCall(id experience, SEL selector, id recipient, BOOL video, int source, BOOL siriInitiated) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.callConfirmation) {
        WTOriginalScheduleOutgoingCall(experience, selector, recipient, video, source, siriInitiated);
        return;
    }
    NSString *title = video ? @"Start a video call?" : @"Start a voice call?";
    WTPresentConfirmationAlert(title, @"Call", ^{
        WTOriginalScheduleOutgoingCall(experience, selector, recipient, video, source, siriInitiated);
    });
}

#pragma mark - Sticker Send Confirmation

static void WTConfirmSendSticker(id sender, SEL selector, id sticker, id attachments, int origin, id chatSessions, id fromVC, id beforeSendCallback, id completion) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.stickerConfirmation) {
        WTOriginalSendSticker(sender, selector, sticker, attachments, origin, chatSessions, fromVC, beforeSendCallback, completion);
        return;
    }
    WTPresentConfirmationAlert(@"Send this sticker?", @"Send", ^{
        WTOriginalSendSticker(sender, selector, sticker, attachments, origin, chatSessions, fromVC, beforeSendCallback, completion);
    });
}

static void WTConfirmSendStickerPremium(id sender, SEL selector, id sticker, id attachments, int origin, id chatSessions, id fromVC, BOOL isPremium, id beforeSendCallback, id completion) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.stickerConfirmation) {
        WTOriginalSendStickerPremium(sender, selector, sticker, attachments, origin, chatSessions, fromVC, isPremium, beforeSendCallback, completion);
        return;
    }
    WTPresentConfirmationAlert(@"Send this sticker?", @"Send", ^{
        WTOriginalSendStickerPremium(sender, selector, sticker, attachments, origin, chatSessions, fromVC, isPremium, beforeSendCallback, completion);
    });
}

@implementation WTConfirmationHooks

+ (void)installHooks {
    Method method = NULL;

    // 1. Outgoing Calls on WACallingExperience (WhatsApp Mac 26.46.74 build 1123374436, arm64)
    Class experience = objc_getClass("WACallingExperience");
    if (!WTOriginalOutgoingCall &&
        WTConfirmMethodOwned(experience,
                             sel_registerName("makeOutgoingCallToJIDIfPossible:video:callUISource:"),
                             "v32@0:8@16B24i28", &method)) {
        WTOriginalOutgoingCall = (WTOutgoingCallIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTConfirmOutgoingCall);
        WTLOG("Installed confirmation for desktop outgoing call path.");
    }

    if (!WTOriginalScheduleOutgoingCall &&
        WTConfirmMethodOwned(experience,
                             sel_registerName("scheduleOutgoingCallToJIDOnConnect:video:callUISource:isSiriInitiated:"),
                             "v36@0:8@16B24i28B32", &method)) {
        WTOriginalScheduleOutgoingCall = (WTScheduleOutgoingCallIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTConfirmScheduleOutgoingCall);
        WTLOG("Installed confirmation for scheduled outgoing call path.");
    }

    // 2. Sticker Send Confirmation on WAMessageSender (WhatsApp Mac 26.46.74 build 1123374436, arm64)
    Class messageSender = objc_getClass("WAMessageSender");
    if (!WTOriginalSendSticker &&
        WTConfirmMethodOwned(messageSender,
                             sel_registerName("sendMessageWithSticker:attachments:messageOrigin:inChatSessions:fromViewController:beforeSendCallback:completion:"),
                             "v68@0:8@16@24i32@36@44@?52@?60", &method)) {
        WTOriginalSendSticker = (WTSendStickerIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTConfirmSendSticker);
        WTLOG("Installed sticker confirmation hook on WAMessageSender.");
    }

    if (!WTOriginalSendStickerPremium &&
        WTConfirmMethodOwned(messageSender,
                             sel_registerName("sendMessageWithSticker:attachments:messageOrigin:inChatSessions:fromViewController:isPremiumMessage:beforeSendCallback:completion:"),
                             "v72@0:8@16@24i32@36@44B52@?56@?64", &method)) {
        WTOriginalSendStickerPremium = (WTSendStickerPremiumIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTConfirmSendStickerPremium);
        WTLOG("Installed premium sticker confirmation hook on WAMessageSender.");
    }
}

+ (BOOL)isAvailable {
    return WTOriginalOutgoingCall != NULL;
}

+ (BOOL)isStickerConfirmationAvailable {
    return WTOriginalSendSticker != NULL || WTOriginalSendStickerPremium != NULL;
}

@end
