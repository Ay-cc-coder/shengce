#import "AWLibraryClient.h"
#import "AWShared.h"

@interface AWLibraryClient ()
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSURLSession *downloadSession;
@end

@implementation AWLibraryClient

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = 25.0;
        configuration.timeoutIntervalForResource = 40.0;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        configuration.HTTPCookieStorage = nil;
        configuration.URLCache = nil;
        _session = [NSURLSession sessionWithConfiguration:configuration];

        NSURLSessionConfiguration *download = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        download.timeoutIntervalForRequest = 60.0;
        download.timeoutIntervalForResource = 600.0;
        download.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        download.HTTPCookieStorage = nil;
        download.URLCache = nil;
        _downloadSession = [NSURLSession sessionWithConfiguration:download];
    }
    return self;
}

- (void)dealloc {
    [_session invalidateAndCancel];
    [_downloadSession invalidateAndCancel];
}

- (void)cancel {
    [self.session invalidateAndCancel];
    [self.downloadSession invalidateAndCancel];
    self.session = nil;
    self.downloadSession = nil;
}

- (NSURL *)URLForPath:(NSString *)path {
    NSURLComponents *components = [NSURLComponents new];
    components.scheme = @"http";
    components.host = @"127.0.0.1";
    components.port = @(AWAPIPort);
    components.path = path;
    return components.URL;
}

- (NSMutableURLRequest *)requestForPath:(NSString *)path method:(NSString *)method body:(NSData *)body timeout:(NSTimeInterval)timeout {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[self URLForPath:path]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:timeout];
    request.HTTPMethod = method;
    [request setValue:AWAPIToken forHTTPHeaderField:@"X-AudioWatch-Token"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (body) {
        request.HTTPBody = body;
        [request setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    }
    return request;
}

static void AWLibraryComplete(dispatch_block_t block) {
    if (!block) return;
    if ([NSThread isMainThread]) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

- (NSError *)errorWithMessage:(NSString *)message {
    return [self errorWithMessage:message code:1];
}

- (NSError *)errorWithMessage:(NSString *)message code:(NSInteger)code {
    return [NSError errorWithDomain:@"AudioWatchLibrary" code:(code > 0 ? code : 1) userInfo:@{NSLocalizedDescriptionKey : message ?: @"资料库请求失败"}];
}

- (void)requestJSON:(NSString *)path
             method:(NSString *)method
               body:(NSDictionary *)body
            timeout:(NSTimeInterval)timeout
         completion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion {
    if (!self.session) {
        if (completion) completion(nil, [self errorWithMessage:@"资料库连接已关闭"]);
        return;
    }
    NSData *data = body ? [NSJSONSerialization dataWithJSONObject:body options:0 error:nil] : nil;
    NSMutableURLRequest *request = [self requestForPath:path method:method body:data timeout:timeout];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *responseData, NSURLResponse *response, NSError *error) {
        if (error) {
            AWLibraryComplete(^{ if (completion) completion(nil, [self errorWithMessage:error.localizedDescription ?: @"无法连接后台服务"]); });
            return;
        }
        NSDictionary *json = responseData.length ? [NSJSONSerialization JSONObjectWithData:responseData options:0 error:nil] : nil;
        if (![json isKindOfClass:NSDictionary.class]) {
            AWLibraryComplete(^{ if (completion) completion(nil, [self errorWithMessage:@"资料库返回了无效数据"]); });
            return;
        }
        if (![json[@"ok"] boolValue]) {
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            NSString *message = [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : @"资料库请求失败";
            AWLibraryComplete(^{ if (completion) completion(nil, [self errorWithMessage:message code:status]); });
            return;
        }
        AWLibraryComplete(^{ if (completion) completion(json, nil); });
    }] resume];
}

- (void)loginWithBaseURL:(NSString *)baseURL password:(NSString *)password completion:(void (^)(BOOL, NSError *))completion {
    [self requestJSON:@"/v1/library/login" method:@"POST" body:@{ @"baseURL": baseURL ?: @"", @"password": password ?: @"" } timeout:20.0 completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

- (void)fetchRecordings:(void (^)(NSArray<NSDictionary *> *, NSError *))completion {
    [self requestJSON:@"/v1/library/recordings" method:@"GET" body:nil timeout:30.0 completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            if (completion) completion(nil, error);
            return;
        }
        NSDictionary *data = [json[@"data"] isKindOfClass:NSDictionary.class] ? json[@"data"] : @{};
        NSArray *items = [data[@"items"] isKindOfClass:NSArray.class] ? data[@"items"] : @[];
        if (completion) completion(items, nil);
    }];
}

- (void)fetchRecording:(NSString *)fileID completion:(void (^)(NSDictionary *, NSError *))completion {
    NSString *path = [@"/v1/library/recordings/" stringByAppendingString:AWPercentEncodedPathComponent(fileID ?: @"")];
    [self requestJSON:path method:@"GET" body:nil timeout:30.0 completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            if (completion) completion(nil, error);
            return;
        }
        NSDictionary *data = [json[@"data"] isKindOfClass:NSDictionary.class] ? json[@"data"] : nil;
        if (!data) {
            if (completion) completion(nil, [self errorWithMessage:@"录音详情为空"]);
            return;
        }
        if (completion) completion(data, nil);
    }];
}

- (void)fetchActions:(void (^)(NSArray<NSDictionary *> *, NSError *))completion {
    [self requestJSON:@"/v1/library/actions" method:@"GET" body:nil timeout:30.0 completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            if (completion) completion(nil, error);
            return;
        }
        NSDictionary *data = [json[@"data"] isKindOfClass:NSDictionary.class] ? json[@"data"] : @{};
        NSArray *items = [data[@"items"] isKindOfClass:NSArray.class] ? data[@"items"] : @[];
        if (completion) completion(items, nil);
    }];
}

- (void)createActionForRecording:(NSString *)fileID text:(NSString *)text completion:(void (^)(BOOL, NSError *))completion {
    NSString *path = [NSString stringWithFormat:@"/v1/library/recordings/%@/actions", AWPercentEncodedPathComponent(fileID ?: @"")];
    [self requestJSON:path method:@"POST" body:@{ @"text": text ?: @"" } timeout:20.0 completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

- (void)updateAction:(NSString *)actionID done:(BOOL)done completion:(void (^)(BOOL, NSError *))completion {
    NSString *path = [@"/v1/library/actions/" stringByAppendingString:AWPercentEncodedPathComponent(actionID ?: @"")];
    [self requestJSON:path method:@"POST" body:@{ @"done": @(done) } timeout:20.0 completion:^(NSDictionary *json, NSError *error) {
        if (completion) completion(error == nil, error);
    }];
}

- (void)downloadAudio:(NSString *)fileID toPath:(NSString *)destination completion:(void (^)(BOOL, NSError *))completion {
    if (!self.downloadSession || fileID.length == 0 || destination.length == 0) {
        if (completion) completion(NO, [self errorWithMessage:@"无法准备音频下载"]);
        return;
    }
    NSString *path = [@"/v1/library/audio/" stringByAppendingString:AWPercentEncodedPathComponent(fileID)];
    NSMutableURLRequest *request = [self requestForPath:path method:@"GET" body:nil timeout:60.0];
    [[self.downloadSession downloadTaskWithRequest:request completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        if (error) {
            AWLibraryComplete(^{ if (completion) completion(NO, [self errorWithMessage:error.localizedDescription ?: @"音频下载失败"]); });
            return;
        }
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        if (status < 200 || status >= 300 || !location) {
            AWLibraryComplete(^{ if (completion) completion(NO, [self errorWithMessage:[NSString stringWithFormat:@"音频下载失败（HTTP %ld）", (long)status]]); });
            return;
        }
        NSFileManager *fm = NSFileManager.defaultManager;
        [fm removeItemAtPath:destination error:nil];
        NSError *moveError = nil;
        if (![fm moveItemAtURL:location toURL:[NSURL fileURLWithPath:destination] error:&moveError]) {
            AWLibraryComplete(^{ if (completion) completion(NO, [self errorWithMessage:moveError.localizedDescription ?: @"无法保存音频"]); });
            return;
        }
        AWLibraryComplete(^{ if (completion) completion(YES, nil); });
    }] resume];
}

@end
