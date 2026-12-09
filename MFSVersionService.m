#import "MFSVersionService.h"
#import "CoreServices.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <dlfcn.h>

@interface MFSInstalledAppProxyHelper : NSObject
@property (nonatomic, readonly, nullable) NSString *shortVersionString;
@property (nonatomic, readonly, nullable) NSNumber *itemID;
@end

@implementation MFSInstalledAppInfo
@end

@implementation MFSVersionFetchResult
@end

@interface MFSVersionEndpoint : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *urlTemplate;
@property (nonatomic, copy, nullable) NSString *containerKey;
@property (nonatomic, assign) BOOL reverseOrder;
@end

@implementation MFSVersionEndpoint
+ (instancetype)endpointWithName:(NSString *)name
                     urlTemplate:(NSString *)urlTemplate
                    containerKey:(NSString * _Nullable)containerKey
                    reverseOrder:(BOOL)reverseOrder {
    MFSVersionEndpoint *ep = [[MFSVersionEndpoint alloc] init];
    ep.name = name;
    ep.urlTemplate = urlTemplate;
    ep.containerKey = containerKey;
    ep.reverseOrder = reverseOrder;
    return ep;
}
@end

static NSString *MFSFirstNonEmptyString(NSDictionary *dict, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        id val = dict[key];
        if ([val isKindOfClass:[NSString class]]) {
            NSString *trimmed = [(NSString *)val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) return trimmed;
        } else if ([val isKindOfClass:[NSNumber class]]) {
            return [(NSNumber *)val stringValue];
        }
    }
    return @"";
}

static long long MFSParsePositiveLongLong(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        long long num = [(NSNumber *)value longLongValue];
        return num > 0 ? num : 0;
    }
    if ([value isKindOfClass:[NSString class]]) {
        NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0) return 0;
        for (NSUInteger i = 0; i < trimmed.length; i++) {
            unichar ch = [trimmed characterAtIndex:i];
            if (ch < '0' || ch > '9') return 0;
        }
        long long num = [trimmed longLongValue];
        return num > 0 ? num : 0;
    }
    return 0;
}

@implementation MFSVersionService

+ (BOOL)isNetworkReachable {
    SCNetworkReachabilityRef reachability = SCNetworkReachabilityCreateWithName(NULL, "itunes.apple.com");
    if (!reachability) return YES;
    SCNetworkReachabilityFlags flags = 0;
    BOOL reachable = NO;
    if (SCNetworkReachabilityGetFlags(reachability, &flags)) {
        BOOL isReachable = (flags & kSCNetworkFlagsReachable) != 0;
        BOOL needsConnection = (flags & kSCNetworkFlagsConnectionRequired) != 0;
        reachable = isReachable && !needsConnection;
    }
    CFRelease(reachability);
    return reachable;
}

+ (long long)parseAppIDFromInput:(NSString *)input {
    if (!input.length) return 0;
    NSString *trimmed = [input stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    long long direct = MFSParsePositiveLongLong(trimmed);
    if (direct > 0) return direct;

    NSError *regexErr = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"(?:^|/|id)([0-9]{5,15})(?:\\?|$|/|#)" options:0 error:&regexErr];
    if (regex && !regexErr) {
        NSTextCheckingResult *match = [regex firstMatchInString:trimmed options:0 range:NSMakeRange(0, trimmed.length)];
        if (match && match.numberOfRanges > 1) {
            NSString *digits = [trimmed substringWithRange:[match rangeAtIndex:1]];
            return MFSParsePositiveLongLong(digits);
        }
    }
    return 0;
}

+ (NSArray<MFSInstalledAppInfo *> *)loadInstalledUserApps {
    Class workspaceCls = NSClassFromString(@"LSApplicationWorkspace");
    if (!workspaceCls) {
        dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_NOW);
        workspaceCls = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (!workspaceCls) return @[];

    LSApplicationWorkspace *workspace = (LSApplicationWorkspace *)[workspaceCls defaultWorkspace];
    if (!workspace) return @[];

    NSMutableArray<MFSInstalledAppInfo *> *apps = [NSMutableArray array];
    [workspace enumerateApplicationsOfType:0 block:^(LSApplicationProxy *proxy) {
        NSString *bundleId = proxy.bundleIdentifier;
        if (!bundleId.length) return;
        if ([proxy respondsToSelector:@selector(isPlaceholder)] && proxy.isPlaceholder) return;

        MFSInstalledAppInfo *info = [[MFSInstalledAppInfo alloc] init];
        info.bundleIdentifier = bundleId;
        NSString *name = [proxy localizedName];
        info.name = name.length ? name : bundleId;

        if ([proxy respondsToSelector:@selector(shortVersionString)]) {
            NSString *sv = [(id)proxy shortVersionString];
            if ([sv isKindOfClass:[NSString class]] && sv.length) info.shortVersion = sv;
        }
        if (!info.shortVersion.length && proxy.bundleURL.isFileURL) {
            NSString *plistPath = [proxy.bundleURL.path stringByAppendingPathComponent:@"Info.plist"];
            NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:plistPath];
            id sv = plist[@"CFBundleShortVersionString"];
            if ([sv isKindOfClass:[NSString class]] && [(NSString *)sv length]) {
                info.shortVersion = sv;
            }
        }
        if ([proxy respondsToSelector:@selector(itemID)]) {
            id item = [(id)proxy itemID];
            if ([item isKindOfClass:[NSNumber class]] && [(NSNumber *)item longLongValue] > 0) {
                info.itemID = item;
            }
        }
        [apps addObject:info];
    }];

    [apps sortUsingComparator:^NSComparisonResult(MFSInstalledAppInfo *a, MFSInstalledAppInfo *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return apps;
}

+ (void)lookupAppIDForBundleIdentifier:(NSString *)bundleId
                            completion:(void (^)(long long appId, NSString * _Nullable errorMessage))completion {
    if (!bundleId.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(0, @"Bundle ID trống.");
        });
        return;
    }

    NSString *encoded = [bundleId stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *primaryURL = [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@&limit=1&media=software", encoded];
    NSString *fallbackURL = [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@&country=us&limit=1&media=software", encoded];

    [self performItunesLookupURL:[NSURL URLWithString:primaryURL] completion:^(long long foundId, NSString *errMsg) {
        if (foundId > 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(foundId, nil);
            });
            return;
        }
        [self performItunesLookupURL:[NSURL URLWithString:fallbackURL] completion:^(long long usId, NSString *usErr) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (usId > 0) {
                    completion(usId, nil);
                } else {
                    completion(0, usErr ?: errMsg ?: @"Không tìm thấy ứng dụng này trên App Store.");
                }
            });
        }];
    }];
}

+ (void)performItunesLookupURL:(NSURL *)url
                    completion:(void (^)(long long foundId, NSString * _Nullable errMsg))completion {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:10.0];
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        (void)response;
        if (error) {
            completion(0, error.localizedDescription);
            return;
        }
        if (!data.length) {
            completion(0, @"Phản hồi rỗng từ itunes.apple.com.");
            return;
        }
        NSError *jsonError = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
        if (jsonError || ![obj isKindOfClass:[NSDictionary class]]) {
            completion(0, jsonError.localizedDescription ?: @"Dữ liệu lookup không hợp lệ.");
            return;
        }
        NSArray *results = ((NSDictionary *)obj)[@"results"];
        if (![results isKindOfClass:[NSArray class]] || results.count == 0) {
            completion(0, nil);
            return;
        }
        id first = results[0];
        if ([first isKindOfClass:[NSDictionary class]]) {
            long long trackId = MFSParsePositiveLongLong(((NSDictionary *)first)[@"trackId"]);
            completion(trackId, nil);
            return;
        }
        completion(0, nil);
    }];
    [task resume];
}

+ (void)fetchVersionsForAppID:(long long)appId
                   completion:(void (^)(MFSVersionFetchResult *result))completion {
    NSArray<MFSVersionEndpoint *> *endpoints = @[
        [MFSVersionEndpoint endpointWithName:@"Bilin"
                                 urlTemplate:@"https://apis.bilin.eu.org/history/%lld"
                                containerKey:@"data"
                                reverseOrder:NO],
        [MFSVersionEndpoint endpointWithName:@"Iosdump"
                                 urlTemplate:@"https://iosdump.apdoilaan.work/history/%lld"
                                containerKey:@"data"
                                reverseOrder:NO],
        [MFSVersionEndpoint endpointWithName:@"Agzy"
                                 urlTemplate:@"https://app.agzy.cn/searchVersion?appid=%lld"
                                containerKey:@"data"
                                reverseOrder:NO],
        [MFSVersionEndpoint endpointWithName:@"Timbrd"
                                 urlTemplate:@"https://api.timbrd.com/apple/app-version/index.php?id=%lld"
                                containerKey:nil
                                reverseOrder:YES],
    ];

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = 10.0;
    cfg.timeoutIntervalForResource = 12.0;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];

    dispatch_group_t group = dispatch_group_create();
    NSLock *lock = [[NSLock alloc] init];
    NSMutableDictionary<NSNumber *, NSMutableDictionary *> *byId = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *responding = [NSMutableArray array];
    NSMutableArray<NSString *> *failed = [NSMutableArray array];

    for (MFSVersionEndpoint *ep in endpoints) {
        dispatch_group_enter(group);
        NSString *urlString = [NSString stringWithFormat:ep.urlTemplate, appId];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:10.0];
        [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 12_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1 Mobile/15E148 Safari/604.1"
            forHTTPHeaderField:@"User-Agent"];
        [req setValue:@"application/json, text/plain, */*" forHTTPHeaderField:@"Accept"];

        NSURLSessionDataTask *task = [session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            if (error || status < 200 || status >= 300 || !data.length) {
                [lock lock];
                [failed addObject:[NSString stringWithFormat:@"%@ (%@)", ep.name, error ? @"net" : [NSString stringWithFormat:@"HTTP %ld", (long)status]]];
                [lock unlock];
                dispatch_group_leave(group);
                return;
            }

            NSError *jsonError = nil;
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
            id rawRecords = nil;
            if (!jsonError) {
                if (ep.containerKey.length && [json isKindOfClass:[NSDictionary class]]) {
                    rawRecords = ((NSDictionary *)json)[ep.containerKey];
                } else if (!ep.containerKey.length && [json isKindOfClass:[NSArray class]]) {
                    rawRecords = json;
                }
            }

            if (![rawRecords isKindOfClass:[NSArray class]]) {
                [lock lock];
                [failed addObject:[NSString stringWithFormat:@"%@ (bad JSON)", ep.name]];
                [lock unlock];
                dispatch_group_leave(group);
                return;
            }

            NSArray *records = (NSArray *)rawRecords;
            if (ep.reverseOrder && records.count > 1) {
                records = [[records reverseObjectEnumerator] allObjects];
            }

            NSUInteger parsedCount = 0;
            [lock lock];
            for (id item in records) {
                if (![item isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *rec = (NSDictionary *)item;
                long long extId = 0;
                for (NSString *k in @[@"external_identifier", @"versionid", @"versionId"]) {
                    extId = MFSParsePositiveLongLong(rec[k]);
                    if (extId > 0) break;
                }
                if (extId <= 0) continue;

                parsedCount++;
                NSString *bundleVer = MFSFirstNonEmptyString(rec, @[@"bundle_version", @"version"]);
                if (!bundleVer.length) bundleVer = [NSString stringWithFormat:@"Build %lld", extId];
                NSString *createdAt = MFSFirstNonEmptyString(rec, @[@"created_at", @"createTime"]);

                NSNumber *key = @(extId);
                NSMutableDictionary *existing = byId[key];
                if (!existing) {
                    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
                    entry[@"external_identifier"] = key;
                    entry[@"bundle_version"] = bundleVer;
                    if (createdAt.length) entry[@"created_at"] = createdAt;
                    entry[@"sources"] = [NSMutableArray arrayWithObject:ep.name];
                    byId[key] = entry;
                } else {
                    NSMutableArray *srcs = existing[@"sources"];
                    if (![srcs containsObject:ep.name]) [srcs addObject:ep.name];
                    if (([existing[@"bundle_version"] hasPrefix:@"Build "] || ![existing[@"bundle_version"] length]) && bundleVer.length) {
                        existing[@"bundle_version"] = bundleVer;
                    }
                    if (![existing[@"created_at"] length] && createdAt.length) {
                        existing[@"created_at"] = createdAt;
                    }
                }
            }
            if (parsedCount > 0) {
                [responding addObject:ep.name];
            } else {
                [failed addObject:[NSString stringWithFormat:@"%@ (0)", ep.name]];
            }
            [lock unlock];
            dispatch_group_leave(group);
        }];
        [task resume];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [session finishTasksAndInvalidate];
        NSMutableArray<NSDictionary *> *sorted = [NSMutableArray arrayWithCapacity:byId.count];
        for (NSDictionary *entry in byId.allValues) {
            [sorted addObject:[entry copy]];
        }
        [sorted sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            long long idA = [a[@"external_identifier"] longLongValue];
            long long idB = [b[@"external_identifier"] longLongValue];
            if (idA > idB) return NSOrderedAscending;
            if (idA < idB) return NSOrderedDescending;
            return NSOrderedSame;
        }];

        MFSVersionFetchResult *result = [[MFSVersionFetchResult alloc] init];
        result.versions = sorted;
        result.respondingSources = responding;
        result.failedSources = failed;
        completion(result);
    });
}

@end
