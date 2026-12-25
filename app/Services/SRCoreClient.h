#import <Foundation/Foundation.h>

extern const int SRCorePort;

typedef void (^SRJSONCallback)(BOOL ok, NSDictionary *json, NSString *error);

@interface SRCoreClient : NSObject

+ (instancetype)shared;
- (BOOL)ensureCoreStarted;
- (void)stopCore;

+ (NSString *)urlEncode:(NSString *)str;
+ (NSString *)localWiFiIP;

- (void)getPath:(NSString *)path completion:(SRJSONCallback)completion;
- (void)postPath:(NSString *)path jsonBody:(id)obj completion:(SRJSONCallback)completion;
- (void)fetchRawData:(NSString *)path completion:(void (^)(NSData *data))completion;

@end
