#import <Foundation/Foundation.h>
#import "WTStatusVideoSplitter.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 4) {
            fprintf(stderr, "usage: test_status_video INPUT OUTPUT_DIRECTORY MAX_SECONDS\n");
            return 2;
        }
        NSURL *input = [NSURL fileURLWithPath:@(argv[1])];
        NSURL *output = [NSURL fileURLWithPath:@(argv[2]) isDirectory:YES];
        NSInteger limit = [@(argv[3]) integerValue];
        [WTStatusVideoSplitter splitVideoAtURL:input intoDirectory:output maximumClipSeconds:limit
                                       progress:nil completion:^(NSArray<NSURL *> *clips, NSError *error) {
            if (error || clips.count == 0) {
                fprintf(stderr, "%s\n", error.localizedDescription.UTF8String ?: "No clips returned.");
                exit(1);
            }
            for (NSURL *clip in clips) {
                puts(clip.fileSystemRepresentation);
            }
            exit(0);
        }];
        dispatch_main();
    }
}
