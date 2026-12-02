#import <Foundation/Foundation.h>
#import "WTClickToChat.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        for (NSString *input in @[@"+1 (202) 555-0142", @"00 1 202 555 0142", @"12025550142",
                                  @" +1 202.555.0142 "]) {
            assert([WTClickToChatURL(input).absoluteString isEqualToString:@"https://wa.me/12025550142"]);
        }

        for (NSString *input in @[@"", @"1", @"01512345", @"+0049151234", @"+49 (0)151234",
                                  @"+49 ( 0 )151234", @"+12025550142 ext 1", @"+12025550142\n1",
                                  @"12025550142?text=hello", @"https://wa.me/12025550142",
                                  @"+1234567890123456", @"+01234567"]) {
            assert(WTClickToChatURL(input) == nil);
        }
        assert(WTClickToChatURL(nil) == nil);
        assert([WTClickToChatURL(@"+123456789012345").path isEqualToString:@"/123456789012345"]);
        puts("Click to Chat URL validation passed");
    }
}
