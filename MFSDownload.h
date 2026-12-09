#import <Foundation/Foundation.h>

typedef void (^MFSDownloadCompletion)(BOOL started, NSString * _Nullable errorMessage);

#ifdef __cplusplus
extern "C" {
#endif

void MFSSubmitAppStoreDownload(long long appId, long long versionId, MFSDownloadCompletion _Nullable completion);

#ifdef __cplusplus
}
#endif
