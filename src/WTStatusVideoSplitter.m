#import "WTStatusVideoSplitter.h"
#import <AVFoundation/AVFoundation.h>

// Objective-C export and asset properties are used to support the project's Catalyst deployment target.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface WTStatusVideoSplitter ()
@property (nonatomic, strong) NSURL *videoURL;
@property (nonatomic, strong) NSURL *directoryURL;
@property (nonatomic, strong) NSURL *stagingURL;
@property (nonatomic, strong) AVURLAsset *asset;
@property (nonatomic, strong) dispatch_queue_t workQueue;
@property (nonatomic, copy) void (^progress)(NSUInteger, NSUInteger);
@property (nonatomic, copy) void (^completion)(NSArray<NSURL *> *, NSError *);
@property (nonatomic, strong) NSMutableArray<NSString *> *clipNames;
@property (nonatomic) CMTime clipLimit;
@property (nonatomic) CMTime position;
@property (nonatomic) CMTime videoEnd;
@property (nonatomic) NSUInteger clipCount;
@property (nonatomic) BOOL accessedVideo;
@property (nonatomic) BOOL accessedDirectory;
@end

@implementation WTStatusVideoSplitter

+ (void)splitVideoAtURL:(NSURL *)videoURL
        intoDirectory:(NSURL *)directoryURL
   maximumClipSeconds:(NSInteger)maximumClipSeconds
              progress:(void (^)(NSUInteger, NSUInteger))progress
            completion:(void (^)(NSArray<NSURL *> *, NSError *))completion {
    WTStatusVideoSplitter *job = [[self alloc] init];
    job.videoURL = videoURL;
    job.directoryURL = directoryURL;
    job.clipLimit = CMTimeMake(maximumClipSeconds, 1);
    job.progress = progress;
    job.completion = completion;
    job.clipNames = [NSMutableArray array];
    job.workQueue = dispatch_queue_create("com.watusi.mac.status-video", DISPATCH_QUEUE_SERIAL);
    dispatch_async(job.workQueue, ^{
        [job prepare];
    });
}

- (NSError *)errorWithDescription:(NSString *)description {
    return [NSError errorWithDomain:@"com.watusi.mac.status-video"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

- (void)prepare {
    if (!self.videoURL.isFileURL || !self.directoryURL.isFileURL ||
        CMTimeCompare(self.clipLimit, kCMTimeZero) <= 0) {
        [self finishWithClips:nil error:[self errorWithDescription:@"Choose a local video, an output folder and a positive clip length."]];
        return;
    }

    self.accessedVideo = [self.videoURL startAccessingSecurityScopedResource];
    self.accessedDirectory = [self.directoryURL startAccessingSecurityScopedResource];
    self.asset = [AVURLAsset URLAssetWithURL:self.videoURL
                                    options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];

    [self.asset loadTracksWithMediaType:AVMediaTypeVideo completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
        dispatch_async(self.workQueue, ^{
            if (tracks.count == 0) {
                [self finishWithClips:nil error:error ?: [self errorWithDescription:@"The selected file has no video track."]];
                return;
            }
            [self prepareExportsForTrack:tracks.firstObject];
        });
    }];
}

- (void)prepareExportsForTrack:(AVAssetTrack *)track {
    CMTimeRange videoRange = track.timeRange;
    if (!CMTIMERANGE_IS_VALID(videoRange) || !CMTIME_IS_NUMERIC(videoRange.start) ||
        !CMTIME_IS_NUMERIC(videoRange.duration) || CMTimeCompare(videoRange.duration, kCMTimeZero) <= 0) {
        [self finishWithClips:nil error:[self errorWithDescription:@"The selected video has no usable duration."]];
        return;
    }

    NSString *stagingName = [@".watusi-status-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSURL *stagingURL = [self.directoryURL URLByAppendingPathComponent:stagingName isDirectory:YES];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:stagingURL
                                withIntermediateDirectories:NO attributes:nil error:&error]) {
        [self finishWithClips:nil error:error];
        return;
    }

    self.stagingURL = stagingURL;
    self.position = videoRange.start;
    self.videoEnd = CMTimeRangeGetEnd(videoRange);
    CMTime rounded = CMTimeConvertScale(videoRange.duration, 1, kCMTimeRoundingMethod_RoundTowardPositiveInfinity);
    self.clipCount = (NSUInteger)((rounded.value - 1) / self.clipLimit.value + 1);
    [self reportProgress];
    [self exportNextClip];
}

- (void)exportNextClip {
    CMTime remaining = CMTimeSubtract(self.videoEnd, self.position);
    if (CMTimeCompare(remaining, kCMTimeZero) <= 0) {
        [self publishClips];
        return;
    }

    NSString *fileName = [NSString stringWithFormat:@"Status-%04lu.mp4", (unsigned long)self.clipNames.count + 1];
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:self.asset
                                                                    presetName:AVAssetExportPreset1280x720];
    if (![session.supportedFileTypes containsObject:AVFileTypeMPEG4]) {
        [self finishWithClips:nil error:[self errorWithDescription:@"This video could not be exported as MP4."]];
        return;
    }

    CMTime length = CMTimeMinimum(remaining, self.clipLimit);
    session.outputURL = [self.stagingURL URLByAppendingPathComponent:fileName];
    session.outputFileType = AVFileTypeMPEG4;
    session.shouldOptimizeForNetworkUse = YES;
    session.timeRange = CMTimeRangeMake(self.position, length);
    [session exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(self.workQueue, ^{
            if (session.status != AVAssetExportSessionStatusCompleted) {
                NSError *error = session.error ?: [self errorWithDescription:@"A video clip could not be exported."];
                [self finishWithClips:nil error:error];
                return;
            }
            [self.clipNames addObject:fileName];
            self.position = CMTimeAdd(self.position, length);
            [self reportProgress];
            [self exportNextClip];
        });
    }];
}

- (void)publishClips {
    NSString *suffix = [NSUUID.UUID.UUIDString substringToIndex:8];
    NSURL *output = [self.directoryURL URLByAppendingPathComponent:[@"Status Clips " stringByAppendingString:suffix]
                                                     isDirectory:YES];
    NSError *error = nil;
    if (![NSFileManager.defaultManager moveItemAtURL:self.stagingURL toURL:output error:&error]) {
        [self finishWithClips:nil error:error];
        return;
    }

    self.stagingURL = nil;
    NSMutableArray<NSURL *> *files = [NSMutableArray arrayWithCapacity:self.clipNames.count];
    for (NSString *name in self.clipNames) {
        [files addObject:[output URLByAppendingPathComponent:name]];
    }
    [self finishWithClips:[files copy] error:nil];
}

- (void)reportProgress {
    if (self.progress) {
        NSUInteger exported = self.clipNames.count;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progress(exported, self.clipCount);
        });
    }
}

- (void)finishWithClips:(NSArray<NSURL *> *)clips error:(NSError *)error {
    if (self.stagingURL) {
        [NSFileManager.defaultManager removeItemAtURL:self.stagingURL error:NULL];
    }
    if (self.accessedVideo) {
        [self.videoURL stopAccessingSecurityScopedResource];
    }
    if (self.accessedDirectory) {
        [self.directoryURL stopAccessingSecurityScopedResource];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        self.completion(clips, error);
    });
}

@end

#pragma clang diagnostic pop
