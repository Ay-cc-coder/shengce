#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Talks to the local daemon's Shengce library proxy. The RootHide app itself
/// has no outbound network access; the daemon performs the remote requests.
@interface AWLibraryClient : NSObject

- (void)loginWithBaseURL:(NSString *)baseURL
                password:(NSString *)password
              completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)fetchRecordings:(void (^)(NSArray<NSDictionary *> * _Nullable items, NSError * _Nullable error))completion;
- (void)fetchRecording:(NSString *)fileID
            completion:(void (^)(NSDictionary * _Nullable detail, NSError * _Nullable error))completion;
- (void)fetchActions:(void (^)(NSArray<NSDictionary *> * _Nullable items, NSError * _Nullable error))completion;
- (void)updateAction:(NSString *)actionID
                done:(BOOL)done
          completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)downloadAudio:(NSString *)fileID
               toPath:(NSString *)destination
           completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)cancel;

@end

NS_ASSUME_NONNULL_END
