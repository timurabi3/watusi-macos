#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTInterfaceHooks : NSObject

/**
 * Installs ABI-verified Interface, Meta AI, Chat List, Contacts Spoofing,
 * Themes, Blur/App Lock, Notification, and Link Viewer hooks for WhatsApp Mac Catalyst 26.46.74.
 */
+ (void)installHooks;

+ (BOOL)isTimestampSecondsAvailable;
+ (BOOL)isLargeEmojiControlAvailable;
+ (BOOL)isComposerCustomizationAvailable;
+ (BOOL)isNotificationPreviewControlAvailable;
+ (BOOL)isOutgoingSoundControlAvailable;
+ (BOOL)isIncomingSoundControlAvailable;
+ (BOOL)isInAppLinkRoutingAvailable;
+ (BOOL)isHideMetaAIAvailable;
+ (BOOL)isChatListPrivacyAvailable;
+ (BOOL)isHideChatsAvailable;
+ (BOOL)isArchiveLockAvailable;
+ (BOOL)isQuickControlsMenuAvailable;
+ (BOOL)isContactsSpoofingAvailable;
+ (BOOL)isThemeEngineAvailable;
+ (BOOL)isNotificationAutomationHookAvailable;

/// Returns descriptor dictionaries for all built-in Watusi themes.
+ (NSArray<NSDictionary *> *)availableThemes;

/// Applies the active theme immediately across cached colors and active windows.
+ (void)applyActiveThemeImmediately;

/// Updates or removes the privacy blur / Touch ID lock overlay on the active window.
+ (void)refreshPrivacyOverlayForActiveState:(BOOL)active;

/// Tag used for online indicator dots in chat list cells.
+ (NSInteger)onlineDotTag;

/// Tag used for the app-switcher privacy blur overlay.
+ (NSInteger)privacyBlurOverlayTag;

@end

NS_ASSUME_NONNULL_END
