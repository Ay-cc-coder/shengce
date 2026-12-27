#import "AWBackgroundKeeper.h"

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

#include <stdint.h>

static void AWAppendLE16(NSMutableData *data, uint16_t value) {
    const uint8_t bytes[2] = { (uint8_t)(value & 0xFF), (uint8_t)((value >> 8) & 0xFF) };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void AWAppendLE32(NSMutableData *data, uint32_t value) {
    const uint8_t bytes[4] = {
        (uint8_t)(value & 0xFF),
        (uint8_t)((value >> 8) & 0xFF),
        (uint8_t)((value >> 16) & 0xFF),
        (uint8_t)((value >> 24) & 0xFF),
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

/// A low-amplitude noise loop. iOS 14+ can reject a media session that only
/// repeats all-zero samples, so use real (but roughly -90 dBFS) PCM instead.
static NSData *AWSilentWAVData(void) {
    const uint32_t sampleRate = 44100;
    const uint32_t frames = sampleRate * 10;
    const uint32_t dataSize = frames * 2;
    NSMutableData *data = [NSMutableData dataWithCapacity:44 + dataSize];
    static const uint8_t riff[4] = { 'R', 'I', 'F', 'F' };
    static const uint8_t wave[4] = { 'W', 'A', 'V', 'E' };
    static const uint8_t fmt[4] = { 'f', 'm', 't', ' ' };
    static const uint8_t pcm[4] = { 'd', 'a', 't', 'a' };

    [data appendBytes:riff length:sizeof(riff)];
    AWAppendLE32(data, 36 + dataSize);
    [data appendBytes:wave length:sizeof(wave)];
    [data appendBytes:fmt length:sizeof(fmt)];
    AWAppendLE32(data, 16);
    AWAppendLE16(data, 1);
    AWAppendLE16(data, 1);
    AWAppendLE32(data, sampleRate);
    AWAppendLE32(data, sampleRate * 2);
    AWAppendLE16(data, 2);
    AWAppendLE16(data, 16);
    [data appendBytes:pcm length:sizeof(pcm)];
    AWAppendLE32(data, dataSize);
    [data increaseLengthBy:dataSize];
    int16_t *samples = (int16_t *)data.mutableBytes + (data.length - dataSize) / 2;
    uint32_t state = 0x5A17C0DE;
    for (uint32_t i = 0; i < frames; i++) {
        state = state * 1664525u + 1013904223u;
        samples[i] = (int16_t)((int32_t)(state >> 16) % 201 - 100);
    }
    return data;
}

@interface AWBackgroundKeeper : NSObject <AVAudioPlayerDelegate>
@property(nonatomic, strong, nullable) AVAudioPlayer *player;
@property(nonatomic, strong, nullable) NSTimer *timer;
@property(nonatomic, assign) BOOL monitoring;
@end

@implementation AWBackgroundKeeper

+ (instancetype)shared {
    static AWBackgroundKeeper *keeper;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keeper = [AWBackgroundKeeper new];
        [keeper registerNotifications];
    });
    return keeper;
}

- (void)registerNotifications {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    __weak typeof(self) weakSelf = self;
    [center addObserverForName:AVAudioSessionInterruptionNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
        typeof(self) self = weakSelf;
        if (!self || !self.monitoring) return;
        NSNumber *type = note.userInfo[AVAudioSessionInterruptionTypeKey];
        if (type.unsignedIntegerValue == AVAudioSessionInterruptionTypeEnded) {
            [self ensurePlaying];
        }
    }];
    [center addObserverForName:AVAudioSessionRouteChangeNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
        typeof(self) self = weakSelf;
        if (self.monitoring) [self ensurePlaying];
    }];
    [center addObserverForName:AVAudioSessionMediaServicesWereResetNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self.player = nil;
        if (self.monitoring) [self ensurePlaying];
    }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
        typeof(self) self = weakSelf;
        if (self.monitoring) [self ensurePlaying];
    }];
}

- (void)startTimer {
    if (self.timer) return;
    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer timerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *timer) {
        typeof(self) self = weakSelf;
        if (self.monitoring) [self ensurePlaying];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)stopTimer {
    [self.timer invalidate];
    self.timer = nil;
}

- (void)setMonitoring:(BOOL)active {
    if (_monitoring == active) {
        if (active) [self ensurePlaying];
        return;
    }
    _monitoring = active;
    if (active) {
        [self startTimer];
        [self ensurePlaying];
    } else {
        [self stopTimer];
        [self.player stop];
        self.player = nil;
        AVAudioSession *session = AVAudioSession.sharedInstance;
        [session setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
    }
}

- (void)ensurePlaying {
    if (!self.monitoring) return;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    NSError *error = nil;
    if (!self.player) {
        self.player = [[AVAudioPlayer alloc] initWithData:AWSilentWAVData() error:&error];
        if (!self.player) {
            NSLog(@"[AudioWatch] silent audio player failed: %@", error.localizedDescription);
            return;
        }
        self.player.numberOfLoops = -1;
        self.player.volume = 0.01;
        self.player.delegate = self;
        [self.player prepareToPlay];
    }
    if (!self.player.isPlaying) {
        [session setCategory:AVAudioSessionCategoryPlayback
                        mode:AVAudioSessionModeDefault
                     options:AVAudioSessionCategoryOptionMixWithOthers
                       error:&error];
        if (error) {
            NSLog(@"[AudioWatch] background audio category failed: %@", error.localizedDescription);
            return;
        }
        [session setActive:YES error:&error];
        if (error) {
            NSLog(@"[AudioWatch] background audio session failed: %@", error.localizedDescription);
            return;
        }
        [self.player play];
    }
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (self.monitoring) [self ensurePlaying];
}

@end

void AWSetBackgroundMonitoring(BOOL active) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[AWBackgroundKeeper shared] setMonitoring:active];
    });
}

void AWReassertBackgroundMonitoring(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        AWBackgroundKeeper *keeper = [AWBackgroundKeeper shared];
        if (keeper.monitoring) [keeper ensurePlaying];
    });
}
