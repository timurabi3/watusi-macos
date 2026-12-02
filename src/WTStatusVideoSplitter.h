#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTStatusVideoSplitter : NSObject

/// Exports numbered MP4 clips into a new subfolder. Callbacks run on the main queue.
+ (void)splitVideoAtURL:(NSURL *)videoURL
        intoDirectory:(NSURL *)directoryURL
   maximumClipSeconds:(NSInteger)maximumClipSeconds
              progress:(nullable void (^)(NSUInteger completed, NSUInteger total))progress
            completion:(void (^)(NSArray<NSURL *> * _Nullable clips, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
