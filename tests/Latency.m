#import <AppKit/AppKit.h>
// Standalone development client. Only sends synthetic motion after the paired
// test listener identifies itself. No input capture, no system event tap.
#import <Foundation/Foundation.h>
#import <IOBluetooth/IOBluetooth.h>
extern uint64_t frame(uint8_t, uint16_t, int32_t);
@interface Benchmark : NSObject <IOBluetoothL2CAPChannelDelegate>
@property(strong) IOBluetoothL2CAPChannel *channel;
@end

@implementation Benchmark {
  double started;
  NSMutableArray<NSNumber *> *samples;
  uint64_t packet;
  BOOL waiting;
}
- (void)start {
  samples = [NSMutableArray array];
  NSString *address = NSProcessInfo.processInfo.environment[@"KEYRAFT_PEER"];
  IOBluetoothDevice *peer = [IOBluetoothDevice deviceWithAddressString:address];
  if (!address.length || !peer.isPaired) exit(2);
  IOBluetoothL2CAPChannel *out = nil;
  IOReturn status = [peer openL2CAPChannelSync:&out withPSM:0x100d delegate:self];
  if (status || !out) { fprintf(stderr,"Channel open failed 0x%x\n",status); exit(3); }
  self.channel = out;
  if ([peer requestAuthentication]) exit(10);
  char hello[] = "KR-bench";
  if ([out writeSync:hello length:8]) exit(11);
}
- (void)l2capChannelData:(IOBluetoothL2CAPChannel *)channel data:(void *)bytes length:(size_t)len {
  double now = NSProcessInfo.processInfo.systemUptime;
  if (self.channel && self.channel != channel) exit(4);
  if (!channel.device.isPaired) exit(5);
  if (!waiting) {
    if (len != 7 || memcmp(bytes,"KR-test",7)) exit(6);
  } else {
    if (len != 5 || memcmp(bytes,"input",5)) exit(7);
    [samples addObject:@((now-started)*1000)];
    if (samples.count == 200) {
      NSArray *times = [samples sortedArrayUsingSelector:@selector(compare:)];
      printf("200 acknowledged pointer events, ms p50 %.2f p95 %.2f p99 %.2f\n",
             [times[99] doubleValue],[times[189] doubleValue],[times[197] doubleValue]);
      exit(0);
    }
  }
  waiting = YES;
  packet = frame(3,samples.count%2 ? (uint16_t)-1 : 1,0);
  started = NSProcessInfo.processInfo.systemUptime;
  if ([channel writeSync:&packet length:8]) exit(8);
}
@end

int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    Benchmark *client = [Benchmark new];
    [client start];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:30]];
    [client.channel closeChannel];
  }
  return 9;
}
