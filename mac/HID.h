#import <IOBluetooth/IOBluetooth.h>
// Experimental Classic HID device for an explicitly selected, paired host.
@interface KRHID : NSObject <IOBluetoothL2CAPChannelDelegate>
- (BOOL)publish;
@property(readonly, copy) NSString *failure;
- (BOOL)open:(IOBluetoothDevice *)peer;
- (BOOL)send:(uint64_t)frame;
- (void)close;
@property(readonly) BOOL connected;
@end
