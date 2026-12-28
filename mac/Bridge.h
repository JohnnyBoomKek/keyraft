#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface KRBridge : NSObject
@property(copy) void (^changed)(NSString *state, NSString *message);
@property(copy) void (^shortcut)(void);
@property double sensitivity;
@property BOOL invertScroll;
@property NSInteger hotKey;
- (BOOL)registerShortcut;
- (void)removeShortcut;
- (void)connect:(NSString *)address test:(BOOL)test hid:(BOOL)hid;
- (void)stop;
+ (BOOL)trusted;
+ (void)requestAccess;
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)paired;
@end
NS_ASSUME_NONNULL_END
