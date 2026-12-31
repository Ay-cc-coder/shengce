#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface AWWorkbenchViewController : UIViewController
@property(nonatomic, copy, nullable) void (^openActivity)(void);
@property(nonatomic, copy, nullable) void (^openSettings)(void);
@end

NS_ASSUME_NONNULL_END
