#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AWLibraryMode) {
    AWLibraryModeBoth = 0,
    AWLibraryModeRecordings,
    AWLibraryModeActions,
};

@interface AWLibraryViewController : UIViewController
- (instancetype)initWithMode:(AWLibraryMode)mode;
- (instancetype)initWithBaseURL:(NSString *)baseURL;
- (instancetype)initWithBaseURL:(NSString *)baseURL mode:(AWLibraryMode)mode NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@property(nonatomic, assign, readonly) AWLibraryMode mode;
@end

NS_ASSUME_NONNULL_END
