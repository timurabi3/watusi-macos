#import "WTAutomationEngine.h"
#import "WTManager.h"
#import "../include/Watusi.h"
#import <objc/message.h>

static __weak id WTRegisteredChatStorage = nil;
static __weak id WTRegisteredMessageSender = nil;
static const NSUInteger kWTMaxAutoRepliesPerHour = 30;

@interface WTAutomationEngine ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDate *> *lastReplyByChat;
@property (nonatomic, strong) NSMutableArray<NSDate *> *recentAutoReplyTimestamps;
@property (nonatomic, strong, nullable) NSTimer *schedulerTimer;
@end

@implementation WTAutomationEngine

+ (instancetype)sharedEngine {
    static WTAutomationEngine *engine = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        engine = [[WTAutomationEngine alloc] init];
    });
    return engine;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lastReplyByChat = [NSMutableDictionary dictionary];
        _recentAutoReplyTimestamps = [NSMutableArray array];
    }
    return self;
}

+ (void)registerChatStorage:(nullable id)storage {
    if (storage) {
        WTRegisteredChatStorage = storage;
    }
}

+ (void)registerMessageSender:(nullable id)sender {
    if (sender) {
        WTRegisteredMessageSender = sender;
    }
}

+ (nullable id)currentChatStorage {
    return WTRegisteredChatStorage;
}

+ (nullable id)currentMessageSender {
    return WTRegisteredMessageSender;
}

- (void)resetRateLimitsForTesting {
    @synchronized (self) {
        [self.lastReplyByChat removeAllObjects];
        [self.recentAutoReplyTimestamps removeAllObjects];
    }
}

+ (NSString *)normalizeChatJIDString:(NSString *)rawInput {
    NSString *trimmed = [rawInput stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) return @"";
    if ([trimmed containsString:@"@"]) return trimmed;
    NSCharacterSet *digits = NSCharacterSet.decimalDigitCharacterSet;
    NSMutableString *onlyDigits = [NSMutableString string];
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar c = [trimmed characterAtIndex:i];
        if ([digits characterIsMember:c]) {
            [onlyDigits appendFormat:@"%C", c];
        }
    }
    if (onlyDigits.length > 0) {
        return [onlyDigits stringByAppendingString:@"@s.whatsapp.net"];
    }
    return trimmed;
}

- (nullable id)resolveChatSessionForJIDString:(NSString *)chatJID {
    id storage = WTRegisteredChatStorage;
    if (!storage || chatJID.length == 0) return nil;
    SEL fetchSel = sel_registerName("fetchChatSessionForJID:");
    if (![storage respondsToSelector:fetchSel]) return nil;

    NSString *normalized = [WTAutomationEngine normalizeChatJIDString:chatJID];
    id jidArg = nil;
    Class chatJIDClass = objc_getClass("WAChatJID");
    SEL factorySel = sel_registerName("ifValidWithStringRepresentation:");
    if (chatJIDClass && [chatJIDClass respondsToSelector:factorySel]) {
        jidArg = ((id (*)(id, SEL, NSString *))objc_msgSend)(chatJIDClass, factorySel, normalized);
    }
    if (!jidArg) {
        Class userJIDClass = objc_getClass("WAUserJID");
        if (userJIDClass && [userJIDClass respondsToSelector:factorySel]) {
            jidArg = ((id (*)(id, SEL, NSString *))objc_msgSend)(userJIDClass, factorySel, normalized);
        }
    }

    id session = ((id (*)(id, SEL, id))objc_msgSend)(storage, fetchSel, jidArg ?: normalized);
    if (!session && jidArg) {
        session = ((id (*)(id, SEL, id))objc_msgSend)(storage, fetchSel, normalized);
    }
    return session;
}

- (BOOL)sendText:(NSString *)text toChatSession:(id)chatSession {
    id sender = WTRegisteredMessageSender;
    if (!sender || !chatSession || text.length == 0) return NO;
    SEL sendSel = sel_registerName("sendMessageWithText:attachments:messageOrigin:inChatSession:");
    if (![sender respondsToSelector:sendSel]) return NO;
    ((void (*)(id, SEL, id, id, int, id))objc_msgSend)(sender, sendSel, text, nil, 0, chatSession);
    return YES;
}

- (NSString *)expandTemplate:(NSString *)tpl senderName:(nullable NSString *)senderName {
    NSString *result = tpl ?: @"";
    NSDate *now = [NSDate date];
    static NSDateFormatter *timeFmt = nil;
    static NSDateFormatter *dateFmt = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        timeFmt = [[NSDateFormatter alloc] init];
        timeFmt.timeStyle = NSDateFormatterShortStyle;
        timeFmt.dateStyle = NSDateFormatterNoStyle;
        dateFmt = [[NSDateFormatter alloc] init];
        dateFmt.dateStyle = NSDateFormatterMediumStyle;
        dateFmt.timeStyle = NSDateFormatterNoStyle;
    });
    result = [result stringByReplacingOccurrencesOfString:@"{name}" withString:(senderName.length > 0 ? senderName : @"there")];
    result = [result stringByReplacingOccurrencesOfString:@"{time}" withString:[timeFmt stringFromDate:now]];
    result = [result stringByReplacingOccurrencesOfString:@"{date}" withString:[dateFmt stringFromDate:now]];
    return result;
}

- (void)handleIncomingMessage:(nullable id)message isAddOn:(BOOL)isAddOn isEdit:(BOOL)isEdit {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || !mgr.autoReplyEnabled || !message || isAddOn || isEdit) return;
    if (mgr.autoReplyText.length == 0) return;

    if ([message respondsToSelector:sel_registerName("isFromMe")]) {
        BOOL fromMe = ((BOOL (*)(id, SEL))objc_msgSend)(message, sel_registerName("isFromMe"));
        if (fromMe) return;
    }

    NSString *chatJID = WTExtractJIDString(message);
    if (chatJID.length == 0) return;

    if (!mgr.autoReplyGroups && [chatJID hasSuffix:@"@g.us"]) return;
    if ([mgr.autoReplyExcludedJIDs containsObject:chatJID]) return;

    NSString *incomingText = WTExtractMessageText(message);
    if (mgr.autoReplyMatchKeyword.length > 0) {
        if (incomingText.length == 0 ||
            [incomingText rangeOfString:mgr.autoReplyMatchKeyword options:NSCaseInsensitiveSearch].location == NSNotFound) {
            return;
        }
    }

    NSString *senderName = WTExtractMessageSenderName(message);
    NSString *rendered = [self expandTemplate:mgr.autoReplyText senderName:senderName];
    if (rendered.length == 0) return;

    // Loop protection: do not echo if the incoming text matches our auto-reply
    if (incomingText.length > 0 && [incomingText isEqualToString:rendered]) {
        return;
    }

    NSDate *now = [NSDate date];
    @synchronized (self) {
        NSDate *last = self.lastReplyByChat[chatJID];
        if (last && [now timeIntervalSinceDate:last] < mgr.autoReplyCooldownSeconds) {
            return;
        }
        NSDate *oneHourAgo = [now dateByAddingTimeInterval:-3600.0];
        NSMutableArray<NSDate *> *recent = [NSMutableArray array];
        for (NSDate *ts in self.recentAutoReplyTimestamps) {
            if ([ts compare:oneHourAgo] == NSOrderedDescending) {
                [recent addObject:ts];
            }
        }
        self.recentAutoReplyTimestamps = recent;
        if (self.recentAutoReplyTimestamps.count >= kWTMaxAutoRepliesPerHour) {
            WTLOG("Auto Reply: hourly cap (%lu) reached, skipping.", (unsigned long)kWTMaxAutoRepliesPerHour);
            return;
        }
        self.lastReplyByChat[chatJID] = now;
        [self.recentAutoReplyTimestamps addObject:now];
    }

    id directSession = nil;
    if ([message respondsToSelector:sel_registerName("chatSession")]) {
        directSession = ((id (*)(id, SEL))objc_msgSend)(message, sel_registerName("chatSession"));
    }

    dispatch_block_t sendBlock = ^{
        id session = directSession ?: [self resolveChatSessionForJIDString:chatJID];
        if (session && [self sendText:rendered toChatSession:session]) {
            WTLOG("Auto Reply: dispatched reply to %{public}@.", chatJID);
        } else {
            WTLOG("Auto Reply: skipped dispatch (sender or chatSession unavailable for %{public}@).", chatJID);
        }
    };

    if (self.dispatchImmediatelyForTesting) {
        sendBlock();
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), sendBlock);
    }
}

#pragma mark - Message Scheduler

- (void)startScheduler {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.schedulerTimer) return;
        self.schedulerTimer = [NSTimer scheduledTimerWithTimeInterval:5.0
                                                               target:self
                                                             selector:@selector(processDueScheduledMessages)
                                                             userInfo:nil
                                                              repeats:YES];
        WTLOG("Message Scheduler started (5s interval).");
    });
}

- (void)stopScheduler {
    [self.schedulerTimer invalidate];
    self.schedulerTimer = nil;
}

- (void)processDueScheduledMessages {
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode) return;

    NSArray<NSDictionary *> *jobs = [mgr scheduledMessages];
    NSDate *now = [NSDate date];
    for (NSUInteger idx = 0; idx < jobs.count; idx++) {
        NSDictionary *job = jobs[idx];
        if (![job[@"status"] isEqualToString:@"Pending"]) continue;
        NSDate *fireDate = job[@"fireDate"];
        if (![fireDate isKindOfClass:[NSDate class]] || [fireDate compare:now] == NSOrderedDescending) {
            continue;
        }
        NSString *chatJID = job[@"chatJID"];
        NSString *text = job[@"text"];
        if (chatJID.length == 0 || text.length == 0) continue;

        id session = [self resolveChatSessionForJIDString:chatJID];
        if (!session) continue;

        if ([self sendText:text toChatSession:session]) {
            NSString *repeat = [job[@"repeatInterval"] isKindOfClass:[NSString class]] ? job[@"repeatInterval"] : @"none";
            if ([repeat isEqualToString:@"daily"]) {
                NSDate *nextDate = [fireDate dateByAddingTimeInterval:86400.0];
                [mgr updateScheduledMessageAtIndex:idx status:@"Pending" sentDate:now nextFireDate:nextDate];
            } else if ([repeat isEqualToString:@"weekly"]) {
                NSDate *nextDate = [fireDate dateByAddingTimeInterval:604800.0];
                [mgr updateScheduledMessageAtIndex:idx status:@"Pending" sentDate:now nextFireDate:nextDate];
            } else {
                [mgr updateScheduledMessageAtIndex:idx status:@"Sent" sentDate:now nextFireDate:nil];
            }
            WTLOG("Message Scheduler: dispatched job %{public}@ to %{public}@", job[@"id"] ?: @"", chatJID);
        }
    }
}

@end
