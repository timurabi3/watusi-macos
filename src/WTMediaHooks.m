#import "WTMediaHooks.h"
#import "WTPrivacyHooks.h"
#import "WTManager.h"
#import "WTAutomationEngine.h"
#import "../include/Watusi.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <limits.h>
#include <string.h>

typedef void (*WTStatusViewDidAppearIMP)(id self, SEL _cmd, BOOL animated);
typedef void (*WTMediaBrowserViewDidAppearIMP)(id self, SEL _cmd, BOOL animated);
typedef void (*WTContactInfoViewDidAppearIMP)(id self, SEL _cmd, BOOL animated);
typedef int (*WTSetChatPinnedIMP)(id self, SEL _cmd, id chatSession, BOOL pinned, BOOL notifyWebClient, id webClientPinDate, BOOL removingOldest);
typedef NSInteger (*WTIntPropertyIMP)(id self, SEL _cmd);
typedef BOOL (*WTBoolPropertyIMP)(id self, SEL _cmd);
typedef BOOL (*WTBoolWithObjIMP)(id self, SEL _cmd, id obj);
typedef void (*WTVoidIMP)(id self, SEL _cmd);
typedef void (*WTVoidBoolIMP)(id self, SEL _cmd, BOOL flag);
typedef void (*WTVoidObjIMP)(id self, SEL _cmd, id obj);
typedef void (*WTVoidObjBoolIMP)(id self, SEL _cmd, id obj, BOOL flag);
typedef void (*WTVoidObjCompletionIMP)(id self, SEL _cmd, id obj, void (^completion)(void));
typedef void (*WTScreenshotLogIMP)(id self, SEL _cmd, BOOL isBlocked, id message);

typedef id (*WTStatusInit10IMP)(id self, SEL _cmd, id status, id initInfo, id items, id chained, BOOL autoAdvance, NSUInteger origin, NSInteger originIndex, BOOL disableAds, BOOL fromDetail, id userContext);
typedef id (*WTStatusInit12IMP)(id self, SEL _cmd, id status, id initInfo, id items, id chained, id prebuilt, BOOL autoAdvance, NSUInteger origin, NSInteger originIndex, BOOL disableAds, BOOL fromDetail, id behaviorCfg, id userContext);

typedef NSInteger (*WTForwardCanSelectIMP)(id self, SEL _cmd, id contact, NSInteger selectedCount, NSInteger groupCount, BOOL hasNewsletter, NSInteger selectionLimit, BOOL allowExceeding, BOOL enableGroupLimit, NSInteger groupLimit);
typedef id (*WTPickerConfigInitIMP)(id self, SEL _cmd, id ctx, NSUInteger mediaType, id quality, NSUInteger origin, NSInteger selectionLimits);
typedef id (*WTPickerCoordInitIMP)(id self, SEL _cmd, NSUInteger origin, id quality, NSInteger selectionLimits, BOOL forceSingle, NSUInteger flowKey, id ctx, NSUInteger mediaType);
typedef void (*WTPTTToggleIMP)(id self, SEL _cmd, id cellData, id msgCtrl, BOOL disableContinuous, NSInteger style);
typedef void (*WTPTTSetRateDoubleIMP)(id self, SEL _cmd, double rate);
typedef BOOL (*WTPTTSetRateFloatIMP)(id self, SEL _cmd, float rate);

typedef double (*WTDoublePropertyIMP)(id self, SEL _cmd);
typedef unsigned long long (*WTU64PropertyIMP)(id self, SEL _cmd);
typedef BOOL (*WTShouldEnableJarvisIMP)(id self, SEL _cmd, id abProps, NSUInteger qualityType);
typedef NSInteger (*WTMaxDocumentSizeChatIMP)(id self, SEL _cmd, BOOL isBotChat, BOOL isHatchChat);

static WTStatusViewDidAppearIMP WTOrigStatusViewDidAppear = NULL;
static WTMediaBrowserViewDidAppearIMP WTOrigMediaBrowserViewDidAppear = NULL;
static WTContactInfoViewDidAppearIMP WTOrigContactInfoViewDidAppear = NULL;
static WTSetChatPinnedIMP WTOrigSetChatPinned = NULL;
static WTDoublePropertyIMP WTOrigImageQuality = NULL;
static WTU64PropertyIMP WTOrigImageMaxFileSize = NULL;
static WTU64PropertyIMP WTOrigVideoMaxFileSize = NULL;
static WTU64PropertyIMP WTOrigTranscoderMaxFileSize = NULL;
static WTShouldEnableJarvisIMP WTOrigJarvisShouldEnable = NULL;
static WTMaxDocumentSizeChatIMP WTOrigMaxDocumentSizeChat = NULL;

// View Once hooks
static WTBoolWithObjIMP WTOrigCanMediaBeSaved = NULL;
static WTVoidObjIMP WTOrigMediaBrowserScreenshot = NULL;
static WTScreenshotLogIMP WTOrigScreenshotLog = NULL;
static WTVoidObjCompletionIMP WTOrigDeleteExpiredViewOnce = NULL;
static WTVoidIMP WTOrigMarkViewOnceExpired = NULL;
static WTVoidObjBoolIMP WTOrigSetViewOnceExpDate = NULL;

// Status enhancement hooks
static WTVoidIMP WTOrigAdvanceStatusContent = NULL;
static WTBoolPropertyIMP WTOrigCanAdvanceStatusContent = NULL;
static WTVoidBoolIMP WTOrigEndAnimatingAdvance = NULL;
static WTVoidIMP WTOrigSectionCheckAdvance = NULL;
static WTStatusInit10IMP WTOrigStatusInit10 = NULL;
static WTStatusInit12IMP WTOrigStatusInit12 = NULL;
static WTVoidObjIMP WTOrigStatusHandleLike = NULL;
static WTVoidIMP WTOrigStatusAddLikeBtn = NULL;

// Forwarding & Picker & PTT hooks
static WTVoidIMP WTOrigAdvanceForwardScore = NULL;
static WTBoolWithObjIMP WTOrigProhibitFreqForwarded = NULL;
static WTForwardCanSelectIMP WTOrigForwardCanSelect = NULL;
static WTPickerConfigInitIMP WTOrigPickerConfigInit = NULL;
static WTPickerCoordInitIMP WTOrigPickerCoordInit = NULL;
static WTIntPropertyIMP WTOrigPickerVideoLimit = NULL;
static WTPTTToggleIMP WTOrigPTTToggle = NULL;
static WTPTTSetRateDoubleIMP WTOrigPTTCtrlSetRate = NULL;
static WTPTTSetRateFloatIMP WTOrigPTTPlayerSetRate = NULL;

static NSUInteger WTInstalledFullResHookCount = 0;
static NSUInteger WTInstalledUnlimitedHookCount = 0;
static NSUInteger WTInstalledViewOnceHookCount = 0;
static NSUInteger WTInstalledStatusEnhancementCount = 0;
static NSUInteger WTInstalledForwardHookCount = 0;

static const char * const kWTStatusToolbarInstalledKey = "kWTStatusToolbarInstalledKey";
static const char * const kWTMediaToolbarInstalledKey = "kWTMediaToolbarInstalledKey";
static const char * const kWTContactToolbarInstalledKey = "kWTContactToolbarInstalledKey";

static const unsigned long long kWT100MiB = 100ULL * 1024ULL * 1024ULL;
static const unsigned long long kWT100GiB = 100ULL * 1024ULL * 1024ULL * 1024ULL;
static const NSInteger kWT1TiBInMB = 1048576;

static BOOL WTMediaMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls || !selector || !expectedEncoding) {
        return NO;
    }
    Method method = class_getInstanceMethod(cls, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(cls), selector);
    const char *encoding = method ? method_getTypeEncoding(method) : NULL;
    if (!encoding || method == inherited || strcmp(encoding, expectedEncoding) != 0) {
        return NO;
    }
    if (outMethod) {
        *outMethod = method;
    }
    return YES;
}

static BOOL WTClassMethodOwned(Class cls, SEL selector, const char *expectedEncoding, Method *outMethod) {
    if (!cls) return NO;
    return WTMediaMethodOwned(object_getClass((id)cls), selector, expectedEncoding, outMethod);
}

static id WTSafeObjectGetter(id target, const char *selectorName) {
    if (!target || !selectorName) return nil;
    SEL sel = sel_registerName(selectorName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static NSMutableSet<NSString *> *WTArchivedStatusKeys(void) {
    static NSMutableSet *set = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        set = [NSMutableSet set];
    });
    return set;
}

#pragma mark - Table-Driven Integer & Boolean Property Hooks

typedef NS_ENUM(NSInteger, WTIntHookKind) {
    WTIntHookQualityMaxEdge = 0,
    WTIntHookABMaxEdge = 1,
    WTIntHookABQuality = 2,
    WTIntHookABImageMaxKB = 3,
    WTIntHookUnlimitedMB = 4,
    WTIntHookForwardLimit = 5
};

typedef struct {
    const char *className;
    const char *selectorName;
    WTIntHookKind kind;
    Class resolvedClass;
    SEL resolvedSel;
    WTIntPropertyIMP origIMP;
} WTIntHookEntry;

static WTIntHookEntry WTIntHookTable[] = {
    { "WAMultiSendMediaItemQuality", "imageMaximumEdge", WTIntHookQualityMaxEdge, Nil, NULL, NULL },
    { "WAABProperties", "image_max_edge", WTIntHookABMaxEdge, Nil, NULL, NULL },
    { "WAABProperties", "hq_image_max_edge", WTIntHookABMaxEdge, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_hd_image_max_edge", WTIntHookABMaxEdge, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_sd_image_max_edge", WTIntHookABMaxEdge, Nil, NULL, NULL },
    { "WAABProperties", "image_quality_2", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "hq_image_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_hd_image_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_sd_image_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "aura_original_quality_image_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "chat_image_jarvis_max_compression_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "chat_image_jarvis_min_compression_quality", WTIntHookABQuality, Nil, NULL, NULL },
    { "WAABProperties", "image_max_kbytes", WTIntHookABImageMaxKB, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_hd_image_max_kb", WTIntHookABImageMaxKB, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_sd_image_max_kb", WTIntHookABImageMaxKB, Nil, NULL, NULL },
    { "WAABProperties", "max_document_size_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAABProperties", "hd_video_limit_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAABProperties", "dual_upload_hd_video_limit_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAABProperties", "ai_file_upload_size_limit_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAABProperties", "ai_hatch_document_upload_size_limit_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAABProperties", "ai_video_upload_size_limit_mb", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "WAMediaEditorConfiguration", "maxDocumentSizeMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "_TtC13WAVaultGating19VaultGatingProvider", "maxDocumentUploadSizeMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "_TtC13WAVaultGating19VaultGatingProvider", "maxVideoUploadSizeMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "_TtC13WAVaultGating19VaultGatingProvider", "maxImageUploadSizeMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "_TtC13WAVaultGating19VaultGatingProvider", "maxAudioUploadSizeMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    { "_TtC13WAVaultGating19VaultGatingProvider", "maxUploadSizePerFileMB", WTIntHookUnlimitedMB, Nil, NULL, NULL },
    // Forwarding limits
    { "WAABProperties", "forward_score_0_1_chat_limit", WTIntHookForwardLimit, Nil, NULL, NULL },
    { "WAABProperties", "forward_score_2_4_chat_limit", WTIntHookForwardLimit, Nil, NULL, NULL },
    { "WAABProperties", "first_time_reachout_forward_limit", WTIntHookForwardLimit, Nil, NULL, NULL },
    { "WAABProperties", "ios_forward_own_first_gen_message_recipient_limit", WTIntHookForwardLimit, Nil, NULL, NULL },
    { "WAABProperties", "ios_forward_self_message_recipient_limitv2", WTIntHookForwardLimit, Nil, NULL, NULL },
};

typedef NS_ENUM(NSInteger, WTBoolHookKind) {
    WTBoolHookFullResYES = 0,
    WTBoolHookFullResNO = 1,
    WTBoolHookViewOnceNO = 2,
    WTBoolHookViewOnceYES = 3,
    WTBoolHookHideStatusBadgesNO = 4,
    WTBoolHookHideForwardedNO = 5,
    WTBoolHookUnlimitedForwardNO = 6,
    WTBoolHookHideFreqContactedNO = 7
};

typedef struct {
    const char *className;
    const char *selectorName;
    WTBoolHookKind kind;
    Class resolvedClass;
    SEL resolvedSel;
    WTBoolPropertyIMP origIMP;
} WTBoolHookEntry;

static WTBoolHookEntry WTBoolHookTable[] = {
    { "WAMediaEditorConfiguration", "isHDQualitySelectionAvailable", WTBoolHookFullResYES, Nil, NULL, NULL },
    { "WAABProperties", "media_default_hd_upload_quality_enabled", WTBoolHookFullResYES, Nil, NULL, NULL },
    { "WAABProperties", "ignore_default_hd_upload_quality_on_low_storage", WTBoolHookFullResNO, Nil, NULL, NULL },
    { "WAABProperties", "chat_media_quality_m2_jarvis_enabled", WTBoolHookFullResNO, Nil, NULL, NULL },
    // View Once
    { "WAMessage", "shouldExpireViewOnceContent", WTBoolHookViewOnceNO, Nil, NULL, NULL },
    { "WAMessage", "isViewOnceExpired", WTBoolHookViewOnceNO, Nil, NULL, NULL },
    { "WAMessage", "isPastViewOnceWindow", WTBoolHookViewOnceNO, Nil, NULL, NULL },
    { "WAMessage", "isViewOnceOpened", WTBoolHookViewOnceNO, Nil, NULL, NULL },
    { "WAMessage", "canOpenViewOnceMessages", WTBoolHookViewOnceYES, Nil, NULL, NULL },
    // Status tab badges
    { "WAChatStorage", "isUpdatesBadgeVisible", WTBoolHookHideStatusBadgesNO, Nil, NULL, NULL },
    { "WAChatStorage", "isStatusOnlyBadgeVisible", WTBoolHookHideStatusBadgesNO, Nil, NULL, NULL },
    { "WAChatStorage", "shouldShowUpdatesBadge", WTBoolHookHideStatusBadgesNO, Nil, NULL, NULL },
    { "WAChatStorage", "shouldShowStatusOnlyBadge", WTBoolHookHideStatusBadgesNO, Nil, NULL, NULL },
    { "WAStatusDBBadge", "isBadgeVisible", WTBoolHookHideStatusBadgesNO, Nil, NULL, NULL },
    // Forwarding & Frequently Contacted
    { "WAMessage", "needsForwardedMessageUI", WTBoolHookHideForwardedNO, Nil, NULL, NULL },
    { "WAMessage", "isFrequentlyForwarded", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAMessage", "isFrequentlyForwardedFanoutLimited", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAMessage", "isFrequentlyForwardedOnNextForward", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAForwardActivity", "enableFrequentlyForwardedLimits", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAABProperties", "forward_score_1_group_limit_enabled", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAABProperties", "forward_score_2_4_group_limit_enabled", WTBoolHookUnlimitedForwardNO, Nil, NULL, NULL },
    { "WAForwardPickerDataSource", "shouldShowFrequentlyContacted", WTBoolHookHideFreqContactedNO, Nil, NULL, NULL },
    { "WAForwardPickerDataSourceSwift", "shouldShowFrequentlyContacted", WTBoolHookHideFreqContactedNO, Nil, NULL, NULL },
    { "WAForwardPickerViewController", "showsFrequentlyContacted", WTBoolHookHideFreqContactedNO, Nil, NULL, NULL },
};

static NSInteger WTIntPropertyTrampoline(id self, SEL _cmd) {
    const size_t count = sizeof(WTIntHookTable) / sizeof(WTIntHookTable[0]);
    for (size_t i = 0; i < count; i++) {
        WTIntHookEntry *entry = &WTIntHookTable[i];
        if (entry->origIMP && entry->resolvedSel == _cmd && [self isKindOfClass:entry->resolvedClass]) {
            NSInteger orig = entry->origIMP(self, _cmd);
            WTManager *mgr = [WTManager sharedManager];
            if (mgr.safeMode) return orig;
            switch (entry->kind) {
                case WTIntHookQualityMaxEdge:
                    return mgr.fullResolutionPhotos ? NSIntegerMax : orig;
                case WTIntHookABMaxEdge:
                    return mgr.fullResolutionPhotos ? ((orig > 16384) ? orig : 16384) : orig;
                case WTIntHookABQuality:
                    return mgr.fullResolutionPhotos ? 100 : orig;
                case WTIntHookABImageMaxKB:
                    if (mgr.unlimitedFileSize) return (orig > kWT1TiBInMB) ? orig : kWT1TiBInMB;
                    if (mgr.fullResolutionPhotos) return (orig > 102400) ? orig : 102400;
                    return orig;
                case WTIntHookUnlimitedMB:
                    return mgr.unlimitedFileSize ? ((orig > kWT1TiBInMB) ? orig : kWT1TiBInMB) : orig;
                case WTIntHookForwardLimit:
                    return mgr.unlimitedForwardLimit ? ((orig > 1000) ? orig : 1000) : orig;
            }
        }
    }
    return 0;
}

static BOOL WTBoolPropertyTrampoline(id self, SEL _cmd) {
    const size_t count = sizeof(WTBoolHookTable) / sizeof(WTBoolHookTable[0]);
    for (size_t i = 0; i < count; i++) {
        WTBoolHookEntry *entry = &WTBoolHookTable[i];
        if (entry->origIMP && entry->resolvedSel == _cmd && [self isKindOfClass:entry->resolvedClass]) {
            if (entry->kind == WTBoolHookHideStatusBadgesNO && [NSStringFromClass(entry->resolvedClass) isEqualToString:@"WAChatStorage"]) {
                [WTAutomationEngine registerChatStorage:self];
            }
            BOOL orig = entry->origIMP(self, _cmd);
            WTManager *mgr = [WTManager sharedManager];
            if (mgr.safeMode) return orig;
            switch (entry->kind) {
                case WTBoolHookFullResYES:
                    return mgr.fullResolutionPhotos ? YES : orig;
                case WTBoolHookFullResNO:
                    return mgr.fullResolutionPhotos ? NO : orig;
                case WTBoolHookViewOnceNO:
                    return mgr.unlimitedViewOnce ? NO : orig;
                case WTBoolHookViewOnceYES:
                    return mgr.unlimitedViewOnce ? YES : orig;
                case WTBoolHookHideStatusBadgesNO:
                    return mgr.hideStatusTabBadges ? NO : orig;
                case WTBoolHookHideForwardedNO:
                    return mgr.hideForwardedLabel ? NO : orig;
                case WTBoolHookUnlimitedForwardNO:
                    return mgr.unlimitedForwardLimit ? NO : orig;
                case WTBoolHookHideFreqContactedNO:
                    return mgr.hideFrequentlyContacted ? NO : orig;
            }
        }
    }
    return NO;
}

#pragma mark - Typed Media & Size Trampolines

static double WTHookImageQualityDouble(id self, SEL _cmd) {
    double orig = WTOrigImageQuality(self, _cmd);
    WTManager *mgr = [WTManager sharedManager];
    return (!mgr.safeMode && mgr.fullResolutionPhotos) ? 1.0 : orig;
}

static unsigned long long WTHookImageMaxFileSizeU64(id self, SEL _cmd) {
    unsigned long long orig = WTOrigImageMaxFileSize(self, _cmd);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode) return orig;
    if (mgr.unlimitedFileSize) return (orig > kWT100GiB) ? orig : kWT100GiB;
    if (mgr.fullResolutionPhotos) return (orig > kWT100MiB) ? orig : kWT100MiB;
    return orig;
}

static unsigned long long WTHookVideoMaxFileSizeU64(id self, SEL _cmd) {
    unsigned long long orig = WTOrigVideoMaxFileSize(self, _cmd);
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedFileSize) {
        return (orig > kWT100GiB) ? orig : kWT100GiB;
    }
    return orig;
}

static unsigned long long WTHookTranscoderMaxFileSizeU64(id self, SEL _cmd) {
    unsigned long long orig = WTOrigTranscoderMaxFileSize(self, _cmd);
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedFileSize) {
        return (orig > kWT100GiB) ? orig : kWT100GiB;
    }
    return orig;
}

static BOOL WTHookJarvisShouldEnable(id self, SEL _cmd, id abProps, NSUInteger qualityType) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.fullResolutionPhotos) {
        return NO;
    }
    return WTOrigJarvisShouldEnable(self, _cmd, abProps, qualityType);
}

static NSInteger WTHookMaxDocumentSizeChat(id self, SEL _cmd, BOOL isBotChat, BOOL isHatchChat) {
    NSInteger orig = WTOrigMaxDocumentSizeChat(self, _cmd, isBotChat, isHatchChat);
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedFileSize) {
        if (orig >= 1048576LL) {
            return (orig > (NSInteger)kWT100GiB) ? orig : (NSInteger)kWT100GiB;
        }
        return (orig > kWT1TiBInMB) ? orig : kWT1TiBInMB;
    }
    return orig;
}

#pragma mark - View Once Trampolines

static BOOL WTHookCanMediaBeSaved(id self, SEL _cmd, id message) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedViewOnce) {
        return YES;
    }
    return WTOrigCanMediaBeSaved(self, _cmd, message);
}

static void WTHookMediaBrowserScreenshot(id self, SEL _cmd, id info) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.allowViewOnceScreenshots) {
        WTLOG("View Once: suppressed screenshot notification.");
        return;
    }
    WTOrigMediaBrowserScreenshot(self, _cmd, info);
}

static void WTHookScreenshotLog(id self, SEL _cmd, BOOL isBlocked, id message) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.allowViewOnceScreenshots) {
        return;
    }
    WTOrigScreenshotLog(self, _cmd, isBlocked, message);
}

static void WTHookDeleteExpiredViewOnce(id self, SEL _cmd, id messages, void (^completion)(void)) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedViewOnce) {
        WTLOG("View Once: prevented deletion of expired view-once media.");
        if (completion) completion();
        return;
    }
    WTOrigDeleteExpiredViewOnce(self, _cmd, messages, completion);
}

static void WTHookMarkViewOnceExpired(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedViewOnce) {
        return;
    }
    WTOrigMarkViewOnceExpired(self, _cmd);
}

static void WTHookSetViewOnceExpDate(id self, SEL _cmd, id date, BOOL postNotif) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedViewOnce) {
        return;
    }
    WTOrigSetViewOnceExpDate(self, _cmd, date, postNotif);
}

static NSString *WTResolveMessageMediaFilePath(id message) {
    if (!message) return nil;
    id mediaItem = WTSafeObjectGetter(message, "mediaItem") ?: message;
    const char *pathGetters[] = { "mediaLocalPath", "filePath", "absoluteMediaPath", "mediaURL", "localURL" };
    for (size_t i = 0; i < sizeof(pathGetters) / sizeof(pathGetters[0]); i++) {
        id val = WTSafeObjectGetter(mediaItem, pathGetters[i]);
        if ([val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0) {
            return (NSString *)val;
        }
        if ([val isKindOfClass:[NSURL class]] && ((NSURL *)val).isFileURL) {
            return ((NSURL *)val).path;
        }
    }
    return nil;
}

static UIImage *WTFindDisplayedImageInView(UIView *view, NSUInteger depth) {
    if (!view || depth > 8) return nil;
    if ([view isKindOfClass:[UIImageView class]]) {
        UIImage *img = ((UIImageView *)view).image;
        if (img && img.size.width > 64.0 && img.size.height > 64.0) {
            return img;
        }
    }
    for (UIView *sub in view.subviews) {
        UIImage *found = WTFindDisplayedImageInView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void WTMediaBrowserViewDidAppearHook(id self, SEL _cmd, BOOL animated) {
    WTOrigMediaBrowserViewDidAppear(self, _cmd, animated);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || ![self isKindOfClass:[UIViewController class]]) return;

    id currentMsg = WTSafeObjectGetter(self, "currentMessage");
    BOOL isViewOnce = currentMsg && [currentMsg respondsToSelector:sel_registerName("isViewOnce")] &&
                      ((BOOL (*)(id, SEL))objc_msgSend)(currentMsg, sel_registerName("isViewOnce"));

    if (mgr.autoSaveViewOnceToVault && isViewOnce) {
        NSString *path = WTResolveMessageMediaFilePath(currentMsg);
        if (path.length > 0 && [[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [mgr saveFileToVaultAtPath:path category:@"ViewOnce" suggestedName:nil];
        } else {
            UIImage *img = WTFindDisplayedImageInView(((UIViewController *)self).view, 0);
            if (img) {
                [mgr saveImageToVault:img category:@"ViewOnce" suggestedName:nil];
            }
        }
    }

    if (mgr.hideWatusiIndicators) return;
    if ([objc_getAssociatedObject(self, kWTMediaToolbarInstalledKey) boolValue]) return;

    UIViewController *vc = (UIViewController *)self;
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
    if (vc.navigationItem.rightBarButtonItems.count > 0) {
        [items addObjectsFromArray:vc.navigationItem.rightBarButtonItems];
    }
    UIBarButtonItem *vaultBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle"]
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(wt_saveCurrentBrowserMediaToVault)];
    vaultBtn.accessibilityLabel = @"Save to Media Vault";
    [items addObject:vaultBtn];
    vc.navigationItem.rightBarButtonItems = items;
    objc_setAssociatedObject(self, kWTMediaToolbarInstalledKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Status Viewer, Auto-Advance, Ads & Likes Trampolines

static void WTHookAdvanceStatusContent(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.disableStatusAutoAdvance) return;
    WTOrigAdvanceStatusContent(self, _cmd);
}

static BOOL WTHookCanAdvanceStatusContent(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.disableStatusAutoAdvance) return NO;
    return WTOrigCanAdvanceStatusContent(self, _cmd);
}

static void WTHookEndAnimatingAdvance(id self, SEL _cmd, BOOL animated) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.disableStatusAutoAdvance) return;
    WTOrigEndAnimatingAdvance(self, _cmd, animated);
}

static void WTHookSectionCheckAdvance(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.disableStatusAutoAdvance) return;
    WTOrigSectionCheckAdvance(self, _cmd);
}

static id WTHookStatusInit10(id self, SEL _cmd, id status, id initInfo, id items, id chained, BOOL autoAdvance, NSUInteger origin, NSInteger originIndex, BOOL disableAds, BOOL fromDetail, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    BOOL effectiveDisableAds = (!mgr.safeMode && mgr.hideStatusAds) ? YES : disableAds;
    return WTOrigStatusInit10(self, _cmd, status, initInfo, items, chained, autoAdvance, origin, originIndex, effectiveDisableAds, fromDetail, userContext);
}

static id WTHookStatusInit12(id self, SEL _cmd, id status, id initInfo, id items, id chained, id prebuilt, BOOL autoAdvance, NSUInteger origin, NSInteger originIndex, BOOL disableAds, BOOL fromDetail, id behaviorCfg, id userContext) {
    WTManager *mgr = [WTManager sharedManager];
    BOOL effectiveDisableAds = (!mgr.safeMode && mgr.hideStatusAds) ? YES : disableAds;
    return WTOrigStatusInit12(self, _cmd, status, initInfo, items, chained, prebuilt, autoAdvance, origin, originIndex, effectiveDisableAds, fromDetail, behaviorCfg, userContext);
}

static void WTHookStatusHandleLike(id self, SEL _cmd, id sender) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.confirmStatusLike) {
        UIWindow *win = WTKeyWindow();
        UIViewController *presenter = win.rootViewController;
        while (presenter.presentedViewController) presenter = presenter.presentedViewController;
        if (presenter.viewIfLoaded.window && ![presenter isKindOfClass:UIAlertController.class]) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Like this Status?"
                                                                           message:@"Confirm sending a reaction to this status update."
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Like" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                WTOrigStatusHandleLike(self, _cmd, sender);
            }]];
            [presenter presentViewController:alert animated:YES completion:nil];
            return;
        }
        return;
    }
    WTOrigStatusHandleLike(self, _cmd, sender);
}

static void WTHookStatusAddLikeBtn(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideStatusQuickReactions) {
        return;
    }
    WTOrigStatusAddLikeBtn(self, _cmd);
}

static void WTStatusViewDidAppearHook(id self, SEL _cmd, BOOL animated) {
    WTOrigStatusViewDidAppear(self, _cmd, animated);
    WTManager *mgr = [WTManager sharedManager];

    if (!mgr.safeMode && mgr.autoArchiveStatuses) {
        id currentItem = WTSafeObjectGetter(self, "currentStatusItem");
        NSString *sourcePath = [WTMediaHooks resolveLocalMediaPathForStatusItem:currentItem];
        if (sourcePath.length > 0 && [[NSFileManager defaultManager] fileExistsAtPath:sourcePath]) {
            NSMutableSet *archived = WTArchivedStatusKeys();
            if (![archived containsObject:sourcePath]) {
                [archived addObject:sourcePath];
                [mgr saveFileToVaultAtPath:sourcePath category:@"Statuses" suggestedName:nil];
            }
        }
    }

    if (mgr.safeMode || mgr.hideWatusiIndicators || ![self isKindOfClass:[UIViewController class]]) {
        return;
    }
    if ([objc_getAssociatedObject(self, kWTStatusToolbarInstalledKey) boolValue]) {
        return;
    }

    UIViewController *vc = (UIViewController *)self;
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
    if (vc.navigationItem.rightBarButtonItems.count > 0) {
        [items addObjectsFromArray:vc.navigationItem.rightBarButtonItems];
    }

    UIBarButtonItem *saveBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle"]
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(wt_saveCurrentStatusMedia)];
    saveBtn.accessibilityLabel = @"Save Status Media";
    [items addObject:saveBtn];

    if ([self respondsToSelector:sel_registerName("isPaused")] &&
        [self respondsToSelector:sel_registerName("setPaused:")]) {
        UIBarButtonItem *pauseBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"pause.circle"]
                                                                     style:UIBarButtonItemStylePlain
                                                                    target:self
                                                                    action:@selector(wt_toggleStatusPause)];
        pauseBtn.accessibilityLabel = @"Pause or Resume Status";
        [items addObject:pauseBtn];
    }

    if (mgr.anonymousStatusView && [WTPrivacyHooks isAnonymousStatusAvailable]) {
        UIBarButtonItem *seenBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"eye"]
                                                                    style:UIBarButtonItemStylePlain
                                                                   target:self
                                                                   action:@selector(wt_markStatusSeenManually)];
        seenBtn.accessibilityLabel = @"Mark Status as Seen";
        [items addObject:seenBtn];
    }

    vc.navigationItem.rightBarButtonItems = items;
    objc_setAssociatedObject(self, kWTStatusToolbarInstalledKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Pins, Forwarding, Picker, Voice Notes, Contact Info

static int WTSetChatPinnedHook(id self, SEL _cmd, id chatSession, BOOL pinned, BOOL notifyWebClient, id webClientPinDate, BOOL removingOldest) {
    [WTAutomationEngine registerChatStorage:self];
    WTManager *mgr = [WTManager sharedManager];
    BOOL effectiveRemoveOldest = removingOldest;
    if (!mgr.safeMode && pinned && mgr.unlimitedPins) {
        effectiveRemoveOldest = NO;
        WTLOG("Unlimited Local Pins: preserving existing pinned chats.");
    }
    return WTOrigSetChatPinned(self, _cmd, chatSession, pinned, notifyWebClient, webClientPinDate, effectiveRemoveOldest);
}

static void WTHookAdvanceForwardScore(id self, SEL _cmd) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.hideForwardedLabel) return;
    WTOrigAdvanceForwardScore(self, _cmd);
}

static BOOL WTHookProhibitFreqForwarded(id self, SEL _cmd, id msg) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedForwardLimit) return NO;
    return WTOrigProhibitFreqForwarded(self, _cmd, msg);
}

static NSInteger WTHookForwardCanSelect(id self, SEL _cmd, id contact, NSInteger selectedCount, NSInteger groupCount, BOOL hasNewsletter, NSInteger selectionLimit, BOOL allowExceeding, BOOL enableGroupLimit, NSInteger groupLimit) {
    WTManager *mgr = [WTManager sharedManager];
    if (!mgr.safeMode && mgr.unlimitedForwardLimit) {
        return WTOrigForwardCanSelect(self, _cmd, contact, selectedCount, groupCount, hasNewsletter, 1000, YES, NO, 1000);
    }
    return WTOrigForwardCanSelect(self, _cmd, contact, selectedCount, groupCount, hasNewsletter, selectionLimit, allowExceeding, enableGroupLimit, groupLimit);
}

static id WTHookPickerConfigInit(id self, SEL _cmd, id ctx, NSUInteger mediaType, id quality, NSUInteger origin, NSInteger selectionLimits) {
    WTManager *mgr = [WTManager sharedManager];
    NSInteger effectiveLimit = (!mgr.safeMode && mgr.unlimitedPhotoSelection) ? MAX(selectionLimits, 1000) : selectionLimits;
    return WTOrigPickerConfigInit(self, _cmd, ctx, mediaType, quality, origin, effectiveLimit);
}

static id WTHookPickerCoordInit(id self, SEL _cmd, NSUInteger origin, id quality, NSInteger selectionLimits, BOOL forceSingle, NSUInteger flowKey, id ctx, NSUInteger mediaType) {
    WTManager *mgr = [WTManager sharedManager];
    NSInteger effectiveLimit = (!mgr.safeMode && mgr.unlimitedPhotoSelection && !forceSingle)
        ? MAX(selectionLimits, 1000)
        : selectionLimits;
    return WTOrigPickerCoordInit(self, _cmd, origin, quality, effectiveLimit, forceSingle, flowKey, ctx, mediaType);
}

static NSInteger WTHookPickerVideoLimit(id self, SEL _cmd) {
    NSInteger orig = WTOrigPickerVideoLimit(self, _cmd);
    WTManager *mgr = [WTManager sharedManager];
    return (!mgr.safeMode && mgr.unlimitedPhotoSelection) ? MAX(orig, 1000) : orig;
}

static void WTHookPTTToggle(id self, SEL _cmd, id cellData, id msgCtrl, BOOL disableContinuous, NSInteger style) {
    WTManager *mgr = [WTManager sharedManager];
    BOOL effectiveDisable = (!mgr.safeMode && mgr.disableContinuousVoicePlayback) ? YES : disableContinuous;
    WTOrigPTTToggle(self, _cmd, cellData, msgCtrl, effectiveDisable, style);
    if (!mgr.safeMode && mgr.defaultVoiceNoteSpeed >= 0.4) {
        if ([self respondsToSelector:sel_registerName("setRate:")]) {
            ((void (*)(id, SEL, double))objc_msgSend)(self, sel_registerName("setRate:"), mgr.defaultVoiceNoteSpeed);
        }
    }
}

static void WTHookPTTCtrlSetRate(id self, SEL _cmd, double rate) {
    WTManager *mgr = [WTManager sharedManager];
    double effectiveRate = rate;
    if (!mgr.safeMode && mgr.defaultVoiceNoteSpeed >= 0.4 && fabs(rate - 1.0) < 0.01) {
        effectiveRate = mgr.defaultVoiceNoteSpeed;
    }
    WTOrigPTTCtrlSetRate(self, _cmd, effectiveRate);
}

static BOOL WTHookPTTPlayerSetRate(id self, SEL _cmd, float rate) {
    WTManager *mgr = [WTManager sharedManager];
    float effectiveRate = rate;
    if (!mgr.safeMode && mgr.defaultVoiceNoteSpeed >= 0.4 && fabsf(rate - 1.0f) < 0.01f) {
        effectiveRate = (float)mgr.defaultVoiceNoteSpeed;
    }
    return WTOrigPTTPlayerSetRate(self, _cmd, effectiveRate);
}

static void WTContactInfoViewDidAppearHook(id self, SEL _cmd, BOOL animated) {
    WTOrigContactInfoViewDidAppear(self, _cmd, animated);
    WTManager *mgr = [WTManager sharedManager];
    if (mgr.safeMode || mgr.hideWatusiIndicators || ![self isKindOfClass:[UIViewController class]]) return;
    if ([objc_getAssociatedObject(self, kWTContactToolbarInstalledKey) boolValue]) return;

    UIViewController *vc = (UIViewController *)self;
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
    if (vc.navigationItem.rightBarButtonItems.count > 0) {
        [items addObjectsFromArray:vc.navigationItem.rightBarButtonItems];
    }

    UIBarButtonItem *savePhotoBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.down"]
                                                                     style:UIBarButtonItemStylePlain
                                                                    target:self
                                                                    action:@selector(wt_saveContactProfilePhoto)];
    savePhotoBtn.accessibilityLabel = @"Save Profile Photo";
    [items addObject:savePhotoBtn];

    UIBarButtonItem *quickBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(wt_openContactQuickControls)];
    quickBtn.accessibilityLabel = @"Watusi Quick Controls";
    [items addObject:quickBtn];

    vc.navigationItem.rightBarButtonItems = items;
    objc_setAssociatedObject(self, kWTContactToolbarInstalledKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation WTMediaHooks

+ (void)installHooks {
    Method method = NULL;

    // 1. Status Viewer
    Class statusViewer = objc_getClass("WAStatusViewerViewController");
    if (!WTOrigStatusViewDidAppear &&
        WTMediaMethodOwned(statusViewer, sel_registerName("viewDidAppear:"), "v20@0:8B16", &method)) {
        WTOrigStatusViewDidAppear = (WTStatusViewDidAppearIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTStatusViewDidAppearHook);
        WTLOG("Installed Status Download / Pause / Manual Seen controls on WAStatusViewerViewController.");
    }
    if (!WTOrigAdvanceStatusContent &&
        WTMediaMethodOwned(statusViewer, sel_registerName("advanceContentIfPossible"), "v16@0:8", &method)) {
        WTOrigAdvanceStatusContent = (WTVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookAdvanceStatusContent);
        WTInstalledStatusEnhancementCount++;
    }
    if (!WTOrigCanAdvanceStatusContent &&
        WTMediaMethodOwned(statusViewer, sel_registerName("canAdvanceContent"), "B16@0:8", &method)) {
        WTOrigCanAdvanceStatusContent = (WTBoolPropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCanAdvanceStatusContent);
        WTInstalledStatusEnhancementCount++;
    }
    if (!WTOrigEndAnimatingAdvance &&
        WTMediaMethodOwned(statusViewer, sel_registerName("endAnimatingAndAdvanceIfNeeded:"), "v20@0:8B16", &method)) {
        WTOrigEndAnimatingAdvance = (WTVoidBoolIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookEndAnimatingAdvance);
        WTInstalledStatusEnhancementCount++;
    }
    if (!WTOrigStatusInit10 &&
        WTMediaMethodOwned(statusViewer,
                           sel_registerName("initWithStatus:initialStatusInfo:statusInfoItems:chainedStatusInfoItems:autoAdvanceChatSession:fromOrigin:originIndex:disableAds:shownFromStatusDetailScreen:userContext:"),
                           "@84@0:8@16@24@32@40B48Q52q60B68B72@76", &method)) {
        WTOrigStatusInit10 = (WTStatusInit10IMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusInit10);
        WTInstalledStatusEnhancementCount++;
    }
    if (!WTOrigStatusInit12 &&
        WTMediaMethodOwned(statusViewer,
                           sel_registerName("initWithStatus:initialStatusInfo:statusInfoItems:chainedStatusInfoItems:prebuiltSections:autoAdvanceChatSession:fromOrigin:originIndex:disableAds:shownFromStatusDetailScreen:behaviorConfig:userContext:"),
                           "@100@0:8@16@24@32@40@48B56Q60q68B76B80@84@92", &method)) {
        WTOrigStatusInit12 = (WTStatusInit12IMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusInit12);
        WTInstalledStatusEnhancementCount++;
    }

    Class sectionView = objc_getClass("WAStatusViewerSectionView");
    if (!WTOrigSectionCheckAdvance &&
        WTMediaMethodOwned(sectionView, sel_registerName("checkNeedsAdvanceToNextMessageIfNeeded"), "v16@0:8", &method)) {
        WTOrigSectionCheckAdvance = (WTVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSectionCheckAdvance);
        WTInstalledStatusEnhancementCount++;
    }

    Class footerView = objc_getClass("WAStatusViewerFooterView");
    if (!WTOrigStatusHandleLike &&
        WTMediaMethodOwned(footerView, sel_registerName("handleLikeAction:"), "v24@0:8@16", &method)) {
        WTOrigStatusHandleLike = (WTVoidObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusHandleLike);
        WTInstalledStatusEnhancementCount++;
    }
    if (!WTOrigStatusAddLikeBtn &&
        WTMediaMethodOwned(footerView, sel_registerName("addLikeButtonIfNeeded"), "v16@0:8", &method)) {
        WTOrigStatusAddLikeBtn = (WTVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookStatusAddLikeBtn);
        WTInstalledStatusEnhancementCount++;
    }

    // 2. Chat Storage Pins & View Once Expiry
    Class chatStorage = objc_getClass("WAChatStorage");
    if (!WTOrigSetChatPinned &&
        WTMediaMethodOwned(chatStorage,
                           sel_registerName("setChatSession:pinned:notifyWebClient:webClientPinDate:removingOldestPinnedChatIfNeeded:"),
                           "i44@0:8@16B24B28@32B40", &method)) {
        WTOrigSetChatPinned = (WTSetChatPinnedIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTSetChatPinnedHook);
        WTLOG("Installed Unlimited Local Pins guard on WAChatStorage.");
    }
    if (!WTOrigDeleteExpiredViewOnce &&
        WTMediaMethodOwned(chatStorage,
                           sel_registerName("deleteExpiredViewOnceContent:completion:"),
                           "v32@0:8@16@?24", &method)) {
        WTOrigDeleteExpiredViewOnce = (WTVoidObjCompletionIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookDeleteExpiredViewOnce);
        WTInstalledViewOnceHookCount++;
    }

    // 3. View Once Message & Media Browser & Screenshot Logger
    Class waMessage = objc_getClass("WAMessage");
    if (!WTOrigMarkViewOnceExpired &&
        WTMediaMethodOwned(waMessage, sel_registerName("markViewOnceMessageExpiredIfPossible"), "v16@0:8", &method)) {
        WTOrigMarkViewOnceExpired = (WTVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookMarkViewOnceExpired);
        WTInstalledViewOnceHookCount++;
    }
    if (!WTOrigSetViewOnceExpDate &&
        WTMediaMethodOwned(waMessage, sel_registerName("setViewOnceMessageExpirationDate:postUpdateNotification:"), "v28@0:8@16B24", &method)) {
        WTOrigSetViewOnceExpDate = (WTVoidObjBoolIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookSetViewOnceExpDate);
        WTInstalledViewOnceHookCount++;
    }
    if (!WTOrigAdvanceForwardScore &&
        WTMediaMethodOwned(waMessage, sel_registerName("advanceForwardingScoreIfPossible"), "v16@0:8", &method)) {
        WTOrigAdvanceForwardScore = (WTVoidIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookAdvanceForwardScore);
        WTInstalledForwardHookCount++;
    }

    Class mediaBrowser = objc_getClass("WAMediaBrowserViewController");
    if (!WTOrigMediaBrowserViewDidAppear &&
        WTMediaMethodOwned(mediaBrowser, sel_registerName("viewDidAppear:"), "v20@0:8B16", &method)) {
        WTOrigMediaBrowserViewDidAppear = (WTMediaBrowserViewDidAppearIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTMediaBrowserViewDidAppearHook);
        WTInstalledViewOnceHookCount++;
    }
    if (!WTOrigCanMediaBeSaved &&
        WTMediaMethodOwned(mediaBrowser, sel_registerName("canMediaBeSaved:"), "B24@0:8@16", &method)) {
        WTOrigCanMediaBeSaved = (WTBoolWithObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookCanMediaBeSaved);
        WTInstalledViewOnceHookCount++;
    }
    if (!WTOrigMediaBrowserScreenshot &&
        WTMediaMethodOwned(mediaBrowser, sel_registerName("userDidTakeScreenshot:"), "v24@0:8@16", &method)) {
        WTOrigMediaBrowserScreenshot = (WTVoidObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookMediaBrowserScreenshot);
        WTInstalledViewOnceHookCount++;
    }

    Class voLogger = objc_getClass("WAViewOnceSpLogger");
    if (!WTOrigScreenshotLog &&
        WTMediaMethodOwned(voLogger, sel_registerName("logWamEventScreenshotAttemptWithIsBlocked:message:"), "v28@0:8B16@20", &method)) {
        WTOrigScreenshotLog = (WTScreenshotLogIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookScreenshotLog);
        WTInstalledViewOnceHookCount++;
    }

    // 4. Forwarding Picker & Selection Limits
    Class forwardMain = objc_getClass("WAForwardPickerViewControllerMain");
    if (!WTOrigProhibitFreqForwarded &&
        WTMediaMethodOwned(forwardMain, sel_registerName("forwardPickerDataSourceShouldProhibitFrequentlyForwardedMessage:"), "B24@0:8@16", &method)) {
        WTOrigProhibitFreqForwarded = (WTBoolWithObjIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookProhibitFreqForwarded);
        WTInstalledForwardHookCount++;
    }
    Class forwardPolicy = objc_getClass("WAForwardPickerSelectionPolicy");
    if (!WTOrigForwardCanSelect &&
        WTClassMethodOwned(forwardPolicy,
                           sel_registerName("canSelectContact:selectedCount:groupCount:hasSelectedNewsletter:selectionLimit:allowExceedingLimit:enableGroupForwardLimit:groupForwardLimit:"),
                           "q68@0:8@16q24q32B40q44B52B56q60", &method)) {
        WTOrigForwardCanSelect = (WTForwardCanSelectIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookForwardCanSelect);
        WTInstalledForwardHookCount++;
    }

    // 5. Unlimited Photo Selection
    Class pickerConfig = objc_getClass("WAMediaPickerConfiguration");
    if (!WTOrigPickerConfigInit &&
        WTMediaMethodOwned(pickerConfig, sel_registerName("initWithUserContext:mediaType:quality:origin:selectionLimits:"), "@56@0:8@16Q24@32Q40q48", &method)) {
        WTOrigPickerConfigInit = (WTPickerConfigInitIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPickerConfigInit);
    }
    Class pickerCoord = objc_getClass("WAMediaPickerCoordinator");
    if (!WTOrigPickerCoordInit &&
        WTMediaMethodOwned(pickerCoord, sel_registerName("initWithOrigin:quality:selectionLimits:forceSingleSelection:mediaFlowSessionKey:userContext:mediaType:"), "@68@0:8Q16@24q32B40Q44@52Q60", &method)) {
        WTOrigPickerCoordInit = (WTPickerCoordInitIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPickerCoordInit);
    }
    if (!WTOrigPickerVideoLimit &&
        WTMediaMethodOwned(pickerCoord, sel_registerName("videoSelectionLimit"), "q16@0:8", &method)) {
        WTOrigPickerVideoLimit = (WTIntPropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPickerVideoLimit);
    }

    // 6. Voice Note Playback Speed & Continuous Playback
    Class pttCtrl = objc_getClass("WAPTTPlaybackControllerV2");
    if (!WTOrigPTTToggle &&
        WTMediaMethodOwned(pttCtrl, sel_registerName("togglePlaybackOfPTTForCellData:inMessagesController:shouldDisableContinuousPlayback:userInterfaceStyle:"), "v44@0:8@16@24B32q36", &method)) {
        WTOrigPTTToggle = (WTPTTToggleIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPTTToggle);
    }
    if (!WTOrigPTTCtrlSetRate &&
        WTMediaMethodOwned(pttCtrl, sel_registerName("setRate:"), "v24@0:8d16", &method)) {
        WTOrigPTTCtrlSetRate = (WTPTTSetRateDoubleIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPTTCtrlSetRate);
    }
    Class pttPlayer = objc_getClass("WAPTTPlayer");
    if (!WTOrigPTTPlayerSetRate &&
        WTMediaMethodOwned(pttPlayer, sel_registerName("setRate:"), "B20@0:8f16", &method)) {
        WTOrigPTTPlayerSetRate = (WTPTTSetRateFloatIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookPTTPlayerSetRate);
    }

    // 7. Contact Info Profile Photo Saver & Quick Controls
    Class contactInfo = objc_getClass("WAContactInfoViewController");
    if (!WTOrigContactInfoViewDidAppear &&
        WTMediaMethodOwned(contactInfo, sel_registerName("viewDidAppear:"), "v20@0:8B16", &method)) {
        WTOrigContactInfoViewDidAppear = (WTContactInfoViewDidAppearIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTContactInfoViewDidAppearHook);
    }

    // 8. Full-Resolution Photos & Unlimited Upload Size
    Class itemQuality = objc_getClass("WAMultiSendMediaItemQuality");
    if (!WTOrigImageQuality &&
        WTMediaMethodOwned(itemQuality, sel_registerName("imageQuality"), "d16@0:8", &method)) {
        WTOrigImageQuality = (WTDoublePropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookImageQualityDouble);
        WTInstalledFullResHookCount++;
    }
    if (!WTOrigImageMaxFileSize &&
        WTMediaMethodOwned(itemQuality, sel_registerName("imageMaximumFileSize"), "Q16@0:8", &method)) {
        WTOrigImageMaxFileSize = (WTU64PropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookImageMaxFileSizeU64);
        WTInstalledFullResHookCount++;
    }
    if (!WTOrigVideoMaxFileSize &&
        WTMediaMethodOwned(itemQuality, sel_registerName("videoMaximumFileSize"), "Q16@0:8", &method)) {
        WTOrigVideoMaxFileSize = (WTU64PropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookVideoMaxFileSizeU64);
        WTInstalledUnlimitedHookCount++;
    }

    Class jarvisHelper = objc_getClass("WAImageTranscodeJarvisQualityHelper");
    if (!WTOrigJarvisShouldEnable &&
        WTClassMethodOwned(jarvisHelper, sel_registerName("shouldEnableImageJarvis:qualityType:"), "B32@0:8@16Q24", &method)) {
        WTOrigJarvisShouldEnable = (WTShouldEnableJarvisIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookJarvisShouldEnable);
        WTInstalledFullResHookCount++;
    }

    Class transcoderDesc = objc_getClass("WAVideoTranscoderDescriptor");
    if (!WTOrigTranscoderMaxFileSize &&
        WTMediaMethodOwned(transcoderDesc, sel_registerName("maximumFileSize"), "Q16@0:8", &method)) {
        WTOrigTranscoderMaxFileSize = (WTU64PropertyIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookTranscoderMaxFileSizeU64);
        WTInstalledUnlimitedHookCount++;
    }

    Class abProps = objc_getClass("WAABProperties");
    if (!WTOrigMaxDocumentSizeChat &&
        WTMediaMethodOwned(abProps, sel_registerName("maxDocumentSizeIsBotChat:isHatchChat:"), "q24@0:8B16B20", &method)) {
        WTOrigMaxDocumentSizeChat = (WTMaxDocumentSizeChatIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)WTHookMaxDocumentSizeChat);
        WTInstalledUnlimitedHookCount++;
    }

    const size_t intCount = sizeof(WTIntHookTable) / sizeof(WTIntHookTable[0]);
    for (size_t i = 0; i < intCount; i++) {
        WTIntHookEntry *entry = &WTIntHookTable[i];
        if (entry->origIMP) continue;
        Class cls = objc_getClass(entry->className);
        SEL sel = sel_registerName(entry->selectorName);
        if (WTMediaMethodOwned(cls, sel, "q16@0:8", &method)) {
            entry->resolvedClass = cls;
            entry->resolvedSel = sel;
            entry->origIMP = (WTIntPropertyIMP)method_getImplementation(method);
            method_setImplementation(method, (IMP)WTIntPropertyTrampoline);
            if (entry->kind == WTIntHookUnlimitedMB) {
                WTInstalledUnlimitedHookCount++;
            } else if (entry->kind == WTIntHookForwardLimit) {
                WTInstalledForwardHookCount++;
            } else {
                WTInstalledFullResHookCount++;
            }
        }
    }

    const size_t boolCount = sizeof(WTBoolHookTable) / sizeof(WTBoolHookTable[0]);
    for (size_t i = 0; i < boolCount; i++) {
        WTBoolHookEntry *entry = &WTBoolHookTable[i];
        if (entry->origIMP) continue;
        Class cls = objc_getClass(entry->className);
        SEL sel = sel_registerName(entry->selectorName);
        if (WTMediaMethodOwned(cls, sel, "B16@0:8", &method)) {
            entry->resolvedClass = cls;
            entry->resolvedSel = sel;
            entry->origIMP = (WTBoolPropertyIMP)method_getImplementation(method);
            method_setImplementation(method, (IMP)WTBoolPropertyTrampoline);
            switch (entry->kind) {
                case WTBoolHookViewOnceNO:
                case WTBoolHookViewOnceYES:
                    WTInstalledViewOnceHookCount++;
                    break;
                case WTBoolHookHideStatusBadgesNO:
                    WTInstalledStatusEnhancementCount++;
                    break;
                case WTBoolHookHideForwardedNO:
                case WTBoolHookUnlimitedForwardNO:
                case WTBoolHookHideFreqContactedNO:
                    WTInstalledForwardHookCount++;
                    break;
                default:
                    WTInstalledFullResHookCount++;
                    break;
            }
        }
    }

    if (WTInstalledFullResHookCount > 0 || WTInstalledUnlimitedHookCount > 0 || WTInstalledViewOnceHookCount > 0) {
        WTLOG("Installed media/status/viewonce/forward hooks (fullRes=%lu, unlimitedSize=%lu, viewOnce=%lu, status=%lu, forward=%lu).",
              (unsigned long)WTInstalledFullResHookCount,
              (unsigned long)WTInstalledUnlimitedHookCount,
              (unsigned long)WTInstalledViewOnceHookCount,
              (unsigned long)WTInstalledStatusEnhancementCount,
              (unsigned long)WTInstalledForwardHookCount);
    }
}

+ (BOOL)isStatusToolsAvailable { return WTOrigStatusViewDidAppear != NULL; }
+ (BOOL)isUnlimitedPinsAvailable { return WTOrigSetChatPinned != NULL; }
+ (BOOL)isFullResolutionPhotosAvailable { return WTOrigImageQuality != NULL || WTInstalledFullResHookCount > 0; }
+ (BOOL)isUnlimitedFileSizeAvailable {
    return WTOrigMaxDocumentSizeChat != NULL || WTOrigVideoMaxFileSize != NULL ||
           WTOrigTranscoderMaxFileSize != NULL || WTInstalledUnlimitedHookCount > 0;
}
+ (BOOL)isViewOnceControlsAvailable { return WTInstalledViewOnceHookCount > 0; }
+ (BOOL)isStatusEnhancementsAvailable { return WTInstalledStatusEnhancementCount > 0 || WTOrigStatusViewDidAppear != NULL; }
+ (BOOL)isForwardingControlsAvailable { return WTInstalledForwardHookCount > 0; }
+ (BOOL)isUnlimitedPhotoSelectionAvailable { return WTOrigPickerConfigInit != NULL || WTOrigPickerCoordInit != NULL || WTOrigPickerVideoLimit != NULL; }
+ (BOOL)isVoiceNoteControlsAvailable { return WTOrigPTTToggle != NULL || WTOrigPTTCtrlSetRate != NULL || WTOrigPTTPlayerSetRate != NULL; }
+ (BOOL)isProfilePhotoSaverAvailable { return WTOrigContactInfoViewDidAppear != NULL; }

+ (nullable NSString *)resolveLocalMediaPathForStatusItem:(nullable id)statusItem {
    if (!statusItem) return nil;
    id statusModel = WTSafeObjectGetter(statusItem, "statusModel") ?: statusItem;

    NSURL *url = WTSafeObjectGetter(statusModel, "mediaFilePathURL");
    if ([url isKindOfClass:[NSURL class]] && url.isFileURL && url.path.length > 0) return url.path;

    NSString *path = WTSafeObjectGetter(statusModel, "mediaFilePath");
    if ([path isKindOfClass:[NSString class]] && path.length > 0) return path;

    NSURL *cachedURL = WTSafeObjectGetter(statusModel, "cachedMediaActivityItemURL");
    if ([cachedURL isKindOfClass:[NSURL class]] && cachedURL.isFileURL && cachedURL.path.length > 0) return cachedURL.path;

    return nil;
}

@end

#pragma mark - Status, Media Browser & Contact Info Actions

@interface NSObject (WTStatusViewerActions)
- (void)wt_saveCurrentStatusMedia;
- (void)wt_toggleStatusPause;
- (void)wt_markStatusSeenManually;
- (void)wt_saveCurrentBrowserMediaToVault;
- (void)wt_saveContactProfilePhoto;
- (void)wt_openContactQuickControls;
@end

@implementation NSObject (WTStatusViewerActions)

- (void)wt_saveCurrentStatusMedia {
    id currentItem = WTSafeObjectGetter(self, "currentStatusItem");
    NSString *sourcePath = [WTMediaHooks resolveLocalMediaPathForStatusItem:currentItem];

    if (sourcePath.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:sourcePath]) {
        WTERROR("Status Downloader: local media file unavailable for active status item.");
        return;
    }

    [[WTManager sharedManager] saveFileToVaultAtPath:sourcePath category:@"Statuses" suggestedName:nil];

    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES);
    NSString *downloadsDir = paths.firstObject;
    if (downloadsDir.length == 0) return;
    NSString *ext = sourcePath.pathExtension.length > 0 ? sourcePath.pathExtension : @"jpg";
    NSString *filename = [NSString stringWithFormat:@"WA_Status_%ld.%@", (long)[[NSDate date] timeIntervalSince1970], ext];
    NSString *destination = [downloadsDir stringByAppendingPathComponent:filename];

    NSError *copyErr = nil;
    if ([[NSFileManager defaultManager] copyItemAtPath:sourcePath toPath:destination error:&copyErr]) {
        WTLOG("Status Downloader: saved status media to %{public}@ and Vault", destination);
    } else {
        WTERROR("Status Downloader: failed to save media: %{public}@", copyErr.localizedDescription);
    }
}

- (void)wt_toggleStatusPause {
    SEL isPausedSel = sel_registerName("isPaused");
    SEL setPausedSel = sel_registerName("setPaused:");
    if (![self respondsToSelector:isPausedSel] || ![self respondsToSelector:setPausedSel]) return;
    BOOL currentlyPaused = ((BOOL (*)(id, SEL))objc_msgSend)(self, isPausedSel);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(self, setPausedSel, !currentlyPaused);
    WTLOG("Status Viewer: toggled playback paused=%d", !currentlyPaused);
}

- (void)wt_markStatusSeenManually {
    [WTPrivacyHooks forceMarkCurrentStatusAsViewedOnController:self];
    WTLOG("Status Viewer: manually marked current status as seen.");
}

- (void)wt_saveCurrentBrowserMediaToVault {
    WTManager *mgr = [WTManager sharedManager];
    id currentMsg = WTSafeObjectGetter(self, "currentMessage");
    NSString *path = WTResolveMessageMediaFilePath(currentMsg);
    NSString *savedPath = nil;
    if (path.length > 0 && [[NSFileManager defaultManager] fileExistsAtPath:path]) {
        savedPath = [mgr saveFileToVaultAtPath:path category:@"Saved" suggestedName:nil];
    } else if ([self isKindOfClass:[UIViewController class]]) {
        UIImage *img = WTFindDisplayedImageInView(((UIViewController *)self).view, 0);
        if (img) {
            savedPath = [mgr saveImageToVault:img category:@"Saved" suggestedName:nil];
        }
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:(savedPath ? @"Saved to Media Vault" : @"Media Unavailable")
                                                                       message:(savedPath ? savedPath.lastPathComponent : @"Could not locate local media file.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [(UIViewController *)self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)wt_saveContactProfilePhoto {
    UIImage *img = nil;
    id picView = WTSafeObjectGetter(self, "profilePictureView");
    if ([picView isKindOfClass:[UIImageView class]]) {
        img = ((UIImageView *)picView).image;
    } else if ([picView isKindOfClass:[UIView class]]) {
        img = WTFindDisplayedImageInView((UIView *)picView, 0);
    }
    if (!img && [self isKindOfClass:[UIViewController class]]) {
        img = WTFindDisplayedImageInView(((UIViewController *)self).view, 0);
    }
    NSString *saved = img ? [[WTManager sharedManager] saveImageToVault:img category:@"ProfilePhotos" suggestedName:nil] : nil;
    if (img) {
        NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES);
        NSString *dl = paths.firstObject;
        if (dl.length > 0) {
            NSString *dest = [dl stringByAppendingPathComponent:[NSString stringWithFormat:@"WA_Profile_%ld.png", (long)[[NSDate date] timeIntervalSince1970]]];
            [UIImagePNGRepresentation(img) writeToFile:dest atomically:YES];
        }
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:(saved ? @"Profile Photo Saved" : @"Photo Unavailable")
                                                                       message:(saved ? @"Saved to Media Vault & Downloads." : @"No profile image loaded.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [(UIViewController *)self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)wt_openContactQuickControls {
    if (![self isKindOfClass:[UIViewController class]]) return;
    NSString *jid = WTExtractJIDString(self) ?: WTExtractJIDString(WTSafeObjectGetter(self, "chatSession"));
    NSString *name = WTSafeObjectGetter(WTSafeObjectGetter(self, "chatSession"), "partnerName") ?: jid;
    Class qcClass = NSClassFromString(@"WTQuickControlsViewController");
    if (!qcClass) return;
    SEL initSel = sel_registerName("initWithChatJID:displayName:");
    UIViewController *vc = [qcClass alloc];
    if ([vc respondsToSelector:initSel]) {
        vc = ((id (*)(id, SEL, NSString *, NSString *))objc_msgSend)(vc, initSel, jid ?: @"", name ?: @"Contact");
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [(UIViewController *)self presentViewController:nav animated:YES completion:nil];
    }
}

@end
