#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Talks to the Shengce library proxy exposed by the in-process background
/// service (or by a legacy local daemon). Remote requests are made by that
/// service, not by the UI process.
@interface AWLibraryClient : NSObject

- (void)loginWithBaseURL:(NSString *)baseURL
                password:(NSString *)password
              completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)fetchRecordings:(void (^)(NSArray<NSDictionary *> * _Nullable items, NSError * _Nullable error))completion;
- (void)fetchRecording:(NSString *)fileID
            completion:(void (^)(NSDictionary * _Nullable detail, NSError * _Nullable error))completion;
- (void)fetchActions:(void (^)(NSArray<NSDictionary *> * _Nullable items, NSError * _Nullable error))completion;
- (void)createActionForRecording:(NSString *)fileID
                            text:(NSString *)text
                      completion:(void (^)(BOOL success, NSError * _Nullable error))completion;
- (void)updateAction:(NSString *)actionID
                done:(BOOL)done
          completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)downloadAudio:(NSString *)fileID
               toPath:(NSString *)destination
           completion:(void (^)(BOOL success, NSError * _Nullable error))completion;

- (void)cancel;

@end

NS_ASSUME_NONNULL_END
