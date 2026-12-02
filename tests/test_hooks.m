#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#import "../include/Watusi.h"
#import "../src/WTManager.h"
#import "../src/WTPrivacyHooks.h"
#import "../src/WTAntiRevokeHooks.h"
#import "../src/WTMediaHooks.h"
#import "../src/WTConfirmationHooks.h"
#import "../src/WTInterfaceHooks.h"
#import "../src/WTLinkViewer.h"
#import "../src/WTSettingsUI.h"
#import "../src/WTAutomationEngine.h"
#import "../src/WTFeatureViewControllers.h"

@interface WTSettingsUI (WTTesting)
+ (void)hookSettingsViewController;
@end

#define WT_ASSERT(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg)); \
        exit(1); \
    } \
} while (0)

#pragma mark - Synthetic 26.46.74 Mac Catalyst Target Classes

@interface XMPPPresenceStanza : NSObject
@property (nonatomic, assign) NSUInteger presence;
@end
@implementation XMPPPresenceStanza
@end

@interface XMPPPresenceControllerMain : NSObject
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sentPresences;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sentChatStates;
@property (nonatomic, strong) NSMutableArray<NSString *> *receivedEvents;
- (void)reallySendPresenceWithNickname:(id)nickname presence:(NSUInteger)presence;
- (void)reportChatState:(NSUInteger)state forJID:(id)jid needsChatStateUpdate:(BOOL)needsUpdate isMetaAIMentioned:(BOOL)isMetaAI mentionedAgentJID:(id)agentJID;
- (void)reallyProcessPresenceStanza:(id)stanza forJID:(id)jid;
- (void)handleAvailablePresenceForClient:(id)client userJID:(id)userJID;
- (void)reallySetIncomingChatState:(NSUInteger)state forJID:(id)jid participantJID:(id)participantJID;
@end

@implementation XMPPPresenceControllerMain
- (instancetype)init {
    self = [super init];
    if (self) {
        _sentPresences = [NSMutableArray array];
        _sentChatStates = [NSMutableArray array];
        _receivedEvents = [NSMutableArray array];
    }
    return self;
}
- (void)reallySendPresenceWithNickname:(id)nickname presence:(NSUInteger)presence {
    [self.sentPresences addObject:@(presence)];
}
- (void)reportChatState:(NSUInteger)state forJID:(id)jid needsChatStateUpdate:(BOOL)needsUpdate isMetaAIMentioned:(BOOL)isMetaAI mentionedAgentJID:(id)agentJID {
    [self.sentChatStates addObject:@(state)];
}
- (void)reallyProcessPresenceStanza:(id)stanza forJID:(id)jid {
    [self.receivedEvents addObject:@"stanza"];
}
- (void)handleAvailablePresenceForClient:(id)client userJID:(id)userJID {
    [self.receivedEvents addObject:@"available"];
}
- (void)reallySetIncomingChatState:(NSUInteger)state forJID:(id)jid participantJID:(id)participantJID {
    [self.receivedEvents addObject:@"chatState"];
}
@end

@interface XMPPConnection : NSObject
@property (nonatomic) NSUInteger connectCount;
@property (nonatomic) NSUInteger reallyConnectCount;
@property (nonatomic) NSUInteger disconnectCount;
- (void)connect;
- (void)reallyConnect;
- (BOOL)connectIfPossible;
- (BOOL)allowReconnectOnReachabilityChange;
- (void)disconnect;
@end

@implementation XMPPConnection
- (void)connect { self.connectCount++; }
- (void)reallyConnect { self.reallyConnectCount++; }
- (BOOL)connectIfPossible { return YES; }
- (BOOL)allowReconnectOnReachabilityChange { return YES; }
- (void)disconnect { self.disconnectCount++; }
@end

@interface XMPPConnectionMain : XMPPConnection
@property (nonatomic) NSUInteger readReceiptCount;
@property (nonatomic) NSUInteger playedReceiptCount;
@property (nonatomic) NSUInteger viewReceiptCount;
- (void)sendReadReceiptsForMessagesIfNeeded:(NSArray *)messages;
- (void)sendReadReceiptsForMessagesIfNeeded:(NSArray *)messages peripheralDeviceOrigin:(id)origin;
- (void)sendPlayedReceiptsForMessages:(NSArray *)messages;
- (void)sendViewReceiptsForMessagesIfNeeded:(NSArray *)messages;
- (void)sendViewReceiptsForMessagesIfNeeded:(NSArray *)messages isStatusReceipt:(BOOL)isStatus;
+ (BOOL)shouldSendReadReceiptForMessage:(id)message userContext:(id)ctx;
+ (BOOL)shouldSendNonSelfReadReceiptForMessage:(id)message userContext:(id)ctx;
@end

@implementation XMPPConnectionMain
- (void)sendReadReceiptsForMessagesIfNeeded:(NSArray *)messages {
    self.readReceiptCount += messages.count;
}
- (void)sendReadReceiptsForMessagesIfNeeded:(NSArray *)messages peripheralDeviceOrigin:(id)origin {
    self.readReceiptCount += messages.count;
}
- (void)sendPlayedReceiptsForMessages:(NSArray *)messages {
    self.playedReceiptCount += messages.count;
}
- (void)sendViewReceiptsForMessagesIfNeeded:(NSArray *)messages {
    self.viewReceiptCount += messages.count;
}
- (void)sendViewReceiptsForMessagesIfNeeded:(NSArray *)messages isStatusReceipt:(BOOL)isStatus {
    self.viewReceiptCount += messages.count;
}
+ (BOOL)shouldSendReadReceiptForMessage:(id)message userContext:(id)ctx { return YES; }
+ (BOOL)shouldSendNonSelfReadReceiptForMessage:(id)message userContext:(id)ctx { return YES; }
@end

@interface WACallManager : NSObject
@property (nonatomic) NSUInteger reportedCallCount;
@property (nonatomic) NSUInteger endedWithoutRejectCount;
@property (nonatomic) NSUInteger rejectedCallCount;
- (void)reportIncomingCallFromCallerJID:(id)callerJID participantJIDs:(id)pids lidToPhoneMapping:(id)lidMap usernameMapping:(id)userMap totalGroupParticipantCount:(NSInteger)total callID:(id)callID groupJID:(id)groupJID isVideo:(BOOL)isVideo isGroupCall:(BOOL)isGroup isCallLinkCall:(BOOL)isLink isCAPICall:(BOOL)isCAPI isParticipantCoexUser:(BOOL)isCoex forceToReport:(BOOL)force isVoiceChat:(BOOL)isVoiceChat;
- (void)endIncomingCallWithoutSendingReject:(id)callID;
- (void)rejectCallWithCallID:(id)callID reason:(NSInteger)reason fromUIAction:(int)fromUI;
@end

@implementation WACallManager
- (void)reportIncomingCallFromCallerJID:(id)callerJID participantJIDs:(id)pids lidToPhoneMapping:(id)lidMap usernameMapping:(id)userMap totalGroupParticipantCount:(NSInteger)total callID:(id)callID groupJID:(id)groupJID isVideo:(BOOL)isVideo isGroupCall:(BOOL)isGroup isCallLinkCall:(BOOL)isLink isCAPICall:(BOOL)isCAPI isParticipantCoexUser:(BOOL)isCoex forceToReport:(BOOL)force isVoiceChat:(BOOL)isVoiceChat {
    self.reportedCallCount++;
}
- (void)endIncomingCallWithoutSendingReject:(id)callID {
    self.endedWithoutRejectCount++;
}
- (void)rejectCallWithCallID:(id)callID reason:(NSInteger)reason fromUIAction:(int)fromUI {
    self.rejectedCallCount++;
}
@end

@interface WAChatManager : NSObject
@property (nonatomic) NSUInteger batchReceiptCount;
@property (nonatomic) BOOL lastMarkReadSentReceipts;
- (void)sendReadReceiptsForMessagesBeforeAndIncludingMessage:(id)message inChatSession:(id)chatSession isMarkedByUser:(BOOL)markedByUser;
- (BOOL)markChatSessions:(id)chatSessions read:(BOOL)read sendReadReceipts:(BOOL)sendReadReceipts error:(NSError **)error;
@end

@implementation WAChatManager
- (void)sendReadReceiptsForMessagesBeforeAndIncludingMessage:(id)message inChatSession:(id)chatSession isMarkedByUser:(BOOL)markedByUser {
    self.batchReceiptCount++;
}
- (BOOL)markChatSessions:(id)chatSessions read:(BOOL)read sendReadReceipts:(BOOL)sendReadReceipts error:(NSError **)error {
    self.lastMarkReadSentReceipts = sendReadReceipts;
    return YES;
}
@end

@interface WAStatusXMPPService : NSObject
@property (nonatomic) NSUInteger statusReceiptCount;
@property (nonatomic) NSUInteger statusResendCount;
- (void)sendReadReceiptsForStatuses:(NSArray *)statuses;
- (void)resendPendingReadReceiptsWithMinDate:(id)minDate limit:(NSInteger)limit;
@end

@implementation WAStatusXMPPService
- (void)sendReadReceiptsForStatuses:(NSArray *)statuses {
    self.statusReceiptCount += statuses.count;
}
- (void)resendPendingReadReceiptsWithMinDate:(id)minDate limit:(NSInteger)limit {
    self.statusResendCount++;
}
@end

@interface WAStatusViewerViewController : UIViewController
@property (nonatomic) NSUInteger viewedCount;
@property (nonatomic) NSUInteger advanceCount;
@property (nonatomic) BOOL paused;
@property (nonatomic) BOOL lastInitDisableAds;
@property (nonatomic, strong) id currentStatusItem;
- (void)markCurrentStatusAsViewed;
- (BOOL)isPaused;
- (void)setPaused:(BOOL)paused;
- (void)advanceContentIfPossible;
- (BOOL)canAdvanceContent;
- (void)endAnimatingAndAdvanceIfNeeded:(BOOL)force;
- (instancetype)initWithStatus:(id)status initialStatusInfo:(id)info statusInfoItems:(id)items chainedStatusInfoItems:(id)chained autoAdvanceChatSession:(BOOL)autoAdv fromOrigin:(NSUInteger)origin originIndex:(NSInteger)idx disableAds:(BOOL)disableAds shownFromStatusDetailScreen:(BOOL)shown userContext:(id)ctx;
@end

@implementation WAStatusViewerViewController
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
}
- (void)markCurrentStatusAsViewed {
    self.viewedCount++;
}
- (BOOL)isPaused {
    return _paused;
}
- (void)setPaused:(BOOL)paused {
    _paused = paused;
}
- (void)advanceContentIfPossible {
    self.advanceCount++;
}
- (BOOL)canAdvanceContent {
    return YES;
}
- (void)endAnimatingAndAdvanceIfNeeded:(BOOL)force {
    self.advanceCount++;
}
- (instancetype)initWithStatus:(id)status initialStatusInfo:(id)info statusInfoItems:(id)items chainedStatusInfoItems:(id)chained autoAdvanceChatSession:(BOOL)autoAdv fromOrigin:(NSUInteger)origin originIndex:(NSInteger)idx disableAds:(BOOL)disableAds shownFromStatusDetailScreen:(BOOL)shown userContext:(id)ctx {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _lastInitDisableAds = disableAds;
    }
    return self;
}
@end

@interface WAStatusViewerSectionView : UIView
@property (nonatomic) NSUInteger checkAdvanceCount;
- (void)checkNeedsAdvanceToNextMessageIfNeeded;
@end
@implementation WAStatusViewerSectionView
- (void)checkNeedsAdvanceToNextMessageIfNeeded { self.checkAdvanceCount++; }
@end

@interface WAStatusViewerFooterView : UIView
@property (nonatomic) NSUInteger likeActionCount;
- (void)handleLikeAction:(id)sender;
- (void)addLikeButtonIfNeeded;
@end
@implementation WAStatusViewerFooterView
- (void)handleLikeAction:(id)sender { self.likeActionCount++; }
- (void)addLikeButtonIfNeeded {}
@end

@interface WAChatStorage : NSObject
@property (nonatomic) NSUInteger revokedCount;
@property (nonatomic) NSUInteger expiredEphemeralBatchCount;
@property (nonatomic) NSUInteger expiredViewOnceCount;
@property (nonatomic) BOOL lastRemovedOldestPin;
- (void)revokeIncomingMessage:(id)message triggeredByMessageWithID:(id)triggerID onDate:(id)onDate outOfOrder:(BOOL)outOfOrder revokedByAdminUserJID:(id)adminJID deferAction:(void (^)(void))deferAction;
- (int)setChatSession:(id)chatSession pinned:(BOOL)pinned notifyWebClient:(BOOL)notify webClientPinDate:(id)date removingOldestPinnedChatIfNeeded:(BOOL)removingOldest;
- (void)attachMessageEdit:(id)editObj stanzaID:(id)stanzaID creationDate:(id)date hasExistingChatSessionTransaction:(BOOL)tx targetMessage:(id)target;
- (void)deleteExpiredEphemeralMessages:(id)msgs forcedUIRefresh:(BOOL)refresh completion:(void (^)(void))completion;
- (void)deleteExpiredViewOnceContent:(id)msgs completion:(void (^)(void))completion;
- (BOOL)isUpdatesBadgeVisible;
- (id)fetchChatSessionForJID:(id)jid;
@end

@interface WTSyntheticChatSession : NSObject
@property (nonatomic, copy) NSString *contactJID;
@end
@implementation WTSyntheticChatSession
@end

@implementation WAChatStorage
- (void)revokeIncomingMessage:(id)message triggeredByMessageWithID:(id)triggerID onDate:(id)onDate outOfOrder:(BOOL)outOfOrder revokedByAdminUserJID:(id)adminJID deferAction:(void (^)(void))deferAction {
    self.revokedCount++;
}
- (int)setChatSession:(id)chatSession pinned:(BOOL)pinned notifyWebClient:(BOOL)notify webClientPinDate:(id)date removingOldestPinnedChatIfNeeded:(BOOL)removingOldest {
    self.lastRemovedOldestPin = removingOldest;
    return 1;
}
- (void)attachMessageEdit:(id)editObj stanzaID:(id)stanzaID creationDate:(id)date hasExistingChatSessionTransaction:(BOOL)tx targetMessage:(id)target {
    if ([editObj isKindOfClass:[NSString class]] && [target respondsToSelector:@selector(setText:)]) {
        [target setText:editObj];
    }
}
- (void)deleteExpiredEphemeralMessages:(id)msgs forcedUIRefresh:(BOOL)refresh completion:(void (^)(void))completion {
    self.expiredEphemeralBatchCount++;
    if (completion) completion();
}
- (void)deleteExpiredViewOnceContent:(id)msgs completion:(void (^)(void))completion {
    self.expiredViewOnceCount++;
    if (completion) completion();
}
- (BOOL)isUpdatesBadgeVisible { return YES; }
- (id)fetchChatSessionForJID:(id)jid {
    WTSyntheticChatSession *s = [[WTSyntheticChatSession alloc] init];
    s.contactJID = [jid isKindOfClass:[NSString class]] ? jid : [jid description];
    return s;
}
@end

@interface WAChatCellData : NSObject
@property (nonatomic, strong) NSArray *messages;
@end
@implementation WAChatCellData
@end

@interface WAMessageContainerView : UIView
@property (nonatomic, strong) UIView *backgroundBubbleView;
@property (nonatomic, strong) id cellData;
@property (nonatomic, weak) UITableViewCell *parentTableViewCell;
- (void)setCellData:(id)cellData bindingProps:(id)bindingProps alwaysHighlighted:(BOOL)alwaysHighlighted highlightedWords:(id)highlightedWords;
- (double)backgroundBubbleViewCornerRadius;
@end
@implementation WAMessageContainerView
- (void)setCellData:(id)cellData bindingProps:(id)bindingProps alwaysHighlighted:(BOOL)alwaysHighlighted highlightedWords:(id)highlightedWords {
    _cellData = cellData;
}
- (double)backgroundBubbleViewCornerRadius {
    return 10.0;
}
@end

@interface WAMessageBubbleTableViewCell : UITableViewCell
@property (nonatomic, strong) id cellData;
@property (nonatomic, strong) WAMessageContainerView *containerView;
@property (nonatomic, strong) id focusedMessage;
@property (nonatomic, strong) UIView *quickActionView;
@end
@implementation WAMessageBubbleTableViewCell
- (void)layoutSubviews {
    [super layoutSubviews];
}
- (void)prepareForReuse {
    [super prepareForReuse];
}
@end

@interface WAMultiSendMediaItemQuality : NSObject
- (NSInteger)imageMaximumEdge;
- (double)imageQuality;
- (unsigned long long)imageMaximumFileSize;
- (unsigned long long)videoMaximumFileSize;
@end
@implementation WAMultiSendMediaItemQuality
- (NSInteger)imageMaximumEdge { return 1600; }
- (double)imageQuality { return 0.8; }
- (unsigned long long)imageMaximumFileSize { return 1024ULL * 1024ULL; }
- (unsigned long long)videoMaximumFileSize { return 100ULL * 1024ULL * 1024ULL; }
@end

@interface WAImageTranscodeJarvisQualityHelper : NSObject
+ (BOOL)shouldEnableImageJarvis:(id)abProps qualityType:(NSUInteger)qualityType;
@end
@implementation WAImageTranscodeJarvisQualityHelper
+ (BOOL)shouldEnableImageJarvis:(id)abProps qualityType:(NSUInteger)qualityType { return YES; }
@end

@interface WAMediaEditorConfiguration : NSObject
- (BOOL)isHDQualitySelectionAvailable;
- (NSInteger)maxDocumentSizeMB;
@end
@implementation WAMediaEditorConfiguration
- (BOOL)isHDQualitySelectionAvailable { return NO; }
- (NSInteger)maxDocumentSizeMB { return 2048; }
@end

@interface WAABProperties : NSObject
- (NSInteger)image_max_edge;
- (NSInteger)image_quality_2;
- (BOOL)media_default_hd_upload_quality_enabled;
- (NSInteger)max_document_size_mb;
- (NSInteger)maxDocumentSizeIsBotChat:(BOOL)isBot isHatchChat:(BOOL)isHatch;
- (NSInteger)forward_score_0_1_chat_limit;
@end
@implementation WAABProperties
- (NSInteger)image_max_edge { return 1600; }
- (NSInteger)image_quality_2 { return 80; }
- (BOOL)media_default_hd_upload_quality_enabled { return NO; }
- (NSInteger)max_document_size_mb { return 2048; }
- (NSInteger)maxDocumentSizeIsBotChat:(BOOL)isBot isHatchChat:(BOOL)isHatch {
    return isBot ? 2048 : (200LL * 1024LL * 1024LL);
}
- (NSInteger)forward_score_0_1_chat_limit { return 5; }
@end

@interface WAVideoTranscoderDescriptor : NSObject
- (unsigned long long)maximumFileSize;
@end
@implementation WAVideoTranscoderDescriptor
- (unsigned long long)maximumFileSize { return 100ULL * 1024ULL * 1024ULL; }
@end

@interface WACallingExperience : NSObject
@property (nonatomic) NSUInteger directCalls;
@property (nonatomic) NSUInteger scheduledCalls;
- (void)makeOutgoingCallToJIDIfPossible:(id)jid video:(BOOL)video callUISource:(int)source;
- (void)scheduleOutgoingCallToJIDOnConnect:(id)jid video:(BOOL)video callUISource:(int)source isSiriInitiated:(BOOL)siri;
@end

@implementation WACallingExperience
- (void)makeOutgoingCallToJIDIfPossible:(id)jid video:(BOOL)video callUISource:(int)source {
    self.directCalls++;
}
- (void)scheduleOutgoingCallToJIDOnConnect:(id)jid video:(BOOL)video callUISource:(int)source isSiriInitiated:(BOOL)siri {
    self.scheduledCalls++;
}
@end

@interface WAMessageSender : NSObject
@property (nonatomic) NSUInteger textSentCount;
@property (nonatomic) NSUInteger simpleTextSentCount;
@property (nonatomic, copy) NSString *lastSentText;
@property (nonatomic) NSUInteger stickerSentCount;
@property (nonatomic) NSUInteger premiumStickerSentCount;
- (void)sendMessageWithText:(id)text multicast:(BOOL)multicast attachments:(id)attachments messageOrigin:(int)origin inChatSession:(id)chatSession statusContentOriginInfo:(id)a statusDistributionInfo:(id)b statusResharePolicy:(id)c statusNotificationInfo:(id)d statusCreativeToolsUsageInfo:(id)e;
- (void)sendMessageWithText:(id)text attachments:(id)attachments messageOrigin:(int)origin inChatSession:(id)chatSession;
- (void)sendMessageWithSticker:(id)sticker attachments:(id)attachments messageOrigin:(int)origin inChatSessions:(id)sessions fromViewController:(id)vc beforeSendCallback:(void (^)(void))before completion:(void (^)(void))completion;
- (void)sendMessageWithSticker:(id)sticker attachments:(id)attachments messageOrigin:(int)origin inChatSessions:(id)sessions fromViewController:(id)vc isPremiumMessage:(BOOL)isPremium beforeSendCallback:(void (^)(void))before completion:(void (^)(void))completion;
@end

@implementation WAMessageSender
- (void)sendMessageWithText:(id)text multicast:(BOOL)multicast attachments:(id)attachments messageOrigin:(int)origin inChatSession:(id)chatSession statusContentOriginInfo:(id)a statusDistributionInfo:(id)b statusResharePolicy:(id)c statusNotificationInfo:(id)d statusCreativeToolsUsageInfo:(id)e {
    self.textSentCount++;
}
- (void)sendMessageWithText:(id)text attachments:(id)attachments messageOrigin:(int)origin inChatSession:(id)chatSession {
    self.simpleTextSentCount++;
    self.lastSentText = [text isKindOfClass:[NSString class]] ? text : nil;
}
- (void)sendMessageWithSticker:(id)sticker attachments:(id)attachments messageOrigin:(int)origin inChatSessions:(id)sessions fromViewController:(id)vc beforeSendCallback:(void (^)(void))before completion:(void (^)(void))completion {
    self.stickerSentCount++;
}
- (void)sendMessageWithSticker:(id)sticker attachments:(id)attachments messageOrigin:(int)origin inChatSessions:(id)sessions fromViewController:(id)vc isPremiumMessage:(BOOL)isPremium beforeSendCallback:(void (^)(void))before completion:(void (^)(void))completion {
    self.premiumStickerSentCount++;
}
@end

@interface WADataFormatters : NSObject
+ (NSString *)messageDateStringFromDate:(NSDate *)date;
@end

@implementation WADataFormatters
+ (NSString *)messageDateStringFromDate:(NSDate *)date {
    return @"12:34";
}
@end

@interface WAEmojiValidator : NSObject
+ (BOOL)shouldRenderLargeEmojiForMessageType:(int)messageType paymentType:(NSUInteger)paymentType;
@end

@implementation WAEmojiValidator
+ (BOOL)shouldRenderLargeEmojiForMessageType:(int)messageType paymentType:(NSUInteger)paymentType {
    return YES;
}
@end

@interface WAMessageNotificationCenter : NSObject
@property (nonatomic) NSUInteger playedSoundCount;
@property (nonatomic) NSUInteger incomingSoundCount;
@property (nonatomic) NSUInteger presentedNotificationCount;
- (BOOL)showMessagePreview;
- (void)playOutgoingSoundEffectIfAllowedForMessage:(id)message;
- (void)playIncomingSoundEffect;
- (void)presentNotificationForMessage:(id)message isAddOnUpdate:(BOOL)isAddOn isMessageEdit:(BOOL)isEdit notificationDisplayStatus:(NSUInteger)status;
@end

@implementation WAMessageNotificationCenter
- (BOOL)showMessagePreview {
    return YES;
}
- (void)playOutgoingSoundEffectIfAllowedForMessage:(id)message {
    self.playedSoundCount++;
}
- (void)playIncomingSoundEffect {
    self.incomingSoundCount++;
}
- (void)presentNotificationForMessage:(id)message isAddOnUpdate:(BOOL)isAddOn isMessageEdit:(BOOL)isEdit notificationDisplayStatus:(NSUInteger)status {
    self.presentedNotificationCount++;
}
@end

@interface WAComposerView : UIView
@property (nonatomic, strong) UIButton *pushRecordingButton;
@end
@implementation WAComposerView
- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    if (self) { _pushRecordingButton = [UIButton buttonWithType:UIButtonTypeSystem]; }
    return self;
}
@end

@interface WAChatBar : UIView
@property (nonatomic, strong) UIButton *cameraButton;
@property (nonatomic, strong) UIButton *gimmickButton;
@property (nonatomic, strong) WAComposerView *composerView;
- (void)didAppearInViewController:(id)viewController;
@end
@implementation WAChatBar
- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _cameraButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _gimmickButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _composerView = [[WAComposerView alloc] init];
    }
    return self;
}
- (void)didAppearInViewController:(id)viewController {}
@end

@interface WAApplication : NSObject
@property (nonatomic, strong) NSMutableArray<NSURL *> *forwardedURLs;
- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL))completion;
@end

@implementation WAApplication
- (instancetype)init {
    self = [super init];
    if (self) { _forwardedURLs = [NSMutableArray array]; }
    return self;
}
- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL))completion {
    [self.forwardedURLs addObject:url];
    if (completion) completion(YES);
}
@end

@interface WAMessage ()
@property (nonatomic, copy) NSString *senderName;
@property (nonatomic, strong) id chatSession;
@property (nonatomic, assign) NSUInteger markViewOnceExpiredCalls;
@property (nonatomic, assign) NSUInteger forwardAdvanceCalls;
- (BOOL)canBeRevoked;
- (BOOL)shouldExpireViewOnceContent;
- (BOOL)isViewOnceExpired;
- (BOOL)isPastViewOnceWindow;
- (BOOL)isViewOnceOpened;
- (BOOL)canOpenViewOnceMessages;
- (void)markViewOnceMessageExpiredIfPossible;
- (void)setViewOnceMessageExpirationDate:(id)date postUpdateNotification:(BOOL)post;
- (void)advanceForwardingScoreIfPossible;
- (BOOL)needsForwardedMessageUI;
- (BOOL)isFrequentlyForwarded;
@end
@implementation WAMessage
@synthesize stanzaID = _stanzaID, chatJID = _chatJID, chatSessionJID = _chatSessionJID,
            text = _text, mediaItem = _mediaItem, isFromMe = _isFromMe,
            isRevoked = _isRevoked, isViewOnce = _isViewOnce;
- (BOOL)canBeRevoked { return NO; }
- (BOOL)shouldExpireViewOnceContent { return YES; }
- (BOOL)isViewOnceExpired { return YES; }
- (BOOL)isPastViewOnceWindow { return YES; }
- (BOOL)isViewOnceOpened { return YES; }
- (BOOL)canOpenViewOnceMessages { return NO; }
- (void)markViewOnceMessageExpiredIfPossible { self.markViewOnceExpiredCalls++; }
- (void)setViewOnceMessageExpirationDate:(id)date postUpdateNotification:(BOOL)post { self.markViewOnceExpiredCalls++; }
- (void)advanceForwardingScoreIfPossible { self.forwardAdvanceCalls++; }
- (BOOL)needsForwardedMessageUI { return YES; }
- (BOOL)isFrequentlyForwarded { return YES; }
@end

@interface WTSyntheticMessage : WAMessage
@end
@implementation WTSyntheticMessage
@end

@interface WAEphemeralMessagesController : NSObject
@property (nonatomic, assign) NSUInteger scheduledPurgeCount;
- (void)scheduleRemoveExpiredMessagesTask;
@end
@implementation WAEphemeralMessagesController
- (void)scheduleRemoveExpiredMessagesTask { self.scheduledPurgeCount++; }
@end

@interface WAStatusRevokeManager : NSObject
@property (nonatomic, assign) NSUInteger revokedStatusCount;
- (void)revokeIncomingStatus:(id)status senderJID:(id)jid;
@end
@implementation WAStatusRevokeManager
- (void)revokeIncomingStatus:(id)status senderJID:(id)jid { self.revokedStatusCount++; }
@end

@interface WADecryptedMessagePayloadMessageProcessorRevoke : NSObject
@property (nonatomic, assign) NSUInteger revokedWAStatusCount;
- (void)revokeIncomingWAStatusMessage:(id)msg senderJID:(id)jid isFromMe:(BOOL)fromMe userContext:(id)ctx;
@end
@implementation WADecryptedMessagePayloadMessageProcessorRevoke
- (void)revokeIncomingWAStatusMessage:(id)msg senderJID:(id)jid isFromMe:(BOOL)fromMe userContext:(id)ctx {
    self.revokedWAStatusCount++;
}
@end

@interface WAMediaBrowserViewController : UIViewController
@property (nonatomic, assign) NSUInteger screenshotHandledCount;
@property (nonatomic, strong) id currentMessage;
- (void)viewDidAppear:(BOOL)animated;
- (BOOL)canMediaBeSaved:(id)msg;
- (void)userDidTakeScreenshot:(id)notification;
@end
@implementation WAMediaBrowserViewController
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; }
- (BOOL)canMediaBeSaved:(id)msg { return NO; }
- (void)userDidTakeScreenshot:(id)notification { self.screenshotHandledCount++; }
@end

@interface WAViewOnceSpLogger : NSObject
@property (nonatomic, assign) NSUInteger loggedScreenshotCount;
- (void)logWamEventScreenshotAttemptWithIsBlocked:(BOOL)blocked message:(id)msg;
@end
@implementation WAViewOnceSpLogger
- (void)logWamEventScreenshotAttemptWithIsBlocked:(BOOL)blocked message:(id)msg {
    self.loggedScreenshotCount++;
}
@end

@interface WAForwardPickerViewControllerMain : UIViewController
- (BOOL)forwardPickerDataSourceShouldProhibitFrequentlyForwardedMessage:(id)msg;
@end
@implementation WAForwardPickerViewControllerMain
- (BOOL)forwardPickerDataSourceShouldProhibitFrequentlyForwardedMessage:(id)msg { return YES; }
@end

@interface WAForwardPickerSelectionPolicy : NSObject
+ (NSInteger)canSelectContact:(id)contact selectedCount:(NSInteger)selectedCount groupCount:(NSInteger)groupCount hasSelectedNewsletter:(BOOL)nl selectionLimit:(NSInteger)limit allowExceedingLimit:(BOOL)allowExceed enableGroupForwardLimit:(BOOL)enableGroupLimit groupForwardLimit:(NSInteger)groupLimit;
@end
@implementation WAForwardPickerSelectionPolicy
+ (NSInteger)canSelectContact:(id)contact selectedCount:(NSInteger)selectedCount groupCount:(NSInteger)groupCount hasSelectedNewsletter:(BOOL)nl selectionLimit:(NSInteger)limit allowExceedingLimit:(BOOL)allowExceed enableGroupForwardLimit:(BOOL)enableGroupLimit groupForwardLimit:(NSInteger)groupLimit {
    return (selectedCount < limit) ? 0 : 1;
}
@end

@interface WAForwardPickerDataSource : NSObject
- (BOOL)shouldShowFrequentlyContacted;
@end
@implementation WAForwardPickerDataSource
- (BOOL)shouldShowFrequentlyContacted { return YES; }
@end

@interface WAMediaPickerConfiguration : NSObject
@property (nonatomic, strong) id capturedSelectionLimits;
- (instancetype)initWithUserContext:(id)ctx mediaType:(NSUInteger)mt quality:(id)q origin:(NSUInteger)origin selectionLimits:(NSInteger)limits;
@end
@implementation WAMediaPickerConfiguration
- (instancetype)initWithUserContext:(id)ctx mediaType:(NSUInteger)mt quality:(id)q origin:(NSUInteger)origin selectionLimits:(NSInteger)limits {
    self = [super init];
    if (self) { _capturedSelectionLimits = @(limits); }
    return self;
}
@end

@interface WAMediaPickerCoordinator : NSObject
@property (nonatomic, assign) NSInteger capturedLimits;
@property (nonatomic, assign) BOOL capturedForceSingle;
- (instancetype)initWithOrigin:(NSUInteger)origin quality:(id)q selectionLimits:(NSInteger)limits forceSingleSelection:(BOOL)forceSingle mediaFlowSessionKey:(NSUInteger)key userContext:(id)ctx mediaType:(NSUInteger)mt;
- (NSInteger)videoSelectionLimit;
@end
@implementation WAMediaPickerCoordinator
- (instancetype)initWithOrigin:(NSUInteger)origin quality:(id)q selectionLimits:(NSInteger)limits forceSingleSelection:(BOOL)forceSingle mediaFlowSessionKey:(NSUInteger)key userContext:(id)ctx mediaType:(NSUInteger)mt {
    self = [super init];
    if (self) { _capturedLimits = limits; _capturedForceSingle = forceSingle; }
    return self;
}
- (NSInteger)videoSelectionLimit { return 30; }
@end

@interface WAPTTPlaybackControllerV2 : NSObject
@property (nonatomic, assign) BOOL lastDisableContinuous;
@property (nonatomic, assign) double lastRate;
+ (void)sendPlayedReceiptIfNeededForMessage:(id)msg userContext:(id)ctx;
- (void)togglePlaybackOfPTTForCellData:(id)cellData inMessagesController:(id)ctrl shouldDisableContinuousPlayback:(BOOL)disable userInterfaceStyle:(NSInteger)style;
- (void)setRate:(double)rate;
@end
static NSUInteger WTPTTStaticPlayedCount = 0;
@implementation WAPTTPlaybackControllerV2
+ (void)sendPlayedReceiptIfNeededForMessage:(id)msg userContext:(id)ctx { WTPTTStaticPlayedCount++; }
- (void)togglePlaybackOfPTTForCellData:(id)cellData inMessagesController:(id)ctrl shouldDisableContinuousPlayback:(BOOL)disable userInterfaceStyle:(NSInteger)style {
    self.lastDisableContinuous = disable;
}
- (void)setRate:(double)rate { self.lastRate = rate; }
@end

@interface WAPTTPlayer : NSObject
@property (nonatomic, assign) float lastRate;
- (BOOL)setRate:(float)rate;
@end
@implementation WAPTTPlayer
- (BOOL)setRate:(float)rate { self.lastRate = rate; return YES; }
@end

@interface WAContactInfoViewController : UIViewController
@property (nonatomic, strong) id contact;
- (void)viewDidAppear:(BOOL)animated;
@end
@implementation WAContactInfoViewController
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; }
@end

@interface WAChatListTableViewCell : UITableViewCell
@property (nonatomic, strong) UIImageView *imageViewContactPicture;
@end
@implementation WAChatListTableViewCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _imageViewContactPicture = [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, 40, 40)];
        [self.contentView addSubview:_imageViewContactPicture];
    }
    return self;
}
@end

@interface WAChatListViewController : UIViewController
@property (nonatomic, assign) NSUInteger showArchivedCallCount;
- (BOOL)hidesMetaAIFAB;
- (BOOL)hidesMuseFAB;
- (id)previewMessageForChatSession:(id)session;
- (void)configureCell:(id)cell forChatSession:(id)session;
- (BOOL)shouldShowArchivedChatsRow;
- (void)showAllArchivedChats;
- (void)inboxFiltersDidTapArchivedChats;
- (NSPredicate *)predicateForFetchRequest;
- (NSPredicate *)filterProvidedPredicate:(NSPredicate *)pred;
- (NSArray *)actionsForChatSession:(id)session sourceView:(id)view;
@end
@implementation WAChatListViewController
- (BOOL)hidesMetaAIFAB { return NO; }
- (BOOL)hidesMuseFAB { return NO; }
- (id)previewMessageForChatSession:(id)session { return @"Preview Text"; }
- (void)configureCell:(id)cell forChatSession:(id)session {}
- (BOOL)shouldShowArchivedChatsRow { return YES; }
- (void)showAllArchivedChats { self.showArchivedCallCount++; }
- (void)inboxFiltersDidTapArchivedChats { self.showArchivedCallCount++; }
- (NSPredicate *)predicateForFetchRequest { return [NSPredicate predicateWithValue:YES]; }
- (NSPredicate *)filterProvidedPredicate:(NSPredicate *)pred { return pred; }
- (NSArray *)actionsForChatSession:(id)session sourceView:(id)view { return @[]; }
@end

@interface WAMetaAIChatsInboxManager : NSObject
- (BOOL)shouldShowMetaAIFilter;
@end
@implementation WAMetaAIChatsInboxManager
- (BOOL)shouldShowMetaAIFilter { return YES; }
@end

@interface WAForwardPickerViewControllerMetaAI : NSObject
- (BOOL)cannotShareToMetaAI;
@end
@implementation WAForwardPickerViewControllerMetaAI
- (BOOL)cannotShareToMetaAI { return NO; }
@end

@interface WANameDirectory : NSObject
- (NSString *)fullNameForJID:(id)jid;
@end
@implementation WANameDirectory
- (NSString *)fullNameForJID:(id)jid { return @"Real Contact"; }
@end

@interface WAChatSessionExtension : NSObject
- (NSString *)displayNameOrDefaultForChatSession:(id)session;
- (NSString *)displayNameForChatSession:(id)session;
@end
@implementation WAChatSessionExtension
- (NSString *)displayNameOrDefaultForChatSession:(id)session { return @"Real Contact"; }
- (NSString *)displayNameForChatSession:(id)session { return @"Real Contact"; }
@end

@interface WAColor : NSObject
+ (UIColor *)tintColor;
+ (UIColor *)accentColor;
+ (UIColor *)incomingBubbleColor;
+ (UIColor *)outgoingBubbleColor;
+ (UIColor *)backgroundColor;
+ (UIColor *)groupTableViewBackgroundColor;
+ (UIColor *)inputBackgroundColor;
@end
@implementation WAColor
+ (UIColor *)tintColor { return UIColor.systemBlueColor; }
+ (UIColor *)accentColor { return UIColor.systemBlueColor; }
+ (UIColor *)incomingBubbleColor { return UIColor.lightGrayColor; }
+ (UIColor *)outgoingBubbleColor { return UIColor.systemGreenColor; }
+ (UIColor *)backgroundColor { return UIColor.whiteColor; }
+ (UIColor *)groupTableViewBackgroundColor { return UIColor.systemGroupedBackgroundColor; }
+ (UIColor *)inputBackgroundColor { return UIColor.secondarySystemBackgroundColor; }
@end

@interface WTSyntheticStatus : NSObject
@property (nonatomic, strong) NSURL *mediaFilePathURL;
@end
@implementation WTSyntheticStatus
@end

@interface WTSyntheticStatusItem : NSObject
@property (nonatomic, strong) WTSyntheticStatus *statusModel;
@end
@implementation WTSyntheticStatusItem
@end

@interface WATableRow : NSObject
@property (nonatomic, strong) UITableViewCell *cell;
@property (nonatomic, assign) UITableViewCellSelectionStyle selectionStyle;
- (instancetype)initWithCell:(UITableViewCell *)cell;
- (void)setSelectionStyle:(UITableViewCellSelectionStyle)style;
@end
@implementation WATableRow
- (instancetype)initWithCell:(UITableViewCell *)cell {
    self = [super init];
    if (self) { _cell = cell; }
    return self;
}
@end

@interface WATableSection : NSObject
@property (nonatomic, strong) NSMutableArray<WATableRow *> *rows;
- (void)addRow:(WATableRow *)row;
@end
@implementation WATableSection
- (instancetype)init {
    self = [super init];
    if (self) { _rows = [NSMutableArray array]; }
    return self;
}
- (void)addRow:(WATableRow *)row {
    if (row) [self.rows addObject:row];
}
@end

@interface WASettingsViewController : UIViewController
@property (nonatomic, strong) NSMutableArray<WATableSection *> *backingSections;
@property (nonatomic, assign) NSUInteger setupCallCount;
- (NSArray<WATableSection *> *)sections;
- (WATableSection *)addSection:(WATableSection *)section;
- (void)reloadAllSections;
- (void)setUpTableView;
@end
@implementation WASettingsViewController
- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (self) { _backingSections = [NSMutableArray array]; }
    return self;
}
- (NSArray<WATableSection *> *)sections {
    return [self.backingSections copy];
}
- (WATableSection *)addSection:(WATableSection *)section {
    if (section) [self.backingSections addObject:section];
    return section;
}
- (void)reloadAllSections {
    [self.backingSections removeAllObjects];
    [self setUpTableView];
}
- (void)setUpTableView {
    self.setupCallCount++;
}
@end

#pragma mark - Test Runner

int main(void) {
    @autoreleasepool {
        char tmpTemplate[] = "/tmp/watusi_test_XXXXXX";
        char *tmpDirCStr = mkdtemp(tmpTemplate);
        WT_ASSERT(tmpDirCStr != NULL, "Failed to create isolated temp config directory");
        setenv("WATUSI_CONFIG_DIR", tmpDirCStr, 1);
        NSString *tempConfigDir = [NSString stringWithUTF8String:tmpDirCStr];

        WTManager *mgr = [WTManager sharedManager];

        // Install all hook subsystems
        [WTPrivacyHooks installHooks];
        [WTAntiRevokeHooks installHooks];
        [WTMediaHooks installHooks];
        [WTConfirmationHooks installHooks];
        [WTInterfaceHooks installHooks];
        [WTSettingsUI hookSettingsViewController];

        // Verify all availability checks reflect installed 26.46.74 hooks
        WT_ASSERT([WTPrivacyHooks isFreezeLastSeenAvailable], "Freeze Last Seen hook must install");
        WT_ASSERT([WTPrivacyHooks isChatStateAvailable], "Chat State hook must install");
        WT_ASSERT([WTPrivacyHooks isReadReceiptsAvailable], "Read Receipts hook must install");
        WT_ASSERT([WTPrivacyHooks isAnonymousStatusAvailable], "Anonymous Status hook must install");
        WT_ASSERT([WTAntiRevokeHooks isAvailable], "Anti-Revoke hook must install");
        WT_ASSERT([WTAntiRevokeHooks isVisualBadgeAvailable], "Anti-Revoke visual x badge hook must install");
        WT_ASSERT([WTMediaHooks isStatusToolsAvailable], "Status Tools hook must install");
        WT_ASSERT([WTMediaHooks isUnlimitedPinsAvailable], "Unlimited Pins hook must install");
        WT_ASSERT([WTMediaHooks isFullResolutionPhotosAvailable], "Full-Resolution Photos hook must install");
        WT_ASSERT([WTMediaHooks isUnlimitedFileSizeAvailable], "Unlimited File Size hook must install");
        WT_ASSERT([WTConfirmationHooks isAvailable], "Call Confirmation hook must install");
        WT_ASSERT([WTConfirmationHooks isStickerConfirmationAvailable], "Sticker Confirmation hook must install");
        WT_ASSERT([WTInterfaceHooks isTimestampSecondsAvailable], "Timestamp Seconds hook must install");
        WT_ASSERT([WTInterfaceHooks isLargeEmojiControlAvailable], "Large Emoji hook must install");
        WT_ASSERT([WTInterfaceHooks isComposerCustomizationAvailable], "Composer Customization hook must install");
        WT_ASSERT([WTInterfaceHooks isNotificationPreviewControlAvailable], "Notification Preview hook must install");
        WT_ASSERT([WTInterfaceHooks isOutgoingSoundControlAvailable], "Outgoing Sound hook must install");
        WT_ASSERT([WTInterfaceHooks isInAppLinkRoutingAvailable], "In-App Link Routing hook must install");

        // 1. Freeze Last Seen + Chat State
        XMPPPresenceControllerMain *presence = [[XMPPPresenceControllerMain alloc] init];
        mgr.freezeLastSeen = YES;
        [presence reallySendPresenceWithNickname:@"Abi" presence:WTPresenceStateAvailable];
        [presence reallySendPresenceWithNickname:@"Abi" presence:WTPresenceStateUnavailable];
        WT_ASSERT(presence.sentPresences.count == 1 && presence.sentPresences[0].unsignedIntegerValue == WTPresenceStateUnavailable,
                  "Freeze Last Seen must block Available(1) and allow Unavailable(3)");

        mgr.freezeLastSeen = NO;
        [presence reallySendPresenceWithNickname:@"Abi" presence:WTPresenceStateAvailable];
        WT_ASSERT(presence.sentPresences.count == 2, "Disabling Freeze Last Seen must forward Available(1)");

        mgr.hideTyping = YES;
        mgr.hideRecording = YES;
        [presence reportChatState:WTChatStateComposing forJID:@"1@s.whatsapp.net" needsChatStateUpdate:YES isMetaAIMentioned:NO mentionedAgentJID:nil];
        [presence reportChatState:WTChatStateRecordingAudio forJID:@"1@s.whatsapp.net" needsChatStateUpdate:YES isMetaAIMentioned:NO mentionedAgentJID:nil];
        [presence reportChatState:WTChatStatePaused forJID:@"1@s.whatsapp.net" needsChatStateUpdate:YES isMetaAIMentioned:NO mentionedAgentJID:nil];
        WT_ASSERT(presence.sentChatStates.count == 1 && presence.sentChatStates[0].unsignedIntegerValue == WTChatStatePaused,
                  "Hide Typing/Recording must suppress Composing(1) and Recording(2) while allowing Paused(0)");

        mgr.hideTyping = NO;
        [presence reportChatState:WTChatStateComposing forJID:@"1@s.whatsapp.net" needsChatStateUpdate:YES isMetaAIMentioned:NO mentionedAgentJID:nil];
        WT_ASSERT(presence.sentChatStates.count == 2, "Disabling Hide Typing must forward Composing(1)");

        // 2. Read Receipts (Disabled + Send-on-Reply + Default) & ChatManager
        XMPPConnectionMain *conn = [[XMPPConnectionMain alloc] init];
        WAChatManager *chatMgr = [[WAChatManager alloc] init];
        WAMessageSender *sender = [[WAMessageSender alloc] init];

        WTSyntheticMessage *msg = [[WTSyntheticMessage alloc] init];
        msg.stanzaID = @"MSG-100";
        msg.chatJID = @"491701234567@s.whatsapp.net";
        msg.text = @"Hello world";

        WTSyntheticChatSession *session = [[WTSyntheticChatSession alloc] init];
        session.contactJID = @"491701234567@s.whatsapp.net";

        mgr.readReceiptPolicy = WTReceiptPolicyDisabled;
        [conn sendReadReceiptsForMessagesIfNeeded:@[msg]];
        [conn sendPlayedReceiptsForMessages:@[msg]];
        [chatMgr sendReadReceiptsForMessagesBeforeAndIncludingMessage:msg inChatSession:session isMarkedByUser:NO];
        [chatMgr markChatSessions:@[session] read:YES sendReadReceipts:YES error:nil];
        WT_ASSERT(conn.readReceiptCount == 0 && conn.playedReceiptCount == 0 && chatMgr.batchReceiptCount == 0 && !chatMgr.lastMarkReadSentReceipts,
                  "Disabled read receipt policy must block all automatic read & played receipts");

        mgr.readReceiptPolicy = WTReceiptPolicySendOnReply;
        [conn sendReadReceiptsForMessagesIfNeeded:@[msg]];
        [conn sendPlayedReceiptsForMessages:@[msg]];
        WT_ASSERT(conn.readReceiptCount == 0 && conn.playedReceiptCount == 0, "Send-on-Reply must defer receipts until reply");
        [sender sendMessageWithText:@"Reply" multicast:NO attachments:nil messageOrigin:0 inChatSession:session
            statusContentOriginInfo:nil statusDistributionInfo:nil statusResharePolicy:nil
             statusNotificationInfo:nil statusCreativeToolsUsageInfo:nil];
        WT_ASSERT(conn.readReceiptCount == 1 && conn.playedReceiptCount == 1 && sender.textSentCount == 1,
                  "Sending a text reply must flush deferred read & played receipts for that chat");

        mgr.readReceiptPolicy = WTReceiptPolicyDefault;
        [conn sendReadReceiptsForMessagesIfNeeded:@[msg]];
        WT_ASSERT(conn.readReceiptCount == 2, "Default receipt policy must forward read receipts immediately");

        // 3. Anonymous Status Viewing + Manual Seen
        WAStatusXMPPService *statusXMPP = [[WAStatusXMPPService alloc] init];
        WAStatusViewerViewController *statusVC = [[WAStatusViewerViewController alloc] init];
        mgr.anonymousStatusView = YES;
        [statusXMPP sendReadReceiptsForStatuses:@[@"S1"]];
        [statusXMPP resendPendingReadReceiptsWithMinDate:[NSDate date] limit:10];
        [statusVC markCurrentStatusAsViewed];
        WT_ASSERT(statusXMPP.statusReceiptCount == 0 && statusXMPP.statusResendCount == 0 && statusVC.viewedCount == 0,
                  "Anonymous status viewing must block status read receipts and automatic mark-viewed");

        [WTPrivacyHooks forceMarkCurrentStatusAsViewedOnController:statusVC];
        WT_ASSERT(statusVC.viewedCount == 1, "Manual Mark Seen must invoke original markCurrentStatusAsViewed once");

        // 4. Anti-Revoke + Visual Circular "x" Badge + Persistent Store
        WAChatStorage *storage = [[WAChatStorage alloc] init];
        mgr.antiRevokeMessages = YES;
        msg.isFromMe = NO;
        [storage revokeIncomingMessage:msg triggeredByMessageWithID:@"REV-1" onDate:[NSDate date]
                            outOfOrder:NO revokedByAdminUserJID:nil deferAction:nil];
        WT_ASSERT(storage.revokedCount == 0, "Anti-Revoke must block incoming revoke");
        WT_ASSERT([mgr isMessageIDRevoked:msg.stanzaID], "Revoked message ID must be tracked in manager");
        NSString *revokedPlistPath = [tempConfigDir stringByAppendingPathComponent:@"revoked_messages.plist"];
        WT_ASSERT([[NSFileManager defaultManager] fileExistsAtPath:revokedPlistPath],
                  "Revoked message IDs must persist to revoked_messages.plist");

        WAChatCellData *cellData = [[WAChatCellData alloc] init];
        cellData.messages = @[msg];
        WAMessageBubbleTableViewCell *cell = [[WAMessageBubbleTableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"bubble"];
        cell.frame = CGRectMake(0, 0, 400, 60);
        cell.contentView.frame = cell.bounds;
        WAMessageContainerView *container = [[WAMessageContainerView alloc] initWithFrame:CGRectMake(16, 8, 120, 40)];
        container.backgroundBubbleView = [[UIView alloc] initWithFrame:container.bounds];
        [container addSubview:container.backgroundBubbleView];
        container.parentTableViewCell = cell;
        [cell.contentView addSubview:container];
        cell.containerView = container;
        cell.cellData = cellData;
        [cell layoutSubviews];

        UIView *badge = [cell.contentView viewWithTag:[WTAntiRevokeHooks revokedBadgeTag]];
        WT_ASSERT([badge isKindOfClass:[UIButton class]] && !badge.hidden,
                  "Preserved incoming revoked message must display visible UIButton 'x' badge");
        WT_ASSERT(badge.frame.size.width == 28.0 && badge.frame.size.height == 28.0,
                  "Deleted indicator badge must measure 28x28 points");
        WT_ASSERT(badge.frame.origin.x >= 136.0 && fabs(CGRectGetMidY(badge.frame) - 28.0) <= 1.0,
                  "Incoming revoked badge must sit vertically centered to the right of the bubble");

        // Outgoing preserved revoked message places badge to the left of the bubble
        WTSyntheticMessage *outMsg = [[WTSyntheticMessage alloc] init];
        outMsg.stanzaID = @"MSG-OUT-200";
        outMsg.text = @"Sent and deleted";
        outMsg.isFromMe = YES;
        [storage revokeIncomingMessage:outMsg triggeredByMessageWithID:@"REV-OUT-1" onDate:[NSDate date]
                            outOfOrder:NO revokedByAdminUserJID:nil deferAction:nil];
        cellData.messages = @[outMsg];
        container.frame = CGRectMake(260, 8, 120, 40);
        container.backgroundBubbleView.frame = container.bounds;
        [container setCellData:cellData bindingProps:nil alwaysHighlighted:NO highlightedWords:nil];
        UIView *outBadge = [cell.contentView viewWithTag:[WTAntiRevokeHooks revokedBadgeTag]];
        WT_ASSERT(outBadge && !outBadge.hidden && CGRectGetMaxX(outBadge.frame) <= 260.0,
                  "Outgoing revoked badge must sit to the left of the bubble");

        [cell prepareForReuse];
        WT_ASSERT(outBadge.hidden, "Cell reuse must hide the revoked 'x' badge");

        mgr.antiRevokeMessages = NO;
        [storage revokeIncomingMessage:msg triggeredByMessageWithID:@"REV-2" onDate:[NSDate date]
                            outOfOrder:NO revokedByAdminUserJID:nil deferAction:nil];
        WT_ASSERT(storage.revokedCount == 1, "Disabling Anti-Revoke must allow revocation");

        // 5. Status Media Path Resolution + Unlimited Local Pins
        WTSyntheticStatus *st = [[WTSyntheticStatus alloc] init];
        st.mediaFilePathURL = [NSURL fileURLWithPath:@"/tmp/status_test.mp4"];
        WTSyntheticStatusItem *stItem = [[WTSyntheticStatusItem alloc] init];
        stItem.statusModel = st;
        WT_ASSERT([[WTMediaHooks resolveLocalMediaPathForStatusItem:stItem] isEqualToString:@"/tmp/status_test.mp4"],
                  "Must resolve local media path through WAStatusItem -> statusModel -> mediaFilePathURL");

        mgr.unlimitedPins = YES;
        [storage setChatSession:session pinned:YES notifyWebClient:YES webClientPinDate:[NSDate date] removingOldestPinnedChatIfNeeded:YES];
        WT_ASSERT(!storage.lastRemovedOldestPin, "Unlimited Local Pins must pass removingOldest=NO");
        mgr.unlimitedPins = NO;
        [storage setChatSession:session pinned:YES notifyWebClient:YES webClientPinDate:[NSDate date] removingOldestPinnedChatIfNeeded:YES];
        WT_ASSERT(storage.lastRemovedOldestPin, "Disabling Unlimited Local Pins must restore stock behavior");

        // 6. Confirmations disabled fast-path (calls + stickers)
        WACallingExperience *calling = [[WACallingExperience alloc] init];
        mgr.callConfirmation = NO;
        [calling makeOutgoingCallToJIDIfPossible:@"peer@s.whatsapp.net" video:NO callUISource:1];
        [calling scheduleOutgoingCallToJIDOnConnect:@"peer@s.whatsapp.net" video:YES callUISource:2 isSiriInitiated:NO];
        WT_ASSERT(calling.directCalls == 1 && calling.scheduledCalls == 1, "Disabled call confirmation must forward immediately");

        mgr.stickerConfirmation = NO;
        [sender sendMessageWithSticker:@"STK" attachments:nil messageOrigin:0 inChatSessions:@[session]
                    fromViewController:nil beforeSendCallback:nil completion:nil];
        [sender sendMessageWithSticker:@"STK" attachments:nil messageOrigin:0 inChatSessions:@[session]
                    fromViewController:nil isPremiumMessage:YES beforeSendCallback:nil completion:nil];
        WT_ASSERT(sender.stickerSentCount == 1 && sender.premiumStickerSentCount == 1,
                  "Disabled sticker confirmation must forward immediately");

        // 7. Interface & Notification Hooks
        mgr.showTimestampSeconds = NO;
        WT_ASSERT([[WADataFormatters messageDateStringFromDate:[NSDate date]] isEqualToString:@"12:34"],
                  "Disabled timestamp seconds must delegate to stock formatter");
        mgr.showTimestampSeconds = YES;
        NSString *withSec = [WADataFormatters messageDateStringFromDate:[NSDate date]];
        WT_ASSERT([withSec componentsSeparatedByString:@":"].count >= 3,
                  "Enabled timestamp seconds must include seconds (HH:mm:ss)");

        mgr.disableLargeEmoji = NO;
        WT_ASSERT([WAEmojiValidator shouldRenderLargeEmojiForMessageType:0 paymentType:0] == YES, "Stock large emoji enabled");
        mgr.disableLargeEmoji = YES;
        WT_ASSERT([WAEmojiValidator shouldRenderLargeEmojiForMessageType:0 paymentType:0] == NO, "Disable large emoji returns NO");

        WAMessageNotificationCenter *notif = [[WAMessageNotificationCenter alloc] init];
        mgr.redactNotificationPreviews = NO;
        WT_ASSERT([notif showMessagePreview] == YES, "Stock notification preview enabled");
        mgr.redactNotificationPreviews = YES;
        WT_ASSERT([notif showMessagePreview] == NO, "Redacted notification preview returns NO");

        mgr.muteOutgoingSendSound = YES;
        [notif playOutgoingSoundEffectIfAllowedForMessage:msg];
        WT_ASSERT(notif.playedSoundCount == 0, "Muted outgoing send sound must suppress sound");
        mgr.muteOutgoingSendSound = NO;
        [notif playOutgoingSoundEffectIfAllowedForMessage:msg];
        WT_ASSERT(notif.playedSoundCount == 1, "Unmuted outgoing send sound must forward");

        WAChatBar *chatBar = [[WAChatBar alloc] init];
        mgr.hideComposerCamera = YES;
        mgr.hideComposerStickers = YES;
        mgr.hideComposerMic = YES;
        [chatBar didAppearInViewController:nil];
        WT_ASSERT(chatBar.cameraButton.hidden && chatBar.gimmickButton.hidden && chatBar.composerView.pushRecordingButton.hidden,
                  "Composer customization must hide camera, sticker, and mic buttons when enabled");

        // 8. In-App Link Viewer URL Policy + WAApplication pass-through for wa.me
        WT_ASSERT([WTLinkViewer shouldOpenInAppViewer:[NSURL URLWithString:@"https://example.com/article"]],
                  "External HTTPS links must be eligible for in-app viewer");
        WT_ASSERT(![WTLinkViewer shouldOpenInAppViewer:[NSURL URLWithString:@"https://wa.me/491701234567"]],
                  "wa.me links must remain handled by host WhatsApp");
        WT_ASSERT(![WTLinkViewer shouldOpenInAppViewer:[NSURL URLWithString:@"https://web.whatsapp.com/"]],
                  "whatsapp.com links must remain handled by host WhatsApp");
        WT_ASSERT(![WTLinkViewer shouldOpenInAppViewer:[NSURL URLWithString:@"https://donate.stripe.com/test"]],
                  "stripe.com links must open in external browser rather than non-persistent WebView");
        WT_ASSERT(![WTLinkViewer shouldOpenInAppViewer:[NSURL URLWithString:@"file:///etc/passwd"]],
                  "file:// URLs must be rejected by in-app viewer");

        WAApplication *app = [[WAApplication alloc] init];
        mgr.openLinksInApp = YES;
        NSURL *waMe = [NSURL URLWithString:@"https://wa.me/491701234567"];
        [app openURL:waMe options:@{} completionHandler:nil];
        WT_ASSERT(app.forwardedURLs.count == 1 && [app.forwardedURLs[0] isEqual:waMe],
                  "wa.me deep links must pass straight through WAApplication even when openLinksInApp is ON");

        // 9. Per-Chat Touch ID Lock JID Filtering
        mgr.touchIDChatLock = YES;
        [mgr.lockedChatJIDs removeAllObjects];
        WT_ASSERT([mgr shouldRequireAuthForChatJID:@"any@s.whatsapp.net"], "Empty allowlist with lock ON protects all chats");
        [mgr setChatLocked:YES forJID:@"secret@s.whatsapp.net"];
        WT_ASSERT([mgr shouldRequireAuthForChatJID:@"secret@s.whatsapp.net"], "Locked JID must require Touch ID");
        WT_ASSERT(![mgr shouldRequireAuthForChatJID:@"public@s.whatsapp.net"], "Unlocked JID must not require Touch ID");

        // 10. WASettingsViewController Non-Recursion & Idempotent Setup
        WASettingsViewController *settingsVC = [[WASettingsViewController alloc] init];
        [settingsVC reloadAllSections];
        [settingsVC reloadAllSections];
        WT_ASSERT(settingsVC.setupCallCount == 2,
                  "setUpTableView hook must NOT recurse into reloadAllSections (expected 2 calls across 2 reloads)");
        WT_ASSERT(settingsVC.sections.count == 1,
                  "Repeated reloadAllSections must keep exactly 1 Watusi section without duplication");

        // 11. Full-Resolution Photo Sending (Unthrottled Quality)
        WAMultiSendMediaItemQuality *mediaQuality = [[WAMultiSendMediaItemQuality alloc] init];
        WAMediaEditorConfiguration *editorConfig = [[WAMediaEditorConfiguration alloc] init];
        WAABProperties *abProps = [[WAABProperties alloc] init];

        mgr.fullResolutionPhotos = YES;
        WT_ASSERT([mediaQuality imageMaximumEdge] == NSIntegerMax,
                  "Full-resolution mode must lift imageMaximumEdge to NSIntegerMax");
        WT_ASSERT(fabs([mediaQuality imageQuality] - 1.0) < 0.0001,
                  "Full-resolution mode must set imageQuality to 1.0");
        WT_ASSERT([mediaQuality imageMaximumFileSize] >= 100ULL * 1024ULL * 1024ULL,
                  "Full-resolution mode must raise imageMaximumFileSize to >= 100 MiB");
        WT_ASSERT(![WAImageTranscodeJarvisQualityHelper shouldEnableImageJarvis:abProps qualityType:0],
                  "Full-resolution mode must disable Jarvis adaptive image down-compression");
        WT_ASSERT([editorConfig isHDQualitySelectionAvailable],
                  "Full-resolution mode must enable HD quality selection");
        WT_ASSERT([abProps image_max_edge] >= 16384 && [abProps image_quality_2] == 100 &&
                  [abProps media_default_hd_upload_quality_enabled],
                  "Full-resolution mode must maximize ABProperties image edge, quality, and HD default");

        mgr.fullResolutionPhotos = NO;
        mgr.unlimitedFileSize = NO;
        WT_ASSERT([mediaQuality imageMaximumEdge] == 1600 && fabs([mediaQuality imageQuality] - 0.8) < 0.0001,
                  "Disabling Full-Resolution Photos must restore stock quality/edge");
        WT_ASSERT([WAImageTranscodeJarvisQualityHelper shouldEnableImageJarvis:abProps qualityType:0],
                  "Disabling Full-Resolution Photos must restore stock Jarvis behavior");
        WT_ASSERT(![editorConfig isHDQualitySelectionAvailable] &&
                  [abProps image_max_edge] == 1600 && [abProps image_quality_2] == 80,
                  "Disabling Full-Resolution Photos must restore stock ABProperties values");

        // 12. Unlimited Client-Side File Send Size
        WAVideoTranscoderDescriptor *transcoder = [[WAVideoTranscoderDescriptor alloc] init];
        mgr.unlimitedFileSize = YES;
        WT_ASSERT([abProps max_document_size_mb] == 1048576,
                  "Unlimited file size must raise max_document_size_mb to 1 TiB in MB");
        WT_ASSERT([abProps maxDocumentSizeIsBotChat:YES isHatchChat:NO] == 1048576,
                  "Unlimited file size must raise MB-unit maxDocumentSizeIsBotChat cleanly");
        WT_ASSERT([abProps maxDocumentSizeIsBotChat:NO isHatchChat:NO] == (NSInteger)(100ULL * 1024ULL * 1024ULL * 1024ULL),
                  "Unlimited file size must raise byte-unit maxDocumentSizeIsBotChat to 100 GiB");
        WT_ASSERT([editorConfig maxDocumentSizeMB] == 1048576,
                  "Unlimited file size must raise WAMediaEditorConfiguration.maxDocumentSizeMB");
        WT_ASSERT([mediaQuality videoMaximumFileSize] == 100ULL * 1024ULL * 1024ULL * 1024ULL &&
                  [transcoder maximumFileSize] == 100ULL * 1024ULL * 1024ULL * 1024ULL,
                  "Unlimited file size must raise video/transcoder caps to 100 GiB");

        mgr.unlimitedFileSize = NO;
        WT_ASSERT([abProps max_document_size_mb] == 2048 &&
                  [abProps maxDocumentSizeIsBotChat:NO isHatchChat:NO] == (200LL * 1024LL * 1024LL) &&
                  [editorConfig maxDocumentSizeMB] == 2048 &&
                  [mediaQuality videoMaximumFileSize] == 100ULL * 1024ULL * 1024ULL &&
                  [transcoder maximumFileSize] == 100ULL * 1024ULL * 1024ULL,
                  "Disabling Unlimited File Size must restore stock limits");

        // 13. WTSettingsViewController Media & About/Support Sections
        WTSettingsViewController *panel = [[WTSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        NSInteger sectionCount = [panel numberOfSectionsInTableView:panel.tableView];
        BOOL foundMediaSection = NO;
        for (NSInteger sec = 0; sec < sectionCount; sec++) {
            NSString *header = [panel tableView:panel.tableView titleForHeaderInSection:sec];
            if ([header isEqualToString:@"Media & Uploads"]) {
                foundMediaSection = YES;
                UITableViewCell *photoCell = [panel tableView:panel.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:sec]];
                UITableViewCell *fileCell = [panel tableView:panel.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:sec]];
                WT_ASSERT([photoCell.textLabel.text isEqualToString:@"Full-Resolution Photos"] &&
                          [fileCell.textLabel.text isEqualToString:@"Unlimited File Send Size"],
                          "Media & Uploads section must expose Full-Resolution Photos and Unlimited File Send Size");
            }
        }
        WT_ASSERT(foundMediaSection, "WTSettingsViewController must contain Media & Uploads section");

        NSInteger lastSec = sectionCount - 1;
        WT_ASSERT([[panel tableView:panel.tableView titleForHeaderInSection:lastSec] isEqualToString:@"About & Support"],
                  "Bottom section must be About & Support");
        WT_ASSERT([panel tableView:panel.tableView numberOfRowsInSection:lastSec] == 3,
                  "About & Support section must contain 3 rows");
        NSString *footer = [panel tableView:panel.tableView titleForFooterInSection:lastSec];
        WT_ASSERT([footer containsString:@"Fouad Raheb"], "Bottom footer must credit Fouad Raheb");
        UITableViewCell *ghCell = [panel tableView:panel.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:lastSec]];
        UITableViewCell *credCell = [panel tableView:panel.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:lastSec]];
        UITableViewCell *coffeeCell = [panel tableView:panel.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:lastSec]];
        WT_ASSERT([ghCell.textLabel.text isEqualToString:@"GitHub — timurabi3"] &&
                  [credCell.textLabel.text isEqualToString:@"Based on Watusi 3 by Fouad Raheb"] &&
                  [coffeeCell.textLabel.text isEqualToString:@"Buy Me a Coffee"],
                  "About & Support rows must display GitHub, Fouad Raheb credit, and Buy Me a Coffee");

        WT_ASSERT([coffeeCell.detailTextLabel.text isEqualToString:@"Donate via Stripe"],
                  "Buy Me a Coffee must show the live Stripe subtitle without a configured override");

        // 14. New Hook Availability & Safe Mode Master Bypass
        WT_ASSERT([WTPrivacyHooks isAlwaysOnlineAvailable], "Always Online hook must install");
        WT_ASSERT([WTPrivacyHooks isInternetBlockAvailable], "Block Internet Access hook must install");
        WT_ASSERT([WTPrivacyHooks isCallBlockingAvailable], "Incoming Call Blocking hook must install");
        WT_ASSERT([WTPrivacyHooks isOnlineActivityTrackingAvailable], "Online Activity Tracking hook must install");
        WT_ASSERT([WTAntiRevokeHooks isStatusAntiRevokeAvailable], "Anti-Revoke Status hook must install");
        WT_ASSERT([WTAntiRevokeHooks isEditHistoryAvailable], "Edit History hook must install");
        WT_ASSERT([WTAntiRevokeHooks isKeepDisappearingAvailable], "Keep Disappearing Messages hook must install");
        WT_ASSERT([WTAntiRevokeHooks isBypassRevokeLimitAvailable], "Bypass Revoke Time Limit hook must install");
        WT_ASSERT([WTMediaHooks isViewOnceControlsAvailable], "View Once Controls hooks must install");
        WT_ASSERT([WTMediaHooks isStatusEnhancementsAvailable], "Status Enhancement hooks must install");
        WT_ASSERT([WTMediaHooks isForwardingControlsAvailable], "Forwarding Control hooks must install");
        WT_ASSERT([WTMediaHooks isUnlimitedPhotoSelectionAvailable], "Unlimited Photo Selection hooks must install");
        WT_ASSERT([WTMediaHooks isVoiceNoteControlsAvailable], "Voice Note Control hooks must install");
        WT_ASSERT([WTMediaHooks isProfilePhotoSaverAvailable], "Profile Photo Saver hook must install");
        WT_ASSERT([WTInterfaceHooks isHideMetaAIAvailable], "Hide Meta AI hooks must install");
        WT_ASSERT([WTInterfaceHooks isChatListPrivacyAvailable], "Chat List Privacy hooks must install");
        WT_ASSERT([WTInterfaceHooks isHideChatsAvailable], "Hide Chats CoreData predicate hooks must install");
        WT_ASSERT([WTInterfaceHooks isArchiveLockAvailable], "Archive Lock hooks must install");
        WT_ASSERT([WTInterfaceHooks isQuickControlsMenuAvailable], "Quick Controls context action hook must install");
        WT_ASSERT([WTInterfaceHooks isContactsSpoofingAvailable], "Contacts Spoofing hooks must install");
        WT_ASSERT([WTInterfaceHooks isThemeEngineAvailable], "Live Theme Engine hooks must install");
        WT_ASSERT([WTInterfaceHooks isNotificationAutomationHookAvailable], "Notification History & Automation hooks must install");
        WT_ASSERT([WTInterfaceHooks isIncomingSoundControlAvailable], "Mute Incoming Sounds hook must install");

        mgr.safeMode = YES;
        mgr.freezeLastSeen = YES;
        mgr.alwaysOnline = NO;
        NSUInteger presBeforeSafe = presence.sentPresences.count;
        [presence reallySendPresenceWithNickname:@"Abi" presence:WTPresenceStateAvailable];
        WT_ASSERT(presence.sentPresences.count == presBeforeSafe + 1 &&
                  presence.sentPresences.lastObject.unsignedIntegerValue == WTPresenceStateAvailable,
                  "Safe Mode must bypass Freeze Last Seen and restore stock presence behavior");
        mgr.freezeLastSeen = NO;
        mgr.safeMode = NO;

        // 15. Always Online, Per-Chat Receipts, Played/View Receipts, Block Internet, Calls & Activity Log
        mgr.alwaysOnline = YES;
        [presence reallySendPresenceWithNickname:@"Abi" presence:WTPresenceStateUnavailable];
        WT_ASSERT(presence.sentPresences.lastObject.unsignedIntegerValue == WTPresenceStateAvailable,
                  "Always Online must rewrite Unavailable presence to Available(1)");
        mgr.alwaysOnline = NO;

        WAMessage *alwaysMsg = [[WAMessage alloc] init];
        alwaysMsg.stanzaID = @"M-ALW";
        alwaysMsg.chatJID = @"vip@s.whatsapp.net";
        WAMessage *neverMsg = [[WAMessage alloc] init];
        neverMsg.stanzaID = @"M-NEV";
        neverMsg.chatJID = @"blocked@s.whatsapp.net";

        mgr.readReceiptPolicy = WTReceiptPolicyDisabled;
        [mgr setAlwaysReadReceipts:YES forJID:@"vip@s.whatsapp.net"];
        WT_ASSERT([XMPPConnectionMain shouldSendReadReceiptForMessage:alwaysMsg userContext:nil],
                  "Per-chat Always Read Receipts override must allow class-level receipt check");
        WT_ASSERT(![XMPPConnectionMain shouldSendReadReceiptForMessage:neverMsg userContext:nil],
                  "Global Disabled policy must block non-VIP messages");

        NSUInteger rrBefore = conn.readReceiptCount;
        [conn sendReadReceiptsForMessagesIfNeeded:@[alwaysMsg, neverMsg] peripheralDeviceOrigin:nil];
        WT_ASSERT(conn.readReceiptCount == rrBefore + 1,
                  "Per-chat Always Read Receipts must selectively pass VIP receipt while suppressing non-VIP");

        mgr.readReceiptPolicy = WTReceiptPolicyDefault;
        [mgr setNeverReadReceipts:YES forJID:@"blocked@s.whatsapp.net"];
        [conn sendReadReceiptsForMessagesIfNeeded:@[alwaysMsg, neverMsg]];
        WT_ASSERT(conn.readReceiptCount == rrBefore + 2,
                  "Per-chat Never Read Receipts must selectively drop blocked JID while keeping default global ON");
        [mgr setAlwaysReadReceipts:NO forJID:@"vip@s.whatsapp.net"];
        [mgr setNeverReadReceipts:NO forJID:@"blocked@s.whatsapp.net"];

        mgr.hidePlayedReceipts = YES;
        NSUInteger prBefore = conn.playedReceiptCount;
        NSUInteger staticPRBefore = WTPTTStaticPlayedCount;
        [conn sendPlayedReceiptsForMessages:@[alwaysMsg]];
        [WAPTTPlaybackControllerV2 sendPlayedReceiptIfNeededForMessage:alwaysMsg userContext:nil];
        WT_ASSERT(conn.playedReceiptCount == prBefore && WTPTTStaticPlayedCount == staticPRBefore,
                  "Hide Played Receipts must suppress both connection and WAPTTPlaybackControllerV2 played receipts");
        mgr.hidePlayedReceipts = NO;

        // Send-on-Typing flushes deferred Send-on-Reply receipts when composing starts
        mgr.readReceiptPolicy = WTReceiptPolicySendOnReply;
        mgr.sendReceiptsOnTyping = YES;
        mgr.hideTyping = NO;
        NSUInteger rrTypingBefore = conn.readReceiptCount;
        [conn sendReadReceiptsForMessagesIfNeeded:@[alwaysMsg]];
        WT_ASSERT(conn.readReceiptCount == rrTypingBefore, "Send-on-Reply must buffer receipt prior to typing");
        [presence reportChatState:WTChatStateComposing forJID:@"vip@s.whatsapp.net" needsChatStateUpdate:YES isMetaAIMentioned:NO mentionedAgentJID:nil];
        WT_ASSERT(conn.readReceiptCount == rrTypingBefore + 1,
                  "Send Receipts on Typing must flush buffered receipts on Composing state");
        mgr.sendReceiptsOnTyping = NO;
        mgr.readReceiptPolicy = WTReceiptPolicyDefault;

        // Block Internet Access
        mgr.blockInternetAccess = YES;
        [conn connect];
        [conn reallyConnect];
        WT_ASSERT(conn.connectCount == 0 && conn.reallyConnectCount == 0 &&
                  ![conn connectIfPossible] && ![conn allowReconnectOnReachabilityChange],
                  "Block Internet Access must prevent XMPP connect, reallyConnect, connectIfPossible, and reconnect");
        [WTPrivacyHooks applyInternetBlockState:YES];
        WT_ASSERT(conn.disconnectCount == 1, "applyInternetBlockState:YES must disconnect active XMPPConnection");
        mgr.blockInternetAccess = NO;
        [WTPrivacyHooks applyInternetBlockState:NO];
        WT_ASSERT(conn.connectCount == 1 && [conn connectIfPossible],
                  "Disabling Block Internet Access must restore XMPP connections");

        // Block Incoming Calls
        WACallManager *callMgr = [[WACallManager alloc] init];
        mgr.blockIncomingCalls = YES;
        mgr.callBlockMode = WTCallBlockModeAll;
        mgr.callBlockSendReject = NO;
        [callMgr reportIncomingCallFromCallerJID:@"spammer@s.whatsapp.net" participantJIDs:nil lidToPhoneMapping:nil usernameMapping:nil totalGroupParticipantCount:2 callID:@"CALL-1" groupJID:nil isVideo:NO isGroupCall:NO isCallLinkCall:NO isCAPICall:NO isParticipantCoexUser:NO forceToReport:YES isVoiceChat:NO];
        WT_ASSERT(callMgr.reportedCallCount == 0 && callMgr.endedWithoutRejectCount == 1 && callMgr.rejectedCallCount == 0,
                  "Call blocker in silent mode must suppress call report and call endIncomingCallWithoutSendingReject");

        mgr.callBlockMode = WTCallBlockModeSelectedJIDs;
        mgr.callBlockSendReject = YES;
        [mgr setCallBlocked:YES forJID:@"blockedcaller@s.whatsapp.net"];
        [callMgr reportIncomingCallFromCallerJID:@"friend@s.whatsapp.net" participantJIDs:nil lidToPhoneMapping:nil usernameMapping:nil totalGroupParticipantCount:2 callID:@"CALL-2" groupJID:nil isVideo:NO isGroupCall:NO isCallLinkCall:NO isCAPICall:NO isParticipantCoexUser:NO forceToReport:YES isVoiceChat:NO];
        [callMgr reportIncomingCallFromCallerJID:@"blockedcaller@s.whatsapp.net" participantJIDs:nil lidToPhoneMapping:nil usernameMapping:nil totalGroupParticipantCount:2 callID:@"CALL-3" groupJID:nil isVideo:YES isGroupCall:NO isCallLinkCall:NO isCAPICall:NO isParticipantCoexUser:NO forceToReport:YES isVoiceChat:NO];
        WT_ASSERT(callMgr.reportedCallCount == 1 && callMgr.rejectedCallCount == 1,
                  "SelectedJIDs call blocker with SendReject must allow friend and busy-reject blocked caller");
        mgr.blockIncomingCalls = NO;

        // Online Activity Tracker + CSV/JSON Export
        mgr.trackOnlineActivity = YES;
        XMPPPresenceStanza *stanzaOnline = [[XMPPPresenceStanza alloc] init];
        stanzaOnline.presence = WTPresenceStateAvailable;
        [presence reallyProcessPresenceStanza:stanzaOnline forJID:@"alice@s.whatsapp.net"];
        WT_ASSERT([mgr isJIDOnlineNow:@"alice@s.whatsapp.net"] && mgr.onlineActivityEntries.count >= 1,
                  "Presence tracker must record incoming available presence and mark JID online");
        NSString *csv = [mgr exportOnlineActivityAsCSV];
        NSData *jsonData = [mgr exportOnlineActivityAsJSON];
        WT_ASSERT([csv containsString:@"alice@s.whatsapp.net"] && [csv containsString:@"online"] && jsonData.length > 10,
                  "Online activity CSV and JSON exports must contain logged events");

        // 16. Anti-Revoke Statuses, Edit History, Disappearing Messages & Bypass Revoke Limit
        mgr.antiRevokeStatuses = YES;
        WAStatusRevokeManager *statusRevokeMgr = [[WAStatusRevokeManager alloc] init];
        WADecryptedMessagePayloadMessageProcessorRevoke *payloadRevoke = [[WADecryptedMessagePayloadMessageProcessorRevoke alloc] init];
        [statusRevokeMgr revokeIncomingStatus:@"ST-REV-1" senderJID:@"bob@s.whatsapp.net"];
        [payloadRevoke revokeIncomingWAStatusMessage:@"ST-REV-2" senderJID:@"bob@s.whatsapp.net" isFromMe:NO userContext:nil];
        WT_ASSERT(statusRevokeMgr.revokedStatusCount == 0 && payloadRevoke.revokedWAStatusCount == 0 &&
                  [mgr isStatusIDRevoked:@"ST-REV-1"] && [mgr isStatusIDRevoked:@"ST-REV-2"],
                  "Keep Deleted Statuses must block incoming status revokes and record revoked status IDs");

        mgr.keepEditedMessagesHistory = YES;
        WAMessage *editMsg = [[WAMessage alloc] init];
        editMsg.stanzaID = @"MSG-EDIT-1";
        editMsg.chatJID = @"alice@s.whatsapp.net";
        editMsg.text = @"Original text v1";
        editMsg.isFromMe = NO;
        [storage attachMessageEdit:@"Edited text v2" stanzaID:@"MSG-EDIT-1" creationDate:[NSDate date] hasExistingChatSessionTransaction:YES targetMessage:editMsg];
        NSArray<NSDictionary *> *revs = [mgr editHistoryForMessageID:@"MSG-EDIT-1"];
        WT_ASSERT(revs.count == 2 && [revs[0][@"text"] isEqualToString:@"Original text v1"] &&
                  [revs[1][@"text"] isEqualToString:@"Edited text v2"],
                  "Edit History hook must record old and new revisions");

        mgr.keepDisappearingMessages = YES;
        WAMessage *ephMsg = [[WAMessage alloc] init];
        ephMsg.stanzaID = @"MSG-EPH-1";
        ephMsg.isFromMe = YES;
        [storage deleteExpiredEphemeralMessages:@[ephMsg] forcedUIRefresh:NO completion:nil];
        WAEphemeralMessagesController *ephCtrl = [[WAEphemeralMessagesController alloc] init];
        [ephCtrl scheduleRemoveExpiredMessagesTask];
        WT_ASSERT(storage.expiredEphemeralBatchCount == 0 && ephCtrl.scheduledPurgeCount == 0 &&
                  [mgr isMessageIDKeptEphemeral:@"MSG-EPH-1"],
                  "Keep Disappearing Messages must block expiry deletion and scheduled purge");

        // Verify edited & disappearing visual badges render on WAMessageBubbleTableViewCell
        cellData.messages = @[editMsg];
        container.frame = CGRectMake(16, 8, 120, 40);
        container.backgroundBubbleView.frame = container.bounds;
        [cell layoutSubviews];
        UIView *editBadge = [cell.contentView viewWithTag:[WTAntiRevokeHooks editedBadgeTag]];
        WT_ASSERT([editBadge isKindOfClass:[UIButton class]] && !editBadge.hidden,
                  "Edited message must display visible WTEditedMessageBadge");

        cellData.messages = @[ephMsg];
        [cell layoutSubviews];
        UIView *ephBadge = [cell.contentView viewWithTag:[WTAntiRevokeHooks ephemeralBadgeTag]];
        WT_ASSERT([ephBadge isKindOfClass:[UIButton class]] && !ephBadge.hidden,
                  "Kept disappearing message must display visible WTEphemeralMessageBadge");
        [cell prepareForReuse];
        WT_ASSERT(editBadge.hidden && ephBadge.hidden, "Cell reuse must hide edited & ephemeral badges");

        mgr.bypassRevokeTimeLimit = YES;
        editMsg.isFromMe = NO;
        ephMsg.isFromMe = YES;
        WT_ASSERT(![editMsg canBeRevoked] && [ephMsg canBeRevoked],
                  "Bypass Revoke Time Limit must return YES for outgoing messages without enabling it for incoming");

        // 17. View Once Controls & Status Enhancements
        mgr.unlimitedViewOnce = YES;
        mgr.allowViewOnceScreenshots = YES;
        WAMessage *voMsg = [[WAMessage alloc] init];
        voMsg.isViewOnce = YES;
        [voMsg markViewOnceMessageExpiredIfPossible];
        [storage deleteExpiredViewOnceContent:@[voMsg] completion:nil];
        WT_ASSERT(![voMsg shouldExpireViewOnceContent] && ![voMsg isViewOnceExpired] &&
                  ![voMsg isPastViewOnceWindow] && ![voMsg isViewOnceOpened] &&
                  [voMsg canOpenViewOnceMessages] && voMsg.markViewOnceExpiredCalls == 0 &&
                  storage.expiredViewOnceCount == 0,
                  "Unlimited View Once must prevent expiry/opened flags and block expiry deletion");

        WAMediaBrowserViewController *mediaBrowser = [[WAMediaBrowserViewController alloc] init];
        WAViewOnceSpLogger *voLogger = [[WAViewOnceSpLogger alloc] init];
        [mediaBrowser userDidTakeScreenshot:nil];
        [voLogger logWamEventScreenshotAttemptWithIsBlocked:YES message:voMsg];
        WT_ASSERT([mediaBrowser canMediaBeSaved:voMsg] && mediaBrowser.screenshotHandledCount == 0 &&
                  voLogger.loggedScreenshotCount == 0,
                  "Allow View Once Screenshots & Unlimited View Once must allow saving and suppress screenshot alerts/logs");

        mgr.disableStatusAutoAdvance = YES;
        mgr.hideStatusAds = YES;
        mgr.hideStatusTabBadges = YES;
        WAStatusViewerSectionView *secView = [[WAStatusViewerSectionView alloc] init];
        [statusVC advanceContentIfPossible];
        [statusVC endAnimatingAndAdvanceIfNeeded:YES];
        [secView checkNeedsAdvanceToNextMessageIfNeeded];
        WAStatusViewerViewController *adlessStatusVC = [[WAStatusViewerViewController alloc] initWithStatus:st initialStatusInfo:nil statusInfoItems:nil chainedStatusInfoItems:nil autoAdvanceChatSession:NO fromOrigin:0 originIndex:0 disableAds:NO shownFromStatusDetailScreen:NO userContext:nil];
        WT_ASSERT(![statusVC canAdvanceContent] && statusVC.advanceCount == 0 &&
                  secView.checkAdvanceCount == 0 && adlessStatusVC.lastInitDisableAds &&
                  ![storage isUpdatesBadgeVisible],
                  "Status enhancements must block auto-advance, force disableAds=YES, and hide status tab badges");

        // 18. Forwarding, Photo Picker Multi-Select & Voice Note Controls
        mgr.hideForwardedLabel = YES;
        mgr.unlimitedForwardLimit = YES;
        mgr.hideFrequentlyContacted = YES;
        mgr.unlimitedPhotoSelection = YES;
        [voMsg advanceForwardingScoreIfPossible];
        WAForwardPickerViewControllerMain *fwdMain = [[WAForwardPickerViewControllerMain alloc] init];
        WAForwardPickerDataSource *fwdDS = [[WAForwardPickerDataSource alloc] init];
        WT_ASSERT(![voMsg needsForwardedMessageUI] && ![voMsg isFrequentlyForwarded] &&
                  voMsg.forwardAdvanceCalls == 0 && [abProps forward_score_0_1_chat_limit] >= 1000 &&
                  ![fwdMain forwardPickerDataSourceShouldProhibitFrequentlyForwardedMessage:voMsg] &&
                  [WAForwardPickerSelectionPolicy canSelectContact:nil selectedCount:10 groupCount:0 hasSelectedNewsletter:NO selectionLimit:5 allowExceedingLimit:NO enableGroupForwardLimit:YES groupForwardLimit:1] == 0 &&
                  ![fwdDS shouldShowFrequentlyContacted],
                  "Forwarding hooks must strip forwarded label, raise limits, and hide Frequently Contacted");

        WAMediaPickerConfiguration *pickerCfg = [[WAMediaPickerConfiguration alloc] initWithUserContext:nil mediaType:1 quality:nil origin:0 selectionLimits:10];
        WAMediaPickerCoordinator *pickerCoord = [[WAMediaPickerCoordinator alloc] initWithOrigin:0 quality:nil selectionLimits:10 forceSingleSelection:NO mediaFlowSessionKey:1 userContext:nil mediaType:1];
        WAMediaPickerCoordinator *singleCoord = [[WAMediaPickerCoordinator alloc] initWithOrigin:0 quality:nil selectionLimits:10 forceSingleSelection:YES mediaFlowSessionKey:1 userContext:nil mediaType:1];
        WT_ASSERT([pickerCfg.capturedSelectionLimits integerValue] >= 1000 &&
                  pickerCoord.capturedLimits >= 1000 && !pickerCoord.capturedForceSingle &&
                  singleCoord.capturedForceSingle && singleCoord.capturedLimits == 10 &&
                  [pickerCoord videoSelectionLimit] >= 1000,
                  "Unlimited Photo Selection must raise multi-picker limits while respecting forceSingleSelection=YES");

        mgr.disableContinuousVoicePlayback = YES;
        mgr.defaultVoiceNoteSpeed = 1.5;
        WAPTTPlaybackControllerV2 *pttCtrl = [[WAPTTPlaybackControllerV2 alloc] init];
        WAPTTPlayer *pttPlayer = [[WAPTTPlayer alloc] init];
        [pttCtrl togglePlaybackOfPTTForCellData:nil inMessagesController:nil shouldDisableContinuousPlayback:NO userInterfaceStyle:0];
        [pttCtrl setRate:1.0];
        [pttPlayer setRate:1.0f];
        WT_ASSERT(pttCtrl.lastDisableContinuous && fabs(pttCtrl.lastRate - 1.5) < 0.01 &&
                  fabsf(pttPlayer.lastRate - 1.5f) < 0.01f,
                  "Voice note controls must force non-continuous playback and apply preferred playback rate");

        // 19. Hide Meta AI, Chat List Privacy, Online Dot, Archive Lock, Hide Chats Predicate & Contacts Spoofing
        WAChatListViewController *chatListVC = [[WAChatListViewController alloc] init];
        WAMetaAIChatsInboxManager *metaInbox = [[WAMetaAIChatsInboxManager alloc] init];
        WAForwardPickerViewControllerMetaAI *metaFwd = [[WAForwardPickerViewControllerMetaAI alloc] init];
        mgr.hideMetaAI = YES;
        WT_ASSERT([chatListVC hidesMetaAIFAB] && [chatListVC hidesMuseFAB] &&
                  ![metaInbox shouldShowMetaAIFilter] && [metaFwd cannotShareToMetaAI],
                  "Hide Meta AI must hide FABs, inbox filter, and forward-to-MetaAI option");

        mgr.hideChatListLastMessage = YES;
        mgr.hideChatListAvatars = YES;
        mgr.showOnlineIndicatorDot = YES;
        mgr.hideArchivedRow = YES;
        WTSyntheticChatSession *onlineChat = [[WTSyntheticChatSession alloc] init];
        onlineChat.contactJID = @"alice@s.whatsapp.net"; // Marked online above
        WAChatListTableViewCell *chatListCell = [[WAChatListTableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
        chatListCell.frame = CGRectMake(0, 0, 320, 64);
        [chatListVC configureCell:chatListCell forChatSession:onlineChat];
        UIView *onlineDot = [chatListCell.contentView viewWithTag:[WTInterfaceHooks onlineDotTag]];
        WT_ASSERT([chatListVC previewMessageForChatSession:onlineChat] == nil &&
                  ![chatListVC shouldShowArchivedChatsRow] &&
                  chatListCell.imageViewContactPicture.hidden &&
                  onlineDot != nil && !onlineDot.hidden,
                  "Chat list privacy hooks must hide last message preview, archived row, avatar, and show online green dot");

        [mgr setChatHidden:YES forJID:@"hidden@s.whatsapp.net"];
        NSPredicate *fetchPred = [chatListVC predicateForFetchRequest];
        WTSyntheticChatSession *hiddenSession = [[WTSyntheticChatSession alloc] init];
        hiddenSession.contactJID = @"hidden@s.whatsapp.net";
        WT_ASSERT(![fetchPred evaluateWithObject:hiddenSession] && [fetchPred evaluateWithObject:onlineChat],
                  "Hide Chats CoreData predicate must filter hidden JID while keeping normal chats visible");

        NSArray *chatActions = [chatListVC actionsForChatSession:onlineChat sourceView:nil];
        WT_ASSERT(chatActions.count == 1, "Quick Controls menu hook must append Watusi action");

        [mgr setSpoofedName:@"Alias Display" forJID:@"alice@s.whatsapp.net"];
        WANameDirectory *nameDir = [[WANameDirectory alloc] init];
        WAChatSessionExtension *sessExt = [[WAChatSessionExtension alloc] init];
        WT_ASSERT([[nameDir fullNameForJID:@"alice@s.whatsapp.net"] isEqualToString:@"Alias Display"] &&
                  [[sessExt displayNameOrDefaultForChatSession:onlineChat] isEqualToString:@"Alias Display"] &&
                  [[sessExt displayNameForChatSession:onlineChat] isEqualToString:@"Alias Display"],
                  "Contacts Spoofing must override WANameDirectory and WAChatSessionExtension names");

        // 20. Incoming Sound Mute, Notification History & Hidden Chat Suppression
        mgr.muteIncomingSounds = YES;
        [notif playIncomingSoundEffect];
        WT_ASSERT(notif.incomingSoundCount == 0, "Mute Incoming Sounds must suppress incoming chime");

        mgr.recordNotificationHistory = YES;
        mgr.redactNotificationPreviews = NO;
        WAMessage *notifNormalMsg = [[WAMessage alloc] init];
        notifNormalMsg.stanzaID = @"NOTIF-1";
        notifNormalMsg.chatJID = @"alice@s.whatsapp.net";
        notifNormalMsg.text = @"Hey Abi";
        notifNormalMsg.chatSession = onlineChat;

        WAMessage *notifHiddenMsg = [[WAMessage alloc] init];
        notifHiddenMsg.stanzaID = @"NOTIF-2";
        notifHiddenMsg.chatJID = @"hidden@s.whatsapp.net";
        notifHiddenMsg.text = @"Hidden ping";

        NSUInteger notifCountBefore = notif.presentedNotificationCount;
        [notif presentNotificationForMessage:notifNormalMsg isAddOnUpdate:NO isMessageEdit:NO notificationDisplayStatus:0];
        [notif presentNotificationForMessage:notifHiddenMsg isAddOnUpdate:NO isMessageEdit:NO notificationDisplayStatus:0];
        WT_ASSERT(notif.presentedNotificationCount == notifCountBefore + 1 &&
                  mgr.notificationHistoryEntries.count >= 1 &&
                  [mgr.notificationHistoryEntries.firstObject[@"sender"] isEqualToString:@"Alias Display"],
                  "Notifications must record history (using spoofed name) and suppress alerts for hidden chats");

        // 21. Live Theme Engine & Bubble Corner Radius
        mgr.activeThemeID = @"pure_black";
        mgr.bubbleCornerRadius = 18.0;
        [WTInterfaceHooks applyActiveThemeImmediately];
        WT_ASSERT(![[WAColor tintColor] isEqual:UIColor.systemBlueColor] &&
                  fabs([container backgroundBubbleViewCornerRadius] - 18.0) < 0.01,
                  "Theme Engine must override WAColor palette and bubble corner radius when active");
        mgr.activeThemeID = @"stock";
        mgr.bubbleCornerRadius = -1.0;
        [WTInterfaceHooks applyActiveThemeImmediately];
        WT_ASSERT([[WAColor tintColor] isEqual:UIColor.systemBlueColor] &&
                  fabs([container backgroundBubbleViewCornerRadius] - 10.0) < 0.01,
                  "Stock theme & radius=-1 must restore original WAColor and bubble radius");

        // 22. Auto Reply & Scheduled Messages Automation Engine
        WTAutomationEngine *autoEngine = [WTAutomationEngine sharedEngine];
        autoEngine.dispatchImmediatelyForTesting = YES;
        [WTAutomationEngine registerChatStorage:storage];
        [WTAutomationEngine registerMessageSender:sender];
        [autoEngine resetRateLimitsForTesting];

        mgr.autoReplyEnabled = YES;
        mgr.autoReplyMatchKeyword = @"urgent";
        mgr.autoReplyGroups = NO;
        mgr.autoReplyCooldownSeconds = 60.0;
        mgr.autoReplyText = @"Hi {name}, auto-reply at {time}";

        WAMessage *ignoredMsg = [[WAMessage alloc] init];
        ignoredMsg.chatJID = @"botpeer@s.whatsapp.net";
        ignoredMsg.senderName = @"Timur";
        ignoredMsg.text = @"casual hello";
        ignoredMsg.chatSession = onlineChat;
        [autoEngine handleIncomingMessage:ignoredMsg isAddOn:NO isEdit:NO];
        WT_ASSERT(sender.simpleTextSentCount == 0, "Auto Reply keyword filter must skip non-matching messages");

        WAMessage *matchMsg = [[WAMessage alloc] init];
        matchMsg.chatJID = @"botpeer@s.whatsapp.net";
        matchMsg.senderName = @"Timur";
        matchMsg.text = @"Need URGENT update";
        matchMsg.chatSession = onlineChat;
        [autoEngine handleIncomingMessage:matchMsg isAddOn:NO isEdit:NO];
        [autoEngine handleIncomingMessage:matchMsg isAddOn:NO isEdit:NO]; // Blocked by cooldown
        WT_ASSERT(sender.simpleTextSentCount == 1 && [sender.lastSentText hasPrefix:@"Hi Timur, auto-reply at "],
                  "Auto Reply must expand {name}/{time} variables once and enforce per-chat cooldown");
        mgr.autoReplyEnabled = NO;

        [mgr addScheduledMessageToChatJID:@"sched@s.whatsapp.net"
                                 chatName:@"Scheduled Peer"
                                     text:@"Scheduled ping"
                                 fireDate:[NSDate dateWithTimeIntervalSinceNow:-5.0]
                           repeatInterval:@"none"];
        [autoEngine processDueScheduledMessages];
        WT_ASSERT(sender.simpleTextSentCount == 2 && [sender.lastSentText isEqualToString:@"Scheduled ping"] &&
                  [mgr.scheduledMessages.firstObject[@"status"] isEqualToString:@"Sent"],
                  "Scheduled Messages engine must dispatch due message and mark status=Sent");

        // 23. Settings Search Filtering (Keywords + Live Table Sections)
        NSArray<NSDictionary<NSString *, NSString *> *> *ghostMatches = [panel filteredRowsForSearchQuery:@"ghost"];
        WT_ASSERT(ghostMatches.count >= 4, "Search for 'ghost' must surface stealth privacy rows via synonym keywords");
        [panel applySearchQuery:@"view once"];
        WT_ASSERT([panel numberOfSectionsInTableView:panel.tableView] == 2,
                  "Live table search for 'view once' must filter to matching sections only");
        [panel applySearchQuery:@""];
        WT_ASSERT([panel numberOfSectionsInTableView:panel.tableView] == sectionCount &&
                  [[panel tableView:panel.tableView titleForHeaderInSection:sectionCount - 1] isEqualToString:@"About & Support"],
                  "Clearing search must restore all settings sections with About & Support last");

        // 24. All 10 WTFeatureViewControllers Instantiate & Render Safely
        NSArray<UIViewController *> *featureVCs = @[
            [[WTMessageHistoryViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTMediaVaultViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTOnlineActivityViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTAutoReplyViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTSchedulerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTNotificationHistoryViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTStorageManagerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTHiddenChatsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTThemePickerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped],
            [[WTQuickControlsViewController alloc] initWithChatJID:@"alice@s.whatsapp.net" displayName:@"Alice"]
        ];
        for (UITableViewController *vc in featureVCs) {
            WT_ASSERT([vc isKindOfClass:[UITableViewController class]], "Feature VC must be UITableViewController");
            NSInteger sCount = [vc numberOfSectionsInTableView:vc.tableView];
            WT_ASSERT(sCount >= 1, "Feature VC must expose at least 1 section");
            NSInteger rCount = [vc tableView:vc.tableView numberOfRowsInSection:0];
            if (rCount > 0) {
                UITableViewCell *firstCell = [vc tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                WT_ASSERT(firstCell != nil, "Feature VC row 0 must render non-nil UITableViewCell");
            }
        }

        [[NSFileManager defaultManager] removeItemAtPath:tempConfigDir error:nil];

        printf("All 26.46.74 Catalyst hook regression tests passed (24 test suites verified)\n");
        return 0;
    }
}
