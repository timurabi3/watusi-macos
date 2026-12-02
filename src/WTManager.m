#import "WTManager.h"
#include <stdlib.h>

os_log_t WTLog = NULL;

const char * const kWTMessageRevokedKey = "kWTMessageRevokedKey";
const char * const kWTMessageRevokedDateKey = "kWTMessageRevokedDateKey";
const char * const kWTMessagePendingReceiptKey = "kWTMessagePendingReceiptKey";

static const NSUInteger kWTMaxMessageHistoryEntries = 1000;
static const NSUInteger kWTMaxOnlineActivityEntries = 2000;
static const NSUInteger kWTMaxNotificationHistoryEntries = 500;

@implementation WTPendingReceipt
@end

@interface WTManager ()
@property (nonatomic, strong) dispatch_queue_t syncQueue;
@property (nonatomic, copy) NSString *watusiDirectory;
@property (nonatomic, copy) NSString *mediaVaultDirectory;
@property (nonatomic, copy) NSString *configPath;
@property (nonatomic, copy) NSString *revokedStorePath;
@property (nonatomic, copy) NSString *editedStorePath;
@property (nonatomic, copy) NSString *keptEphemeralStorePath;
@property (nonatomic, copy) NSString *revokedStatusStorePath;
@property (nonatomic, copy) NSString *messageHistoryStorePath;
@property (nonatomic, copy) NSString *onlineActivityStorePath;
@property (nonatomic, copy) NSString *notificationHistoryStorePath;
@property (nonatomic, copy) NSString *scheduledMessagesStorePath;

@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDate *> *revokedMessagesByID;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *editedMessagesByID;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDate *> *keptEphemeralByID;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *revokedStatusesByID;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary *> *messageHistoryList;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *onlineActivityList;
@property (nonatomic, strong) NSMutableSet<NSString *> *onlineNowJIDs;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *notificationHistoryList;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary *> *scheduledMessagesList;
@end

@implementation WTManager

+ (instancetype)sharedManager {
    static WTManager *manager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[WTManager alloc] init];
    });
    return manager;
}

static NSMutableSet<NSString *> *WTSetFromArrayValue(id obj) {
    if (![obj isKindOfClass:[NSArray class]]) {
        return [NSMutableSet set];
    }
    NSMutableSet<NSString *> *result = [NSMutableSet set];
    for (id item in (NSArray *)obj) {
        if ([item isKindOfClass:[NSString class]] && ((NSString *)item).length > 0) {
            [result addObject:(NSString *)item];
        }
    }
    return result;
}

static NSMutableArray *WTLoadArrayPlist(NSString *path, BOOL mutableItems) {
    NSArray *raw = [NSArray arrayWithContentsOfFile:path];
    if (![raw isKindOfClass:[NSArray class]]) {
        return [NSMutableArray array];
    }
    if (!mutableItems) {
        return [raw mutableCopy];
    }
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:raw.count];
    for (id item in raw) {
        if ([item isKindOfClass:[NSDictionary class]]) {
            [out addObject:[(NSDictionary *)item mutableCopy]];
        }
    }
    return out;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        WTLog = os_log_create("com.watusi.mac", "TweakCore");
        _syncQueue = dispatch_queue_create("com.watusi.mac.syncQueue", DISPATCH_QUEUE_SERIAL);
        _pendingReceiptsByChat = [NSMutableDictionary dictionary];
        _lockedChatJIDs = [NSMutableSet set];
        _hiddenChatJIDs = [NSMutableSet set];
        _spoofedContactNames = [NSMutableDictionary dictionary];
        _alwaysReadReceiptJIDs = [NSMutableSet set];
        _neverReadReceiptJIDs = [NSMutableSet set];
        _hideTypingJIDs = [NSMutableSet set];
        _neverSendStatusSeenJIDs = [NSMutableSet set];
        _alwaysSendStatusSeenJIDs = [NSMutableSet set];
        _blockedCallJIDs = [NSMutableSet set];
        _autoReplyExcludedJIDs = [NSMutableSet set];
        _onlineNowJIDs = [NSMutableSet set];

        _revokedMessagesByID = [NSMutableDictionary dictionary];
        _editedMessagesByID = [NSMutableDictionary dictionary];
        _keptEphemeralByID = [NSMutableDictionary dictionary];
        _revokedStatusesByID = [NSMutableDictionary dictionary];

        const char *envDir = getenv("WATUSI_CONFIG_DIR");
        NSString *watusiDir = nil;
        if (envDir && envDir[0] != '\0') {
            watusiDir = [NSString stringWithUTF8String:envDir];
        } else {
            NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
            NSString *appSupport = paths.firstObject ?: NSTemporaryDirectory();
            watusiDir = [appSupport stringByAppendingPathComponent:@"WhatsApp"];
        }

        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:watusiDir withIntermediateDirectories:YES attributes:nil error:nil];

        _watusiDirectory = [watusiDir copy];
        _mediaVaultDirectory = [[watusiDir stringByAppendingPathComponent:@"MediaVault"] copy];
        [fm createDirectoryAtPath:_mediaVaultDirectory withIntermediateDirectories:YES attributes:nil error:nil];

        _configPath = [watusiDir stringByAppendingPathComponent:@"watusi_config.plist"];
        _revokedStorePath = [watusiDir stringByAppendingPathComponent:@"revoked_messages.plist"];
        _editedStorePath = [watusiDir stringByAppendingPathComponent:@"edited_messages.plist"];
        _keptEphemeralStorePath = [watusiDir stringByAppendingPathComponent:@"kept_ephemeral.plist"];
        _revokedStatusStorePath = [watusiDir stringByAppendingPathComponent:@"revoked_statuses.plist"];
        _messageHistoryStorePath = [watusiDir stringByAppendingPathComponent:@"message_history.plist"];
        _onlineActivityStorePath = [watusiDir stringByAppendingPathComponent:@"online_activity.plist"];
        _notificationHistoryStorePath = [watusiDir stringByAppendingPathComponent:@"notification_history.plist"];
        _scheduledMessagesStorePath = [watusiDir stringByAppendingPathComponent:@"scheduled_messages.plist"];

        NSDictionary *storedRevoked = [NSDictionary dictionaryWithContentsOfFile:_revokedStorePath];
        if ([storedRevoked isKindOfClass:[NSDictionary class]]) {
            [storedRevoked enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL *stop) {
                if ([key isKindOfClass:[NSString class]] && [val isKindOfClass:[NSDate class]]) {
                    _revokedMessagesByID[(NSString *)key] = (NSDate *)val;
                }
            }];
        }

        NSDictionary *storedEdits = [NSDictionary dictionaryWithContentsOfFile:_editedStorePath];
        if ([storedEdits isKindOfClass:[NSDictionary class]]) {
            [storedEdits enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL *stop) {
                if ([key isKindOfClass:[NSString class]] && [val isKindOfClass:[NSArray class]]) {
                    _editedMessagesByID[(NSString *)key] = [(NSArray *)val mutableCopy];
                }
            }];
        }

        NSDictionary *storedEphemeral = [NSDictionary dictionaryWithContentsOfFile:_keptEphemeralStorePath];
        if ([storedEphemeral isKindOfClass:[NSDictionary class]]) {
            [storedEphemeral enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL *stop) {
                if ([key isKindOfClass:[NSString class]] && [val isKindOfClass:[NSDate class]]) {
                    _keptEphemeralByID[(NSString *)key] = (NSDate *)val;
                }
            }];
        }

        NSDictionary *storedStatuses = [NSDictionary dictionaryWithContentsOfFile:_revokedStatusStorePath];
        if ([storedStatuses isKindOfClass:[NSDictionary class]]) {
            [_revokedStatusesByID addEntriesFromDictionary:storedStatuses];
        }

        _messageHistoryList = WTLoadArrayPlist(_messageHistoryStorePath, YES);
        _onlineActivityList = WTLoadArrayPlist(_onlineActivityStorePath, NO);
        _notificationHistoryList = WTLoadArrayPlist(_notificationHistoryStorePath, NO);
        _scheduledMessagesList = WTLoadArrayPlist(_scheduledMessagesStorePath, YES);

        [self loadSettings];
    }
    return self;
}

static BOOL WTBoolValue(NSDictionary *dict, NSString *key, BOOL fallback) {
    id value = dict[key];
    return value ? [value boolValue] : fallback;
}

static double WTDoubleValue(NSDictionary *dict, NSString *key, double fallback) {
    id value = dict[key];
    return value ? [value doubleValue] : fallback;
}

- (void)applyDefaultSettings {
    _safeMode = NO;
    _hideWatusiIndicators = NO;

    _freezeLastSeen = NO;
    _alwaysOnline = NO;
    _readReceiptPolicy = WTReceiptPolicyDisabled;
    _sendReceiptsOnTyping = NO;
    _hidePlayedReceipts = NO;
    _hideTyping = YES;
    _hideRecording = YES;
    _anonymousStatusView = YES;
    _blockInternetAccess = NO;
    _blockIncomingCalls = NO;
    _callBlockMode = WTCallBlockModeAll;
    _callBlockSendReject = NO;
    _trackOnlineActivity = NO;
    _onlineActivityAlerts = NO;

    _antiRevokeMessages = YES;
    _antiRevokeStatuses = YES;
    _keepEditedMessagesHistory = YES;
    _keepDisappearingMessages = NO;
    _bypassRevokeTimeLimit = NO;

    _unlimitedViewOnce = NO;
    _allowViewOnceScreenshots = NO;
    _autoSaveViewOnceToVault = NO;
    _disableStatusAutoAdvance = NO;
    _hideStatusAds = NO;
    _hideStatusTabBadges = NO;
    _confirmStatusLike = NO;
    _hideStatusQuickReactions = NO;
    _autoArchiveStatuses = NO;

    _fullResolutionPhotos = YES;
    _unlimitedFileSize = YES;
    _unlimitedPhotoSelection = NO;

    _hideForwardedLabel = NO;
    _unlimitedForwardLimit = NO;
    _hideFrequentlyContacted = NO;
    _disableContinuousVoicePlayback = NO;
    _defaultVoiceNoteSpeed = 0.0;

    _stripeDonationURL = nil;
    _callConfirmation = YES;
    _stickerConfirmation = NO;
    _openLinksInApp = NO;
    _unlimitedPins = NO;

    _showTimestampSeconds = NO;
    _disableLargeEmoji = NO;
    _hideComposerCamera = NO;
    _hideComposerStickers = NO;
    _hideComposerMic = NO;
    _hideMetaAI = NO;
    _hideChatListAvatars = NO;
    _hideChatListLastMessage = NO;
    _showOnlineIndicatorDot = NO;
    _hideArchivedRow = NO;
    _redactNotificationPreviews = NO;
    _muteOutgoingSendSound = NO;
    _muteIncomingSounds = NO;
    _recordNotificationHistory = YES;
    _activeThemeID = @"stock";
    _bubbleCornerRadius = -1.0;

    _touchIDChatLock = NO;
    _appLockTouchID = NO;
    _appSwitcherBlur = NO;
    _archiveLock = NO;

    _autoReplyEnabled = NO;
    _autoReplyText = @"";
    _autoReplyMatchKeyword = @"";
    _autoReplyGroups = NO;
    _autoReplyCooldownSeconds = 300.0;
}

- (void)loadSettings {
    dispatch_sync(self.syncQueue, ^{
        [self applyDefaultSettings];
        NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:self.configPath];
        if (!dict) {
            [self saveSettingsInternal];
            return;
        }

        _safeMode = WTBoolValue(dict, @"safeMode", NO);
        _hideWatusiIndicators = WTBoolValue(dict, @"hideWatusiIndicators", NO);

        _freezeLastSeen = WTBoolValue(dict, @"freezeLastSeen", NO);
        _alwaysOnline = WTBoolValue(dict, @"alwaysOnline", NO);
        _readReceiptPolicy = dict[@"readReceiptPolicy"]
            ? (WTReceiptPolicy)[dict[@"readReceiptPolicy"] integerValue]
            : WTReceiptPolicyDisabled;
        _sendReceiptsOnTyping = WTBoolValue(dict, @"sendReceiptsOnTyping", NO);
        _hidePlayedReceipts = WTBoolValue(dict, @"hidePlayedReceipts", NO);
        _hideTyping = WTBoolValue(dict, @"hideTyping", YES);
        _hideRecording = WTBoolValue(dict, @"hideRecording", YES);
        _anonymousStatusView = WTBoolValue(dict, @"anonymousStatusView", YES);
        _blockInternetAccess = WTBoolValue(dict, @"blockInternetAccess", NO);
        _blockIncomingCalls = WTBoolValue(dict, @"blockIncomingCalls", NO);
        _callBlockMode = dict[@"callBlockMode"]
            ? (WTCallBlockMode)[dict[@"callBlockMode"] integerValue]
            : WTCallBlockModeAll;
        _callBlockSendReject = WTBoolValue(dict, @"callBlockSendReject", NO);
        _trackOnlineActivity = WTBoolValue(dict, @"trackOnlineActivity", NO);
        _onlineActivityAlerts = WTBoolValue(dict, @"onlineActivityAlerts", NO);

        _antiRevokeMessages = WTBoolValue(dict, @"antiRevokeMessages", YES);
        _antiRevokeStatuses = WTBoolValue(dict, @"antiRevokeStatuses", YES);
        _keepEditedMessagesHistory = WTBoolValue(dict, @"keepEditedMessagesHistory", YES);
        _keepDisappearingMessages = WTBoolValue(dict, @"keepDisappearingMessages", NO);
        _bypassRevokeTimeLimit = WTBoolValue(dict, @"bypassRevokeTimeLimit", NO);

        _unlimitedViewOnce = WTBoolValue(dict, @"unlimitedViewOnce", NO);
        _allowViewOnceScreenshots = WTBoolValue(dict, @"allowViewOnceScreenshots", NO);
        _autoSaveViewOnceToVault = WTBoolValue(dict, @"autoSaveViewOnceToVault", NO);
        _disableStatusAutoAdvance = WTBoolValue(dict, @"disableStatusAutoAdvance", NO);
        _hideStatusAds = WTBoolValue(dict, @"hideStatusAds", NO);
        _hideStatusTabBadges = WTBoolValue(dict, @"hideStatusTabBadges", NO);
        _confirmStatusLike = WTBoolValue(dict, @"confirmStatusLike", NO);
        _hideStatusQuickReactions = WTBoolValue(dict, @"hideStatusQuickReactions", NO);
        _autoArchiveStatuses = WTBoolValue(dict, @"autoArchiveStatuses", NO);

        _fullResolutionPhotos = WTBoolValue(dict, @"fullResolutionPhotos", YES);
        _unlimitedFileSize = WTBoolValue(dict, @"unlimitedFileSize", YES);
        _unlimitedPhotoSelection = WTBoolValue(dict, @"unlimitedPhotoSelection", NO);

        _hideForwardedLabel = WTBoolValue(dict, @"hideForwardedLabel", NO);
        _unlimitedForwardLimit = WTBoolValue(dict, @"unlimitedForwardLimit", NO);
        _hideFrequentlyContacted = WTBoolValue(dict, @"hideFrequentlyContacted", NO);
        _disableContinuousVoicePlayback = WTBoolValue(dict, @"disableContinuousVoicePlayback", NO);
        _defaultVoiceNoteSpeed = WTDoubleValue(dict, @"defaultVoiceNoteSpeed", 0.0);

        _callConfirmation = WTBoolValue(dict, @"callConfirmation", YES);
        _stickerConfirmation = WTBoolValue(dict, @"stickerConfirmation", NO);
        _openLinksInApp = WTBoolValue(dict, @"openLinksInApp", NO);
        _unlimitedPins = WTBoolValue(dict, @"unlimitedPins", NO);

        _showTimestampSeconds = WTBoolValue(dict, @"showTimestampSeconds", NO);
        _disableLargeEmoji = WTBoolValue(dict, @"disableLargeEmoji", NO);
        _hideComposerCamera = WTBoolValue(dict, @"hideComposerCamera", NO);
        _hideComposerStickers = WTBoolValue(dict, @"hideComposerStickers", NO);
        _hideComposerMic = WTBoolValue(dict, @"hideComposerMic", NO);
        _hideMetaAI = WTBoolValue(dict, @"hideMetaAI", NO);
        _hideChatListAvatars = WTBoolValue(dict, @"hideChatListAvatars", NO);
        _hideChatListLastMessage = WTBoolValue(dict, @"hideChatListLastMessage", NO);
        _showOnlineIndicatorDot = WTBoolValue(dict, @"showOnlineIndicatorDot", NO);
        _hideArchivedRow = WTBoolValue(dict, @"hideArchivedRow", NO);
        _redactNotificationPreviews = WTBoolValue(dict, @"redactNotificationPreviews", NO);
        _muteOutgoingSendSound = WTBoolValue(dict, @"muteOutgoingSendSound", NO);
        _muteIncomingSounds = WTBoolValue(dict, @"muteIncomingSounds", NO);
        _recordNotificationHistory = WTBoolValue(dict, @"recordNotificationHistory", YES);

        id themeVal = dict[@"activeThemeID"];
        if ([themeVal isKindOfClass:[NSString class]] && ((NSString *)themeVal).length > 0) {
            _activeThemeID = [themeVal copy];
        }
        _bubbleCornerRadius = WTDoubleValue(dict, @"bubbleCornerRadius", -1.0);

        _touchIDChatLock = WTBoolValue(dict, @"touchIDChatLock", NO);
        _appLockTouchID = WTBoolValue(dict, @"appLockTouchID", NO);
        _appSwitcherBlur = WTBoolValue(dict, @"appSwitcherBlur", NO);
        _archiveLock = WTBoolValue(dict, @"archiveLock", NO);

        _autoReplyEnabled = WTBoolValue(dict, @"autoReplyEnabled", NO);
        if ([dict[@"autoReplyText"] isKindOfClass:[NSString class]]) {
            _autoReplyText = [dict[@"autoReplyText"] copy];
        }
        if ([dict[@"autoReplyMatchKeyword"] isKindOfClass:[NSString class]]) {
            _autoReplyMatchKeyword = [dict[@"autoReplyMatchKeyword"] copy];
        }
        _autoReplyGroups = WTBoolValue(dict, @"autoReplyGroups", NO);
        _autoReplyCooldownSeconds = WTDoubleValue(dict, @"autoReplyCooldownSeconds", 300.0);

        id stripeVal = dict[@"stripeDonationURL"];
        _stripeDonationURL = ([stripeVal isKindOfClass:[NSString class]] && ((NSString *)stripeVal).length > 0)
            ? [((NSString *)stripeVal) copy]
            : nil;

        _lockedChatJIDs = WTSetFromArrayValue(dict[@"lockedChatJIDs"]);
        _hiddenChatJIDs = WTSetFromArrayValue(dict[@"hiddenChatJIDs"]);
        _alwaysReadReceiptJIDs = WTSetFromArrayValue(dict[@"alwaysReadReceiptJIDs"]);
        _neverReadReceiptJIDs = WTSetFromArrayValue(dict[@"neverReadReceiptJIDs"]);
        _hideTypingJIDs = WTSetFromArrayValue(dict[@"hideTypingJIDs"]);
        _neverSendStatusSeenJIDs = WTSetFromArrayValue(dict[@"neverSendStatusSeenJIDs"]);
        _alwaysSendStatusSeenJIDs = WTSetFromArrayValue(dict[@"alwaysSendStatusSeenJIDs"]);
        _blockedCallJIDs = WTSetFromArrayValue(dict[@"blockedCallJIDs"]);
        _autoReplyExcludedJIDs = WTSetFromArrayValue(dict[@"autoReplyExcludedJIDs"]);

        id spoofs = dict[@"spoofedContactNames"];
        if ([spoofs isKindOfClass:[NSDictionary class]]) {
            [(NSDictionary *)spoofs enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
                if ([k isKindOfClass:[NSString class]] && [v isKindOfClass:[NSString class]] && ((NSString *)v).length > 0) {
                    _spoofedContactNames[(NSString *)k] = (NSString *)v;
                }
            }];
        }
    });
}

- (void)saveSettings {
    dispatch_async(self.syncQueue, ^{
        [self saveSettingsInternal];
    });
}

- (void)saveSettingsInternal {
    NSMutableDictionary *dict = [@{
        @"safeMode": @(_safeMode),
        @"hideWatusiIndicators": @(_hideWatusiIndicators),
        @"freezeLastSeen": @(_freezeLastSeen),
        @"alwaysOnline": @(_alwaysOnline),
        @"readReceiptPolicy": @(_readReceiptPolicy),
        @"sendReceiptsOnTyping": @(_sendReceiptsOnTyping),
        @"hidePlayedReceipts": @(_hidePlayedReceipts),
        @"hideTyping": @(_hideTyping),
        @"hideRecording": @(_hideRecording),
        @"anonymousStatusView": @(_anonymousStatusView),
        @"blockInternetAccess": @(_blockInternetAccess),
        @"blockIncomingCalls": @(_blockIncomingCalls),
        @"callBlockMode": @(_callBlockMode),
        @"callBlockSendReject": @(_callBlockSendReject),
        @"trackOnlineActivity": @(_trackOnlineActivity),
        @"onlineActivityAlerts": @(_onlineActivityAlerts),
        @"antiRevokeMessages": @(_antiRevokeMessages),
        @"antiRevokeStatuses": @(_antiRevokeStatuses),
        @"keepEditedMessagesHistory": @(_keepEditedMessagesHistory),
        @"keepDisappearingMessages": @(_keepDisappearingMessages),
        @"bypassRevokeTimeLimit": @(_bypassRevokeTimeLimit),
        @"unlimitedViewOnce": @(_unlimitedViewOnce),
        @"allowViewOnceScreenshots": @(_allowViewOnceScreenshots),
        @"autoSaveViewOnceToVault": @(_autoSaveViewOnceToVault),
        @"disableStatusAutoAdvance": @(_disableStatusAutoAdvance),
        @"hideStatusAds": @(_hideStatusAds),
        @"hideStatusTabBadges": @(_hideStatusTabBadges),
        @"confirmStatusLike": @(_confirmStatusLike),
        @"hideStatusQuickReactions": @(_hideStatusQuickReactions),
        @"autoArchiveStatuses": @(_autoArchiveStatuses),
        @"fullResolutionPhotos": @(_fullResolutionPhotos),
        @"unlimitedFileSize": @(_unlimitedFileSize),
        @"unlimitedPhotoSelection": @(_unlimitedPhotoSelection),
        @"hideForwardedLabel": @(_hideForwardedLabel),
        @"unlimitedForwardLimit": @(_unlimitedForwardLimit),
        @"hideFrequentlyContacted": @(_hideFrequentlyContacted),
        @"disableContinuousVoicePlayback": @(_disableContinuousVoicePlayback),
        @"defaultVoiceNoteSpeed": @(_defaultVoiceNoteSpeed),
        @"callConfirmation": @(_callConfirmation),
        @"stickerConfirmation": @(_stickerConfirmation),
        @"openLinksInApp": @(_openLinksInApp),
        @"unlimitedPins": @(_unlimitedPins),
        @"showTimestampSeconds": @(_showTimestampSeconds),
        @"disableLargeEmoji": @(_disableLargeEmoji),
        @"hideComposerCamera": @(_hideComposerCamera),
        @"hideComposerStickers": @(_hideComposerStickers),
        @"hideComposerMic": @(_hideComposerMic),
        @"hideMetaAI": @(_hideMetaAI),
        @"hideChatListAvatars": @(_hideChatListAvatars),
        @"hideChatListLastMessage": @(_hideChatListLastMessage),
        @"showOnlineIndicatorDot": @(_showOnlineIndicatorDot),
        @"hideArchivedRow": @(_hideArchivedRow),
        @"redactNotificationPreviews": @(_redactNotificationPreviews),
        @"muteOutgoingSendSound": @(_muteOutgoingSendSound),
        @"muteIncomingSounds": @(_muteIncomingSounds),
        @"recordNotificationHistory": @(_recordNotificationHistory),
        @"activeThemeID": _activeThemeID ?: @"stock",
        @"bubbleCornerRadius": @(_bubbleCornerRadius),
        @"touchIDChatLock": @(_touchIDChatLock),
        @"appLockTouchID": @(_appLockTouchID),
        @"appSwitcherBlur": @(_appSwitcherBlur),
        @"archiveLock": @(_archiveLock),
        @"autoReplyEnabled": @(_autoReplyEnabled),
        @"autoReplyText": _autoReplyText ?: @"",
        @"autoReplyMatchKeyword": _autoReplyMatchKeyword ?: @"",
        @"autoReplyGroups": @(_autoReplyGroups),
        @"autoReplyCooldownSeconds": @(_autoReplyCooldownSeconds),
        @"lockedChatJIDs": [_lockedChatJIDs allObjects],
        @"hiddenChatJIDs": [_hiddenChatJIDs allObjects],
        @"alwaysReadReceiptJIDs": [_alwaysReadReceiptJIDs allObjects],
        @"neverReadReceiptJIDs": [_neverReadReceiptJIDs allObjects],
        @"hideTypingJIDs": [_hideTypingJIDs allObjects],
        @"neverSendStatusSeenJIDs": [_neverSendStatusSeenJIDs allObjects],
        @"alwaysSendStatusSeenJIDs": [_alwaysSendStatusSeenJIDs allObjects],
        @"blockedCallJIDs": [_blockedCallJIDs allObjects],
        @"autoReplyExcludedJIDs": [_autoReplyExcludedJIDs allObjects],
        @"spoofedContactNames": [_spoofedContactNames copy],
    } mutableCopy];
    if (_stripeDonationURL.length > 0) {
        dict[@"stripeDonationURL"] = _stripeDonationURL;
    }
    [dict writeToFile:self.configPath atomically:YES];
    WTLOG("Saved Watusi configuration to %{public}@", self.configPath);
}

#pragma mark - Deferred Receipts

- (void)addPendingReceipt:(WTPendingReceipt *)receipt forChat:(NSString *)chatJID {
    if (!receipt || chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        NSMutableArray *list = self.pendingReceiptsByChat[chatJID];
        if (!list) {
            list = [NSMutableArray array];
            self.pendingReceiptsByChat[chatJID] = list;
        }
        [list addObject:receipt];
    });
}

- (NSArray<WTPendingReceipt *> *)flushPendingReceiptsForChat:(NSString *)chatJID {
    if (chatJID.length == 0) return @[];
    __block NSArray *flushed = nil;
    dispatch_sync(self.syncQueue, ^{
        flushed = [self.pendingReceiptsByChat[chatJID] copy];
        [self.pendingReceiptsByChat removeObjectForKey:chatJID];
    });
    return flushed ?: @[];
}

#pragma mark - Per-Chat Overrides & Lock/Hide/Spoof

- (WTReceiptPolicy)effectiveReceiptPolicyForChatJID:(nullable NSString *)chatJID {
    __block WTReceiptPolicy policy = self.readReceiptPolicy;
    dispatch_sync(self.syncQueue, ^{
        if (chatJID.length > 0) {
            if ([self.alwaysReadReceiptJIDs containsObject:chatJID]) {
                policy = WTReceiptPolicyDefault;
            } else if ([self.neverReadReceiptJIDs containsObject:chatJID]) {
                policy = WTReceiptPolicyDisabled;
            }
        }
    });
    return policy;
}

- (BOOL)shouldSuppressTypingForChatJID:(nullable NSString *)chatJID {
    if (self.safeMode) return NO;
    if (self.hideTyping) return YES;
    if (chatJID.length == 0) return NO;
    __block BOOL suppress = NO;
    dispatch_sync(self.syncQueue, ^{
        suppress = [self.hideTypingJIDs containsObject:chatJID];
    });
    return suppress;
}

- (BOOL)shouldSuppressStatusSeenForJID:(nullable NSString *)jid {
    if (self.safeMode) return NO;
    __block BOOL suppress = self.anonymousStatusView;
    dispatch_sync(self.syncQueue, ^{
        if (jid.length > 0) {
            if ([self.alwaysSendStatusSeenJIDs containsObject:jid]) {
                suppress = NO;
            } else if ([self.neverSendStatusSeenJIDs containsObject:jid]) {
                suppress = YES;
            }
        }
    });
    return suppress;
}

- (BOOL)shouldBlockCallFromJID:(nullable NSString *)jid {
    if (self.safeMode || !self.blockIncomingCalls) {
        return NO;
    }
    if (self.callBlockMode == WTCallBlockModeAll) {
        return YES;
    }
    if (jid.length == 0) {
        return NO;
    }
    __block BOOL blocked = NO;
    dispatch_sync(self.syncQueue, ^{
        blocked = [self.blockedCallJIDs containsObject:jid];
    });
    return blocked;
}

- (BOOL)shouldRequireAuthForChatJID:(nullable NSString *)chatJID {
    if (self.safeMode || !self.touchIDChatLock) {
        return NO;
    }
    __block BOOL required = NO;
    dispatch_sync(self.syncQueue, ^{
        if (self.lockedChatJIDs.count == 0) {
            required = YES;
        } else if (chatJID.length > 0) {
            required = [self.lockedChatJIDs containsObject:chatJID];
        }
    });
    return required;
}

- (BOOL)isChatHiddenForJID:(nullable NSString *)jid {
    if (self.safeMode || jid.length == 0) {
        return NO;
    }
    __block BOOL hidden = NO;
    dispatch_sync(self.syncQueue, ^{
        hidden = [self.hiddenChatJIDs containsObject:jid];
    });
    return hidden;
}

- (nullable NSString *)spoofedNameForJID:(nullable NSString *)jid {
    if (self.safeMode || jid.length == 0) {
        return nil;
    }
    __block NSString *name = nil;
    dispatch_sync(self.syncQueue, ^{
        name = [self.spoofedContactNames[jid] copy];
    });
    return name.length > 0 ? name : nil;
}

- (void)mutateSet:(NSMutableSet<NSString *> *)targetSet include:(BOOL)include jid:(NSString *)jid {
    if (jid.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        if (include) {
            [targetSet addObject:jid];
        } else {
            [targetSet removeObject:jid];
        }
        [self saveSettingsInternal];
    });
}

- (void)setChatLocked:(BOOL)locked forJID:(NSString *)chatJID {
    [self mutateSet:self.lockedChatJIDs include:locked jid:chatJID];
}

- (void)setChatHidden:(BOOL)hidden forJID:(NSString *)chatJID {
    [self mutateSet:self.hiddenChatJIDs include:hidden jid:chatJID];
}

- (void)setCallBlocked:(BOOL)blocked forJID:(NSString *)chatJID {
    [self mutateSet:self.blockedCallJIDs include:blocked jid:chatJID];
}

- (void)setReadReceiptOverride:(WTReceiptPolicy)policy forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        [self.alwaysReadReceiptJIDs removeObject:chatJID];
        [self.neverReadReceiptJIDs removeObject:chatJID];
        if (policy == WTReceiptPolicyDisabled) {
            [self.neverReadReceiptJIDs addObject:chatJID];
        } else if (policy == WTReceiptPolicyDefault) {
            [self.alwaysReadReceiptJIDs addObject:chatJID];
        }
        [self saveSettingsInternal];
    });
}

- (void)setAlwaysReadReceipts:(BOOL)always forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        if (always) {
            [self.alwaysReadReceiptJIDs addObject:chatJID];
            [self.neverReadReceiptJIDs removeObject:chatJID];
        } else {
            [self.alwaysReadReceiptJIDs removeObject:chatJID];
        }
        [self saveSettingsInternal];
    });
}

- (void)setNeverReadReceipts:(BOOL)never forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        if (never) {
            [self.neverReadReceiptJIDs addObject:chatJID];
            [self.alwaysReadReceiptJIDs removeObject:chatJID];
        } else {
            [self.neverReadReceiptJIDs removeObject:chatJID];
        }
        [self saveSettingsInternal];
    });
}

- (void)setNeverSendStatusSeen:(BOOL)never forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        if (never) {
            [self.neverSendStatusSeenJIDs addObject:chatJID];
            [self.alwaysSendStatusSeenJIDs removeObject:chatJID];
        } else {
            [self.neverSendStatusSeenJIDs removeObject:chatJID];
        }
        [self saveSettingsInternal];
    });
}

- (void)setAlwaysSendStatusSeen:(BOOL)always forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        if (always) {
            [self.alwaysSendStatusSeenJIDs addObject:chatJID];
            [self.neverSendStatusSeenJIDs removeObject:chatJID];
        } else {
            [self.alwaysSendStatusSeenJIDs removeObject:chatJID];
        }
        [self saveSettingsInternal];
    });
}

- (void)setSpoofedName:(nullable NSString *)name forJID:(NSString *)chatJID {
    if (chatJID.length == 0) return;
    NSString *trimmed = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    dispatch_sync(self.syncQueue, ^{
        if (trimmed.length > 0) {
            self.spoofedContactNames[chatJID] = trimmed;
        } else {
            [self.spoofedContactNames removeObjectForKey:chatJID];
        }
        [self saveSettingsInternal];
    });
}

#pragma mark - Anti-Revoke, Edit History, Disappearing & Message History

- (void)appendMessageHistoryLocked:(NSMutableDictionary *)entry {
    [self.messageHistoryList insertObject:entry atIndex:0];
    while (self.messageHistoryList.count > kWTMaxMessageHistoryEntries) {
        [self.messageHistoryList removeLastObject];
    }
    [self.messageHistoryList writeToFile:self.messageHistoryStorePath atomically:YES];
}

- (void)markMessageIDRevoked:(NSString *)messageID onDate:(nullable NSDate *)date {
    [self recordDeletedMessageID:messageID chatJID:nil sender:nil text:nil onDate:date];
}

- (void)recordDeletedMessageID:(NSString *)messageID
                       chatJID:(nullable NSString *)chatJID
                        sender:(nullable NSString *)sender
                          text:(nullable NSString *)text
                        onDate:(nullable NSDate *)date {
    if (messageID.length == 0) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        self.revokedMessagesByID[messageID] = timestamp;
        if (self.revokedStorePath.length > 0) {
            [self.revokedMessagesByID writeToFile:self.revokedStorePath atomically:YES];
        }
        NSMutableDictionary *entry = [@{
            @"id": messageID,
            @"kind": WTMessageHistoryKindDeleted,
            @"chatJID": chatJID ?: @"",
            @"sender": sender ?: (chatJID ?: @"Unknown"),
            @"text": text ?: @"[Media or attachment]",
            @"eventDate": timestamp
        } mutableCopy];
        [self appendMessageHistoryLocked:entry];
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:WTMessageHistoryDidUpdateNotification object:messageID];
}

- (nullable NSDate *)revokedDateForMessageID:(NSString *)messageID {
    if (messageID.length == 0) return nil;
    __block NSDate *result = nil;
    dispatch_sync(self.syncQueue, ^{
        result = self.revokedMessagesByID[messageID];
    });
    return result;
}

- (BOOL)isMessageIDRevoked:(nullable NSString *)messageID {
    return [self revokedDateForMessageID:messageID] != nil;
}

- (void)recordEditedMessageID:(NSString *)messageID
                      chatJID:(nullable NSString *)chatJID
                       sender:(nullable NSString *)sender
                 previousText:(nullable NSString *)previousText
                      newText:(nullable NSString *)newText
                       onDate:(nullable NSDate *)date {
    if (messageID.length == 0) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        NSMutableArray<NSDictionary *> *versions = self.editedMessagesByID[messageID];
        if (!versions) {
            versions = [NSMutableArray array];
            self.editedMessagesByID[messageID] = versions;
        }
        if (previousText.length > 0) {
            NSDictionary *last = versions.lastObject;
            if (!last || ![last[@"text"] isEqualToString:previousText]) {
                [versions addObject:@{ @"text": previousText, @"date": timestamp, @"phase": @"previous" }];
            }
        }
        if (newText.length > 0) {
            NSDictionary *last = versions.lastObject;
            if (!last || ![last[@"text"] isEqualToString:newText]) {
                [versions addObject:@{ @"text": newText, @"date": timestamp, @"phase": @"edited" }];
            }
        }
        [self.editedMessagesByID writeToFile:self.editedStorePath atomically:YES];

        NSMutableArray<NSString *> *prevTexts = [NSMutableArray array];
        for (NSDictionary *v in versions) {
            if ([v[@"text"] isKindOfClass:[NSString class]]) {
                [prevTexts addObject:v[@"text"]];
            }
        }
        NSMutableDictionary *entry = [@{
            @"id": messageID,
            @"kind": WTMessageHistoryKindEdited,
            @"chatJID": chatJID ?: @"",
            @"sender": sender ?: (chatJID ?: @"Unknown"),
            @"text": newText ?: (previousText ?: @""),
            @"previousText": previousText ?: @"",
            @"previousTexts": prevTexts,
            @"eventDate": timestamp
        } mutableCopy];
        [self appendMessageHistoryLocked:entry];
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:WTMessageHistoryDidUpdateNotification object:messageID];
}

- (NSArray<NSDictionary *> *)editHistoryForMessageID:(nullable NSString *)messageID {
    if (messageID.length == 0) return @[];
    __block NSArray *result = @[];
    dispatch_sync(self.syncQueue, ^{
        result = [self.editedMessagesByID[messageID] copy] ?: @[];
    });
    return result;
}

- (BOOL)isMessageIDEdited:(nullable NSString *)messageID {
    return [self editHistoryForMessageID:messageID].count > 0;
}

- (void)markMessageIDKeptEphemeral:(NSString *)messageID onDate:(nullable NSDate *)date {
    if (messageID.length == 0) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        self.keptEphemeralByID[messageID] = timestamp;
        [self.keptEphemeralByID writeToFile:self.keptEphemeralStorePath atomically:YES];
    });
}

- (BOOL)isMessageIDKeptEphemeral:(nullable NSString *)messageID {
    return [self keptEphemeralDateForMessageID:messageID] != nil;
}

- (nullable NSDate *)keptEphemeralDateForMessageID:(NSString *)messageID {
    if (messageID.length == 0) return nil;
    __block NSDate *result = nil;
    dispatch_sync(self.syncQueue, ^{
        result = self.keptEphemeralByID[messageID];
    });
    return result;
}

- (void)recordRevokedStatusID:(NSString *)statusID senderJID:(nullable NSString *)senderJID onDate:(nullable NSDate *)date {
    if (statusID.length == 0) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        self.revokedStatusesByID[statusID] = @{
            @"id": statusID,
            @"senderJID": senderJID ?: @"",
            @"date": timestamp
        };
        [self.revokedStatusesByID writeToFile:self.revokedStatusStorePath atomically:YES];
    });
}

- (BOOL)isStatusIDRevoked:(nullable NSString *)statusID {
    if (statusID.length == 0) return NO;
    __block BOOL found = NO;
    dispatch_sync(self.syncQueue, ^{
        found = (self.revokedStatusesByID[statusID] != nil);
    });
    return found;
}

- (NSArray<NSDictionary *> *)messageHistoryEntries {
    __block NSArray *snapshot = @[];
    dispatch_sync(self.syncQueue, ^{
        snapshot = [self.messageHistoryList copy];
    });
    return snapshot;
}

- (void)clearMessageHistory {
    dispatch_sync(self.syncQueue, ^{
        [self.messageHistoryList removeAllObjects];
        [self.messageHistoryList writeToFile:self.messageHistoryStorePath atomically:YES];
    });
}

#pragma mark - Online Activity Tracking

- (void)recordOnlineActivityEvent:(NSString *)event forJID:(NSString *)jid onDate:(nullable NSDate *)date {
    if (event.length == 0 || jid.length == 0) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        if ([event isEqualToString:@"online"] ||
            [event isEqualToString:@"composing"] ||
            [event isEqualToString:@"recording"]) {
            [self.onlineNowJIDs addObject:jid];
        } else if ([event isEqualToString:@"offline"]) {
            [self.onlineNowJIDs removeObject:jid];
        }
        NSDictionary *entry = @{
            @"jid": jid,
            @"event": event,
            @"date": timestamp
        };
        [self.onlineActivityList insertObject:entry atIndex:0];
        while (self.onlineActivityList.count > kWTMaxOnlineActivityEntries) {
            [self.onlineActivityList removeLastObject];
        }
        [self.onlineActivityList writeToFile:self.onlineActivityStorePath atomically:YES];
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:WTOnlineActivityDidUpdateNotification object:jid];
}

- (BOOL)isJIDOnlineNow:(nullable NSString *)jid {
    if (jid.length == 0) return NO;
    __block BOOL online = NO;
    dispatch_sync(self.syncQueue, ^{
        online = [self.onlineNowJIDs containsObject:jid];
    });
    return online;
}

- (NSArray<NSDictionary *> *)onlineActivityEntries {
    __block NSArray *snapshot = @[];
    dispatch_sync(self.syncQueue, ^{
        snapshot = [self.onlineActivityList copy];
    });
    return snapshot;
}

- (NSSet<NSString *> *)onlineNowJIDsSnapshot {
    __block NSSet *snapshot = [NSSet set];
    dispatch_sync(self.syncQueue, ^{
        snapshot = [self.onlineNowJIDs copy];
    });
    return snapshot;
}

- (void)clearOnlineActivity {
    dispatch_sync(self.syncQueue, ^{
        [self.onlineActivityList removeAllObjects];
        [self.onlineNowJIDs removeAllObjects];
        [self.onlineActivityList writeToFile:self.onlineActivityStorePath atomically:YES];
    });
}

- (NSString *)exportOnlineActivityAsCSV {
    NSArray<NSDictionary *> *entries = [self onlineActivityEntries];
    NSISO8601DateFormatter *fmt = [[NSISO8601DateFormatter alloc] init];
    NSMutableString *csv = [NSMutableString stringWithString:@"timestamp,jid,event\n"];
    for (NSDictionary *item in entries) {
        NSString *ts = [item[@"date"] isKindOfClass:[NSDate class]] ? [fmt stringFromDate:item[@"date"]] : @"";
        NSString *jid = [item[@"jid"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""] ?: @"";
        NSString *ev = [item[@"event"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""] ?: @"";
        [csv appendFormat:@"\"%@\",\"%@\",\"%@\"\n", ts, jid, ev];
    }
    return [csv copy];
}

- (NSData *)exportOnlineActivityAsJSON {
    NSArray<NSDictionary *> *entries = [self onlineActivityEntries];
    NSISO8601DateFormatter *fmt = [[NSISO8601DateFormatter alloc] init];
    NSMutableArray *jsonRows = [NSMutableArray arrayWithCapacity:entries.count];
    for (NSDictionary *item in entries) {
        NSString *ts = [item[@"date"] isKindOfClass:[NSDate class]] ? [fmt stringFromDate:item[@"date"]] : @"";
        [jsonRows addObject:@{
            @"timestamp": ts,
            @"jid": item[@"jid"] ?: @"",
            @"event": item[@"event"] ?: @""
        }];
    }
    return [NSJSONSerialization dataWithJSONObject:jsonRows options:NSJSONWritingPrettyPrinted error:nil] ?: [NSData data];
}

#pragma mark - Notification History

- (void)recordNotificationForChatJID:(nullable NSString *)chatJID
                              sender:(nullable NSString *)sender
                             preview:(nullable NSString *)preview
                              onDate:(nullable NSDate *)date {
    if (!self.recordNotificationHistory) return;
    NSDate *timestamp = date ?: [NSDate date];
    dispatch_sync(self.syncQueue, ^{
        [self.notificationHistoryList insertObject:@{
            @"chatJID": chatJID ?: @"",
            @"sender": sender ?: (chatJID ?: @"WhatsApp"),
            @"preview": preview ?: @"",
            @"date": timestamp
        } atIndex:0];
        while (self.notificationHistoryList.count > kWTMaxNotificationHistoryEntries) {
            [self.notificationHistoryList removeLastObject];
        }
        [self.notificationHistoryList writeToFile:self.notificationHistoryStorePath atomically:YES];
    });
}

- (NSArray<NSDictionary *> *)notificationHistoryEntries {
    __block NSArray *snapshot = @[];
    dispatch_sync(self.syncQueue, ^{
        snapshot = [self.notificationHistoryList copy];
    });
    return snapshot;
}

- (void)clearNotificationHistory {
    dispatch_sync(self.syncQueue, ^{
        [self.notificationHistoryList removeAllObjects];
        [self.notificationHistoryList writeToFile:self.notificationHistoryStorePath atomically:YES];
    });
}

#pragma mark - Scheduled Messages

- (NSArray<NSDictionary *> *)scheduledMessages {
    __block NSMutableArray *copies = [NSMutableArray array];
    dispatch_sync(self.syncQueue, ^{
        for (NSDictionary *item in self.scheduledMessagesList) {
            [copies addObject:[item copy]];
        }
    });
    return [copies copy];
}

- (NSDictionary *)addScheduledMessageToChatJID:(NSString *)chatJID
                                      chatName:(nullable NSString *)chatName
                                          text:(NSString *)text
                                      fireDate:(NSDate *)fireDate
                                repeatInterval:(NSString *)repeatInterval {
    NSString *jobID = [[NSUUID UUID] UUIDString];
    NSMutableDictionary *job = [@{
        @"id": jobID,
        @"chatJID": chatJID ?: @"",
        @"chatName": chatName.length > 0 ? chatName : (chatJID ?: @""),
        @"text": text ?: @"",
        @"fireDate": fireDate ?: [NSDate date],
        @"repeatInterval": repeatInterval.length > 0 ? repeatInterval : @"none",
        @"status": @"Pending"
    } mutableCopy];
    dispatch_sync(self.syncQueue, ^{
        [self.scheduledMessagesList addObject:job];
        [self.scheduledMessagesList writeToFile:self.scheduledMessagesStorePath atomically:YES];
    });
    return [job copy];
}

- (void)updateScheduledMessageAtIndex:(NSUInteger)index status:(NSString *)status sentDate:(nullable NSDate *)sentDate nextFireDate:(nullable NSDate *)nextFireDate {
    dispatch_sync(self.syncQueue, ^{
        if (index >= self.scheduledMessagesList.count) return;
        NSMutableDictionary *job = self.scheduledMessagesList[index];
        if (status.length > 0) job[@"status"] = status;
        if (sentDate) job[@"sentDate"] = sentDate;
        if (nextFireDate) job[@"fireDate"] = nextFireDate;
        [self.scheduledMessagesList writeToFile:self.scheduledMessagesStorePath atomically:YES];
    });
}

- (void)removeScheduledMessageWithID:(NSString *)jobID {
    if (jobID.length == 0) return;
    dispatch_sync(self.syncQueue, ^{
        NSIndexSet *matches = [self.scheduledMessagesList indexesOfObjectsPassingTest:^BOOL(NSDictionary *obj, NSUInteger idx, BOOL *stop) {
            return [obj[@"id"] isEqualToString:jobID];
        }];
        if (matches.count > 0) {
            [self.scheduledMessagesList removeObjectsAtIndexes:matches];
            [self.scheduledMessagesList writeToFile:self.scheduledMessagesStorePath atomically:YES];
        }
    });
}

#pragma mark - Media Vault

- (nullable NSString *)saveFileToVaultAtPath:(NSString *)sourcePath
                                    category:(NSString *)category
                               suggestedName:(nullable NSString *)name {
    if (sourcePath.length == 0) return nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:sourcePath]) return nil;

    NSString *catDir = [self.mediaVaultDirectory stringByAppendingPathComponent:(category.length > 0 ? category : @"Saved")];
    [fm createDirectoryAtPath:catDir withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *ext = sourcePath.pathExtension.length > 0 ? sourcePath.pathExtension : @"dat";
    NSString *base = name.length > 0
        ? [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"]
        : [NSString stringWithFormat:@"WT_%ld", (long)[[NSDate date] timeIntervalSince1970]];
    if (![base.pathExtension.lowercaseString isEqualToString:ext.lowercaseString]) {
        base = [base stringByAppendingPathExtension:ext];
    }

    NSString *dest = [catDir stringByAppendingPathComponent:base];
    NSUInteger counter = 1;
    while ([fm fileExistsAtPath:dest]) {
        NSString *stem = [base stringByDeletingPathExtension];
        dest = [catDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@_%lu.%@", stem, (unsigned long)counter++, ext]];
    }

    NSError *err = nil;
    if ([fm copyItemAtPath:sourcePath toPath:dest error:&err]) {
        WTLOG("Media Vault: saved %{public}@ -> %{public}@", category, dest);
        return dest;
    }
    WTERROR("Media Vault copy failed: %{public}@", err.localizedDescription);
    return nil;
}

- (nullable NSString *)saveImageToVault:(UIImage *)image
                               category:(NSString *)category
                          suggestedName:(nullable NSString *)name {
    if (!image) return nil;
    NSData *png = UIImagePNGRepresentation(image);
    if (!png) return nil;
    NSString *catDir = [self.mediaVaultDirectory stringByAppendingPathComponent:(category.length > 0 ? category : @"Saved")];
    [[NSFileManager defaultManager] createDirectoryAtPath:catDir withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *base = name.length > 0
        ? [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"]
        : [NSString stringWithFormat:@"WT_Image_%ld", (long)[[NSDate date] timeIntervalSince1970]];
    if (![base.pathExtension.lowercaseString isEqualToString:@"png"]) {
        base = [base stringByAppendingPathExtension:@"png"];
    }
    NSString *dest = [catDir stringByAppendingPathComponent:base];
    NSUInteger counter = 1;
    while ([[NSFileManager defaultManager] fileExistsAtPath:dest]) {
        NSString *stem = [base stringByDeletingPathExtension];
        dest = [catDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@_%lu.png", stem, (unsigned long)counter++]];
    }
    if ([png writeToFile:dest atomically:YES]) {
        WTLOG("Media Vault: saved image %{public}@", dest);
        return dest;
    }
    return nil;
}

- (NSArray<NSDictionary *> *)vaultItemsForCategory:(nullable NSString *)category {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSArray<NSString *> *categories = category.length > 0
        ? @[category]
        : ([fm contentsOfDirectoryAtPath:self.mediaVaultDirectory error:nil] ?: @[]);

    for (NSString *cat in categories) {
        NSString *catPath = [self.mediaVaultDirectory stringByAppendingPathComponent:cat];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:catPath isDirectory:&isDir] || !isDir) continue;
        NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:catPath error:nil] ?: @[];
        for (NSString *file in files) {
            if ([file hasPrefix:@"."]) continue;
            NSString *fullPath = [catPath stringByAppendingPathComponent:file];
            NSDictionary *attrs = [fm attributesOfItemAtPath:fullPath error:nil];
            [items addObject:@{
                @"name": file,
                @"category": cat,
                @"path": fullPath,
                @"size": attrs[NSFileSize] ?: @0,
                @"date": attrs[NSFileModificationDate] ?: [NSDate distantPast]
            }];
        }
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    return [items copy];
}

@end
