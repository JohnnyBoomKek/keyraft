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
      8,    0x15, 0,    0x25, 0x65, 0x19, 0,    0x29, 0x65, 0x81, 0,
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
}
- (BOOL)publish {
  if (service)
    return YES;
  service = [IOBluetoothSDPServiceRecord
      publishedServiceRecordWithDictionary:record()];
  BluetoothL2CAPPSM psm = 0;
  if (!service || [service getL2CAPPSM:&psm] || psm != 17) {
    _failure = @"This Mac could not offer a Bluetooth keyboard and mouse. Check Bluetooth access and try again.";
    [self close];
    return NO;
  }
  return YES;
}
- (BOOL)open:(IOBluetoothDevice *)peer {
  if (!peer.isPaired) {
    _failure = @"Pair the device in Bluetooth settings first.";
    return NO;
  }
  if (![self publish])
    return NO;
  IOBluetoothL2CAPChannel *a = nil, *b = nil;
  if ([peer openL2CAPChannelSync:&a withPSM:17 delegate:self] || !a) {
    _failure = @"Paired, but the keyboard connection failed. Wake the device and check its Bluetooth settings.";
    return NO;
  }
  control = a;
  if ([peer requestAuthentication] || ![peer getEncryptionMode]) {
    _failure = @"Bluetooth could not secure the connection. Check pairing on both devices.";
    return NO;
  }
  if ([peer openL2CAPChannelSync:&b withPSM:19 delegate:self] || !b) {
    _failure = @"The device connected but could not open an input channel. Check Bluetooth keyboard support.";
    return NO;
  }
  interrupt = b;
  live = YES;
  return self.connected;
}
- (BOOL)connected {
  return live && !disconnected && control && interrupt && interrupt.device.isConnected &&
         [interrupt.device getEncryptionMode] != 0;
}
- (void)close {
  if (sentInput && self.connected) {
    uint8_t up[10] = {0xa1, 1}, release[6] = {0xa1, 2};
    [interrupt writeSync:up length:10];
    [interrupt writeSync:release length:6];
  }
  live = NO;
  [interrupt closeChannel];
  [control closeChannel];
  [service removeServiceRecord];
  service = nil;
}
- (void)l2capChannelClosed:(IOBluetoothL2CAPChannel *)c {
  disconnected = YES;
  live = NO;
}
- (void)l2capChannelData:(IOBluetoothL2CAPChannel *)c
                    data:(void *)p
                  length:(size_t)n {
  if (c != control || !n)
    return;
  uint8_t command = *(uint8_t *)p;
  if (command == 0x15) {
    disconnected = YES;
    live = NO;
    return;
  }
  uint8_t reply = command == 0x71 ? 0 : command == 0x60 ? 0xa1 : 3;
  [c writeSync:&reply length:1];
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
- (BOOL)send:(uint64_t)word {
  if (!live || outstanding >= 64)
    return NO;
  uint8_t kind = word & 255;
  uint16_t code = word >> 16;
  int32_t value = word >> 32;
  uint8_t report[10] = {0xa1, 2, buttons};
  int len = 6;
  if (kind == 1 && code < 256) {
    uint8_t key = usage(code);
    if (!key)
      return YES;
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
  else
    return YES;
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
