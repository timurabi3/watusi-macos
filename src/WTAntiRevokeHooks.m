#import "WTAntiRevokeHooks.h"
#import "WTSwizzle.h"
#import "WTManager.h"
#import "WTAutomationEngine.h"
#import "../include/Watusi.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <string.h>

static const NSInteger kWTRevokedBadgeTag = 0x57545256;
static const NSInteger kWTEditedBadgeTag = 0x57544544;
static const NSInteger kWTEphemeralBadgeTag = 0x57544550;

static char kWTBadgeRevokedDateAssocKey;
static char kWTBadgeEditedMessageIDAssocKey;
static char kWTBadgeEphemeralDateAssocKey;

typedef void (*WTRevokeIncomingMessageIMP)(id self, SEL _cmd, id message, id triggeredByID, id onDate, BOOL outOfOrder, id revokedByAdminJID, id deferAction);
typedef void (*WTAttachMessageEditIMP)(id self, SEL _cmd, id editObj, id stanzaID, id creationDate, BOOL hasExistingTx, id targetMessage);
typedef void (*WTDeleteExpiredEphemeralIMP)(id self, SEL _cmd, id messages, BOOL forcedUIRefresh, void (^completion)(void));
typedef void (*WTDeleteExpiredByIDIMP)(id self, SEL _cmd, id messageID);
typedef void (*WTScheduleRemoveExpiredIMP)(id self, SEL _cmd);
typedef void (*WTRevokeIncomingStatusIMP)(id self, SEL _cmd, id status, id senderJID);
typedef void (*WTRevokeIncomingWAStatusMsgIMP)(id self, SEL _cmd, id statusMsg, id senderJID, BOOL isFromMe, id userContext);
typedef BOOL (*WTCanBeRevokedIMP)(id self, SEL _cmd);
typedef void (*WTSetCellDataIMP)(id self, SEL _cmd, id cellData, id bindingProps, BOOL alwaysHighlighted, id highlightedWords);

static WTRevokeIncomingMessageIMP WTOrigRevokeIncomingMessage = NULL;
static WTAttachMessageEditIMP WTOrigAttachMessageEdit = NULL;
static WTDeleteExpiredEphemeralIMP WTOrigDeleteExpiredEphemeral = NULL;
static WTDeleteExpiredByIDIMP WTOrigDeleteExpiredByID = NULL;
static WTDeleteExpiredByIDIMP WTOrigClearAndDeleteExpiredByID = NULL;
static WTScheduleRemoveExpiredIMP WTOrigScheduleRemoveExpired = NULL;
static WTRevokeIncomingStatusIMP WTOrigRevokeIncomingStatus = NULL;
static WTRevokeIncomingWAStatusMsgIMP WTOrigRevokeIncomingWAStatusMsg = NULL;
static WTCanBeRevokedIMP WTOrigCanBeRevoked = NULL;
static WTSetCellDataIMP WTOrigContainerSetCellData = NULL;
static WTSetCellDataIMP WTOrigHostingSetCellData = NULL;
static BOOL WTVisualBadgeHooked = NO;

static BOOL WTMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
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

static NSString *WTExtractMessageID(id message) {
    if (!message) return nil;
    if ([message isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)message;
        return s.length > 0 ? s : nil;
    }
    SEL candidates[] = { sel_registerName("stanzaID"), sel_registerName("messageID"), sel_registerName("uniqueKey"), sel_registerName("uuid") };
    for (size_t i = 0; i < 4; i++) {
        if ([message respondsToSelector:candidates[i]]) {
            id val = ((id (*)(id, SEL))objc_msgSend)(message, candidates[i]);
            if ([val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0) {
                return (NSString *)val;
            }
        }
    }
    return nil;
}

@interface NSObject (WTAntiRevokeCellCategory)
- (void)wt_bubbleCellLayoutSubviews;
- (void)wt_bubbleCellPrepareForReuse;
- (void)wt_updateRevokedBadge;
@end

static void WTWalkAndRefreshRevokedCells(UIView *view) {
    if (!view) return;
    Class bubbleCellClass = objc_getClass("WAMessageBubbleTableViewCell");
    if (bubbleCellClass && [view isKindOfClass:bubbleCellClass]) {
        [view wt_updateRevokedBadge];
        return;
    }
    for (UIView *subview in view.subviews) {
        WTWalkAndRefreshRevokedCells(subview);
    }
}

static void WTRefreshVisibleRevokedCellsOnMainQueue(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            for (UIWindow *window in windowScene.windows) {
                WTWalkAndRefreshRevokedCells(window);
            }
        }
    });
}

#pragma mark - Storage & Anti-Revoke Trampolines

static void WTHookRevokeIncomingMessage(id self, SEL _cmd, id message, id triggeredByID, id onDate, BOOL outOfOrder, id revokedByAdminJID, id deferAction) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.antiRevokeMessages && message) {
        NSDate *revokedDate = [onDate isKindOfClass:[NSDate class]] ? (NSDate *)onDate : [NSDate date];
        objc_setAssociatedObject(message, kWTMessageRevokedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(message, kWTMessageRevokedDateKey, revokedDate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        NSString *msgID = WTExtractMessageID(message);
        if (msgID.length > 0) {
            [mgr recordDeletedMessageID:msgID
                                chatJID:WTExtractJIDString(message)
                                 sender:WTExtractMessageSenderName(message)
                                   text:WTExtractMessageText(message)
                                 onDate:revokedDate];
        }
        WTLOG("Anti-Revoke: preserved incoming revoked message (id=%{public}@).", msgID ?: @"<unknown>");
        WTRefreshVisibleRevokedCellsOnMainQueue();
        return;
    }
    WTOrigRevokeIncomingMessage(self, _cmd, message, triggeredByID, onDate, outOfOrder, revokedByAdminJID, deferAction);
}

static void WTHookAttachMessageEdit(id self, SEL _cmd, id editObj, id stanzaID, id creationDate, BOOL hasExistingTx, id targetMessage) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.keepEditedMessagesHistory && targetMessage) {
        NSString *previousText = WTExtractMessageText(targetMessage);
        NSString *msgID = WTExtractMessageID(targetMessage) ?: ([stanzaID isKindOfClass:[NSString class]] ? (NSString *)stanzaID : nil);
        NSString *chatJID = WTExtractJIDString(targetMessage);
        NSString *sender = WTExtractMessageSenderName(targetMessage);

        WTOrigAttachMessageEdit(self, _cmd, editObj, stanzaID, creationDate, hasExistingTx, targetMessage);

        NSString *newText = WTExtractMessageText(targetMessage);
        NSDate *editDate = [creationDate isKindOfClass:[NSDate class]] ? (NSDate *)creationDate : [NSDate date];
        if (msgID.length > 0 && (previousText.length > 0 || newText.length > 0)) {
            [mgr recordEditedMessageID:msgID
                               chatJID:chatJID
                                sender:sender
                          previousText:previousText
                               newText:newText
                                onDate:editDate];
            WTLOG("Edit History: recorded edit for message id=%{public}@.", msgID);
            WTRefreshVisibleRevokedCellsOnMainQueue();
        }
        return;
    }
    WTOrigAttachMessageEdit(self, _cmd, editObj, stanzaID, creationDate, hasExistingTx, targetMessage);
}

static void WTHookDeleteExpiredEphemeral(id self, SEL _cmd, id messages, BOOL forcedUIRefresh, void (^completion)(void)) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.keepDisappearingMessages) {
        if ([messages conformsToProtocol:@protocol(NSFastEnumeration)]) {
            for (id msg in messages) {
                NSString *msgID = WTExtractMessageID(msg);
                if (msgID.length > 0) {
                    [mgr markMessageIDKeptEphemeral:msgID onDate:nil];
                }
            }
        }
        WTLOG("Disappearing Messages: preserved expired ephemeral batch.");
        if (completion) {
            completion();
        }
        WTRefreshVisibleRevokedCellsOnMainQueue();
        return;
    }
    WTOrigDeleteExpiredEphemeral(self, _cmd, messages, forcedUIRefresh, completion);
}

static void WTHookDeleteExpiredByID(id self, SEL _cmd, id messageID) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.keepDisappearingMessages) {
        NSString *msgID = WTExtractMessageID(messageID);
        if (msgID.length > 0) {
            [mgr markMessageIDKeptEphemeral:msgID onDate:nil];
        }
        WTRefreshVisibleRevokedCellsOnMainQueue();
        return;
    }
    WTOrigDeleteExpiredByID(self, _cmd, messageID);
}

static void WTHookClearAndDeleteExpiredByID(id self, SEL _cmd, id messageID) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.keepDisappearingMessages) {
        NSString *msgID = WTExtractMessageID(messageID);
        if (msgID.length > 0) {
            [mgr markMessageIDKeptEphemeral:msgID onDate:nil];
        }
        WTRefreshVisibleRevokedCellsOnMainQueue();
        return;
    }
    WTOrigClearAndDeleteExpiredByID(self, _cmd, messageID);
}

static void WTHookScheduleRemoveExpired(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.keepDisappearingMessages) {
        WTLOG("Disappearing Messages: suppressed scheduled ephemeral purge.");
        return;
    }
    WTOrigScheduleRemoveExpired(self, _cmd);
}

static void WTHookRevokeIncomingStatus(id self, SEL _cmd, id status, id senderJID) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.antiRevokeStatuses) {
        NSString *sid = WTExtractMessageID(status) ?: @"status";
        [mgr recordRevokedStatusID:sid senderJID:WTExtractJIDString(senderJID) onDate:nil];
        WTLOG("Anti-Revoke Status: preserved revoked status (id=%{public}@).", sid);
        return;
    }
    WTOrigRevokeIncomingStatus(self, _cmd, status, senderJID);
}

static void WTHookRevokeIncomingWAStatusMsg(id self, SEL _cmd, id statusMsg, id senderJID, BOOL isFromMe, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && !isFromMe && mgr.antiRevokeStatuses) {
        NSString *sid = WTExtractMessageID(statusMsg) ?: @"status";
        [mgr recordRevokedStatusID:sid senderJID:WTExtractJIDString(senderJID) onDate:nil];
        WTLOG("Anti-Revoke Status: preserved incoming WAStatus revoke (id=%{public}@).", sid);
        return;
    }
    WTOrigRevokeIncomingWAStatusMsg(self, _cmd, statusMsg, senderJID, isFromMe, userContext);
}

static BOOL WTHookCanBeRevoked(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.bypassRevokeTimeLimit) {
        if ([self respondsToSelector:sel_registerName("isFromMe")]) {
            BOOL fromMe = ((BOOL (*)(id, SEL))objc_msgSend)(self, sel_registerName("isFromMe"));
            if (fromMe) {
                return YES;
            }
        }
    }
    return WTOrigCanBeRevoked(self, _cmd);
}

static void WTRefreshEnclosingBubbleCell(id containerSelf) {
    if (![containerSelf isKindOfClass:UIView.class]) return;
    UIView *view = (UIView *)containerSelf;

    id parentCell = nil;
    SEL parentSel = sel_registerName("parentTableViewCell");
    if ([containerSelf respondsToSelector:parentSel]) {
        parentCell = ((id (*)(id, SEL))objc_msgSend)(containerSelf, parentSel);
    }
    Class bubbleCellClass = objc_getClass("WAMessageBubbleTableViewCell");
    if (!parentCell) {
        for (UIView *cursor = view.superview; cursor; cursor = cursor.superview) {
            if ((bubbleCellClass && [cursor isKindOfClass:bubbleCellClass]) ||
                [cursor isKindOfClass:UITableViewCell.class]) {
                parentCell = cursor;
                break;
            }
        }
    }
    if (parentCell && (!bubbleCellClass || [parentCell isKindOfClass:bubbleCellClass])) {
        [parentCell wt_updateRevokedBadge];
    }
}

static void WTHookContainerSetCellData(id self, SEL _cmd, id cellData, id bindingProps, BOOL alwaysHighlighted, id highlightedWords) {
    WTOrigContainerSetCellData(self, _cmd, cellData, bindingProps, alwaysHighlighted, highlightedWords);
    WTRefreshEnclosingBubbleCell(self);
}

static void WTHookHostingSetCellData(id self, SEL _cmd, id cellData, id bindingProps, BOOL alwaysHighlighted, id highlightedWords) {
    WTOrigHostingSetCellData(self, _cmd, cellData, bindingProps, alwaysHighlighted, highlightedWords);
    WTRefreshEnclosingBubbleCell(self);
}

#pragma mark - Badge Tap Handlers

@interface WTAntiRevokeBadgeHelper : NSObject
+ (void)didTapBadge:(UIButton *)sender;
+ (void)didTapEditedBadge:(UIButton *)sender;
+ (void)didTapEphemeralBadge:(UIButton *)sender;
@end

@implementation WTAntiRevokeBadgeHelper

+ (UIViewController *)topPresenter {
    UIViewController *presenter = WTKeyWindow().rootViewController;
    while (presenter.presentedViewController) {
        presenter = presenter.presentedViewController;
    }
    if (!presenter.viewIfLoaded.window || presenter.isBeingDismissed ||
        [presenter isKindOfClass:UIAlertController.class]) {
        return nil;
    }
    return presenter;
}

+ (void)didTapBadge:(UIButton *)sender {
    NSDate *revokedDate = objc_getAssociatedObject(sender, &kWTBadgeRevokedDateAssocKey);
    static NSDateFormatter *timeFormatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        timeFormatter = [[NSDateFormatter alloc] init];
        timeFormatter.dateFormat = @"HH:mm";
    });

    NSString *msgText = @"This message was deleted by the sender.";
    if ([revokedDate isKindOfClass:NSDate.class]) {
        msgText = [NSString stringWithFormat:@"This message was deleted by the sender at %@.",
                   [timeFormatter stringFromDate:revokedDate]];
    }

    UIViewController *presenter = [self topPresenter];
    if (!presenter) return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Message Deleted"
                                                                   message:msgText
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

+ (void)didTapEditedBadge:(UIButton *)sender {
    NSString *msgID = objc_getAssociatedObject(sender, &kWTBadgeEditedMessageIDAssocKey);
    NSArray<NSDictionary *> *versions = [[WTManager sharedManager] editHistoryForMessageID:msgID];
    UIViewController *presenter = [self topPresenter];
    if (!presenter || versions.count == 0) return;

    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"HH:mm:ss";
    NSMutableString *body = [NSMutableString string];
    for (NSUInteger i = 0; i < versions.count; i++) {
        NSDictionary *v = versions[i];
        NSString *ts = [v[@"date"] isKindOfClass:NSDate.class] ? [fmt stringFromDate:v[@"date"]] : @"";
        [body appendFormat:@"%lu. [%@] %@\n", (unsigned long)(i + 1), ts, v[@"text"] ?: @""];
    }

    NSString *originalText = versions.firstObject[@"text"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Edit History"
                                                                   message:body
                                                            preferredStyle:UIAlertControllerStyleAlert];
    if ([originalText isKindOfClass:NSString.class] && originalText.length > 0) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Copy Original"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            UIPasteboard.generalPasteboard.string = originalText;
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

+ (void)didTapEphemeralBadge:(UIButton *)sender {
    NSDate *keptDate = objc_getAssociatedObject(sender, &kWTBadgeEphemeralDateAssocKey);
    NSString *msgText = @"This disappearing message expired and was preserved locally by Watusi.";
    if ([keptDate isKindOfClass:NSDate.class]) {
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"MMM d, HH:mm";
        msgText = [NSString stringWithFormat:@"Expired disappearing message kept locally on %@.",
                   [fmt stringFromDate:keptDate]];
    }
    UIViewController *presenter = [self topPresenter];
    if (!presenter) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Disappearing Message Kept"
                                                                   message:msgText
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

@end

static UIView *WTFindBubbleContainerInView(UIView *view, NSUInteger depth) {
    if (!view || depth > 6) return nil;
    Class hostingCls = objc_getClass("WAMessageContainerHostingView");
    Class containerCls = objc_getClass("WAMessageContainerView");
    if ((hostingCls && [view isKindOfClass:hostingCls]) ||
        (containerCls && [view isKindOfClass:containerCls])) {
        return view;
    }
    for (UIView *sub in view.subviews) {
        UIView *found = WTFindBubbleContainerInView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static BOOL WTCheckMessageRevoked(id msg, NSDate **outDate) {
    if (!msg) return NO;
    BOOL revoked = [objc_getAssociatedObject(msg, kWTMessageRevokedKey) boolValue];
    NSDate *date = objc_getAssociatedObject(msg, kWTMessageRevokedDateKey);
    if (!revoked) {
        NSString *msgID = WTExtractMessageID(msg);
        if (msgID.length > 0) {
            date = [[WTManager sharedManager] revokedDateForMessageID:msgID];
            revoked = (date != nil);
        }
    }
    if (outDate) *outDate = date;
    return revoked;
}

static UIButton *WTEnsureCircleBadgeButton(UIView *contentView, NSInteger tag, NSString *symbolName, UIColor *lightBg, UIColor *darkBg, NSString *a11yLabel, NSString *a11yID, CGFloat diameter, SEL action) {
    UIView *existing = [contentView viewWithTag:tag];
    UIButton *badge = [existing isKindOfClass:UIButton.class] ? (UIButton *)existing : nil;
    if (!badge) {
        badge = [UIButton buttonWithType:UIButtonTypeCustom];
        badge.tag = tag;
        badge.accessibilityLabel = a11yLabel;
        badge.accessibilityIdentifier = a11yID;
        badge.layer.cornerRadius = diameter * 0.5;
        badge.clipsToBounds = YES;
        badge.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *trait) {
            return trait.userInterfaceStyle == UIUserInterfaceStyleDark ? darkBg : lightBg;
        }];
        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:(diameter * 0.46)
                                                                                           weight:UIImageSymbolWeightBold];
        UIImage *img = [[UIImage systemImageNamed:symbolName withConfiguration:symCfg]
                        imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        [badge setImage:img forState:UIControlStateNormal];
        badge.tintColor = UIColor.whiteColor;
        [badge addTarget:WTAntiRevokeBadgeHelper.class action:action forControlEvents:UIControlEventTouchUpInside];
        [contentView addSubview:badge];
    }
    return badge;
}

@implementation NSObject (WTAntiRevokeCellCategory)

- (void)wt_bubbleCellLayoutSubviews {
    [self wt_bubbleCellLayoutSubviews];
    [self wt_updateRevokedBadge];
}

- (void)wt_bubbleCellPrepareForReuse {
    [self wt_bubbleCellPrepareForReuse];
    if ([self isKindOfClass:UITableViewCell.class]) {
        UIView *cv = ((UITableViewCell *)self).contentView;
        [cv viewWithTag:kWTRevokedBadgeTag].hidden = YES;
        [cv viewWithTag:kWTEditedBadgeTag].hidden = YES;
        [cv viewWithTag:kWTEphemeralBadgeTag].hidden = YES;
    }
}

- (void)wt_updateRevokedBadge {
    if (![self isKindOfClass:UITableViewCell.class]) {
        return;
    }
    UITableViewCell *cell = (UITableViewCell *)self;
    UIView *contentView = cell.contentView;
    UIView *existingRevoked = [contentView viewWithTag:kWTRevokedBadgeTag];
    UIView *existingEdited = [contentView viewWithTag:kWTEditedBadgeTag];
    UIView *existingEphemeral = [contentView viewWithTag:kWTEphemeralBadgeTag];

    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || mgr.hideWatusiIndicators) {
        existingRevoked.hidden = YES;
        existingEdited.hidden = YES;
        existingEphemeral.hidden = YES;
        return;
    }

    UIView *containerView = nil;
    SEL containerSel = sel_registerName("containerView");
    if ([self respondsToSelector:containerSel]) {
        id candidate = ((id (*)(id, SEL))objc_msgSend)(self, containerSel);
        if ([candidate isKindOfClass:UIView.class]) {
            containerView = (UIView *)candidate;
        }
    }
    if (!containerView) {
        containerView = WTFindBubbleContainerInView(contentView, 0) ?: WTFindBubbleContainerInView(cell, 0);
    }

    id cellData = nil;
    SEL cellDataSel = sel_registerName("cellData");
    if ([self respondsToSelector:cellDataSel]) {
        cellData = ((id (*)(id, SEL))objc_msgSend)(self, cellDataSel);
    }
    if (!cellData && containerView && [containerView respondsToSelector:cellDataSel]) {
        cellData = ((id (*)(id, SEL))objc_msgSend)(containerView, cellDataSel);
    }

    NSMutableArray *allMessages = [NSMutableArray array];
    SEL messagesSel = sel_registerName("messages");
    if (cellData && [cellData respondsToSelector:messagesSel]) {
        id msgsObj = ((id (*)(id, SEL))objc_msgSend)(cellData, messagesSel);
        if ([msgsObj isKindOfClass:NSArray.class]) {
            [allMessages addObjectsFromArray:(NSArray *)msgsObj];
        }
    }
    if (allMessages.count == 0) {
        SEL focusedSel = sel_registerName("focusedMessage");
        if ([self respondsToSelector:focusedSel]) {
            id focused = ((id (*)(id, SEL))objc_msgSend)(self, focusedSel);
            if (focused) [allMessages addObject:focused];
        }
    }

    id revokedMsg = nil;
    NSDate *revokedDate = nil;
    NSString *editedMsgID = nil;
    id editedMsg = nil;
    id ephemeralMsg = nil;
    NSDate *ephemeralDate = nil;

    for (id msg in allMessages) {
        if (!revokedMsg && WTCheckMessageRevoked(msg, &revokedDate)) {
            revokedMsg = msg;
        }
        NSString *mid = WTExtractMessageID(msg);
        if (mid.length > 0) {
            if (!editedMsg && mgr.keepEditedMessagesHistory && [mgr isMessageIDEdited:mid]) {
                editedMsg = msg;
                editedMsgID = mid;
            }
            if (!ephemeralMsg && mgr.keepDisappearingMessages && [mgr isMessageIDKeptEphemeral:mid]) {
                ephemeralMsg = msg;
                ephemeralDate = [mgr keptEphemeralDateForMessageID:mid];
            }
        }
    }

    if (!revokedMsg && !editedMsg && !ephemeralMsg) {
        existingRevoked.hidden = YES;
        existingEdited.hidden = YES;
        existingEphemeral.hidden = YES;
        return;
    }

    UIView *bubbleView = containerView;
    SEL bgBubbleSel = sel_registerName("backgroundBubbleView");
    if (containerView && [containerView respondsToSelector:bgBubbleSel]) {
        id bg = ((id (*)(id, SEL))objc_msgSend)(containerView, bgBubbleSel);
        if ([bg isKindOfClass:UIView.class]) {
            UIView *bgView = (UIView *)bg;
            if (!CGRectIsEmpty(bgView.bounds) &&
                bgView.bounds.size.width > 1.0 &&
                bgView.bounds.size.height > 1.0) {
                bubbleView = bgView;
            }
        }
    }
    if (!bubbleView) {
        existingRevoked.hidden = YES;
        existingEdited.hidden = YES;
        existingEphemeral.hidden = YES;
        return;
    }

    CGRect bubbleRect = [contentView convertRect:bubbleView.bounds fromView:bubbleView];
    if (CGRectIsEmpty(bubbleRect) || bubbleRect.size.width < 2.0) {
        existingRevoked.hidden = YES;
        existingEdited.hidden = YES;
        existingEphemeral.hidden = YES;
        return;
    }

    id refMsg = revokedMsg ?: (editedMsg ?: ephemeralMsg);
    BOOL isOutgoing = CGRectGetMidX(bubbleRect) > CGRectGetMidX(contentView.bounds);
    SEL fromMeSel = sel_registerName("isFromMe");
    if ([refMsg respondsToSelector:fromMeSel]) {
        isOutgoing = ((BOOL (*)(id, SEL))objc_msgSend)(refMsg, fromMeSel);
    }

    // Track horizontal offset from bubble edge so multiple badges never collide.
    CGFloat offsetFromEdge = 8.0;

    if (revokedMsg) {
        const CGFloat diameter = 28.0;
        UIButton *badge = WTEnsureCircleBadgeButton(
            contentView, kWTRevokedBadgeTag, @"xmark",
            [UIColor colorWithWhite:0.74 alpha:0.90],
            [UIColor colorWithWhite:0.48 alpha:0.88],
            @"Deleted message", @"WTRevokedMessageBadge", diameter, @selector(didTapBadge:)
        );
        CGFloat badgeY = round(CGRectGetMidY(bubbleRect) - diameter * 0.5);
        CGFloat badgeX = isOutgoing
            ? round(CGRectGetMinX(bubbleRect) - offsetFromEdge - diameter)
            : round(CGRectGetMaxX(bubbleRect) + offsetFromEdge);
        CGRect badgeFrame = CGRectMake(badgeX, badgeY, diameter, diameter);

        SEL quickActionSel = sel_registerName("quickActionView");
        if ([self respondsToSelector:quickActionSel]) {
            id qaObj = ((id (*)(id, SEL))objc_msgSend)(self, quickActionSel);
            if ([qaObj isKindOfClass:UIView.class]) {
                UIView *qa = (UIView *)qaObj;
                if (!qa.hidden && qa.alpha > 0.05 && !CGRectIsEmpty(qa.frame)) {
                    CGRect qaRect = [contentView convertRect:qa.bounds fromView:qa];
                    if (CGRectIntersectsRect(badgeFrame, qaRect)) {
                        badgeX = isOutgoing
                            ? round(CGRectGetMinX(qaRect) - 6.0 - diameter)
                            : round(CGRectGetMaxX(qaRect) + 6.0);
                    }
                }
            }
        }
        CGFloat maxX = MAX(4.0, CGRectGetWidth(contentView.bounds) - diameter - 4.0);
        badgeX = MIN(MAX(4.0, badgeX), maxX);
        badge.frame = CGRectMake(badgeX, MAX(0.0, badgeY), diameter, diameter);
        badge.hidden = NO;
        objc_setAssociatedObject(badge, &kWTBadgeRevokedDateAssocKey, revokedDate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [contentView bringSubviewToFront:badge];
        offsetFromEdge += diameter + 4.0;
    } else {
        existingRevoked.hidden = YES;
    }

    if (editedMsg && editedMsgID.length > 0) {
        const CGFloat diameter = 24.0;
        UIButton *badge = WTEnsureCircleBadgeButton(
            contentView, kWTEditedBadgeTag, @"clock.arrow.circlepath",
            [UIColor colorWithRed:0.18 green:0.50 blue:0.86 alpha:0.90],
            [UIColor colorWithRed:0.25 green:0.58 blue:0.95 alpha:0.88],
            @"Edited message history", @"WTEditedMessageBadge", diameter, @selector(didTapEditedBadge:)
        );
        CGFloat badgeY = round(CGRectGetMidY(bubbleRect) - diameter * 0.5);
        CGFloat badgeX = isOutgoing
            ? round(CGRectGetMinX(bubbleRect) - offsetFromEdge - diameter)
            : round(CGRectGetMaxX(bubbleRect) + offsetFromEdge);
        CGFloat maxX = MAX(4.0, CGRectGetWidth(contentView.bounds) - diameter - 4.0);
        badgeX = MIN(MAX(4.0, badgeX), maxX);
        badge.frame = CGRectMake(badgeX, MAX(0.0, badgeY), diameter, diameter);
        badge.hidden = NO;
        objc_setAssociatedObject(badge, &kWTBadgeEditedMessageIDAssocKey, editedMsgID, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [contentView bringSubviewToFront:badge];
        offsetFromEdge += diameter + 4.0;
    } else {
        existingEdited.hidden = YES;
    }

    if (ephemeralMsg) {
        const CGFloat diameter = 24.0;
        UIButton *badge = WTEnsureCircleBadgeButton(
            contentView, kWTEphemeralBadgeTag, @"timer",
            [UIColor colorWithRed:0.55 green:0.35 blue:0.85 alpha:0.90],
            [UIColor colorWithRed:0.65 green:0.45 blue:0.95 alpha:0.88],
            @"Preserved disappearing message", @"WTEphemeralMessageBadge", diameter, @selector(didTapEphemeralBadge:)
        );
        CGFloat badgeY = round(CGRectGetMidY(bubbleRect) - diameter * 0.5);
        CGFloat badgeX = isOutgoing
            ? round(CGRectGetMinX(bubbleRect) - offsetFromEdge - diameter)
            : round(CGRectGetMaxX(bubbleRect) + offsetFromEdge);
        CGFloat maxX = MAX(4.0, CGRectGetWidth(contentView.bounds) - diameter - 4.0);
        badgeX = MIN(MAX(4.0, badgeX), maxX);
        badge.frame = CGRectMake(badgeX, MAX(0.0, badgeY), diameter, diameter);
        badge.hidden = NO;
        objc_setAssociatedObject(badge, &kWTBadgeEphemeralDateAssocKey, ephemeralDate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [contentView bringSubviewToFront:badge];
    } else {
        existingEphemeral.hidden = YES;
    }
}

@end

@implementation WTAntiRevokeHooks

+ (void)installHooks {
    Method method = NULL;

    Class chatStorage = objc_getClass("WAChatStorage");
    if (!WTOrigRevokeIncomingMessage &&
        WTMethodOwned(chatStorage,
                      sel_registerName("revokeIncomingMessage:triggeredByMessageWithID:onDate:outOfOrder:revokedByAdminUserJID:deferAction:"),
                      "v60@0:8@16@24@32B40@44@?52", &method)) {
        WTOrigRevokeIncomingMessage = (WTRevokeIncomingMessageIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookRevokeIncomingMessage);
        WTLOG("Installed Anti-Revoke hook on WAChatStorage.");
    }

    if (!WTOrigAttachMessageEdit &&
        WTMethodOwned(chatStorage,
                      sel_registerName("attachMessageEdit:stanzaID:creationDate:hasExistingChatSessionTransaction:targetMessage:"),
                      "v52@0:8@16@24@32B40@44", &method)) {
        WTOrigAttachMessageEdit = (WTAttachMessageEditIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookAttachMessageEdit);
        WTLOG("Installed Edit History hook on WAChatStorage.");
    }

    if (!WTOrigDeleteExpiredEphemeral &&
        WTMethodOwned(chatStorage,
                      sel_registerName("deleteExpiredEphemeralMessages:forcedUIRefresh:completion:"),
                      "v36@0:8@16B24@?28", &method)) {
        WTOrigDeleteExpiredEphemeral = (WTDeleteExpiredEphemeralIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookDeleteExpiredEphemeral);
        WTLOG("Installed Keep Disappearing Messages hook on WAChatStorage.");
    }

    if (!WTOrigDeleteExpiredByID &&
        WTMethodOwned(chatStorage,
                      sel_registerName("deleteExpiredEphemeralMessageInBackgroundWithMessageID:"),
                      "v24@0:8@16", &method)) {
        WTOrigDeleteExpiredByID = (WTDeleteExpiredByIDIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookDeleteExpiredByID);
    }

    if (!WTOrigClearAndDeleteExpiredByID &&
        WTMethodOwned(chatStorage,
                      sel_registerName("clearChatPreviewAndDeleteExpiredEphemeralMessageInBackgroundWithMessageID:"),
                      "v24@0:8@16", &method)) {
        WTOrigClearAndDeleteExpiredByID = (WTDeleteExpiredByIDIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookClearAndDeleteExpiredByID);
    }

    Class ephCtrl = objc_getClass("WAEphemeralMessagesController");
    if (!WTOrigScheduleRemoveExpired &&
        WTMethodOwned(ephCtrl,
                      sel_registerName("scheduleRemoveExpiredMessagesTask"),
                      "v16@0:8", &method)) {
        WTOrigScheduleRemoveExpired = (WTScheduleRemoveExpiredIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookScheduleRemoveExpired);
    }

    Class statusRevokeMgr = objc_getClass("WAStatusRevokeManager");
    if (!WTOrigRevokeIncomingStatus &&
        WTMethodOwned(statusRevokeMgr,
                      sel_registerName("revokeIncomingStatus:senderJID:"),
                      "v32@0:8@16@24", &method)) {
        WTOrigRevokeIncomingStatus = (WTRevokeIncomingStatusIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookRevokeIncomingStatus);
        WTLOG("Installed Keep Deleted Statuses hook on WAStatusRevokeManager.");
    }

    Class payloadRevoke = objc_getClass("WADecryptedMessagePayloadMessageProcessorRevoke");
    if (!WTOrigRevokeIncomingWAStatusMsg &&
        WTMethodOwned(payloadRevoke,
                      sel_registerName("revokeIncomingWAStatusMessage:senderJID:isFromMe:userContext:"),
                      "v44@0:8@16@24B32@36", &method)) {
        WTOrigRevokeIncomingWAStatusMsg = (WTRevokeIncomingWAStatusMsgIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookRevokeIncomingWAStatusMsg);
    }

    Class waMessage = objc_getClass("WAMessage");
    if (!WTOrigCanBeRevoked &&
        WTMethodOwned(waMessage, sel_registerName("canBeRevoked"), "B16@0:8", &method)) {
        WTOrigCanBeRevoked = (WTCanBeRevokedIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCanBeRevoked);
        WTLOG("Installed Bypass Revoke Time Limit hook on WAMessage.");
    }

    Class bubbleCell = objc_getClass("WAMessageBubbleTableViewCell");
    if (!WTVisualBadgeHooked && bubbleCell) {
        BOOL layoutOK = WTCanSwizzleInstanceMethod(bubbleCell, @selector(layoutSubviews), @selector(wt_bubbleCellLayoutSubviews)) &&
                        WTSwizzleInstanceMethod(bubbleCell, @selector(layoutSubviews), @selector(wt_bubbleCellLayoutSubviews));
        BOOL reuseOK = YES;
        if (WTCanSwizzleInstanceMethod(bubbleCell, @selector(prepareForReuse), @selector(wt_bubbleCellPrepareForReuse))) {
            reuseOK = WTSwizzleInstanceMethod(bubbleCell, @selector(prepareForReuse), @selector(wt_bubbleCellPrepareForReuse));
        }
        if (layoutOK && reuseOK) {
            WTVisualBadgeHooked = YES;
            WTLOG("Installed visual revoked/edited/ephemeral badge hooks on WAMessageBubbleTableViewCell.");
        }
    }

    SEL setCellDataSel = sel_registerName("setCellData:bindingProps:alwaysHighlighted:highlightedWords:");
    Class containerCls = objc_getClass("WAMessageContainerView");
    if (!WTOrigContainerSetCellData &&
        WTMethodOwned(containerCls, setCellDataSel, "v44@0:8@16@24B32@36", &method)) {
        WTOrigContainerSetCellData = (WTSetCellDataIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookContainerSetCellData);
    }

    Class hostingCls = objc_getClass("WAMessageContainerHostingView");
    if (!WTOrigHostingSetCellData &&
        WTMethodOwned(hostingCls, setCellDataSel, "v44@0:8@16@24B32@36", &method)) {
        WTOrigHostingSetCellData = (WTSetCellDataIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookHostingSetCellData);
    }
}

+ (BOOL)isAvailable {
    return WTOrigRevokeIncomingMessage != NULL;
}

+ (BOOL)isVisualBadgeAvailable {
    return WTVisualBadgeHooked;
}

+ (BOOL)isStatusAntiRevokeAvailable {
    return WTOrigRevokeIncomingStatus != NULL || WTOrigRevokeIncomingWAStatusMsg != NULL;
}

+ (BOOL)isEditHistoryAvailable {
    return WTOrigAttachMessageEdit != NULL;
}

+ (BOOL)isKeepDisappearingAvailable {
    return WTOrigDeleteExpiredEphemeral != NULL || WTOrigScheduleRemoveExpired != NULL;
}

+ (BOOL)isBypassRevokeLimitAvailable {
    return WTOrigCanBeRevoked != NULL;
}

+ (NSInteger)revokedBadgeTag {
    return kWTRevokedBadgeTag;
}

+ (NSInteger)editedBadgeTag {
    return kWTEditedBadgeTag;
}

+ (NSInteger)ephemeralBadgeTag {
    return kWTEphemeralBadgeTag;
}

@end
