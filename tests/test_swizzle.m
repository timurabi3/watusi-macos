#import <Foundation/Foundation.h>
#import <os/log.h>
#import "WTSwizzle.h"
#include <assert.h>

os_log_t WTLog;

@interface Base : NSObject
- (NSString *)replacement;
- (NSString *)inherited;
- (NSInteger)wrong;
@end
@implementation Base
- (NSString *)replacement { return @"replacement"; }
- (NSString *)inherited { return @"inherited"; }
- (NSInteger)wrong { return 7; }
@end

@interface Example : Base
- (NSString *)original;
@end
@implementation Example
- (NSString *)original { return @"original"; }
@end

@interface Sibling : Base
@end
@implementation Sibling
@end

int main(void) {
    @autoreleasepool {
        WTLog = OS_LOG_DEFAULT;
        Example *target = [Example new];
        Sibling *sibling = [Sibling new];
        assert(WTCanSwizzleInstanceMethod(Example.class, @selector(original), @selector(replacement)));
        assert(!WTCanSwizzleInstanceMethod(Example.class, @selector(original), @selector(missing)));
        assert(WTSwizzleInstanceMethod(Example.class, @selector(original), @selector(replacement)));
        assert([target.original isEqualToString:@"replacement"]);
        assert([target.replacement isEqualToString:@"original"]);
        assert([sibling.replacement isEqualToString:@"replacement"]);

        assert(!WTCanSwizzleInstanceMethod(Example.class, @selector(original), @selector(wrong)));
        assert(!WTSwizzleInstanceMethod(Example.class, @selector(original), @selector(wrong)));
        assert([target.original isEqualToString:@"replacement"]);

        assert(WTSwizzleInstanceMethod(Example.class, @selector(inherited), @selector(replacement)));
        assert([target.inherited isEqualToString:@"original"]);
        assert([target.replacement isEqualToString:@"inherited"]);
        assert([sibling.inherited isEqualToString:@"inherited"]);
        puts("Swizzle smoke test passed");
    }
}
