#import "../mac/HID.h"
#import <AppKit/AppKit.h>

// Accept two connections from one selected paired host. Never install an
// event tap, create a virtual device or forward keyboard or pointer input.
int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    NSString *address = NSProcessInfo.processInfo.environment[@"KEYRAFT_PEER"];
    if (!address.length)
      return 2;
    IOBluetoothDevice *device =
        [IOBluetoothDevice deviceWithAddressString:address];
    __block KRHID *hid = [KRHID new];
    if (![hid listen:device])
      return 2;
    puts("Waiting for paired host");
    fflush(stdout);
    __block BOOL opened = NO;
    __block int sessions = 0;
    double start = NSProcessInfo.processInfo.systemUptime;
    [NSTimer
        scheduledTimerWithTimeInterval:0.05
                               repeats:YES
                                 block:^(NSTimer *timer) {
                                   BOOL expired =
                                       NSProcessInfo.processInfo.systemUptime -
                                           start >
                                       22;
                                   if (hid.connected)
                                     opened = YES;
                                   if (expired || (opened && !hid.connected)) {
                                     puts(hid.timeline.UTF8String);
                                     fflush(stdout);
                                     [hid close];
                                     if (expired)
                                       exit(1);
                                     if (++sessions == 2)
                                       exit(0);
                                     hid = [KRHID new];
                                     opened = NO;
                                     if (![hid listen:device])
                                       exit(2);
                                   }
                                 }];
    [NSApp run];
    return 1;
  }
}
