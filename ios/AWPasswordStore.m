#import "AWPasswordStore.h"
#import <Security/Security.h>

static NSString *const AWPasswordService = @"com.liseng.audiowatch.webdav";
static NSString *const AWPasswordAccount = @"webdav";
static NSString *const AWPasswordFallbackKey = @"AudioWatch.savedPassword";

@implementation AWPasswordStore

+ (NSMutableDictionary *)baseQueryForAccount:(NSString *)account {
    return [@{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: AWPasswordService,
        (__bridge id)kSecAttrAccount: account.length ? account : AWPasswordAccount,
    } mutableCopy];
}

+ (NSMutableDictionary *)baseQuery {
    return [self baseQueryForAccount:AWPasswordAccount];
}

+ (NSString *)fallbackKeyForAccount:(NSString *)account {
    NSString *resolved = account.length ? account : AWPasswordAccount;
    if ([resolved isEqualToString:AWPasswordAccount]) return AWPasswordFallbackKey;
    return [AWPasswordFallbackKey stringByAppendingFormat:@".%@", resolved];
}

+ (NSString *)loadPasswordForAccount:(NSString *)account {
    NSMutableDictionary *query = [self baseQueryForAccount:account];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status == errSecSuccess && result) {
        NSData *data = (__bridge_transfer NSData *)result;
        NSString *password = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (password.length) return password;
    }
    NSString *fallbackKey = [self fallbackKeyForAccount:account];
    NSString *fallback = [NSUserDefaults.standardUserDefaults stringForKey:fallbackKey];
    return fallback.length ? fallback : nil;
}

+ (NSString *)loadPassword {
    return [self loadPasswordForAccount:AWPasswordAccount];
}

+ (void)savePassword:(NSString *)password forAccount:(NSString *)account {
    NSString *resolvedAccount = account.length ? account : AWPasswordAccount;
    if (password.length == 0) {
        [self clearPasswordForAccount:resolvedAccount];
        return;
    }
    SecItemDelete((__bridge CFDictionaryRef)[self baseQueryForAccount:resolvedAccount]);
    NSMutableDictionary *add = [self baseQueryForAccount:resolvedAccount];
    add[(__bridge id)kSecValueData] = [password dataUsingEncoding:NSUTF8StringEncoding];
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    NSString *fallbackKey = [self fallbackKeyForAccount:resolvedAccount];
    if (status == errSecSuccess) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:fallbackKey];
    } else {
        // RootHide system apps may not have a usable keychain access group.
        // Keep a local fallback rather than forcing a password re-entry.
        [NSUserDefaults.standardUserDefaults setObject:password forKey:fallbackKey];
    }
    [NSUserDefaults.standardUserDefaults synchronize];
}

+ (void)savePassword:(NSString *)password {
    [self savePassword:password forAccount:AWPasswordAccount];
}

+ (void)clearPasswordForAccount:(NSString *)account {
    SecItemDelete((__bridge CFDictionaryRef)[self baseQueryForAccount:account]);
    NSString *fallbackKey = [self fallbackKeyForAccount:account];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:fallbackKey];
    [NSUserDefaults.standardUserDefaults synchronize];
}

+ (void)clearPassword {
    [self clearPasswordForAccount:AWPasswordAccount];
}

@end
