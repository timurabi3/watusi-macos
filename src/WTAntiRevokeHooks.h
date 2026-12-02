#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTAntiRevokeHooks : NSObject

/**
 * Installs ABI-verified Anti-Revoke, Edit History, Disappearing Message Preservation &
 * Bypass Revoke Time Limit hooks for WhatsApp Mac Catalyst 26.46.74.
 */
+ (void)installHooks;

+ (BOOL)isAvailable;
+ (BOOL)isVisualBadgeAvailable;
+ (BOOL)isStatusAntiRevokeAvailable;
+ (BOOL)isEditHistoryAvailable;
+ (BOOL)isKeepDisappearingAvailable;
+ (BOOL)isBypassRevokeLimitAvailable;

+ (NSInteger)revokedBadgeTag;
+ (NSInteger)editedBadgeTag;
+ (NSInteger)ephemeralBadgeTag;

@end

NS_ASSUME_NONNULL_END
