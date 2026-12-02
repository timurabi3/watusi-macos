#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTAutomationEngine : NSObject

+ (instancetype)sharedEngine;

+ (void)registerChatStorage:(nullable id)storage;
+ (void)registerMessageSender:(nullable id)sender;
+ (nullable id)currentChatStorage;
+ (nullable id)currentMessageSender;

/// When YES (unit testing), auto-replies dispatch synchronously instead of using a 0.5s GCD delay.
@property (nonatomic, assign) BOOL dispatchImmediatelyForTesting;

/// Evaluates an incoming message for Auto Reply rules and schedules/sends a response if eligible.
- (void)handleIncomingMessage:(nullable id)message isAddOn:(BOOL)isAddOn isEdit:(BOOL)isEdit;

/// Starts the 5-second background polling timer for Scheduled Messages.
- (void)startScheduler;

/// Stops the scheduler timer.
- (void)stopScheduler;

/// Checks and dispatches any scheduled messages whose fireDate <= now.
- (void)processDueScheduledMessages;

/// Resets per-chat cooldowns & hourly counters (primarily for unit testing).
- (void)resetRateLimitsForTesting;

@end

NS_ASSUME_NONNULL_END
