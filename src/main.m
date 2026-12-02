#import <Foundation/Foundation.h>
#import "../include/Watusi.h"
#import "WTManager.h"
#import "WTPrivacyHooks.h"
#import "WTAntiRevokeHooks.h"
#import "WTMediaHooks.h"
#import "WTConfirmationHooks.h"
#import "WTInterfaceHooks.h"
#import "WTSettingsUI.h"
#import "WTAutomationEngine.h"
#include <stdlib.h>

#define WT_DYLD_INTERPOSE(_replacement, _replacee) \
    __attribute__((used)) static struct { const void *replacement; const void *replacee; } \
    _wt_interpose_##_replacee __attribute__((section("__DATA,__interpose"))) = { \
        (const void *)(unsigned long)&_replacement, \
        (const void *)(unsigned long)&_replacee \
    };

typedef NSURL * (*WTContainerURLIMP)(id self, SEL _cmd, NSString *groupIdentifier);
typedef id (*WTInitWithSuiteIMP)(__attribute__((ns_consumed)) id self, SEL _cmd, NSString *suiteName) __attribute__((ns_returns_retained));
typedef NSArray<NSURL *> * (*WTURLsForDirectoryIMP)(id self, SEL _cmd, NSSearchPathDirectory directory, NSSearchPathDomainMask domainMask);
typedef NSURL * (*WTURLForDirectoryIMP)(id self, SEL _cmd, NSSearchPathDirectory directory, NSSearchPathDomainMask domain, NSURL *url, BOOL shouldCreate, NSError **error);

static WTContainerURLIMP WTOrigContainerURL = NULL;
static WTInitWithSuiteIMP WTOrigInitWithSuite = NULL;
static WTURLsForDirectoryIMP WTOrigURLsForDirectory = NULL;
static WTURLForDirectoryIMP WTOrigURLForDirectory = NULL;
static NSString *WTTestContainerRoot = nil;

static NSString *WTIsolatedAppDataRoot(void) {
    static NSString *appDataRoot = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        const char *env = getenv("WATUSI_TEST_CONTAINER_ROOT");
        if (env && env[0] != '\0') {
            appDataRoot = [[NSString stringWithUTF8String:env] stringByDeletingLastPathComponent];
            return;
        }
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
        if ([bundleID hasPrefix:@"com.watusi."]) {
            NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
            NSString *appSupport = paths.firstObject ?: NSTemporaryDirectory();
            appDataRoot = [appSupport stringByAppendingPathComponent:@"WhatsAppWatusi"];
        }
    });
    return appDataRoot;
}

static NSString *WTIsolatedDocumentsDirectory(void) {
    NSString *root = WTIsolatedAppDataRoot();
    if (root.length == 0) {
        return nil;
    }
    NSString *docs = [root stringByAppendingPathComponent:@"Documents"];
    [[NSFileManager defaultManager] createDirectoryAtPath:docs
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return docs;
}

static NSArray<NSString *> *WTHookSearchPathForDirectoriesInDomains(NSSearchPathDirectory directory,
                                                                   NSSearchPathDomainMask domainMask,
                                                                   BOOL expandTilde) {
    if (directory == NSDocumentDirectory && (domainMask & NSUserDomainMask)) {
        NSString *docs = WTIsolatedDocumentsDirectory();
        if (docs.length > 0) {
            return @[docs];
        }
    }
    return NSSearchPathForDirectoriesInDomains(directory, domainMask, expandTilde);
}

WT_DYLD_INTERPOSE(WTHookSearchPathForDirectoriesInDomains, NSSearchPathForDirectoriesInDomains)

static NSURL *WTHookContainerURL(id self, SEL _cmd, NSString *groupIdentifier) {
    if (WTTestContainerRoot.length > 0 && groupIdentifier.length > 0) {
        NSString *dir = [WTTestContainerRoot stringByAppendingPathComponent:groupIdentifier];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
        return [NSURL fileURLWithPath:dir isDirectory:YES];
    }
    return WTOrigContainerURL(self, _cmd, groupIdentifier);
}

static id __attribute__((ns_returns_retained)) WTHookInitWithSuite(__attribute__((ns_consumed)) id self, SEL _cmd, NSString *suiteName) {
    NSString *effectiveSuite = suiteName;
    if ([suiteName hasPrefix:@"group.net.whatsapp."] || [suiteName hasPrefix:@"group.com.facebook."]) {
        effectiveSuite = [@"com.watusi." stringByAppendingString:suiteName];
    }
    return WTOrigInitWithSuite(self, _cmd, effectiveSuite);
}

static NSArray<NSURL *> *WTHookURLsForDirectory(id self, SEL _cmd, NSSearchPathDirectory directory, NSSearchPathDomainMask domainMask) {
    if (directory == NSDocumentDirectory && (domainMask & NSUserDomainMask)) {
        NSString *docs = WTIsolatedDocumentsDirectory();
        if (docs.length > 0) {
            return @[[NSURL fileURLWithPath:docs isDirectory:YES]];
        }
    }
    return WTOrigURLsForDirectory(self, _cmd, directory, domainMask);
}

static NSURL *WTHookURLForDirectory(id self, SEL _cmd, NSSearchPathDirectory directory, NSSearchPathDomainMask domain, NSURL *url, BOOL shouldCreate, NSError **error) {
    if (directory == NSDocumentDirectory && (domain & NSUserDomainMask)) {
        NSString *docs = WTIsolatedDocumentsDirectory();
        if (docs.length > 0) {
            if (error) {
                *error = nil;
            }
            return [NSURL fileURLWithPath:docs isDirectory:YES];
        }
    }
    return WTOrigURLForDirectory(self, _cmd, directory, domain, url, shouldCreate, error);
}

static void WTInstallTestContainerRedirectIfConfigured(void) {
    const char *env = getenv("WATUSI_TEST_CONTAINER_ROOT");
    if (env && env[0] != '\0') {
        WTTestContainerRoot = [NSString stringWithUTF8String:env];
    } else {
        NSString *root = WTIsolatedAppDataRoot();
        if (root.length > 0) {
            WTTestContainerRoot = [root stringByAppendingPathComponent:@"Containers"];
        }
    }
    if (WTTestContainerRoot.length == 0) {
        return;
    }
    Method m = class_getInstanceMethod([NSFileManager class],
                                       @selector(containerURLForSecurityApplicationGroupIdentifier:));
    if (m && !WTOrigContainerURL) {
        WTOrigContainerURL = (WTContainerURLIMP)method_getImplementation(m);
        method_setImplementation(m, (IMP)WTHookContainerURL);
        WTLOG("Isolated container root enabled -> %{public}@", WTTestContainerRoot);
    }

    Method urlsMethod = class_getInstanceMethod([NSFileManager class], @selector(URLsForDirectory:inDomains:));
    if (urlsMethod && !WTOrigURLsForDirectory) {
        WTOrigURLsForDirectory = (WTURLsForDirectoryIMP)method_getImplementation(urlsMethod);
        method_setImplementation(urlsMethod, (IMP)WTHookURLsForDirectory);
    }

    Method urlMethod = class_getInstanceMethod([NSFileManager class],
                                               @selector(URLForDirectory:inDomain:appropriateForURL:create:error:));
    if (urlMethod && !WTOrigURLForDirectory) {
        WTOrigURLForDirectory = (WTURLForDirectoryIMP)method_getImplementation(urlMethod);
        method_setImplementation(urlMethod, (IMP)WTHookURLForDirectory);
    }

    NSString *docs = WTIsolatedDocumentsDirectory();
    if (docs.length > 0) {
        WTLOG("Isolated NSDocumentDirectory redirect enabled -> %{public}@", docs);
    }

    Method suiteMethod = class_getInstanceMethod([NSUserDefaults class], @selector(initWithSuiteName:));
    if (suiteMethod && !WTOrigInitWithSuite) {
        WTOrigInitWithSuite = (WTInitWithSuiteIMP)method_getImplementation(suiteMethod);
        method_setImplementation(suiteMethod, (IMP)WTHookInitWithSuite);
        WTLOG("Isolated NSUserDefaults suite redirect enabled.");
    }
}

/**
 * Dynamic library constructor.
 * Executed automatically by dyld when libwatusimac.dylib is loaded into WhatsApp.
 */
__attribute__((constructor))
static void WatusiMacInitialize(void) {
    @autoreleasepool {
        // 0. Optional isolated container root & UserDefaults suite isolation
        WTInstallTestContainerRedirectIfConfigured();

        // 1. Initialize Configuration Manager
        [WTManager sharedManager];
        WTLOG("Initializing Watusi 3 for macOS (Apple Silicon arm64)...");

        // 2. Install Privacy & Presence Hooks
        [WTPrivacyHooks installHooks];

        // 3. Install Anti-Revoke Hooks
        [WTAntiRevokeHooks installHooks];

        // 4. Install Status & Chat List Hooks
        [WTMediaHooks installHooks];

        // 5. Install Outgoing Call & Sticker Confirmation Hooks
        [WTConfirmationHooks installHooks];

        // 6. Install Interface, Composer, Notification & Link Viewer Hooks
        [WTInterfaceHooks installHooks];

        // 7. Install Integrated Settings, Sidebar & Per-Chat Lock Hooks
        [WTSettingsUI installUIHooks];

        // 8. Start Scheduled Messages & Auto-Reply Automation Engine
        [[WTAutomationEngine sharedEngine] startScheduler];

        WTLOG("Watusi 3 for macOS initialization finished.");
    }
}
