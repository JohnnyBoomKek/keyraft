#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface KRBridge : NSObject
@property(copy) void (^changed)(NSString *state, NSString *message);
@property(copy) void (^shortcut)(NSInteger digit);
@property(copy, nullable) void (^interrupted)(void);
+ (BOOL)testInterruption;
@property double sensitivity;
@property BOOL invertScroll;
- (BOOL)registerDigit:(NSInteger)digit;
- (void)removeShortcut;
- (void)connect:(NSString *)address test:(BOOL)test hid:(BOOL)hid;
- (nullable NSString *)preparePairing;
@property(copy) NSString *destination;
@property BOOL swapModifiers;
- (void)cancelPairing;
- (BOOL)listenForPeer:(NSString *)address;
- (NSString *)connectionSteps;
+ (BOOL)testReports;
+ (BOOL)checkSecureRelease;
- (void)stop;
+ (NSInteger)radioPower;
+ (BOOL)trusted;
+ (void)requestAccess;
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)paired;
@end
@interface KRBridge (SetupDiscovery)
+ (void)cancelDiscovery;
+ (void)findReceivers:(void (^)(NSArray<NSDictionary<NSString *,NSString *> *> *))completion;
@end
NS_ASSUME_NONNULL_END
