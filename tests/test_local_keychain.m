#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

#import "../src/WTLocalKeychainFallback.h"

#define WT_ASSERT(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg)); \
        exit(1); \
    } \
} while (0)

int main(void) {
    @autoreleasepool {
        NSString *plistPath = [NSString stringWithFormat:@"/tmp/wt_keychain_test_%d.plist", getpid()];
        [[NSFileManager defaultManager] removeItemAtPath:plistPath error:nil];

        [WTLocalKeychainFallback configureStorePath:plistPath];
        [WTLocalKeychainFallback setForceLocalStore:YES];

        NSData *acctBytes = [@"WADeviceID" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *val1 = [@"device-secret-1" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *val2 = [@"device-secret-2-updated" dataUsingEncoding:NSUTF8StringEncoding];

        // 1. Add with NSData account and kSecAttrSynchronizable = @NO (exact WhatsApp pattern)
        NSDictionary *addQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"WADeviceID",
            (__bridge id)kSecAttrAccount: acctBytes,
            (__bridge id)kSecAttrSynchronizable: @NO,
            (__bridge id)kSecValueData: val1,
        };
        OSStatus status = SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
        WT_ASSERT(status == errSecSuccess, "Initial SecItemAdd must succeed");

        // Verify 0600 file permissions
        struct stat st;
        WT_ASSERT(stat(plistPath.fileSystemRepresentation, &st) == 0, "Local keychain plist must exist");
        WT_ASSERT((st.st_mode & 0777) == 0600, "Local keychain plist must have 0600 permissions");

        // 2. Read back using kSecAttrSynchronizableAny and NSData account
        NSDictionary *readQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"WADeviceID",
            (__bridge id)kSecAttrAccount: acctBytes,
            (__bridge id)kSecAttrSynchronizable: (__bridge id)kSecAttrSynchronizableAny,
            (__bridge id)kSecReturnAttributes: @YES,
            (__bridge id)kSecReturnData: @YES,
        };
        CFTypeRef outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)readQuery, &outRef);
        WT_ASSERT(status == errSecSuccess && outRef != NULL, "SecItemCopyMatching must read back stored item");
        NSDictionary *outDict = (__bridge_transfer NSDictionary *)outRef;
        WT_ASSERT([outDict[(__bridge id)kSecValueData] isEqualToData:val1], "Read-back data must match added bytes");

        // 3. Cross-type NSString vs UTF-8 NSData account matching
        NSDictionary *strReadQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"WADeviceID",
            (__bridge id)kSecAttrAccount: @"WADeviceID",
            (__bridge id)kSecReturnData: @YES,
        };
        outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)strReadQuery, &outRef);
        WT_ASSERT(status == errSecSuccess && outRef != NULL, "NSString account query must match UTF-8 NSData account");
        NSData *strOutData = (__bridge_transfer NSData *)outRef;
        WT_ASSERT([strOutData isEqualToData:val1], "Cross-type matched data must equal stored bytes");

        // 4. Duplicate SecItemAdd must fail with errSecDuplicateItem (-25299)
        status = SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
        WT_ASSERT(status == errSecDuplicateItem, "Duplicate SecItemAdd must return errSecDuplicateItem (-25299)");

        // 5. SecItemUpdate must update value data
        NSDictionary *updateQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"WADeviceID",
            (__bridge id)kSecAttrAccount: acctBytes,
        };
        status = SecItemUpdate((__bridge CFDictionaryRef)updateQuery, (__bridge CFDictionaryRef)@{
            (__bridge id)kSecValueData: val2,
        });
        WT_ASSERT(status == errSecSuccess, "SecItemUpdate must succeed");

        outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)strReadQuery, &outRef);
        WT_ASSERT(status == errSecSuccess && outRef != NULL, "SecItemCopyMatching after update must succeed");
        NSData *updatedData = (__bridge_transfer NSData *)outRef;
        WT_ASSERT([updatedData isEqualToData:val2], "Updated bytes must match val2");

        // 6. SecItemDelete must remove record, subsequent read returns errSecItemNotFound, re-add succeeds
        status = SecItemDelete((__bridge CFDictionaryRef)updateQuery);
        WT_ASSERT(status == errSecSuccess, "SecItemDelete must succeed");

        outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)readQuery, &outRef);
        WT_ASSERT(status == errSecItemNotFound && outRef == NULL, "Read after delete must return errSecItemNotFound");

        status = SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
        WT_ASSERT(status == errSecSuccess, "Re-adding after delete must succeed");

        // 7. kSecMatchLimitAll and numeric @(2)
        for (int i = 0; i < 3; i++) {
            NSDictionary *multi = @{
                (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                (__bridge id)kSecAttrService: @"com.watusi.multi",
                (__bridge id)kSecAttrAccount: [NSString stringWithFormat:@"acct-%d", i],
                (__bridge id)kSecValueData: [@"x" dataUsingEncoding:NSUTF8StringEncoding],
            };
            WT_ASSERT(SecItemAdd((__bridge CFDictionaryRef)multi, NULL) == errSecSuccess, "Multi add must succeed");
        }

        NSDictionary *allQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"com.watusi.multi",
            (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitAll,
            (__bridge id)kSecReturnData: @YES,
        };
        outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)allQuery, &outRef);
        WT_ASSERT(status == errSecSuccess && outRef != NULL, "kSecMatchLimitAll query must succeed");
        NSArray *allArr = (__bridge_transfer NSArray *)outRef;
        WT_ASSERT([allArr isKindOfClass:[NSArray class]] && allArr.count == 3, "kSecMatchLimitAll must return NSArray of 3 items");

        NSDictionary *limitTwoQuery = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"com.watusi.multi",
            (__bridge id)kSecMatchLimit: @(2),
            (__bridge id)kSecReturnData: @YES,
        };
        outRef = NULL;
        status = SecItemCopyMatching((__bridge CFDictionaryRef)limitTwoQuery, &outRef);
        WT_ASSERT(status == errSecSuccess && outRef != NULL, "Numeric kSecMatchLimit @(2) must succeed");
        NSArray *twoArr = (__bridge_transfer NSArray *)outRef;
        WT_ASSERT([twoArr isKindOfClass:[NSArray class]] && twoArr.count == 2, "Numeric kSecMatchLimit @(2) must return NSArray of 2 items");

        [[NSFileManager defaultManager] removeItemAtPath:plistPath error:nil];
        printf("Local keychain fallback tests passed\n");
        return 0;
    }
}
