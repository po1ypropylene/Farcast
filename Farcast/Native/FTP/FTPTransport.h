#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// A single serial worker owns the handle and its connection cache.
@interface FCFTPTransport : NSObject
- (instancetype)initWithHost:(NSString *)host
                        port:(NSInteger)port
                      secure:(BOOL)secure
                    username:(NSString *)username
                    password:(NSString *)password;
@property(nonatomic) NSInteger tunnelPort;
@property(nonatomic, copy, nullable) NSString *tunnelToken;
@property(nonatomic, copy) BOOL (^progress)(uint64_t bytes, uint64_t total);
@property(nonatomic, readonly, nullable) NSString *home;
@property(nonatomic, readonly) NSInteger response;
- (nullable NSData *)perform:(NSString *)path
                     listing:(nullable NSString *)listing
                    commands:(NSArray<NSString *> *)commands
                      upload:(nullable NSString *)upload
                    download:(nullable NSString *)download
                       error:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
