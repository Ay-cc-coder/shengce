#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Stores the WebDAV password for the app. Keychain is preferred; on
/// fake-signed builds where the app has no usable keychain application
/// identifier (TrollStore or the old RootHide packages), a local NSUserDefaults
/// fallback keeps the password across launches.
@interface AWPasswordStore : NSObject
+ (nullable NSString *)loadPassword;
+ (nullable NSString *)loadPasswordForAccount:(NSString *)account;
+ (void)savePassword:(NSString *)password;
+ (void)savePassword:(NSString *)password forAccount:(NSString *)account;
+ (void)clearPassword;
+ (void)clearPasswordForAccount:(NSString *)account;
@end

NS_ASSUME_NONNULL_END
