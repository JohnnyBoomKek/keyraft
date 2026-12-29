#import <IOBluetooth/IOBluetooth.h>
static inline BOOL KRShouldQueue(uint64_t word, unsigned depth) {
  return (word & 255) != 3 || depth < 48;
}
// Experimental Classic HID device for an explicitly selected, paired host.
@interface KRHID : NSObject <IOBluetoothL2CAPChannelDelegate>
- (BOOL)publish;
- (BOOL)listen:(IOBluetoothDevice *)peer;
@property(readonly) NSString *timeline;
+ (BOOL)testReports;
@property(readonly, copy) NSString *failure;
- (BOOL)open:(IOBluetoothDevice *)peer;
- (BOOL)send:(uint64_t)frame;
- (void)close;
@property(readonly) BOOL connected;
@end
