#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTSettingsUI : NSObject

/**
 * Installs integrated UI hooks:
 * - Adds a Settings tab entry when the host table supports it (WASettingsViewController)
 * - Adds Sidebar -> More / localized Mehr -> Watusi 3 Settings (WATabSidebarController)
 * - Adds "Watusi Settings..." to the macOS application menu bar (Option-Command-,)
 * - Handles per-chat Touch ID authentication (WAChatListViewController)
 */
+ (void)installUIHooks;

/// Adds the Mac application-menu item when the Catalyst scene is ready.
+ (void)installMenuEntry;

/// Returns YES when the per-chat Touch ID lock hook is installed on WAChatListViewController.
+ (BOOL)isChatLockAvailable;

@end

@interface WTSettingsViewController : UITableViewController
- (void)applySearchQuery:(nullable NSString *)query;
- (NSArray<NSDictionary<NSString *, NSString *> *> *)filteredRowsForSearchQuery:(nullable NSString *)query;
@end

NS_ASSUME_NONNULL_END
