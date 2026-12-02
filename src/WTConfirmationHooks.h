#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTConfirmationHooks : NSObject

/**
 * Installs ABI-verified confirmation hooks for WhatsApp Mac Catalyst 26.46.74:
 * - Outgoing voice and video calls (WACallingExperience)
 * - Outgoing stickers (WAMessageSender)
 */
+ (void)installHooks;

/** Returns YES when the outgoing call confirmation hook is installed. */
+ (BOOL)isAvailable;

/** Returns YES when the sticker send confirmation hook is installed. */
+ (BOOL)isStickerConfirmationAvailable;

@end

NS_ASSUME_NONNULL_END
