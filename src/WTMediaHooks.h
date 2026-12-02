#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTMediaHooks : NSObject

/**
 * Installs ABI-verified Status, View Once, Forwarding, Multi-Photo, Voice Note,
 * Profile Photo, Pin, Full-Resolution Photo, and Client-Side File Size hooks
 * for WhatsApp Mac Catalyst 26.46.74.
 */
+ (void)installHooks;

+ (BOOL)isStatusToolsAvailable;
+ (BOOL)isUnlimitedPinsAvailable;
+ (BOOL)isFullResolutionPhotosAvailable;
+ (BOOL)isUnlimitedFileSizeAvailable;
+ (BOOL)isViewOnceControlsAvailable;
+ (BOOL)isStatusEnhancementsAvailable;
+ (BOOL)isForwardingControlsAvailable;
+ (BOOL)isUnlimitedPhotoSelectionAvailable;
+ (BOOL)isVoiceNoteControlsAvailable;
+ (BOOL)isProfilePhotoSaverAvailable;

/** Resolves a local file path for an ordinary (non-view-once) WAStatusItem / WAStatus object. */
+ (nullable NSString *)resolveLocalMediaPathForStatusItem:(nullable id)statusItem;

@end

NS_ASSUME_NONNULL_END
