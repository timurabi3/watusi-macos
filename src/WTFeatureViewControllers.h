#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTMessageHistoryViewController : UITableViewController
@property (nonatomic, copy, nullable) NSString *filterChatJID;
@end

@interface WTMediaVaultViewController : UITableViewController
@end

@interface WTOnlineActivityViewController : UITableViewController
@end

@interface WTAutoReplyViewController : UITableViewController
@end

@interface WTSchedulerViewController : UITableViewController
@property (nonatomic, copy, nullable) NSString *prefillChatJID;
@property (nonatomic, copy, nullable) NSString *prefillChatName;
@end

@interface WTNotificationHistoryViewController : UITableViewController
@end

@interface WTStorageManagerViewController : UITableViewController
@end

@interface WTHiddenChatsViewController : UITableViewController
@end

@interface WTThemePickerViewController : UITableViewController
@end

@interface WTQuickControlsViewController : UITableViewController
- (instancetype)initWithChatJID:(NSString *)chatJID displayName:(nullable NSString *)displayName;
@property (nonatomic, copy, readonly) NSString *chatJID;
@property (nonatomic, copy, readonly, nullable) NSString *displayName;
@end

NS_ASSUME_NONNULL_END
