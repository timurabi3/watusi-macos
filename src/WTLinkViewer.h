#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTLinkViewer : UIViewController

- (instancetype)initWithInitialURL:(nullable NSURL *)initialURL;

/**
 * Returns YES for external HTTPS links suitable for the embedded viewer.
 * Excludes non-HTTPS schemes, userinfo credentials, and WhatsApp's own domains
 * (wa.me, whatsapp.com) so Click-to-Chat and deep links remain handled by the host.
 */
+ (BOOL)shouldOpenInAppViewer:(nullable NSURL *)url;

@end

NS_ASSUME_NONNULL_END
