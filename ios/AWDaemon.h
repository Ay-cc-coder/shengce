#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// In-process upload/WebDAV/library service.
///
/// The iPhone app starts this inside the application process and talks to it over
/// the existing loopback API. A second instance (for example the legacy root
/// daemon from an older .deb) keeps the API port busy; in that case this instance
/// stays idle and the app keeps using the already running service.
@interface AWDaemon : NSObject

- (void)run;

@end

NS_ASSUME_NONNULL_END
