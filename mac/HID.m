#import "HID.h"
extern uint8_t usage(uint16_t);
static NSDictionary *number(unsigned n, int bytes) {
  return @{
    @"DataElementType" : @1,
    @"DataElementSize" : @(bytes),
    @"DataElementValue" : @(n)
  };
}
static NSDictionary *flag(BOOL v) {
  return @{@"DataElementType" : @5, @"DataElementValue" : @(v)};
}
static NSDictionary *record(void) {
  // Report 1: modifiers, reserved byte and six keys. Report 2: five buttons, X,
  // Y, wheel.
  static const unsigned char desc[] = {
      0x05, 1,    0x09, 6,    0xa1, 1,    0x85, 1,    0x05, 7,    0x19,
      0xe0, 0x29, 0xe7, 0x15, 0,    0x25, 1,    0x75, 1,    0x95, 8,
      0x81, 2,    0x95, 1,    0x75, 8,    0x81, 1,    0x95, 6,    0x75,
      8,    0x15, 0,    0x26, 0x8c, 0, 0x19, 0,    0x29, 0x8c, 0x81, 0,
      0xc0, 0x05, 1,    0x09, 2,    0xa1, 1,    0x85, 2,    0x09, 1,
      0xa1, 0,    0x05, 9,    0x19, 1,    0x29, 5,    0x15, 0,    0x25,
      1,    0x95, 5,    0x75, 1,    0x81, 2,    0x95, 1,    0x75, 3,
      0x81, 1,    0x05, 1,    0x09, 0x30, 0x09, 0x31, 0x09, 0x38, 0x15,
      0x81, 0x25, 127,  0x75, 8,    0x95, 3,    0x81, 6,    0xc0, 0xc0};
  id l2 = [IOBluetoothSDPUUID uuid16:0x100],
     hid = [IOBluetoothSDPUUID uuid16:0x1124],
     proto = [IOBluetoothSDPUUID uuid16:0x11];
  return @{
    @"0001" : @[ hid ],
    @"0004" : @[ @[ l2, number(17, 2) ], @[ proto ] ],
    @"0005" : @[ [IOBluetoothSDPUUID uuid16:0x1002] ],
    @"0009" : @[ @[ hid, number(0x101, 2) ] ],
    @"000d" : @[ @[ @[ l2, number(19, 2) ], @[ proto ] ] ],
    @"0100" : @"KeyRaft",
    @"0201" : number(0x111, 2),
    @"0202" : number(0xc0, 1),
    @"0203" : number(0, 1),
    @"0204" : flag(NO),
    @"0205" : flag(YES),
    @"0206" : @[ @[
      number(0x22, 1), @{
        @"DataElementType" : @4,
        @"DataElementValue" : [NSData dataWithBytes:desc length:sizeof(desc)]
      }
    ] ],
    @"0207" : @[ @[ number(0x409, 2), number(0x100, 2) ] ],
    @"020d" : flag(NO),
    @"020e" : flag(NO)
  };
}
@implementation KRHID {
  IOBluetoothSDPServiceRecord *service;
  IOBluetoothL2CAPChannel *control, *interrupt;
  uint8_t modifiers, buttons, keys[6];
  BOOL live, sentInput, disconnected;
  unsigned outstanding;
  IOBluetoothUserNotification *controlNotice, *inputNotice;
  NSString *expected;
  NSMutableArray<NSString *> *steps;
  double epoch;
}
- (void)trace:(NSString *)event {
  double now = NSProcessInfo.processInfo.systemUptime;
  if (!steps) { steps = [NSMutableArray array]; epoch = now; }
  if (steps.count < 20) [steps addObject:[NSString stringWithFormat:@"%.0f ms %@", (now-epoch)*1000,event]];
}
- (NSString *)timeline { return [steps componentsJoinedByString:@" · "] ?: @""; }
- (void)unlisten {
  [controlNotice unregister]; controlNotice = nil;
  [inputNotice unregister]; inputNotice = nil;
}
- (BOOL)listen:(IOBluetoothDevice *)peer {
  if (!peer.isPaired || !peer.addressString.length || ![self publish]) return NO;
  expected = peer.addressString;
  controlNotice = [IOBluetoothL2CAPChannel registerForChannelOpenNotifications:self selector:@selector(incoming:channel:) withPSM:17 direction:kIOBluetoothUserNotificationChannelDirectionIncoming];
  inputNotice = [IOBluetoothL2CAPChannel registerForChannelOpenNotifications:self selector:@selector(incoming:channel:) withPSM:19 direction:kIOBluetoothUserNotificationChannelDirectionIncoming];
  if (!controlNotice || !inputNotice) { [self unlisten]; return NO; }
  [self trace:@"Waiting for paired device"];
  return YES;
}
- (BOOL)matches:(IOBluetoothDevice *)peer {
  return peer.isPaired && [expected isEqualToString:peer.addressString] && peer.getEncryptionMode != 0;
}
- (void)incoming:(IOBluetoothUserNotification *)notice channel:(IOBluetoothL2CAPChannel *)c {
  // Ignore unrelated channels entirely. They may belong to a physical input device.
  if (!notice || (notice != controlNotice && notice != inputNotice) || !c.isIncoming ||
      disconnected || ![self matches:c.device]) return;
  if (c.PSM == 17 && !control && ![c setDelegate:self]) {
    control = c; [self trace:@"Control received"];
  } else if (c.PSM == 19 && !interrupt && ![c setDelegate:self]) {
    interrupt = c; [self trace:@"Input received"];
  }
  if (control && interrupt) { live = YES; [self unlisten]; }
}
- (BOOL)publish {
  if (service)
    return YES;
  [self trace:@"Offering keyboard service"];
  service = [IOBluetoothSDPServiceRecord
      publishedServiceRecordWithDictionary:record()];
  BluetoothL2CAPPSM psm = 0;
  if (!service || [service getL2CAPPSM:&psm] || psm != 17) {
    _failure = @"This Mac could not offer a Bluetooth keyboard and mouse. Check Bluetooth access and try again.";
    [self close];
    return NO;
  }
  [self trace:@"Service published"];
  return YES;
}
- (BOOL)open:(IOBluetoothDevice *)peer {
  if (!peer.isPaired) {
    _failure = @"Pair the device in Bluetooth settings first.";
    return NO;
  }
  if (expected && ![expected isEqualToString:peer.addressString]) {
    _failure = @"The selected device changed. Start pairing again."; return NO;
  }
  expected = peer.addressString;
  [self unlisten];
  if (self.connected) return YES;
  if (control || interrupt || disconnected) {
    _failure = @"Only part of the connection opened. Please reconnect the device."; return NO;
  }
  if (![self publish]) return NO;
  [self trace:@"Opening control"];
  IOBluetoothL2CAPChannel *a = nil, *b = nil;
  if ([peer openL2CAPChannelSync:&a withPSM:17 delegate:self] || !a) {
    _failure = @"Paired, but the keyboard connection failed. Wake the device and check its Bluetooth settings.";
    return NO;
  }
  control = a;
  [self trace:@"Control opened"];
  if ([peer requestAuthentication] || ![peer getEncryptionMode]) {
    _failure = @"Bluetooth could not secure the connection. Check pairing on both devices.";
    return NO;
  }
  if ([peer openL2CAPChannelSync:&b withPSM:19 delegate:self] || !b) {
    _failure = @"The device connected but could not open an input channel. Check Bluetooth keyboard support.";
    return NO;
  }
  interrupt = b;
  [self trace:@"Input opened"];
  live = YES;
  return self.connected;
}
- (BOOL)connected {
  return live && !disconnected && control && interrupt && control.device.isConnected && interrupt.device.isConnected &&
         [self matches:control.device] && [self matches:interrupt.device];
}
- (void)close {
  [self unlisten];
  if (sentInput && self.connected) {
    uint8_t up[10] = {0xa1, 1}, release[6] = {0xa1, 2};
    [interrupt writeSync:up length:10];
    [interrupt writeSync:release length:6];
  }
  live = NO;
  [interrupt closeChannel];
  [control closeChannel];
  control = nil; interrupt = nil;
  [service removeServiceRecord];
  service = nil;
}
- (void)l2capChannelClosed:(IOBluetoothL2CAPChannel *)c {
  [self trace:@"Disconnected"];
  disconnected = YES;
  live = NO;
}
// A control response includes its HIDP header. Only state already encoded
// for this remote session belongs in a GET_REPORT reply.
- (size_t)replyTo:(const uint8_t *)request
           length:(size_t)n
             into:(uint8_t *)reply {
  memset(reply, 0, 10);
  if (!n)
    return 0;
  uint8_t command = request[0];
  if ((command & 0xf0) == 0x10) {
    if (command == 0x15 && n == 1) {
      disconnected = YES;
      live = NO;
    }
    return 0; // HID_CONTROL has no handshake.
  }
  if (n == 1 && command == 0x60) {
    reply[0] = 0xa0; // DATA, Other
    reply[1] = 1;    // Report protocol
    return 2;
  }
  if (n == 1 && command == 0x71)
    return 1; // SET_PROTOCOL, Report
  if (command == 0x41 || command == 0x49) {
    BOOL sized = command == 0x49;
    if (n != (sized ? 4 : 2)) {
      reply[0] = 4;
      return 1;
    }
    uint8_t reportID = request[1];
    if (reportID != 1 && reportID != 2) {
      reply[0] = 2;
      return 1;
    }
    reply[0] = 0xa1; // DATA, Input
    reply[1] = reportID;
    reply[2] = reportID == 1 ? modifiers : buttons;
    if (reportID == 1)
      memcpy(reply + 4, keys, sizeof(keys));
    size_t payload = reportID == 1 ? 9 : 5;
    if (sized) {
      size_t limit = request[2] | (request[3] << 8);
      payload = MIN(payload, limit);
    }
    return 1 + payload;
  }
  reply[0] = 3; // Unsupported request, including Boot protocol.
  return 1;
}
- (void)l2capChannelData:(IOBluetoothL2CAPChannel *)c
                    data:(void *)p
                  length:(size_t)n {
  if (c != control || !n || disconnected || ![self matches:c.device])
    return;
  uint8_t reply[10];
  size_t len = [self replyTo:p length:n into:reply];
  if (len && [c writeSync:reply length:len]) {
    disconnected = YES;
    live = NO;
  }
}
- (void)l2capChannelWriteComplete:(IOBluetoothL2CAPChannel *)c
                           refcon:(void *)p
                           status:(IOReturn)s {
  free(p);
  outstanding--;
  if (s)
    live = NO;
}
static uint8_t delta(int value) { return (uint8_t)MAX(-127, MIN(127, value)); }
- (int)encode:(uint64_t)word into:(uint8_t *)report {
  memset(report, 0, 10);
  report[0] = 0xa1; report[1] = 2; report[2] = buttons;
  uint8_t kind = word & 255;
  uint16_t code = word >> 16;
  int32_t value = word >> 32;

  int len = 6;
  if (kind == 1 && code < 256) {
    uint8_t key = usage(code);
    if (!key) return 0;
    if (key >= 224) {
      uint8_t bit = 1 << (key - 224);
      if (value)
        modifiers |= bit;
      else
        modifiers &= ~bit;
    } else if (value) {
      if (!memchr(keys, key, 6))
        for (int i = 0; i < 6; i++)
          if (!keys[i]) {
            keys[i] = key;
            break;
          }
    } else
      for (int i = 0; i < 6; i++)
        if (keys[i] == key)
          keys[i] = 0;
    report[1] = 1;
    report[2] = modifiers;
    memcpy(report + 4, keys, 6);
    len = 10;
  } else if (kind == 1 && code >= 272 && code <= 276) {
    int bit = 1 << (code - 272);
    if (value)
      buttons |= bit;
    else
      buttons &= ~bit;
    report[2] = buttons;
  } else if (kind == 3) {
    report[3] = delta((int16_t)code);
    report[4] = delta(value);
  } else if (kind == 2 && code == 8)
    report[5] = delta(value);
  else return 0;
  return len;
}
+ (BOOL)testReports {
  extern uint64_t frame(uint8_t,uint16_t,int32_t);
  // Saturate the pointer allowance. A release must still be admitted.
  unsigned depth = 0;
  for (int i=0; i<100000; i++)
    if (KRShouldQueue(frame(3,1,-1),depth)) depth++;
  if (depth!=48 || !KRShouldQueue(frame(1,42,0),depth) ||
      !KRShouldQueue(frame(1,272,0),depth) || !KRShouldQueue(frame(0,0,0),depth)) return NO;
  KRHID *encoder = [KRHID new];
  uint8_t r[10];
  for (int i=0;i<5;i++) {
    if ([encoder encode:frame(1,272+i,1) into:r]!=6 || r[2]!=(1<<(i+1))-1) return NO;
  }
  for (int i=0;i<5;i++) [encoder encode:frame(1,272+i,0) into:r];
  if (r[2]) return NO;
  for (int i=-32768;i<=32767;i++) {
    if ([encoder encode:frame(3,i,-i) into:r]!=6 || (int8_t)r[3]!=MAX(-127,MIN(127,i)) ||
        (int8_t)r[4]!=MAX(-127,MIN(127,-i))) return NO;
    if ([encoder encode:frame(2,8,i) into:r]!=6 || (int8_t)r[5]!=MAX(-127,MIN(127,i))) return NO;
  }
  [encoder encode:frame(1,42,1) into:r];
  if ([encoder encode:frame(1,30,1) into:r]!=10 || r[1]!=1 || r[2]!=2 || r[4]!=4) return NO;
  uint8_t keyboard[10];
  memcpy(keyboard, r, sizeof(r));
  if ([encoder replyTo:(uint8_t[]){0x60} length:1 into:r] != 2 ||
      r[0] != 0xa0 || r[1] != 1 ||
      [encoder replyTo:(uint8_t[]){0x71} length:1 into:r] != 1 || r[0] ||
      [encoder replyTo:(uint8_t[]){0x70} length:1 into:r] != 1 || r[0] != 3 ||
      [encoder replyTo:(uint8_t[]){0x41, 1} length:2 into:r] != 10 ||
      memcmp(keyboard, r, 10) ||
      [encoder replyTo:(uint8_t[]){0x49, 1, 3, 0} length:4 into:r] != 4 ||
      memcmp(keyboard, r, 4) ||
      [encoder replyTo:(uint8_t[]){0x49, 1, 0, 1} length:4 into:r] != 10 ||
      [encoder replyTo:(uint8_t[]){0x49, 1} length:2 into:r] != 1 ||
      r[0] != 4 ||
      [encoder replyTo:(uint8_t[]){0x41, 3} length:2 into:r] != 1 || r[0] != 2)
    return NO;
  [encoder encode:frame(1, 272, 1) into:r];
  [encoder encode:frame(3, 20, -12) into:r];
  if ([encoder replyTo:(uint8_t[]){0x41, 2} length:2 into:r] != 6 ||
      memcmp(r, (uint8_t[]){0xa1, 2, 1, 0, 0, 0}, 6))
    return NO;
  [encoder encode:frame(1, 272, 0) into:r];
  [encoder encode:frame(1, 42, 0) into:r];
  [encoder encode:frame(1,30,0) into:r];
  return !r[2] && !r[4];
}
- (BOOL)send:(uint64_t)word {
  if (!live || outstanding >= 64) return NO;
  if (!KRShouldQueue(word, outstanding)) return YES;
  uint8_t report[10];
  int len = [self encode:word into:report];
  if (!len) return YES;
  sentInput = YES;
  void *buf = malloc(len);
  memcpy(buf, report, len);
  outstanding++;
  if ([interrupt writeAsync:buf length:len refcon:buf]) {
    free(buf);
    outstanding--;
    return NO;
  }
  return YES;
}
@end
