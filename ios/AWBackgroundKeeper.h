#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Starts/stops an inaudible audio loop that keeps the app eligible to run in
/// the background while folder monitoring is enabled. The app must not be
/// force-quit by the user for this to keep working.
FOUNDATION_EXPORT void AWSetBackgroundMonitoring(BOOL active);

/// Re-asserts the audio session without changing whether monitoring is enabled.
/// Audio playback elsewhere in the app (for example the library player) can
/// deactivate the shared audio session; call this afterwards to keep monitoring.
FOUNDATION_EXPORT void AWReassertBackgroundMonitoring(void);

NS_ASSUME_NONNULL_END
