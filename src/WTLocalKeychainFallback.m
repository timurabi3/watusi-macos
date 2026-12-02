#import "WTLocalKeychainFallback.h"
#import "../include/Watusi.h"
#import <Security/Security.h>
#include <stdlib.h>
#include <sys/stat.h>

#define WT_DYLD_INTERPOSE(_replacement, _replacee) \
    __attribute__((used)) static struct { const void *replacement; const void *replacee; } \
    _wt_interpose_##_replacee __attribute__((section("__DATA,__interpose"))) = { \
        (const void *)(unsigned long)&_replacement, \
        (const void *)(unsigned long)&_replacee \
    };

static dispatch_queue_t WTKeychainQueue(void) {
    static dispatch_queue_t q = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        q = dispatch_queue_create("com.watusi.mac.localKeychain", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

static NSString *WTKeychainStorePathOverride = nil;
static BOOL WTForceLocalStore = NO;

static BOOL WTShouldUseLocalKeychain(void) {
    if (WTForceLocalStore) {
        return YES;
    }
    static BOOL shouldUse = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
        const char *env = getenv("WATUSI_TEST_CONTAINER_ROOT");
        if ([bundleID hasPrefix:@"com.watusi."] || (env && env[0] != '\0')) {
            shouldUse = YES;
            return;
        }
        NSDictionary *probe = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"com.watusi.mac.entitlementProbe",
            (__bridge id)kSecAttrAccount: @"probe",
            (__bridge id)kSecValueData: [@"probe" dataUsingEncoding:NSUTF8StringEncoding],
        };
        OSStatus probeStatus = SecItemAdd((__bridge CFDictionaryRef)probe, NULL);
        if (probeStatus == errSecMissingEntitlement) {
            shouldUse = YES;
        } else if (probeStatus == errSecSuccess || probeStatus == errSecDuplicateItem) {
            NSDictionary *delQuery = @{
                (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                (__bridge id)kSecAttrService: @"com.watusi.mac.entitlementProbe",
                (__bridge id)kSecAttrAccount: @"probe",
            };
            SecItemDelete((__bridge CFDictionaryRef)delQuery);
        }
    });
    return shouldUse;
}

static NSString *WTDefaultKeychainStorePath(void) {
    if (WTKeychainStorePathOverride.length > 0) {
        NSString *parent = [WTKeychainStorePathOverride stringByDeletingLastPathComponent];
        if (parent.length > 0) {
            [[NSFileManager defaultManager] createDirectoryAtPath:parent
                                      withIntermediateDirectories:YES
                                                       attributes:@{NSFilePosixPermissions: @(0700)}
                                                            error:nil];
        }
        return WTKeychainStorePathOverride;
    }
    const char *env = getenv("WATUSI_TEST_CONTAINER_ROOT");
    NSString *baseDir = nil;
    if (env && env[0] != '\0') {
        baseDir = [NSString stringWithUTF8String:env];
    } else {
        NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
        baseDir = [(paths.firstObject ?: NSTemporaryDirectory()) stringByAppendingPathComponent:@"WhatsAppWatusi"];
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:baseDir
                              withIntermediateDirectories:YES
                                               attributes:@{NSFilePosixPermissions: @(0700)}
                                                    error:nil];
    chmod(baseDir.fileSystemRepresentation, 0700);
    return [baseDir stringByAppendingPathComponent:@"local_keychain.plist"];
}

// Keys that uniquely identify or filter a keychain record
static NSArray<NSString *> *WTMatchKeys(void) {
    static NSArray<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = @[
            (__bridge NSString *)kSecClass,
            (__bridge NSString *)kSecAttrService,
            (__bridge NSString *)kSecAttrAccount,
            (__bridge NSString *)kSecAttrGeneric,
            (__bridge NSString *)kSecAttrApplicationTag,
            (__bridge NSString *)kSecAttrLabel,
            (__bridge NSString *)kSecAttrKeyClass,
            (__bridge NSString *)kSecAttrKeyType,
            (__bridge NSString *)kSecAttrAccessGroup,
        ];
    });
    return keys;
}

static NSArray<NSString *> *WTPrimaryKeys(void) {
    static NSArray<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = @[
            (__bridge NSString *)kSecClass,
            (__bridge NSString *)kSecAttrService,
            (__bridge NSString *)kSecAttrAccount,
            (__bridge NSString *)kSecAttrApplicationTag,
            (__bridge NSString *)kSecAttrAccessGroup,
        ];
    });
    return keys;
}

static BOOL WTIsPlistValue(id val) {
    return [val isKindOfClass:[NSString class]] ||
           [val isKindOfClass:[NSData class]] ||
           [val isKindOfClass:[NSNumber class]] ||
           [val isKindOfClass:[NSDate class]];
}

static BOOL WTAttrValuesEqual(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    if ([a isEqual:b]) return YES;
    if ([a isKindOfClass:[NSString class]] && [b isKindOfClass:[NSData class]]) {
        NSData *utf8 = [(NSString *)a dataUsingEncoding:NSUTF8StringEncoding];
        return utf8 && [utf8 isEqualToData:(NSData *)b];
    }
    if ([a isKindOfClass:[NSData class]] && [b isKindOfClass:[NSString class]]) {
        NSData *utf8 = [(NSString *)b dataUsingEncoding:NSUTF8StringEncoding];
        return utf8 && [(NSData *)a isEqualToData:utf8];
    }
    return NO;
}

static NSMutableDictionary<NSString *, id> *WTSanitizeRecord(NSDictionary *input) {
    NSMutableDictionary<NSString *, id> *out = [NSMutableDictionary dictionary];
    for (id key in input) {
        if (![key isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString *k = (NSString *)key;
        // Skip query-only control keys
        if ([k isEqualToString:(__bridge NSString *)kSecReturnData] ||
            [k isEqualToString:(__bridge NSString *)kSecReturnAttributes] ||
            [k isEqualToString:(__bridge NSString *)kSecReturnRef] ||
            [k isEqualToString:(__bridge NSString *)kSecReturnPersistentRef] ||
            [k isEqualToString:(__bridge NSString *)kSecMatchLimit] ||
            [k isEqualToString:(__bridge NSString *)kSecUseDataProtectionKeychain]) {
            continue;
        }
        id val = input[k];
        if (WTIsPlistValue(val)) {
            out[k] = val;
        }
    }
    return out;
}

static NSMutableArray<NSMutableDictionary<NSString *, id> *> *WTLoadRecordsLocked(void) {
    NSString *path = WTDefaultKeychainStorePath();
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) {
        return [NSMutableArray array];
    }
    id parsed = [NSPropertyListSerialization propertyListWithData:data
                                                          options:NSPropertyListMutableContainersAndLeaves
                                                           format:NULL
                                                            error:nil];
    if ([parsed isKindOfClass:[NSMutableArray class]]) {
        return (NSMutableArray *)parsed;
    }
    return [NSMutableArray array];
}

static void WTSaveRecordsLocked(NSArray *records) {
    NSString *path = WTDefaultKeychainStorePath();
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:records
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:nil];
    if (data) {
        [data writeToFile:path atomically:YES];
        chmod(path.fileSystemRepresentation, 0600);
    }
}

static BOOL WTRecordMatchesQuery(NSDictionary *record, NSDictionary *query, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        id qv = query[k];
        if (!qv) {
            continue;
        }
        id rv = record[k];
        if (!WTAttrValuesEqual(rv, qv)) {
            return NO;
        }
    }
    id syncQuery = query[(__bridge NSString *)kSecAttrSynchronizable];
    if (syncQuery && ![syncQuery isEqual:(__bridge id)kSecAttrSynchronizableAny]) {
        BOOL wantSync = [syncQuery boolValue];
        BOOL recSync = [record[(__bridge NSString *)kSecAttrSynchronizable] boolValue];
        if (wantSync != recSync) {
            return NO;
        }
    }
    return YES;
}

static BOOL WTRecordHasSamePrimaryKey(NSDictionary *a, NSDictionary *b) {
    for (NSString *k in WTPrimaryKeys()) {
        id va = a[k];
        id vb = b[k];
        if (va == nil && vb == nil) continue;
        if (!WTAttrValuesEqual(va, vb)) return NO;
    }
    return YES;
}

static id WTFormatMatchedRecord(NSDictionary *record, NSDictionary *query) {
    BOOL retData = [query[(__bridge NSString *)kSecReturnData] boolValue];
    BOOL retAttrs = [query[(__bridge NSString *)kSecReturnAttributes] boolValue];

    if (retAttrs) {
        NSMutableDictionary *copy = [record mutableCopy];
        if (!retData) {
            [copy removeObjectForKey:(__bridge NSString *)kSecValueData];
        }
        return copy;
    }
    if (retData) {
        return record[(__bridge NSString *)kSecValueData] ?: [NSData data];
    }
    return [record copy];
}

#pragma mark - Local Store Operations

static OSStatus WTLocalSecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
    NSDictionary *dict = (__bridge NSDictionary *)attributes;
    if (!dict) return errSecParam;

    __block OSStatus status = errSecSuccess;
    __block id resultObj = nil;

    dispatch_sync(WTKeychainQueue(), ^{
        NSMutableArray<NSMutableDictionary<NSString *, id> *> *records = WTLoadRecordsLocked();
        NSMutableDictionary<NSString *, id> *newRecord = WTSanitizeRecord(dict);
        NSDate *now = [NSDate date];
        if (!newRecord[(__bridge NSString *)kSecAttrCreationDate]) {
            newRecord[(__bridge NSString *)kSecAttrCreationDate] = now;
        }
        newRecord[(__bridge NSString *)kSecAttrModificationDate] = now;

        for (NSDictionary *existing in records) {
            if (WTRecordHasSamePrimaryKey(existing, newRecord)) {
                status = errSecDuplicateItem;
                return;
            }
        }
        [records addObject:newRecord];
        WTSaveRecordsLocked(records);
        if (result) {
            resultObj = WTFormatMatchedRecord(newRecord, dict);
        }
    });

    if (status == errSecSuccess && result && resultObj) {
        *result = CFBridgingRetain(resultObj);
    }
    return status;
}

static OSStatus WTLocalSecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    NSDictionary *dict = (__bridge NSDictionary *)query;
    if (!dict) return errSecParam;

    __block OSStatus status = errSecItemNotFound;
    __block id matchedObj = nil;

    dispatch_sync(WTKeychainQueue(), ^{
        NSArray<NSMutableDictionary<NSString *, id> *> *records = WTLoadRecordsLocked();
        id matchLimit = dict[(__bridge NSString *)kSecMatchLimit];
        BOOL wantAll = [matchLimit isEqual:(__bridge id)kSecMatchLimitAll];
        NSUInteger maxMatches = 1;
        BOOL returnArray = NO;

        if (wantAll) {
            returnArray = YES;
            maxMatches = NSUIntegerMax;
        } else if ([matchLimit isKindOfClass:[NSNumber class]]) {
            NSInteger limitVal = [matchLimit integerValue];
            if (limitVal > 1) {
                returnArray = YES;
                maxMatches = (NSUInteger)limitVal;
            }
        }

        NSMutableArray *matches = [NSMutableArray array];
        for (NSDictionary *rec in records) {
            if (WTRecordMatchesQuery(rec, dict, WTMatchKeys())) {
                [matches addObject:WTFormatMatchedRecord(rec, dict)];
                if (matches.count >= maxMatches) {
                    break;
                }
            }
        }

        if (matches.count > 0) {
            status = errSecSuccess;
            matchedObj = returnArray ? [matches copy] : matches.firstObject;
        }
    });

    if (status == errSecSuccess && result && matchedObj) {
        *result = CFBridgingRetain(matchedObj);
    }
    return status;
}

static OSStatus WTLocalSecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
    NSDictionary *qDict = (__bridge NSDictionary *)query;
    NSDictionary *uDict = (__bridge NSDictionary *)attributesToUpdate;
    if (!qDict || !uDict) return errSecParam;

    __block OSStatus status = errSecItemNotFound;
    dispatch_sync(WTKeychainQueue(), ^{
        NSMutableArray<NSMutableDictionary<NSString *, id> *> *records = WTLoadRecordsLocked();
        NSDictionary *sanitizedUpdates = WTSanitizeRecord(uDict);
        BOOL updated = NO;
        for (NSMutableDictionary *rec in records) {
            if (WTRecordMatchesQuery(rec, qDict, WTMatchKeys())) {
                [rec addEntriesFromDictionary:sanitizedUpdates];
                rec[(__bridge NSString *)kSecAttrModificationDate] = [NSDate date];
                updated = YES;
            }
        }
        if (updated) {
            WTSaveRecordsLocked(records);
            status = errSecSuccess;
        }
    });
    return status;
}

static OSStatus WTLocalSecItemDelete(CFDictionaryRef query) {
    NSDictionary *qDict = (__bridge NSDictionary *)query;
    if (!qDict) return errSecParam;

    __block OSStatus status = errSecItemNotFound;
    dispatch_sync(WTKeychainQueue(), ^{
        NSMutableArray<NSMutableDictionary<NSString *, id> *> *records = WTLoadRecordsLocked();
        NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
        [records enumerateObjectsUsingBlock:^(NSMutableDictionary *rec, NSUInteger idx, BOOL *stop) {
            if (WTRecordMatchesQuery(rec, qDict, WTMatchKeys())) {
                [toRemove addIndex:idx];
            }
        }];
        if (toRemove.count > 0) {
            [records removeObjectsAtIndexes:toRemove];
            WTSaveRecordsLocked(records);
            status = errSecSuccess;
        }
    });
    return status;
}

#pragma mark - Interposed Security.framework Functions

static OSStatus WT_SecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
    if (WTShouldUseLocalKeychain()) {
        return WTLocalSecItemAdd(attributes, result);
    }
    OSStatus realStatus = SecItemAdd(attributes, result);
    if (realStatus == errSecMissingEntitlement) {
        return WTLocalSecItemAdd(attributes, result);
    }
    return realStatus;
}

static OSStatus WT_SecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    if (WTShouldUseLocalKeychain()) {
        return WTLocalSecItemCopyMatching(query, result);
    }
    OSStatus realStatus = SecItemCopyMatching(query, result);
    if (realStatus == errSecMissingEntitlement) {
        return WTLocalSecItemCopyMatching(query, result);
    }
    return realStatus;
}

static OSStatus WT_SecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
    if (WTShouldUseLocalKeychain()) {
        return WTLocalSecItemUpdate(query, attributesToUpdate);
    }
    OSStatus realStatus = SecItemUpdate(query, attributesToUpdate);
    if (realStatus == errSecMissingEntitlement) {
        return WTLocalSecItemUpdate(query, attributesToUpdate);
    }
    return realStatus;
}

static OSStatus WT_SecItemDelete(CFDictionaryRef query) {
    if (WTShouldUseLocalKeychain()) {
        return WTLocalSecItemDelete(query);
    }
    OSStatus realStatus = SecItemDelete(query);
    if (realStatus == errSecMissingEntitlement) {
        return WTLocalSecItemDelete(query);
    }
    return realStatus;
}

WT_DYLD_INTERPOSE(WT_SecItemAdd, SecItemAdd)
WT_DYLD_INTERPOSE(WT_SecItemCopyMatching, SecItemCopyMatching)
WT_DYLD_INTERPOSE(WT_SecItemUpdate, SecItemUpdate)
WT_DYLD_INTERPOSE(WT_SecItemDelete, SecItemDelete)

@implementation WTLocalKeychainFallback

+ (void)configureStorePath:(NSString *)plistPath {
    dispatch_sync(WTKeychainQueue(), ^{
        WTKeychainStorePathOverride = [plistPath copy];
    });
}

+ (NSString *)storePath {
    __block NSString *path = nil;
    dispatch_sync(WTKeychainQueue(), ^{
        path = WTDefaultKeychainStorePath();
    });
    return path;
}

+ (void)setForceLocalStore:(BOOL)force {
    WTForceLocalStore = force;
}

@end
