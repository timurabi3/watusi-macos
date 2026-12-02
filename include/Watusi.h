#ifndef WATUSI_H
#define WATUSI_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/log.h>

// Global Logging
extern os_log_t WTLog;

#define WTLOG(fmt, ...) os_log(WTLog, "[WatusiMac] " fmt, ##__VA_ARGS__)
#define WTERROR(fmt, ...) os_log_error(WTLog, "[WatusiMac ERROR] " fmt, ##__VA_ARGS__)

// Read Receipt Policies
typedef NS_ENUM(NSInteger, WTReceiptPolicy) {
    WTReceiptPolicyDefault = 0,
    WTReceiptPolicyDisabled = 1,
    WTReceiptPolicySendOnReply = 2,
    WTReceiptPolicyManual = 3
};

// Incoming Call Block Modes
typedef NS_ENUM(NSInteger, WTCallBlockMode) {
    WTCallBlockModeAll = 0,
    WTCallBlockModeSelectedJIDs = 1
};

// Verified against WhatsApp Mac Catalyst 26.46.74 (build 1123374436) arm64 disassembly:
// -[XMPPPresenceControllerMain sendPresenceWithNickname:deviceAvailable:]
// calls reallySendPresenceWithNickname:presence: with 1 (available) and 3 (unavailable).
typedef NS_ENUM(NSUInteger, WTPresenceState) {
    WTPresenceStateAvailable = 1,
    WTPresenceStateUnavailable = 3
};

// Verified against WhatsApp Mac Catalyst 26.46.74 (build 1123374436) arm64 disassembly:
// -[XMPPPresenceControllerMain chatStateStanzaForChatState:JID:isMetaAIMentioned:mentionedAgentJID:]
typedef NS_ENUM(NSUInteger, WTChatState) {
    WTChatStatePaused = 0,
    WTChatStateComposing = 1,
    WTChatStateRecordingAudio = 2
};

// History & Notification Constants
static NSString *const WTMessageHistoryKindDeleted = @"deleted";
static NSString *const WTMessageHistoryKindEdited = @"edited";
static NSNotificationName const WTOnlineActivityDidUpdateNotification = @"WTOnlineActivityDidUpdateNotification";
static NSNotificationName const WTThemeDidChangeNotification = @"WTThemeDidChangeNotification";
static NSNotificationName const WTMessageHistoryDidUpdateNotification = @"WTMessageHistoryDidUpdateNotification";

// Associated Object Keys
extern const char * const kWTMessageRevokedKey;
extern const char * const kWTMessageRevokedDateKey;
extern const char * const kWTMessagePendingReceiptKey;

// Mac Catalyst / iOS 13+ safe keyWindow lookup
static inline UIWindow *WTKeyWindow(void) {
    UISceneActivationState states[] = {
        UISceneActivationStateForegroundActive,
        UISceneActivationStateForegroundInactive
    };
    for (size_t i = 0; i < sizeof(states) / sizeof(states[0]); i++) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == states[i] &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene *)scene;
                for (UIWindow *window in windowScene.windows) {
                    if (window.isKeyWindow) {
                        return window;
                    }
                }
                if (windowScene.windows.firstObject) {
                    return windowScene.windows.firstObject;
                }
            }
        }
    }
    return nil;
}

// Extract a stable string identifier from a WhatsApp JID or message/session object.
static inline NSString *WTExtractJIDString(id obj) {
    if (!obj) {
        return nil;
    }
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *str = (NSString *)obj;
        return str.length > 0 ? str : nil;
    }
    SEL jidSelectors[] = {
        sel_registerName("stringRepresentation"),
        sel_registerName("contactJID"),
        sel_registerName("chatJID"),
        sel_registerName("chatSessionJID"),
        sel_registerName("remoteChatJID"),
        sel_registerName("sessionID"),
        sel_registerName("chatSession"),
        sel_registerName("userJID"),
        sel_registerName("senderJID"),
    };
    for (size_t i = 0; i < sizeof(jidSelectors) / sizeof(jidSelectors[0]); i++) {
        if ([obj respondsToSelector:jidSelectors[i]]) {
            #pragma clang diagnostic push
            #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id value = [obj performSelector:jidSelectors[i]];
            #pragma clang diagnostic pop
            if ([value isKindOfClass:[NSString class]] && ((NSString *)value).length > 0) {
                return (NSString *)value;
            }
            if (value && value != obj) {
                NSString *nested = WTExtractJIDString(value);
                if (nested.length > 0) {
                    return nested;
                }
            }
        }
    }
    return nil;
}

// Safely extract human-readable text or caption from a WAMessage-like object.
static inline NSString *WTExtractMessageText(id message) {
    if (!message) {
        return nil;
    }
    SEL textSelectors[] = {
        sel_registerName("text"),
        sel_registerName("caption"),
        sel_registerName("mediaCaption"),
    };
    for (size_t i = 0; i < sizeof(textSelectors) / sizeof(textSelectors[0]); i++) {
        if ([message respondsToSelector:textSelectors[i]]) {
            id value = ((id (*)(id, SEL))objc_msgSend)(message, textSelectors[i]);
            if ([value isKindOfClass:[NSString class]] && ((NSString *)value).length > 0) {
                return (NSString *)value;
            }
        }
    }
    return nil;
}

// Safely extract sender / partner name from a WAMessage-like object.
static inline NSString *WTExtractMessageSenderName(id message) {
    if (!message) {
        return nil;
    }
    SEL directSelectors[] = {
        sel_registerName("pushName"),
        sel_registerName("senderName"),
        sel_registerName("partnerName"),
    };
    for (size_t i = 0; i < sizeof(directSelectors) / sizeof(directSelectors[0]); i++) {
        if ([message respondsToSelector:directSelectors[i]]) {
            id value = ((id (*)(id, SEL))objc_msgSend)(message, directSelectors[i]);
            if ([value isKindOfClass:[NSString class]] && ((NSString *)value).length > 0) {
                return (NSString *)value;
            }
        }
    }
    SEL sessionSelectors[] = {
        sel_registerName("chatSession"),
        sel_registerName("mutableChatSession"),
    };
    for (size_t i = 0; i < sizeof(sessionSelectors) / sizeof(sessionSelectors[0]); i++) {
        if ([message respondsToSelector:sessionSelectors[i]]) {
            id session = ((id (*)(id, SEL))objc_msgSend)(message, sessionSelectors[i]);
            if (session && [session respondsToSelector:sel_registerName("partnerName")]) {
                id partner = ((id (*)(id, SEL))objc_msgSend)(session, sel_registerName("partnerName"));
                if ([partner isKindOfClass:[NSString class]] && ((NSString *)partner).length > 0) {
                    return (NSString *)partner;
                }
            }
        }
    }
    return WTExtractJIDString(message);
}

// Forward declarations of audited WhatsApp 26.46.74 Mac Catalyst classes
@interface WAMessage : NSObject
@property (nonatomic, copy) NSString *stanzaID;
@property (nonatomic, copy) NSString *chatJID;
@property (nonatomic, copy) NSString *chatSessionJID;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) id mediaItem;
@property (nonatomic, assign) BOOL isFromMe;
@property (nonatomic, assign) BOOL isRevoked;
@property (nonatomic, assign) BOOL isViewOnce;
@end

@interface WAChatSession : NSObject
@property (nonatomic, copy) NSString *contactJID;
@property (nonatomic, copy) NSString *chatJID;
@property (nonatomic, copy) NSString *sessionID;
@property (nonatomic, copy) NSString *partnerName;
@end

#endif /* WATUSI_H */
