#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface AWLibraryDetailViewController : UIViewController
- (instancetype)initWithItem:(NSDictionary *)item baseURL:(NSString *)baseURL NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
