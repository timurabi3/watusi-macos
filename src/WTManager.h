#import <Foundation/Foundation.h>
#import "../include/Watusi.h"

NS_ASSUME_NONNULL_BEGIN

@interface WTPendingReceipt : NSObject
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, strong, nullable) id payload;
@property (nonatomic, assign) BOOL isPlayedReceipt;
@property (nonatomic, assign) BOOL isViewReceipt;
@end

@interface WTManager : NSObject

+ (instancetype)sharedManager;

// Master Controls
@property (nonatomic, assign) BOOL safeMode;
@property (nonatomic, assign) BOOL hideWatusiIndicators;

// Privacy & Stealth Settings
@property (nonatomic, assign) BOOL freezeLastSeen;
@property (nonatomic, assign) BOOL alwaysOnline;
@property (nonatomic, assign) WTReceiptPolicy readReceiptPolicy;
@property (nonatomic, assign) BOOL sendReceiptsOnTyping;
@property (nonatomic, assign) BOOL hidePlayedReceipts;
@property (nonatomic, assign) BOOL hideTyping;
@property (nonatomic, assign) BOOL hideRecording;
@property (nonatomic, assign) BOOL anonymousStatusView;
@property (nonatomic, assign) BOOL blockInternetAccess;
@property (nonatomic, assign) BOOL blockIncomingCalls;
@property (nonatomic, assign) WTCallBlockMode callBlockMode;
@property (nonatomic, assign) BOOL callBlockSendReject;
@property (nonatomic, assign) BOOL trackOnlineActivity;
@property (nonatomic, assign) BOOL onlineActivityAlerts;

// Per-Chat Privacy Override Lists
@property (nonatomic, strong) NSMutableSet<NSString *> *alwaysReadReceiptJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *neverReadReceiptJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *hideTypingJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *neverSendStatusSeenJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *alwaysSendStatusSeenJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *blockedCallJIDs;

// Anti-Revoke & Message History Settings
@property (nonatomic, assign) BOOL antiRevokeMessages;
@property (nonatomic, assign) BOOL antiRevokeStatuses;
@property (nonatomic, assign) BOOL keepEditedMessagesHistory;
@property (nonatomic, assign) BOOL keepDisappearingMessages;
@property (nonatomic, assign) BOOL bypassRevokeTimeLimit;

// View Once & Status Settings
@property (nonatomic, assign) BOOL unlimitedViewOnce;
@property (nonatomic, assign) BOOL allowViewOnceScreenshots;
@property (nonatomic, assign) BOOL autoSaveViewOnceToVault;
@property (nonatomic, assign) BOOL disableStatusAutoAdvance;
@property (nonatomic, assign) BOOL hideStatusAds;
@property (nonatomic, assign) BOOL hideStatusTabBadges;
@property (nonatomic, assign) BOOL confirmStatusLike;
@property (nonatomic, assign) BOOL hideStatusQuickReactions;
@property (nonatomic, assign) BOOL autoArchiveStatuses;

// Media & Upload Settings
@property (nonatomic, assign) BOOL fullResolutionPhotos;
@property (nonatomic, assign) BOOL unlimitedFileSize;
@property (nonatomic, assign) BOOL unlimitedPhotoSelection;

// Forwarding & Voice Note Settings
@property (nonatomic, assign) BOOL hideForwardedLabel;
@property (nonatomic, assign) BOOL unlimitedForwardLimit;
@property (nonatomic, assign) BOOL hideFrequentlyContacted;
@property (nonatomic, assign) BOOL disableContinuousVoicePlayback;
@property (nonatomic, assign) double defaultVoiceNoteSpeed;

// Configurable Support URL (overrides default placeholder if set)
@property (nonatomic, copy, nullable) NSString *stripeDonationURL;

// Confirmation & Chat Settings
@property (nonatomic, assign) BOOL callConfirmation;
@property (nonatomic, assign) BOOL stickerConfirmation;
@property (nonatomic, assign) BOOL openLinksInApp;
@property (nonatomic, assign) BOOL unlimitedPins;

// Interface, Theme & Notification Settings
@property (nonatomic, assign) BOOL showTimestampSeconds;
@property (nonatomic, assign) BOOL disableLargeEmoji;
@property (nonatomic, assign) BOOL hideComposerCamera;
@property (nonatomic, assign) BOOL hideComposerStickers;
@property (nonatomic, assign) BOOL hideComposerMic;
@property (nonatomic, assign) BOOL hideMetaAI;
@property (nonatomic, assign) BOOL hideChatListAvatars;
@property (nonatomic, assign) BOOL hideChatListLastMessage;
@property (nonatomic, assign) BOOL showOnlineIndicatorDot;
@property (nonatomic, assign) BOOL hideArchivedRow;
@property (nonatomic, assign) BOOL redactNotificationPreviews;
@property (nonatomic, assign) BOOL muteOutgoingSendSound;
@property (nonatomic, assign) BOOL muteIncomingSounds;
@property (nonatomic, assign) BOOL recordNotificationHistory;
@property (nonatomic, copy) NSString *activeThemeID;
@property (nonatomic, assign) double bubbleCornerRadius;

// Protection & Security Settings
@property (nonatomic, assign) BOOL touchIDChatLock;
@property (nonatomic, assign) BOOL appLockTouchID;
@property (nonatomic, assign) BOOL appSwitcherBlur;
@property (nonatomic, assign) BOOL archiveLock;

// Locked Chat JIDs (empty set when touchIDChatLock is ON = lock all chats; non-empty = lock matching JIDs)
@property (nonatomic, strong) NSMutableSet<NSString *> *lockedChatJIDs;
@property (nonatomic, strong) NSMutableSet<NSString *> *hiddenChatJIDs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *spoofedContactNames;

// Auto Reply Settings
@property (nonatomic, assign) BOOL autoReplyEnabled;
@property (nonatomic, copy) NSString *autoReplyText;
@property (nonatomic, copy) NSString *autoReplyMatchKeyword;
@property (nonatomic, assign) BOOL autoReplyGroups;
@property (nonatomic, assign) NSTimeInterval autoReplyCooldownSeconds;
@property (nonatomic, strong) NSMutableSet<NSString *> *autoReplyExcludedJIDs;

// Pending Receipts buffer for SendOnReply
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<WTPendingReceipt *> *> *pendingReceiptsByChat;

// Paths
@property (nonatomic, copy, readonly) NSString *watusiDirectory;
@property (nonatomic, copy, readonly) NSString *mediaVaultDirectory;

// Persistence methods
- (void)loadSettings;
- (void)saveSettings;

// Deferred read receipt helpers
- (void)addPendingReceipt:(WTPendingReceipt *)receipt forChat:(NSString *)chatJID;
- (NSArray<WTPendingReceipt *> *)flushPendingReceiptsForChat:(NSString *)chatJID;

// Per-chat privacy, lock, hide & spoofing helpers
- (WTReceiptPolicy)effectiveReceiptPolicyForChatJID:(nullable NSString *)chatJID;
- (BOOL)shouldSuppressTypingForChatJID:(nullable NSString *)chatJID;
- (BOOL)shouldSuppressStatusSeenForJID:(nullable NSString *)jid;
- (BOOL)shouldBlockCallFromJID:(nullable NSString *)jid;
- (BOOL)shouldRequireAuthForChatJID:(nullable NSString *)chatJID;
- (BOOL)isChatHiddenForJID:(nullable NSString *)jid;
- (nullable NSString *)spoofedNameForJID:(nullable NSString *)jid;

- (void)setChatLocked:(BOOL)locked forJID:(NSString *)chatJID;
- (void)setChatHidden:(BOOL)hidden forJID:(NSString *)chatJID;
- (void)setCallBlocked:(BOOL)blocked forJID:(NSString *)chatJID;
- (void)setReadReceiptOverride:(WTReceiptPolicy)policy forJID:(NSString *)chatJID; // WTReceiptPolicyDefault clears override unless forceAlways
- (void)setAlwaysReadReceipts:(BOOL)always forJID:(NSString *)chatJID;
- (void)setNeverReadReceipts:(BOOL)never forJID:(NSString *)chatJID;
- (void)setNeverSendStatusSeen:(BOOL)never forJID:(NSString *)chatJID;
- (void)setAlwaysSendStatusSeen:(BOOL)always forJID:(NSString *)chatJID;
- (void)setSpoofedName:(nullable NSString *)name forJID:(NSString *)chatJID;

// Revoked message metadata tracking (keyed by stanzaID)
- (void)markMessageIDRevoked:(NSString *)messageID onDate:(nullable NSDate *)date;
- (void)recordDeletedMessageID:(NSString *)messageID
                       chatJID:(nullable NSString *)chatJID
                        sender:(nullable NSString *)sender
                          text:(nullable NSString *)text
                        onDate:(nullable NSDate *)date;
- (nullable NSDate *)revokedDateForMessageID:(NSString *)messageID;
- (BOOL)isMessageIDRevoked:(nullable NSString *)messageID;

// Edited messages & disappearing messages & revoked statuses tracking
- (void)recordEditedMessageID:(NSString *)messageID
                      chatJID:(nullable NSString *)chatJID
                       sender:(nullable NSString *)sender
                 previousText:(nullable NSString *)previousText
                      newText:(nullable NSString *)newText
                       onDate:(nullable NSDate *)date;
- (NSArray<NSDictionary *> *)editHistoryForMessageID:(nullable NSString *)messageID;
- (BOOL)isMessageIDEdited:(nullable NSString *)messageID;

- (void)markMessageIDKeptEphemeral:(NSString *)messageID onDate:(nullable NSDate *)date;
- (BOOL)isMessageIDKeptEphemeral:(nullable NSString *)messageID;
- (nullable NSDate *)keptEphemeralDateForMessageID:(NSString *)messageID;

- (void)recordRevokedStatusID:(NSString *)statusID senderJID:(nullable NSString *)senderJID onDate:(nullable NSDate *)date;
- (BOOL)isStatusIDRevoked:(nullable NSString *)statusID;

// Unified Message History (deleted + edited)
- (NSArray<NSDictionary *> *)messageHistoryEntries;
- (void)clearMessageHistory;

// Online Activity Tracking
- (void)recordOnlineActivityEvent:(NSString *)event forJID:(NSString *)jid onDate:(nullable NSDate *)date;
- (BOOL)isJIDOnlineNow:(nullable NSString *)jid;
- (NSArray<NSDictionary *> *)onlineActivityEntries;
- (NSSet<NSString *> *)onlineNowJIDsSnapshot;
- (void)clearOnlineActivity;
- (NSString *)exportOnlineActivityAsCSV;
- (NSData *)exportOnlineActivityAsJSON;

// Notification History
- (void)recordNotificationForChatJID:(nullable NSString *)chatJID
                              sender:(nullable NSString *)sender
                             preview:(nullable NSString *)preview
                              onDate:(nullable NSDate *)date;
- (NSArray<NSDictionary *> *)notificationHistoryEntries;
- (void)clearNotificationHistory;

// Scheduled Messages
- (NSArray<NSDictionary *> *)scheduledMessages;
- (NSDictionary *)addScheduledMessageToChatJID:(NSString *)chatJID
                                      chatName:(nullable NSString *)chatName
                                          text:(NSString *)text
                                      fireDate:(NSDate *)fireDate
                                repeatInterval:(NSString *)repeatInterval; // @"none", @"daily", @"weekly"
- (void)updateScheduledMessageAtIndex:(NSUInteger)index status:(NSString *)status sentDate:(nullable NSDate *)sentDate nextFireDate:(nullable NSDate *)nextFireDate;
- (void)removeScheduledMessageWithID:(NSString *)jobID;

// Media Vault helpers
- (nullable NSString *)saveFileToVaultAtPath:(NSString *)sourcePath
                                    category:(NSString *)category
                               suggestedName:(nullable NSString *)name;
- (nullable NSString *)saveImageToVault:(UIImage *)image
                               category:(NSString *)category
                          suggestedName:(nullable NSString *)name;
- (NSArray<NSDictionary *> *)vaultItemsForCategory:(nullable NSString *)category;

@end

NS_ASSUME_NONNULL_END
