#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTPrivacyHooks : NSObject

/**
 * Installs ABI-verified Privacy, Presence, Call Blocking, Offline Mode & Online Activity hooks
 * for WhatsApp Mac Catalyst 26.46.74.
 */
+ (void)installHooks;

+ (BOOL)isFreezeLastSeenAvailable;
+ (BOOL)isAlwaysOnlineAvailable;
+ (BOOL)isChatStateAvailable;
+ (BOOL)isReadReceiptsAvailable;
+ (BOOL)isAnonymousStatusAvailable;
+ (BOOL)isInternetBlockAvailable;
+ (BOOL)isCallBlockingAvailable;
+ (BOOL)isOnlineActivityTrackingAvailable;

/** Immediately disconnects or reconnects active XMPPConnection when Block Internet Access toggles. */
+ (void)applyInternetBlockState:(BOOL)blocked;

/** Manually marks the active status item viewed even while anonymousStatusView is enabled. */
+ (void)forceMarkCurrentStatusAsViewedOnController:(id)statusViewer;

/** Flushes any deferred Send-on-Reply read/played/view receipts for the given chat JID. */
+ (void)flushDeferredReceiptsForChatJID:(nullable NSString *)chatJID;

@end

NS_ASSUME_NONNULL_END
