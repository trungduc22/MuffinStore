#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSInstalledAppInfo : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy, nullable) NSString *shortVersion;
@property (nonatomic, strong, nullable) NSNumber *itemID;
@end

@interface MFSVersionFetchResult : NSObject
@property (nonatomic, strong) NSArray<NSDictionary *> *versions;
@property (nonatomic, strong) NSArray<NSString *> *respondingSources;
@property (nonatomic, strong) NSArray<NSString *> *failedSources;
@end

@interface MFSVersionService : NSObject

+ (BOOL)isNetworkReachable;
+ (long long)parseAppIDFromInput:(NSString *)input;
+ (NSArray<MFSInstalledAppInfo *> *)loadInstalledUserApps;

+ (void)lookupAppIDForBundleIdentifier:(NSString *)bundleId
                            completion:(void (^)(long long appId, NSString * _Nullable errorMessage))completion;

+ (void)fetchVersionsForAppID:(long long)appId
                   completion:(void (^)(MFSVersionFetchResult *result))completion;

@end

NS_ASSUME_NONNULL_END
