#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * Local 0600-permission keychain fallback used when macOS Security.framework
 * lacks keychain entitlements (errSecMissingEntitlement / -34018) in an
 * unprovisioned local Catalyst build. Never reads or modifies Apple's Data Protection Keychain.
 */
@interface WTLocalKeychainFallback : NSObject

+ (void)configureStorePath:(NSString *)plistPath;
+ (NSString *)storePath;
+ (void)setForceLocalStore:(BOOL)force;

@end

NS_ASSUME_NONNULL_END
