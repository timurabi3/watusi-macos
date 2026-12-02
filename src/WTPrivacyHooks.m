#import "WTPrivacyHooks.h"
#import "WTManager.h"
#import "WTAutomationEngine.h"
#import "../include/Watusi.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <string.h>

typedef void (*WTReallySendPresenceIMP)(id self, SEL _cmd, id nickname, NSUInteger presence);
typedef void (*WTReportChatStateIMP)(id self, SEL _cmd, NSUInteger state, id jid, BOOL needsUpdate, BOOL isMetaAIMentioned, id mentionedAgentJID);
typedef void (*WTProcessPresenceStanzaJIDIMP)(id self, SEL _cmd, id stanza, id jid);
typedef void (*WTHandleAvailablePresenceIMP)(id self, SEL _cmd, id client, id userJID);
typedef void (*WTSetIncomingChatStateIMP)(id self, SEL _cmd, NSUInteger state, id jid, id participantJID);

typedef void (*WTSendReadReceiptsIMP)(id self, SEL _cmd, NSArray *messages);
typedef void (*WTSendReadReceiptsOriginIMP)(id self, SEL _cmd, NSArray *messages, id origin);
typedef void (*WTSendPlayedReceiptsIMP)(id self, SEL _cmd, NSArray *messages);
typedef void (*WTSendViewReceiptsIMP)(id self, SEL _cmd, NSArray *messages);
typedef void (*WTSendViewReceiptsFlagIMP)(id self, SEL _cmd, NSArray *messages, BOOL isStatusReceipt);
typedef BOOL (*WTShouldSendReadReceiptIMP)(id self, SEL _cmd, id message, id userContext);
typedef void (*WTPTTPlayedReceiptIMP)(id self, SEL _cmd, id message, id userContext);
typedef void (*WTCMSendReadReceiptsIMP)(id self, SEL _cmd, id message, id chatSession, BOOL markedByUser);
typedef BOOL (*WTCMMarkChatsReadIMP)(id self, SEL _cmd, id chatSessions, BOOL read, BOOL sendReadReceipts, NSError **error);
typedef void (*WTStatusSendReceiptsIMP)(id self, SEL _cmd, NSArray *statuses);
typedef void (*WTStatusResendReceiptsIMP)(id self, SEL _cmd, id minDate, NSInteger limit);
typedef void (*WTStatusMarkViewedIMP)(id self, SEL _cmd);

typedef void (*WTSendTextMessageIMP)(id self, SEL _cmd, id text, BOOL multicast, id attachments, int origin, id chatSession, id originInfo, id distInfo, id resharePolicy, id notifInfo, id creativeInfo);
typedef void (*WTSendTextSimpleIMP)(id self, SEL _cmd, id text, id attachments, int origin, id chatSession);

typedef void (*WTXMPPVoidIMP)(id self, SEL _cmd);
typedef BOOL (*WTXMPPBoolIMP)(id self, SEL _cmd);

typedef void (*WTReportIncomingCallIMP)(id self, SEL _cmd, id callerJID, id participantJIDs, id lidMapping, id usernameMapping, NSInteger totalGroupCount, id callID, id groupJID, BOOL isVideo, BOOL isGroupCall, BOOL isCallLink, BOOL isCAPI, BOOL isCoex, BOOL forceReport, BOOL isVoiceChat);

static WTReallySendPresenceIMP WTOrigReallySendPresence = NULL;
static WTReportChatStateIMP WTOrigReportChatState = NULL;
static WTProcessPresenceStanzaJIDIMP WTOrigProcessPresenceStanzaJID = NULL;
static WTHandleAvailablePresenceIMP WTOrigHandleAvailablePresence = NULL;
static WTSetIncomingChatStateIMP WTOrigSetIncomingChatState = NULL;

static WTSendReadReceiptsIMP WTOrigSendReadReceipts = NULL;
static WTSendReadReceiptsOriginIMP WTOrigSendReadReceiptsOrigin = NULL;
static WTSendPlayedReceiptsIMP WTOrigSendPlayedReceipts = NULL;
static WTSendViewReceiptsIMP WTOrigSendViewReceipts = NULL;
static WTSendViewReceiptsFlagIMP WTOrigSendViewReceiptsFlag = NULL;
static WTShouldSendReadReceiptIMP WTOrigShouldSendReadReceipt = NULL;
static WTShouldSendReadReceiptIMP WTOrigShouldSendNonSelfReadReceipt = NULL;
static WTPTTPlayedReceiptIMP WTOrigPTTPlayedReceipt = NULL;
static WTCMSendReadReceiptsIMP WTOrigCMSendReadReceipts = NULL;
static WTCMMarkChatsReadIMP WTOrigCMMarkChatsRead = NULL;
static WTStatusSendReceiptsIMP WTOrigStatusSendReceipts = NULL;
static WTStatusResendReceiptsIMP WTOrigStatusResendReceipts = NULL;
static WTStatusMarkViewedIMP WTOrigStatusMarkViewed = NULL;

static WTSendTextMessageIMP WTOrigSendTextMessage = NULL;
static WTSendTextSimpleIMP WTOrigSendTextSimple = NULL;

static WTXMPPVoidIMP WTOrigXMPPConnect = NULL;
static WTXMPPVoidIMP WTOrigXMPPReallyConnect = NULL;
static WTXMPPBoolIMP WTOrigXMPPConnectIfPossible = NULL;
static WTXMPPBoolIMP WTOrigXMPPAllowReconnect = NULL;

static WTReportIncomingCallIMP WTOrigReportIncomingCall = NULL;

static __weak id WTActiveXMPPConnection = nil;
static BOOL WTBypassAnonymousStatusOnce = NO;

static BOOL WTMethodOwnedWithEncoding(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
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

static BOOL WTClassMethodOwnedWithEncoding(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls) return NO;
    return WTMethodOwnedWithEncoding(object_getClass((id)cls), selector, expectedEncoding, outMethod);
}

#pragma mark - Activity Toast Banner

static void WTShowOnlineActivityToast(NSString *jid, NSString *eventLabel) {
    if (![WTManager sharedManager].onlineActivityAlerts || [WTManager sharedManager].safeMode) return;
    if (jid.length == 0 || eventLabel.length == 0) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = WTKeyWindow();
        if (!win) return;

        static NSTimeInterval lastToastTime = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - lastToastTime < 1.2) return;
        lastToastTime = now;

        NSString *displayName = [[WTManager sharedManager] spoofedNameForJID:jid] ?: [jid componentsSeparatedByString:@"@"].firstObject;
        UIView *banner = [[UIView alloc] init];
        banner.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
            return t.userInterfaceStyle == UIUserInterfaceStyleDark
                ? [UIColor colorWithWhite:0.16 alpha:0.94]
                : [UIColor colorWithWhite:0.96 alpha:0.95];
        }];
        banner.layer.cornerRadius = 14.0;
        banner.layer.shadowColor = UIColor.blackColor.CGColor;
        banner.layer.shadowOpacity = 0.2;
        banner.layer.shadowRadius = 8.0;
        banner.layer.shadowOffset = CGSizeMake(0, 3);
        banner.translatesAutoresizingMaskIntoConstraints = NO;
        banner.alpha = 0.0;

        UIView *dot = [[UIView alloc] init];
        dot.backgroundColor = [UIColor systemGreenColor];
        dot.layer.cornerRadius = 4.0;
        dot.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *label = [[UILabel alloc] init];
        label.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        label.textColor = UIColor.labelColor;
        label.text = [NSString stringWithFormat:@"%@ is %@", displayName ?: jid, eventLabel];
        label.translatesAutoresizingMaskIntoConstraints = NO;

        [banner addSubview:dot];
        [banner addSubview:label];
        [win addSubview:banner];

        [NSLayoutConstraint activateConstraints:@[
            [dot.leadingAnchor constraintEqualToAnchor:banner.leadingAnchor constant:12],
            [dot.centerYAnchor constraintEqualToAnchor:banner.centerYAnchor],
            [dot.widthAnchor constraintEqualToConstant:8],
            [dot.heightAnchor constraintEqualToConstant:8],
            [label.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:8],
            [label.trailingAnchor constraintEqualToAnchor:banner.trailingAnchor constant:-14],
            [label.topAnchor constraintEqualToAnchor:banner.topAnchor constant:8],
            [label.bottomAnchor constraintEqualToAnchor:banner.bottomAnchor constant:-8],
            [banner.centerXAnchor constraintEqualToAnchor:win.centerXAnchor],
            [banner.topAnchor constraintEqualToAnchor:win.safeAreaLayoutGuide.topAnchor constant:12],
            [banner.widthAnchor constraintLessThanOrEqualToConstant:360]
        ]];

        [UIView animateWithDuration:0.22 animations:^{
            banner.alpha = 1.0;
        } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.25 animations:^{
                    banner.alpha = 0.0;
                } completion:^(BOOL done) {
                    [banner removeFromSuperview];
                }];
            });
        }];
    });
}

#pragma mark - Hook Trampolines

static void WTHookReallySendPresence(id self, SEL _cmd, id nickname, NSUInteger presence) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        if (mgr.freezeLastSeen && presence == WTPresenceStateAvailable) {
            WTLOG("Freeze Last Seen: suppressed online presence broadcast (state=%lu).", (unsigned long)presence);
            return;
        }
        if (mgr.alwaysOnline && presence == WTPresenceStateUnavailable) {
            WTLOG("Always Online: promoted Unavailable(3) -> Available(1).");
            WTOrigReallySendPresence(self, _cmd, nickname, WTPresenceStateAvailable);
            return;
        }
    }
    WTOrigReallySendPresence(self, _cmd, nickname, presence);
}

static void WTHookReportChatState(id self, SEL _cmd, NSUInteger state, id jid, BOOL needsUpdate, BOOL isMetaAIMentioned, id mentionedAgentJID) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        NSString *jidStr = WTExtractJIDString(jid);
        if (state == WTChatStateComposing) {
            if (mgr.sendReceiptsOnTyping && mgr.readReceiptPolicy == WTReceiptPolicySendOnReply && jidStr.length > 0) {
                [WTPrivacyHooks flushDeferredReceiptsForChatJID:jidStr];
            }
            if ([mgr shouldSuppressTypingForChatJID:jidStr]) {
                WTLOG("Hide Typing: suppressed composing chat state.");
                return;
            }
        }
        if (state == WTChatStateRecordingAudio && mgr.hideRecording) {
            WTLOG("Hide Recording: suppressed audio recording chat state.");
            return;
        }
    }
    WTOrigReportChatState(self, _cmd, state, jid, needsUpdate, isMetaAIMentioned, mentionedAgentJID);
}

static void WTHookProcessPresenceStanzaJID(id self, SEL _cmd, id stanza, id jid) {
    WTOrigProcessPresenceStanzaJID(self, _cmd, stanza, jid);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || (!mgr.trackOnlineActivity && !mgr.showOnlineIndicatorDot)) return;

    NSString *jidStr = WTExtractJIDString(jid);
    if (jidStr.length == 0) return;

    NSString *eventName = nil;
    if (stanza && [stanza respondsToSelector:sel_registerName("presence")]) {
        NSUInteger p = ((NSUInteger (*)(id, SEL))objc_msgSend)(stanza, sel_registerName("presence"));
        if (p == WTPresenceStateAvailable) {
            eventName = @"online";
        } else if (p == WTPresenceStateUnavailable) {
            eventName = @"offline";
        }
    }
    if (eventName) {
        [mgr recordOnlineActivityEvent:eventName forJID:jidStr onDate:nil];
        if ([eventName isEqualToString:@"online"]) {
            WTShowOnlineActivityToast(jidStr, @"online");
        }
    }
}

static void WTHookHandleAvailablePresence(id self, SEL _cmd, id client, id userJID) {
    WTOrigHandleAvailablePresence(self, _cmd, client, userJID);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || (!mgr.trackOnlineActivity && !mgr.showOnlineIndicatorDot)) return;

    NSString *jidStr = WTExtractJIDString(userJID);
    if (jidStr.length > 0) {
        [mgr recordOnlineActivityEvent:@"online" forJID:jidStr onDate:nil];
        WTShowOnlineActivityToast(jidStr, @"online");
    }
}

static void WTHookSetIncomingChatState(id self, SEL _cmd, NSUInteger state, id jid, id participantJID) {
    WTOrigSetIncomingChatState(self, _cmd, state, jid, participantJID);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.trackOnlineActivity) return;

    NSString *jidStr = WTExtractJIDString(participantJID) ?: WTExtractJIDString(jid);
    if (jidStr.length == 0) return;

    if (state == WTChatStateComposing) {
        [mgr recordOnlineActivityEvent:@"composing" forJID:jidStr onDate:nil];
        WTShowOnlineActivityToast(jidStr, @"typing…");
    } else if (state == WTChatStateRecordingAudio) {
        [mgr recordOnlineActivityEvent:@"recording" forJID:jidStr onDate:nil];
        WTShowOnlineActivityToast(jidStr, @"recording audio…");
    } else if (state == WTChatStatePaused) {
        [mgr recordOnlineActivityEvent:@"paused" forJID:jidStr onDate:nil];
    }
}

static void WTBufferMessagesForReply(id target, NSArray *messages, BOOL isPlayed, BOOL isView) {
    WTManager *mgr = [WTManager sharedManager];
    NSMutableDictionary<NSString *, NSMutableArray *> *byChat = [NSMutableDictionary dictionary];
    for (id msg in messages) {
        NSString *jid = WTExtractJIDString(msg);
        if (jid.length == 0) continue;
        NSMutableArray *bucket = byChat[jid];
        if (!bucket) {
            bucket = [NSMutableArray array];
            byChat[jid] = bucket;
        }
        [bucket addObject:msg];
    }
    for (NSString *jid in byChat) {
        WTPendingReceipt *entry = [[WTPendingReceipt alloc] init];
        entry.target = target;
        entry.payload = [byChat[jid] copy];
        entry.isPlayedReceipt = isPlayed;
        entry.isViewReceipt = isView;
        [mgr addPendingReceipt:entry forChat:jid];
    }
}

static void WTPartitionMessagesByReceiptPolicy(NSArray *messages,
                                               NSMutableArray **outForward,
                                               NSMutableArray **outDefer) {
    WTManager *mgr = [WTManager sharedManager];
    NSMutableArray *forward = [NSMutableArray array];
    NSMutableArray *defer = [NSMutableArray array];
    for (id msg in messages) {
        NSString *jid = WTExtractJIDString(msg);
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:jid];
        if (policy == WTReceiptPolicyDefault) {
            [forward addObject:msg];
        } else if (policy == WTReceiptPolicySendOnReply) {
            [defer addObject:msg];
        }
        // WTReceiptPolicyDisabled & WTReceiptPolicyManual drop automatically
    }
    if (outForward) *outForward = forward;
    if (outDefer) *outDefer = defer;
}

static void WTHookSendReadReceipts(id self, SEL _cmd, NSArray *messages) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || messages.count == 0) {
        WTOrigSendReadReceipts(self, _cmd, messages);
        return;
    }
    NSMutableArray *forward = nil, *defer = nil;
    WTPartitionMessagesByReceiptPolicy(messages, &forward, &defer);
    if (defer.count > 0) {
        WTLOG("Send-on-Reply: deferred %lu read receipt(s).", (unsigned long)defer.count);
        WTBufferMessagesForReply(self, defer, NO, NO);
    }
    if (forward.count > 0) {
        WTOrigSendReadReceipts(self, _cmd, forward);
    } else if (defer.count == 0) {
        WTLOG("Read Receipts Disabled: suppressed %lu read receipt(s).", (unsigned long)messages.count);
    }
}

static void WTHookSendReadReceiptsOrigin(id self, SEL _cmd, NSArray *messages, id origin) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || messages.count == 0) {
        WTOrigSendReadReceiptsOrigin(self, _cmd, messages, origin);
        return;
    }
    NSMutableArray *forward = nil, *defer = nil;
    WTPartitionMessagesByReceiptPolicy(messages, &forward, &defer);
    if (defer.count > 0) {
        WTBufferMessagesForReply(self, defer, NO, NO);
    }
    if (forward.count > 0) {
        WTOrigSendReadReceiptsOrigin(self, _cmd, forward, origin);
    }
}

static void WTHookSendPlayedReceipts(id self, SEL _cmd, NSArray *messages) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || messages.count == 0) {
        WTOrigSendPlayedReceipts(self, _cmd, messages);
        return;
    }
    if (mgr.hidePlayedReceipts) {
        WTLOG("Hide Played Receipts: suppressed %lu played receipt(s).", (unsigned long)messages.count);
        return;
    }
    NSMutableArray *forward = nil, *defer = nil;
    WTPartitionMessagesByReceiptPolicy(messages, &forward, &defer);
    if (defer.count > 0) {
        WTLOG("Send-on-Reply: deferred %lu played receipt(s).", (unsigned long)defer.count);
        WTBufferMessagesForReply(self, defer, YES, NO);
    }
    if (forward.count > 0) {
        WTOrigSendPlayedReceipts(self, _cmd, forward);
    }
}

static void WTHookSendViewReceipts(id self, SEL _cmd, NSArray *messages) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || messages.count == 0) {
        WTOrigSendViewReceipts(self, _cmd, messages);
        return;
    }
    NSMutableArray *forward = [NSMutableArray array];
    NSMutableArray *defer = [NSMutableArray array];
    for (id msg in messages) {
        BOOL isVO = [msg respondsToSelector:sel_registerName("isViewOnce")] &&
                    ((BOOL (*)(id, SEL))objc_msgSend)(msg, sel_registerName("isViewOnce"));
        if (isVO && mgr.unlimitedViewOnce) {
            continue;
        }
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:WTExtractJIDString(msg)];
        if (policy == WTReceiptPolicyDefault) {
            [forward addObject:msg];
        } else if (policy == WTReceiptPolicySendOnReply) {
            [defer addObject:msg];
        }
    }
    if (defer.count > 0) WTBufferMessagesForReply(self, defer, NO, YES);
    if (forward.count > 0) WTOrigSendViewReceipts(self, _cmd, forward);
}

static void WTHookSendViewReceiptsFlag(id self, SEL _cmd, NSArray *messages, BOOL isStatusReceipt) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || messages.count == 0) {
        WTOrigSendViewReceiptsFlag(self, _cmd, messages, isStatusReceipt);
        return;
    }
    NSMutableArray *forward = [NSMutableArray array];
    for (id msg in messages) {
        NSString *jid = WTExtractJIDString(msg);
        if (isStatusReceipt) {
            if (![mgr shouldSuppressStatusSeenForJID:jid]) {
                [forward addObject:msg];
            }
        } else {
            BOOL isVO = [msg respondsToSelector:sel_registerName("isViewOnce")] &&
                        ((BOOL (*)(id, SEL))objc_msgSend)(msg, sel_registerName("isViewOnce"));
            if (isVO && mgr.unlimitedViewOnce) continue;
            if ([mgr effectiveReceiptPolicyForChatJID:jid] == WTReceiptPolicyDefault) {
                [forward addObject:msg];
            }
        }
    }
    if (forward.count > 0) {
        WTOrigSendViewReceiptsFlag(self, _cmd, forward, isStatusReceipt);
    }
}

static BOOL WTHookShouldSendReadReceipt(id self, SEL _cmd, id message, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:WTExtractJIDString(message)];
        if (policy == WTReceiptPolicyDisabled || policy == WTReceiptPolicyManual) {
            return NO;
        }
    }
    return WTOrigShouldSendReadReceipt(self, _cmd, message, userContext);
}

static BOOL WTHookShouldSendNonSelfReadReceipt(id self, SEL _cmd, id message, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:WTExtractJIDString(message)];
        if (policy == WTReceiptPolicyDisabled || policy == WTReceiptPolicyManual) {
            return NO;
        }
    }
    return WTOrigShouldSendNonSelfReadReceipt(self, _cmd, message, userContext);
}

static void WTHookPTTPlayedReceipt(id self, SEL _cmd, id message, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        if (mgr.hidePlayedReceipts) {
            return;
        }
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:WTExtractJIDString(message)];
        if (policy == WTReceiptPolicyDisabled || policy == WTReceiptPolicyManual) {
            return;
        }
    }
    WTOrigPTTPlayedReceipt(self, _cmd, message, userContext);
}

static void WTHookCMSendReadReceipts(id self, SEL _cmd, id message, id chatSession, BOOL markedByUser) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode) {
        NSString *jid = WTExtractJIDString(chatSession) ?: WTExtractJIDString(message);
        WTReceiptPolicy policy = [mgr effectiveReceiptPolicyForChatJID:jid];
        if ((policy == WTReceiptPolicyDisabled || policy == WTReceiptPolicySendOnReply || policy == WTReceiptPolicyManual) && !markedByUser) {
            WTLOG("ChatManager: suppressed automatic read receipt batch.");
            return;
        }
    }
    WTOrigCMSendReadReceipts(self, _cmd, message, chatSession, markedByUser);
}

static BOOL WTHookCMMarkChatsRead(id self, SEL _cmd, id chatSessions, BOOL read, BOOL sendReadReceipts, NSError **error) {
    WTManager *mgr = [WTManager sharedManager];
    BOOL effectiveSend = sendReadReceipts;
    if (!mgr.safeMode && read && sendReadReceipts) {
        BOOL anyBlocked = NO;
        if ([chatSessions isKindOfClass:[NSArray class]]) {
            for (id session in (NSArray *)chatSessions) {
                WTReceiptPolicy p = [mgr effectiveReceiptPolicyForChatJID:WTExtractJIDString(session)];
                if (p != WTReceiptPolicyDefault) {
                    anyBlocked = YES;
                    break;
                }
            }
        } else {
            anyBlocked = (mgr.readReceiptPolicy != WTReceiptPolicyDefault);
        }
        if (anyBlocked) {
            effectiveSend = NO;
            WTLOG("ChatManager: stripped sendReadReceipts when marking chat sessions read.");
        }
    }
    return WTOrigCMMarkChatsRead(self, _cmd, chatSessions, read, effectiveSend, error);
}

static void WTHookStatusSendReceipts(id self, SEL _cmd, NSArray *statuses) {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || WTBypassAnonymousStatusOnce) {
        WTOrigStatusSendReceipts(self, _cmd, statuses);
        return;
    }
    NSMutableArray *allowed = [NSMutableArray array];
    for (id st in statuses) {
        NSString *jid = WTExtractJIDString(st);
        if (![mgr shouldSuppressStatusSeenForJID:jid]) {
            [allowed addObject:st];
        }
    }
    if (allowed.count > 0) {
        WTOrigStatusSendReceipts(self, _cmd, allowed);
    } else {
        WTLOG("Anonymous Status: suppressed %lu outgoing status read receipt(s).", (unsigned long)statuses.count);
    }
}

static void WTHookStatusResendReceipts(id self, SEL _cmd, id minDate, NSInteger limit) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && !WTBypassAnonymousStatusOnce && mgr.anonymousStatusView) {
        WTLOG("Anonymous Status: suppressed pending status read receipt resend.");
        return;
    }
    WTOrigStatusResendReceipts(self, _cmd, minDate, limit);
}

static void WTHookStatusMarkViewed(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && !WTBypassAnonymousStatusOnce) {
        NSString *senderJID = nil;
        if ([self respondsToSelector:sel_registerName("currentStatusItem")]) {
            id item = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("currentStatusItem"));
            id model = ([item respondsToSelector:sel_registerName("statusModel")])
                ? ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("statusModel"))
                : item;
            senderJID = WTExtractJIDString(model);
        }
        if ([mgr shouldSuppressStatusSeenForJID:senderJID]) {
            WTLOG("Anonymous Status: suppressed markCurrentStatusAsViewed.");
            return;
        }
    }
    WTOrigStatusMarkViewed(self, _cmd);
}

static void WTHookSendTextMessage(id self, SEL _cmd, id text, BOOL multicast, id attachments, int origin, id chatSession, id originInfo, id distInfo, id resharePolicy, id notifInfo, id creativeInfo) {
    [WTAutomationEngine registerMessageSender:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.readReceiptPolicy == WTReceiptPolicySendOnReply) {
        [WTPrivacyHooks flushDeferredReceiptsForChatJID:WTExtractJIDString(chatSession)];
    }
    WTOrigSendTextMessage(self, _cmd, text, multicast, attachments, origin, chatSession, originInfo, distInfo, resharePolicy, notifInfo, creativeInfo);
}

static void WTHookSendTextSimple(id self, SEL _cmd, id text, id attachments, int origin, id chatSession) {
    [WTAutomationEngine registerMessageSender:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.readReceiptPolicy == WTReceiptPolicySendOnReply) {
        [WTPrivacyHooks flushDeferredReceiptsForChatJID:WTExtractJIDString(chatSession)];
    }
    WTOrigSendTextSimple(self, _cmd, text, attachments, origin, chatSession);
}

#pragma mark - Block Internet Access (XMPPConnection)

static void WTHookXMPPConnect(id self, SEL _cmd) {
    WTActiveXMPPConnection = self;
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.blockInternetAccess) {
        WTLOG("Block Internet Access: suppressed XMPP connect.");
        return;
    }
    WTOrigXMPPConnect(self, _cmd);
}

static void WTHookXMPPReallyConnect(id self, SEL _cmd) {
    WTActiveXMPPConnection = self;
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.blockInternetAccess) {
        WTLOG("Block Internet Access: suppressed XMPP reallyConnect.");
        return;
    }
    WTOrigXMPPReallyConnect(self, _cmd);
}

static BOOL WTHookXMPPConnectIfPossible(id self, SEL _cmd) {
    WTActiveXMPPConnection = self;
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.blockInternetAccess) {
        return NO;
    }
    return WTOrigXMPPConnectIfPossible(self, _cmd);
}

static BOOL WTHookXMPPAllowReconnect(id self, SEL _cmd) {
    WTActiveXMPPConnection = self;
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.blockInternetAccess) {
        return NO;
    }
    return WTOrigXMPPAllowReconnect(self, _cmd);
}

#pragma mark - Block Incoming Calls (WACallManager)

static void WTHookReportIncomingCall(id self, SEL _cmd, id callerJID, id participantJIDs, id lidMapping, id usernameMapping, NSInteger totalGroupCount, id callID, id groupJID, BOOL isVideo, BOOL isGroupCall, BOOL isCallLink, BOOL isCAPI, BOOL isCoex, BOOL forceReport, BOOL isVoiceChat) {
    WTManager *mgr = [WTManager sharedManager];
    NSString *callerStr = WTExtractJIDString(callerJID);
    NSString *groupStr = WTExtractJIDString(groupJID);
    if (!mgr.safeMode && ([mgr shouldBlockCallFromJID:callerStr] || [mgr shouldBlockCallFromJID:groupStr])) {
        WTLOG("Call Blocker: intercepted incoming call (caller=%{public}@, callID=%{public}@).", callerStr ?: @"", callID ?: @"");
        if (mgr.callBlockSendReject) {
            SEL rejectSel = sel_registerName("rejectCallWithCallID:reason:fromUIAction:");
            if ([self respondsToSelector:rejectSel]) {
                ((void (*)(id, SEL, id, NSInteger, int))objc_msgSend)(self, rejectSel, callID, 0, 1);
            }
        } else {
            SEL endSel = sel_registerName("endIncomingCallWithoutSendingReject:");
            if ([self respondsToSelector:endSel]) {
                ((void (*)(id, SEL, id))objc_msgSend)(self, endSel, callID);
            }
        }
        return;
    }
    WTOrigReportIncomingCall(self, _cmd, callerJID, participantJIDs, lidMapping, usernameMapping, totalGroupCount, callID, groupJID, isVideo, isGroupCall, isCallLink, isCAPI, isCoex, forceReport, isVoiceChat);
}

@implementation WTPrivacyHooks

+ (void)installHooks {
    Method method = NULL;

    // 1. Freeze Last Seen, Always Online, Chat State & Online Activity on XMPPPresenceControllerMain
    Class presenceCtrl = objc_getClass("XMPPPresenceControllerMain");
    if (!WTOrigReallySendPresence &&
        WTMethodOwnedWithEncoding(presenceCtrl,
                                  sel_registerName("reallySendPresenceWithNickname:presence:"),
                                  "v32@0:8@16Q24", &method)) {
        WTOrigReallySendPresence = (WTReallySendPresenceIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookReallySendPresence);
        WTLOG("Installed Freeze Last Seen / Always Online hook on XMPPPresenceControllerMain.");
    }

    if (!WTOrigReportChatState &&
        WTMethodOwnedWithEncoding(presenceCtrl,
                                  sel_registerName("reportChatState:forJID:needsChatStateUpdate:isMetaAIMentioned:mentionedAgentJID:"),
                                  "v48@0:8Q16@24B32B36@40", &method)) {
        WTOrigReportChatState = (WTReportChatStateIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookReportChatState);
        WTLOG("Installed Typing/Recording chat-state hook on XMPPPresenceControllerMain.");
    }

    if (!WTOrigProcessPresenceStanzaJID &&
        WTMethodOwnedWithEncoding(presenceCtrl,
                                  sel_registerName("reallyProcessPresenceStanza:forJID:"),
                                  "v32@0:8@16@24", &method)) {
        WTOrigProcessPresenceStanzaJID = (WTProcessPresenceStanzaJIDIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookProcessPresenceStanzaJID);
    }

    if (!WTOrigHandleAvailablePresence &&
        WTMethodOwnedWithEncoding(presenceCtrl,
                                  sel_registerName("handleAvailablePresenceForClient:userJID:"),
                                  "v32@0:8@16@24", &method)) {
        WTOrigHandleAvailablePresence = (WTHandleAvailablePresenceIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookHandleAvailablePresence);
    }

    if (!WTOrigSetIncomingChatState &&
        WTMethodOwnedWithEncoding(presenceCtrl,
                                  sel_registerName("reallySetIncomingChatState:forJID:participantJID:"),
                                  "v40@0:8Q16@24@32", &method)) {
        WTOrigSetIncomingChatState = (WTSetIncomingChatStateIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSetIncomingChatState);
    }

    // 2. Read, Played & View Receipts on XMPPConnectionMain & WAPTTPlaybackControllerV2
    Class connectionMain = objc_getClass("XMPPConnectionMain");
    if (!WTOrigSendReadReceipts &&
        WTMethodOwnedWithEncoding(connectionMain,
                                  sel_registerName("sendReadReceiptsForMessagesIfNeeded:"),
                                  "v24@0:8@16", &method)) {
        WTOrigSendReadReceipts = (WTSendReadReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendReadReceipts);
        WTLOG("Installed Read Receipt hook on XMPPConnectionMain.");
    }

    if (!WTOrigSendReadReceiptsOrigin &&
        WTMethodOwnedWithEncoding(connectionMain,
                                  sel_registerName("sendReadReceiptsForMessagesIfNeeded:peripheralDeviceOrigin:"),
                                  "v32@0:8@16@24", &method)) {
        WTOrigSendReadReceiptsOrigin = (WTSendReadReceiptsOriginIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendReadReceiptsOrigin);
    }

    if (!WTOrigSendPlayedReceipts &&
        WTMethodOwnedWithEncoding(connectionMain,
                                  sel_registerName("sendPlayedReceiptsForMessages:"),
                                  "v24@0:8@16", &method)) {
        WTOrigSendPlayedReceipts = (WTSendPlayedReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendPlayedReceipts);
        WTLOG("Installed Played Receipt hook on XMPPConnectionMain.");
    }

    if (!WTOrigSendViewReceipts &&
        WTMethodOwnedWithEncoding(connectionMain,
                                  sel_registerName("sendViewReceiptsForMessagesIfNeeded:"),
                                  "v24@0:8@16", &method)) {
        WTOrigSendViewReceipts = (WTSendViewReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendViewReceipts);
    }

    if (!WTOrigSendViewReceiptsFlag &&
        WTMethodOwnedWithEncoding(connectionMain,
                                  sel_registerName("sendViewReceiptsForMessagesIfNeeded:isStatusReceipt:"),
                                  "v28@0:8@16B24", &method)) {
        WTOrigSendViewReceiptsFlag = (WTSendViewReceiptsFlagIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendViewReceiptsFlag);
    }

    if (!WTOrigShouldSendReadReceipt &&
        WTClassMethodOwnedWithEncoding(connectionMain,
                                       sel_registerName("shouldSendReadReceiptForMessage:userContext:"),
                                       "B32@0:8@16@24", &method)) {
        WTOrigShouldSendReadReceipt = (WTShouldSendReadReceiptIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShouldSendReadReceipt);
    }

    if (!WTOrigShouldSendNonSelfReadReceipt &&
        WTClassMethodOwnedWithEncoding(connectionMain,
                                       sel_registerName("shouldSendNonSelfReadReceiptForMessage:userContext:"),
                                       "B32@0:8@16@24", &method)) {
        WTOrigShouldSendNonSelfReadReceipt = (WTShouldSendReadReceiptIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookShouldSendNonSelfReadReceipt);
    }

    Class pttCtrl = objc_getClass("WAPTTPlaybackControllerV2");
    if (!WTOrigPTTPlayedReceipt &&
        WTClassMethodOwnedWithEncoding(pttCtrl,
                                       sel_registerName("sendPlayedReceiptIfNeededForMessage:userContext:"),
                                       "v32@0:8@16@24", &method)) {
        WTOrigPTTPlayedReceipt = (WTPTTPlayedReceiptIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPTTPlayedReceipt);
    }

    // 3. ChatManager receipt gates
    Class chatManager = objc_getClass("WAChatManager");
    if (!WTOrigCMSendReadReceipts &&
        WTMethodOwnedWithEncoding(chatManager,
                                  sel_registerName("sendReadReceiptsForMessagesBeforeAndIncludingMessage:inChatSession:isMarkedByUser:"),
                                  "v36@0:8@16@24B32", &method)) {
        WTOrigCMSendReadReceipts = (WTCMSendReadReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCMSendReadReceipts);
        WTLOG("Installed Read Receipt gate on WAChatManager.");
    }

    if (!WTOrigCMMarkChatsRead &&
        WTMethodOwnedWithEncoding(chatManager,
                                  sel_registerName("markChatSessions:read:sendReadReceipts:error:"),
                                  "B40@0:8@16B24B28^@32", &method)) {
        WTOrigCMMarkChatsRead = (WTCMMarkChatsReadIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCMMarkChatsRead);
        WTLOG("Installed Mark-Chats-Read receipt gate on WAChatManager.");
    }

    // 4. Send-on-Reply trigger + MessageSender registration on WAMessageSender
    Class messageSender = objc_getClass("WAMessageSender");
    if (!WTOrigSendTextMessage &&
        WTMethodOwnedWithEncoding(messageSender,
                                  sel_registerName("sendMessageWithText:multicast:attachments:messageOrigin:inChatSession:statusContentOriginInfo:statusDistributionInfo:statusResharePolicy:statusNotificationInfo:statusCreativeToolsUsageInfo:"),
                                  "v88@0:8@16B24@28i36@40@48@56@64@72@80", &method)) {
        WTOrigSendTextMessage = (WTSendTextMessageIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendTextMessage);
        WTLOG("Installed Send-on-Reply flush hook on WAMessageSender.");
    }
    if (!WTOrigSendTextSimple &&
        WTMethodOwnedWithEncoding(messageSender,
                                  sel_registerName("sendMessageWithText:attachments:messageOrigin:inChatSession:"),
                                  "v44@0:8@16@24i32@36", &method)) {
        WTOrigSendTextSimple = (WTSendTextSimpleIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSendTextSimple);
    }

    // 5. Anonymous Status Viewing on WAStatusXMPPService & WAStatusViewerViewController
    Class statusService = objc_getClass("WAStatusXMPPService");
    if (!WTOrigStatusSendReceipts &&
        WTMethodOwnedWithEncoding(statusService,
                                  sel_registerName("sendReadReceiptsForStatuses:"),
                                  "v24@0:8@16", &method)) {
        WTOrigStatusSendReceipts = (WTStatusSendReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusSendReceipts);
        WTLOG("Installed Anonymous Status hook on WAStatusXMPPService.");
    }

    if (!WTOrigStatusResendReceipts &&
        WTMethodOwnedWithEncoding(statusService,
                                  sel_registerName("resendPendingReadReceiptsWithMinDate:limit:"),
                                  "v32@0:8@16q24", &method)) {
        WTOrigStatusResendReceipts = (WTStatusResendReceiptsIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusResendReceipts);
    }

    Class statusViewer = objc_getClass("WAStatusViewerViewController");
    if (!WTOrigStatusMarkViewed &&
        WTMethodOwnedWithEncoding(statusViewer,
                                  sel_registerName("markCurrentStatusAsViewed"),
                                  "v16@0:8", &method)) {
        WTOrigStatusMarkViewed = (WTStatusMarkViewedIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusMarkViewed);
        WTLOG("Installed Status markCurrentStatusAsViewed hook.");
    }

    // 6. Block Internet Access on XMPPConnection (SharedModules)
    Class xmppConn = objc_getClass("XMPPConnection");
    if (!WTOrigXMPPConnect &&
        WTMethodOwnedWithEncoding(xmppConn, sel_registerName("connect"), "v16@0:8", &method)) {
        WTOrigXMPPConnect = (WTXMPPVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookXMPPConnect);
        WTLOG("Installed Block Internet Access hook on XMPPConnection.");
    }
    if (!WTOrigXMPPReallyConnect &&
        WTMethodOwnedWithEncoding(xmppConn, sel_registerName("reallyConnect"), "v16@0:8", &method)) {
        WTOrigXMPPReallyConnect = (WTXMPPVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookXMPPReallyConnect);
    }
    if (!WTOrigXMPPConnectIfPossible &&
        WTMethodOwnedWithEncoding(xmppConn, sel_registerName("connectIfPossible"), "B16@0:8", &method)) {
        WTOrigXMPPConnectIfPossible = (WTXMPPBoolIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookXMPPConnectIfPossible);
    }
    if (!WTOrigXMPPAllowReconnect &&
        WTMethodOwnedWithEncoding(xmppConn, sel_registerName("allowReconnectOnReachabilityChange"), "B16@0:8", &method)) {
        WTOrigXMPPAllowReconnect = (WTXMPPBoolIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookXMPPAllowReconnect);
    }

    // 7. Block Incoming Calls on WACallManager
    Class callMgr = objc_getClass("WACallManager");
    if (!WTOrigReportIncomingCall &&
        WTMethodOwnedWithEncoding(callMgr,
                                  sel_registerName("reportIncomingCallFromCallerJID:participantJIDs:lidToPhoneMapping:usernameMapping:totalGroupParticipantCount:callID:groupJID:isVideo:isGroupCall:isCallLinkCall:isCAPICall:isParticipantCoexUser:forceToReport:isVoiceChat:"),
                                  "v100@0:8@16@24@32@40q48@56@64B72B76B80B84B88B92B96", &method)) {
        WTOrigReportIncomingCall = (WTReportIncomingCallIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookReportIncomingCall);
        WTLOG("Installed Block Incoming Calls hook on WACallManager.");
    }
}

+ (void)applyInternetBlockState:(BOOL)blocked {
    id conn = WTActiveXMPPConnection;
    if (!conn) return;
    if (blocked) {
        SEL discSel = sel_registerName("disconnect");
        if ([conn respondsToSelector:discSel]) {
            ((void (*)(id, SEL))objc_msgSend)(conn, discSel);
            WTLOG("Block Internet Access: disconnected active XMPPConnection.");
        }
    } else {
        SEL connSel = sel_registerName("connect");
        if ([conn respondsToSelector:connSel]) {
            ((void (*)(id, SEL))objc_msgSend)(conn, connSel);
            WTLOG("Block Internet Access: reconnected active XMPPConnection.");
        }
    }
}

+ (BOOL)isFreezeLastSeenAvailable {
    return WTOrigReallySendPresence != NULL;
}

+ (BOOL)isAlwaysOnlineAvailable {
    return WTOrigReallySendPresence != NULL;
}

+ (BOOL)isChatStateAvailable {
    return WTOrigReportChatState != NULL;
}

+ (BOOL)isReadReceiptsAvailable {
    return WTOrigSendReadReceipts != NULL || WTOrigCMSendReadReceipts != NULL;
}

+ (BOOL)isAnonymousStatusAvailable {
    return WTOrigStatusSendReceipts != NULL || WTOrigStatusMarkViewed != NULL;
}

+ (BOOL)isInternetBlockAvailable {
    return WTOrigXMPPConnect != NULL || WTOrigXMPPConnectIfPossible != NULL;
}

+ (BOOL)isCallBlockingAvailable {
    return WTOrigReportIncomingCall != NULL;
}

+ (BOOL)isOnlineActivityTrackingAvailable {
    return WTOrigProcessPresenceStanzaJID != NULL ||
           WTOrigHandleAvailablePresence != NULL ||
           WTOrigSetIncomingChatState != NULL;
}

+ (void)forceMarkCurrentStatusAsViewedOnController:(id)statusViewer {
    if (!statusViewer || !WTOrigStatusMarkViewed) {
        return;
    }
    WTBypassAnonymousStatusOnce = YES;
    @try {
        WTOrigStatusMarkViewed(statusViewer, sel_registerName("markCurrentStatusAsViewed"));
    } @finally {
        WTBypassAnonymousStatusOnce = NO;
    }
}

+ (void)flushDeferredReceiptsForChatJID:(nullable NSString *)chatJID {
    if (chatJID.length == 0) return;
    NSArray<WTPendingReceipt *> *pending = [[WTManager sharedManager] flushPendingReceiptsForChat:chatJID];
    if (pending.count == 0) return;

    WTLOG("Send-on-Reply: flushing %lu deferred receipt batch(es) for %{public}@",
          (unsigned long)pending.count, chatJID);
    for (WTPendingReceipt *entry in pending) {
        id target = entry.target;
        NSArray *messages = [entry.payload isKindOfClass:[NSArray class]] ? (NSArray *)entry.payload : nil;
        if (!target || messages.count == 0) continue;

        if (entry.isPlayedReceipt && WTOrigSendPlayedReceipts) {
            WTOrigSendPlayedReceipts(target, sel_registerName("sendPlayedReceiptsForMessages:"), messages);
        } else if (entry.isViewReceipt && WTOrigSendViewReceipts) {
            WTOrigSendViewReceipts(target, sel_registerName("sendViewReceiptsForMessagesIfNeeded:"), messages);
        } else if (!entry.isPlayedReceipt && !entry.isViewReceipt && WTOrigSendReadReceipts) {
            WTOrigSendReadReceipts(target, sel_registerName("sendReadReceiptsForMessagesIfNeeded:"), messages);
        }
    }
}

@end
