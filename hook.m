#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// GlassCode License Bypass Hook
// 通过 NSURLProtocol 拦截 license API，返回伪造的激活响应
// 用法: DYLD_INSERT_LIBRARIES=./GlassCodeHook.dylib /Applications/GlassCode.app/Contents/MacOS/GlassCode

@interface GlassCodeInterceptor : NSURLProtocol
@end

@implementation GlassCodeInterceptor

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    NSString *url = [[request URL] absoluteString];
    if ([NSURLProtocol propertyForKey:@"GCHandled" inRequest:request]) return NO;
    if ([url containsString:@"activate-license"] || [url containsString:@"deactivate-activation"] ||
        [url containsString:@"license-portal"]) {
        return YES;
    }
    return NO;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }

- (NSData *)requestBodyData {
    if (self.request.HTTPBody.length) return self.request.HTTPBody;
    NSInputStream *stream = self.request.HTTPBodyStream;
    if (!stream) return nil;
    NSMutableData *data = [NSMutableData data];
    [stream open];
    uint8_t buffer[4096];
    while ([stream hasBytesAvailable]) {
        NSInteger n = [stream read:buffer maxLength:sizeof(buffer)];
        if (n <= 0) break;
        [data appendBytes:buffer length:(NSUInteger)n];
    }
    [stream close];
    return data.length ? data : nil;
}

- (NSDictionary *)jsonBody {
    NSData *body = [self requestBodyData];
    if (!body.length) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? obj : nil;
}

- (void)sendJSON:(id)obj {
    NSData *data = [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
    NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL
                                                          statusCode:200
                                                         HTTPVersion:@"HTTP/1.1"
                                                        headerFields:@{@"Content-Type": @"application/json"}];
    [[self client] URLProtocol:self didReceiveResponse:resp cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [[self client] URLProtocol:self didLoadData:data];
    [[self client] URLProtocolDidFinishLoading:self];
}

- (void)startLoading {
    NSString *url = self.request.URL.absoluteString ?: @"";
    NSDictionary *body = [self jsonBody] ?: @{};

    NSString *deviceId = body[@"deviceId"] ?: [[NSUserDefaults standardUserDefaults] stringForKey:@"glasscode.license.deviceId"] ?: @"unknown";
    NSString *licenseKey = body[@"licenseKey"] ?: @"GLAS-CRACK-0000-0001";
    NSString *requestNonce = body[@"requestNonce"] ?: @"crack-nonce-001";
    NSString *licenseId = @"crack-lic-001";
    NSString *email = @"user@glasscode.local";
    long now = (long)[[NSDate date] timeIntervalSince1970];

    if ([url containsString:@"activate-license"]) {
        // SignedActivatePayload (6 fields exactly)
        NSDictionary *payload = @{
            @"licenseId": licenseId,
            @"email": email,
            @"licenseKey": licenseKey,
            @"deviceId": deviceId,
            @"requestNonce": requestNonce,
            @"issuedAtUnixSeconds": @(now)
        };
        NSData *payloadJSON = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
        NSString *payloadB64 = [payloadJSON base64EncodedStringWithOptions:0];
        NSMutableData *fakeSig = [NSMutableData dataWithLength:64];
        [self sendJSON:@{@"payload": payloadB64, @"signature": [fakeSig base64EncodedStringWithOptions:0]}];
        return;
    }

    if ([url containsString:@"license-portal"]) {
        [self sendJSON:@{
            @"licenseId": licenseId,
            @"licenseKey": licenseKey,
            @"activations": @[@{@"id": @"crack-act-001", @"deviceId": deviceId, @"active": @YES}]
        }];
        return;
    }

    if ([url containsString:@"deactivate-activation"]) {
        [self sendJSON:@{}];
        return;
    }
}

- (void)stopLoading {}
@end

__attribute__((constructor))
static void hook_init(void) {
    if (![[[NSProcessInfo processInfo] processName] isEqualToString:@"GlassCode"]) return;

    // 注册 URLProtocol 拦截器
    [NSURLProtocol registerClass:[GlassCodeInterceptor class]];

    // Hook URLSessionConfiguration.protocolClasses 确保所有 session 都用我们的拦截器
    Method m = class_getInstanceMethod([NSURLSessionConfiguration class], @selector(protocolClasses));
    static IMP orig = NULL;
    orig = method_getImplementation(m);
    method_setImplementation(m, imp_implementationWithBlock(^NSArray*(NSURLSessionConfiguration *self) {
        NSArray *o = ((NSArray*(*)(id,SEL))orig)(self, @selector(protocolClasses));
        NSMutableArray *n = [NSMutableArray arrayWithObject:[GlassCodeInterceptor class]];
        if (o) [n addObjectsFromArray:o];
        return n;
    }));

    // 预设 license 数据触发自动激活
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:@"GLAS-CRACK-0000-0001" forKey:@"glasscode.license.storedKey"];
    [d setObject:@"crack-lic-001" forKey:@"glasscode.license.licenseId"];
    [d setObject:@"user@glasscode.local" forKey:@"glasscode.license.email"];
    [d synchronize];
}
