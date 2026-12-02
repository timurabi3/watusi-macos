#import "WTClickToChat.h"

NSURL *WTClickToChatURL(NSString *input) {
    if (input.length == 0 || input.length > 128 ||
        [input rangeOfString:@"\\(\\s*0\\s*\\)" options:NSRegularExpressionSearch].location != NSNotFound) {
        return nil;
    }

    NSMutableCharacterSet *separators = [NSCharacterSet.whitespaceCharacterSet mutableCopy];
    [separators addCharactersInString:@"().-"];
    NSString *number = [[input componentsSeparatedByCharactersInSet:separators] componentsJoinedByString:@""];
    if ([number hasPrefix:@"+"]) {
        number = [number substringFromIndex:1];
    } else if ([number hasPrefix:@"00"]) {
        number = [number substringFromIndex:2];
    }

    if ([number rangeOfString:@"\\A[1-9][0-9]{1,14}\\z" options:NSRegularExpressionSearch].location == NSNotFound) {
        return nil;
    }
    return [NSURL URLWithString:[@"https://wa.me/" stringByAppendingString:number]];
}
