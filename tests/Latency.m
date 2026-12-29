#import <AppKit/AppKit.h>
// Standalone development client. Only sends synthetic motion after the paired
// test listener identifies itself. No input capture, no system event tap.
#import <Foundation/Foundation.h>
#import <IOBluetooth/IOBluetooth.h>
extern uint64_t frame(uint8_t, uint16_t, int32_t);
#import "../mac/Bridge.h"

@interface KRBridge (Test)
- (void)forward:(CGEventRef)event type:(CGEventType)type;
@end

// Exercise the production conversion without installing an event tap.
@interface PointerFixture : KRBridge
@property(strong) NSMutableArray<NSNumber *> *frames;
@end
@implementation PointerFixture
- (void)send:(uint64_t)value { [self.frames addObject:@(value)]; }
- (NSArray<NSNumber *> *)generate {
  self.frames = [NSMutableArray array];
  [self setValue:@YES forKey:@"ready"];
  [self setValue:@NO forKey:@"stopping"];
  CGEventRef e = CGEventCreate(NULL);
  if (!e) exit(12);
  CGEventSetType(e, kCGEventScrollWheel);
  CGEventSetIntegerValueField(e, kCGScrollWheelEventIsContinuous, 1);
  CGEventSetIntegerValueField(e, kCGScrollWheelEventPointDeltaAxis1, 6);
  CGEventSetIntegerValueField(e, kCGScrollWheelEventPointDeltaAxis2, -6);
  for (int i = 0; i < 4; i++) {
    self.invertScroll = i >= 2;
    [self forward:e type:kCGEventScrollWheel];
  }
  // A partial trackpad gesture must not swallow an opposite wheel click.
  self.invertScroll = NO;
  [self forward:e type:kCGEventScrollWheel];
  CGEventSetIntegerValueField(e, kCGScrollWheelEventIsContinuous, 0);
  CGEventSetIntegerValueField(e, kCGScrollWheelEventDeltaAxis1, -1);
  CGEventSetIntegerValueField(e, kCGScrollWheelEventDeltaAxis2, 1);
  [self forward:e type:kCGEventScrollWheel];
  for (int b = 3; b <= 4; b++) {
    CGEventSetType(e, kCGEventOtherMouseDown);
    CGEventSetIntegerValueField(e, kCGMouseEventButtonNumber, b);
    [self forward:e type:kCGEventOtherMouseDown];
    [self forward:e type:kCGEventOtherMouseUp];
  }
  CGEventSetType(e, kCGEventMouseMoved);
  self.sensitivity = 0.5;
  CGEventSetIntegerValueField(e, kCGMouseEventDeltaX, 1);
  CGEventSetIntegerValueField(e, kCGMouseEventDeltaY, -1);
  [self forward:e type:kCGEventMouseMoved];
  [self forward:e type:kCGEventMouseMoved];
  self.sensitivity = 2;
  CGEventSetIntegerValueField(e, kCGMouseEventDeltaX, -40);
  CGEventSetIntegerValueField(e, kCGMouseEventDeltaY, 24);
  [self forward:e type:kCGEventMouseMoved];
  CFRelease(e);
  NSArray *expected = @[
    @(frame(2,8,1)), @(frame(2,6,1)), @(frame(2,8,-1)), @(frame(2,6,-1)),
    @(frame(2,8,-1)), @(frame(2,6,-1)),
    @(frame(1,275,1)), @(frame(1,275,0)), @(frame(1,276,1)), @(frame(1,276,0)),
    @(frame(3,1,-1)), @(frame(3,(uint16_t)-80,48))
  ];
  if (![self.frames isEqualToArray:expected]) {
    fprintf(stderr, "Pointer conversion mismatch (%lu of %lu frames)\n",
            (unsigned long)self.frames.count, (unsigned long)expected.count);
    exit(13);
  }
  return self.frames;
}
@end

@interface Benchmark : NSObject <IOBluetoothL2CAPChannelDelegate>
@property(strong) IOBluetoothL2CAPChannel *channel;
@end

@implementation Benchmark {
  double started;
  NSMutableArray<NSNumber *> *samples;
  uint64_t packet;
  BOOL waiting;
  NSArray<NSNumber *> *fixture;
  NSUInteger next;
}
- (void)start {
  fixture = [[PointerFixture new] generate];
  samples = [NSMutableArray array];
  NSString *address = NSProcessInfo.processInfo.environment[@"KEYRAFT_PEER"];
  IOBluetoothDevice *peer = [IOBluetoothDevice deviceWithAddressString:address];
  if (!address.length || !peer.isPaired) exit(2);
  IOBluetoothL2CAPChannel *out = nil;
  IOReturn status = peer.isConnected ? kIOReturnSuccess : [peer openConnection];
  if (!status) status = [peer requestAuthentication];
  if (!status) status = [peer openL2CAPChannelSync:&out withPSM:0x100d delegate:self];
  if (status || !out) { fprintf(stderr,"Channel open failed 0x%x\n",status); exit(3); }
  self.channel = out;
  char hello[] = "KR-move2";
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
    if (next > fixture.count) [samples addObject:@((now-started)*1000)];
    if (samples.count == 200) {
      NSArray *times = [samples sortedArrayUsingSelector:@selector(compare:)];
      printf("200 acknowledged pointer events, ms p50 %.2f p95 %.2f p99 %.2f\n",
             [times[99] doubleValue],[times[189] doubleValue],[times[197] doubleValue]);
      [channel closeChannel];
      exit(0);
    }
  }
  waiting = YES;
  packet = next < fixture.count ? fixture[next].unsignedLongLongValue
                                : frame(3,samples.count%2 ? (uint16_t)-1 : 1,0);
  next++;
  started = NSProcessInfo.processInfo.systemUptime;
  if ([channel writeSync:&packet length:8]) exit(8);
}
@end

int main(int argc, char **argv) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    if (argc == 2 && !strcmp(argv[1], "--offline")) {
      [[PointerFixture new] generate];
      puts("Pointer conversion passed");
      return 0;
    }
    Benchmark *client = [Benchmark new];
    [client start];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:30]];
    [client.channel closeChannel];
  }
  return 9;
}
