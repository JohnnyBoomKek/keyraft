#import "Bridge.h"
#import "HID.h"
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <IOBluetooth/IOBluetooth.h>
extern uint16_t linux_key(uint16_t);
extern uint64_t frame(uint8_t, uint16_t, int32_t);

@interface KRBridge () <IOBluetoothL2CAPChannelDelegate> {
  IOBluetoothL2CAPChannel *channel;
  KRHID *direct, *pairing;
  NSString *lastSteps;
  NSPanel *panel;
  BOOL ready, stopping, probe;
  double last, started, wheel, horiz, dx, dy;
  unsigned pending, acks;
  NSUInteger connectionTicket;
  CFMachPortRef tap;
  CFRunLoopSourceRef source;
  NSTimer *timer;
  EventHotKeyRef bindings[10];
  EventHandlerRef handler;
}
- (NSInteger)digitForKey:(int)key;
- (void)forward:(CGEventRef)e type:(CGEventType)t;
- (void)send:(uint64_t)packet;
- (void)end:(NSString *)message;
@end

static const UInt32 digits[] = {kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3,
                                kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
                                kVK_ANSI_8, kVK_ANSI_9};
static OSStatus togglePressed(EventHandlerCallRef ref, EventRef event,
                              void *context) {
  EventHotKeyID key;
  if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                        sizeof key, NULL, &key) ||
      key.signature != 'KRft')
    return eventNotHandledErr;
  KRBridge *bridge = (__bridge KRBridge *)context;
  if (bridge.shortcut)
    bridge.shortcut(key.id);
  return noErr;
}
static CGEventRef filter(CGEventTapProxy proxy, CGEventType type,
                         CGEventRef event, void *context) {
  KRBridge *bridge = (__bridge KRBridge *)context;
  if (type == kCGEventTapDisabledByTimeout ||
      type == kCGEventTapDisabledByUserInput || IsSecureEventInputEnabled()) {
    [bridge end:@"Input released by macOS."];
    return event;
  }
  if (type == kCGEventKeyDown) {
    CGEventFlags combo = kCGEventFlagMaskControl | kCGEventFlagMaskShift;
    int key = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    NSInteger digit = [bridge digitForKey:key];
    if ((CGEventGetFlags(event) & combo) == combo &&
        (key == kVK_Escape || digit)) {
      if (!CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat)) {
        if (key == kVK_Escape)
          [bridge stop];
        else if (bridge.shortcut)
          bridge.shortcut(digit);
      }
      return NULL;
    }
  }
  [bridge forward:event type:type];
  return NULL;
}
@implementation KRBridge
+ (NSInteger)radioPower {
  IOBluetoothHostController *controller = IOBluetoothHostController.defaultController;
  if (!controller) return -1;
  return controller.powerState;
}
+ (BOOL)trusted {
  return AXIsProcessTrusted();
}
+ (void)requestAccess {
  AXIsProcessTrustedWithOptions(
      (__bridge CFDictionaryRef)
          @{(__bridge id)kAXTrustedCheckOptionPrompt : @YES});
}
+ (NSArray *)paired {
  NSMutableArray *list = [NSMutableArray array];
  for (IOBluetoothDevice *d in IOBluetoothDevice.pairedDevices) {
    if (d.addressString)
      [list addObject:@{
        @"name" : d.name ?: @"Bluetooth device",
        @"address" : d.addressString
      }];
  }
  return list;
}
- (instancetype)init {
  if ((self = [super init])) {
    _sensitivity = 1;
    stopping = YES;
    NSNotificationCenter *nc = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSString *name in @[
           NSWorkspaceSessionDidResignActiveNotification,
           NSWorkspaceWillSleepNotification,
           NSWorkspaceScreensDidSleepNotification
         ])
      [nc addObserver:self
             selector:@selector(cancelSession:)
                 name:name
               object:nil];
    [[NSDistributedNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(cancelSession:)
               name:@"com.apple.screenIsLocked"
             object:nil];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(cancelSession:)
               name:NSApplicationWillTerminateNotification
             object:nil];
  }
  return self;
}
- (NSInteger)digitForKey:(int)key {
  for (int i = 1; i <= 9; i++)
    if (bindings[i] && digits[i] == key)
      return i;
  return 0;
}
- (void)removeShortcut {
  for (int i = 1; i <= 9; i++) {
    if (bindings[i])
      UnregisterEventHotKey(bindings[i]);
    bindings[i] = NULL;
  }
}
- (BOOL)registerDigit:(NSInteger)digit {
  if (digit < 1 || digit > 9 || bindings[digit])
    return NO;
  EventTypeSpec spec = {kEventClassKeyboard, kEventHotKeyPressed};
  if (!handler && InstallApplicationEventHandler(
                      togglePressed, 1, &spec, (__bridge void *)self, &handler))
    return NO;
  return RegisterEventHotKey(digits[digit], controlKey | shiftKey,
                             (EventHotKeyID){'KRft', (UInt32)digit},
                             GetApplicationEventTarget(), 0, &bindings[digit]) == noErr;
}
// Make the service visible during the peer's initial Bluetooth service discovery.
// Advertising never opens a channel or captures input.
- (NSString *)preparePairing {
  if (!stopping || pairing)
    return nil;
  KRHID *candidate = [KRHID new];
  if (![candidate publish])
    return candidate.failure;
  pairing = candidate;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC),
                 dispatch_get_main_queue(), ^{
    if (self->pairing == candidate) {
      [self cancelPairing];
    }
  });
  return nil;
}
+ (BOOL)checkSecureRelease {
  if (!IsSecureEventInputEnabled()) return NO;
  KRBridge *probe = [KRBridge new];
  __block BOOL released = NO;
  probe.changed = ^(NSString *state, NSString *message) {
    released = [state isEqualToString:@"idle"];
  };
  // Invoke the actual filter with an unposted event. No event tap or channel.
  probe->stopping = NO;
  CGEventRef event = CGEventCreateKeyboardEvent(NULL,kVK_ANSI_A,true);
  if (!event) return NO;
  BOOL local = filter(NULL,kCGEventKeyDown,event,(__bridge void *)probe) == event;
  CFRelease(event);
  return local && released && probe->stopping;
}
+ (BOOL)testReports { return [KRHID testReports]; }
- (NSString *)connectionSteps { return direct.timeline ?: pairing.timeline ?: lastSteps ?: @""; }
- (BOOL)listenForPeer:(NSString *)address {
  [self cancelPairing];
  if ([self preparePairing] || ![pairing listen:[IOBluetoothDevice deviceWithAddressString:address]]) {
    [self cancelPairing]; return NO;
  }
  return YES;
}
- (void)cancelPairing {
  if (pairing) lastSteps = pairing.timeline;
  [pairing close];
  pairing = nil;
}
- (void)stop {
  [self end:@"Control returned to this Mac."];
}
- (void)cancelSession:(NSNotification *)n {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ [self cancelSession:n]; });
    return;
  }
  // Setup can be running even when the input bridge is idle.
  [self cancelPairing];
  [KRBridge cancelDiscovery];
  [self stop];
  if (_interrupted) _interrupted();
}
+ (BOOL)testInterruption {
  // No real radio, event tap or system-wide lock notification.
  KRBridge *bridge = [KRBridge new];
  __block int interrupts = 0, releases = 0;
  bridge.interrupted = ^{ interrupts++; };
  bridge.changed = ^(NSString *state, NSString *message) {
    if ([state isEqualToString:@"idle"]) releases++;
  };
  bridge->pairing = [KRHID new];
  NSNotification *lock = [NSNotification notificationWithName:@"com.apple.screenIsLocked" object:nil];
  [bridge cancelSession:lock];
  if (bridge->pairing || interrupts != 1 || releases) return NO;
  bridge->stopping = NO;
  [bridge cancelSession:lock];
  [bridge cancelSession:lock];
  return bridge->stopping && interrupts == 3 && releases == 1;
}
- (void)end:(NSString *)message {
  if (stopping)
    return;
  stopping = YES;
  [timer invalidate];
  timer = nil;
  if (tap) {
    CGEventTapEnable(tap, false);
    CFMachPortInvalidate(tap);
    CFRelease(tap);
    tap = NULL;
  }
  if (source) {
    CFRunLoopRemoveSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    source = NULL;
  }
  if (ready) {
    CGAssociateMouseAndMouseCursorPosition(true);
    CGDisplayShowCursor(kCGDirectMainDisplay);
    ready = NO;
  }
  [panel orderOut:nil];
  panel = nil;
  if (direct) lastSteps = direct.timeline;
  [direct close];
  direct = nil;
  [channel closeChannel];
  channel = nil;
  if (_changed)
    _changed(@"idle", message);
}
- (void)showIndicator {
  NSRect r = NSScreen.mainScreen.visibleFrame;
  panel = [[NSPanel alloc]
      initWithContentRect:NSMakeRect(NSMidX(r) - 194, NSMaxY(r) - 58, 388, 42)
                styleMask:NSWindowStyleMaskBorderless |
                          NSWindowStyleMaskNonactivatingPanel
                  backing:NSBackingStoreBuffered
                    defer:NO];
  panel.hidesOnDeactivate = NO;
  panel.level = NSStatusWindowLevel;
  panel.ignoresMouseEvents = YES;
  panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                             NSWindowCollectionBehaviorFullScreenAuxiliary;
  panel.opaque = NO;
  panel.backgroundColor = NSColor.clearColor;
  NSView *v = panel.contentView;
  v.wantsLayer = YES;
  v.layer.cornerRadius = 17;
  v.layer.backgroundColor =
      [NSColor colorWithSRGBRed:.055 green:.13 blue:.15 alpha:.96].CGColor;
  NSTextField *label = [NSTextField
      labelWithString:[NSString stringWithFormat:@"●  %@    ⌃ ⇧ Esc to return", _destination ?: @"Sharing"]];
  label.lineBreakMode = NSLineBreakByTruncatingMiddle;
  label.maximumNumberOfLines = 1;
  label.textColor = [NSColor colorWithSRGBRed:.57 green:.99 blue:.82 alpha:1];
  label.font = [NSFont boldSystemFontOfSize:14];
  label.frame = NSMakeRect(5, 10, 378, 22);
  label.alignment = NSTextAlignmentCenter;
  [v addSubview:label];
  [panel orderFrontRegardless];
}
- (BOOL)installFilter {
  if (IsSecureEventInputEnabled() || !AXIsProcessTrusted())
    return NO;
  CGEventMask mask = 0;
  const CGEventType types[] = {
      kCGEventKeyDown,           kCGEventKeyUp,
      kCGEventFlagsChanged,      kCGEventMouseMoved,
      kCGEventLeftMouseDown,     kCGEventRightMouseDown,
      kCGEventOtherMouseDown,    kCGEventLeftMouseUp,
      kCGEventRightMouseUp,      kCGEventOtherMouseUp,
      kCGEventLeftMouseDragged,  kCGEventRightMouseDragged,
      kCGEventOtherMouseDragged, kCGEventScrollWheel};
  for (unsigned i = 0; i < sizeof(types) / sizeof(*types); i++)
    mask |= CGEventMaskBit(types[i]);
  tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap,
                         kCGEventTapOptionDefault, mask, filter,
                         (__bridge void *)self);
  if (!tap)
    return NO;
  source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
  if (!source)
    return NO;
  CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
  CGEventTapEnable(tap, true);
  if (!CGEventTapIsEnabled(tap))
    return NO;
  if (!NSApp.active ||
      CGAssociateMouseAndMouseCursorPosition(false) != kCGErrorSuccess)
    return NO;
  ready = YES;
  CGDisplayHideCursor(kCGDirectMainDisplay);
  [self showIndicator];
  _changed(@"active", @"Press Control + Shift + Escape to return.");
  return YES;
}
- (void)forward:(CGEventRef)e type:(CGEventType)t {
  if (!ready || stopping)
    return;
  switch (t) {
  case kCGEventKeyDown:
  case kCGEventKeyUp:
  case kCGEventFlagsChanged: {
    unsigned k = CGEventGetIntegerValueField(e, kCGKeyboardEventKeycode);
    if (t == kCGEventKeyDown &&
        CGEventGetIntegerValueField(e, kCGKeyboardEventAutorepeat))
      return;
    if (k == kVK_CapsLock) {
      if (t == kCGEventFlagsChanged) {
        [self send:frame(1, 58, 1)];
        [self send:frame(1, 58, 0)];
      }
      return;
    }
    uint16_t code = linux_key(k);
    if (_swapModifiers) {
      switch (code) {
      case 29: code = 125; break;
      case 125: code = 29; break;
      case 97: code = 126; break;
      case 126: code = 97; break;
      }
    }
    if (code)
      [self send:frame(1, code,
                       t == kCGEventFlagsChanged
                           ? CGEventSourceKeyState(
                                 kCGEventSourceStateHIDSystemState, k)
                           : t == kCGEventKeyDown)];
    break;
  }
  case kCGEventMouseMoved:
  case kCGEventLeftMouseDragged:
  case kCGEventRightMouseDragged:
  case kCGEventOtherMouseDragged: {
    int x = CGEventGetIntegerValueField(e, kCGMouseEventDeltaX),
        y = CGEventGetIntegerValueField(e, kCGMouseEventDeltaY);
    dx += x * _sensitivity;
    dy += y * _sensitivity;
    int mx = dx, my = dy;
    dx -= mx;
    dy -= my;
    if (mx || my)
      [self send:frame(3, mx, my)];
    break;
  }
  case kCGEventScrollWheel: {
    BOOL fine = CGEventGetIntegerValueField(e, kCGScrollWheelEventIsContinuous);
    wheel +=
        fine ? CGEventGetDoubleValueField(e,
                                          kCGScrollWheelEventPointDeltaAxis1) /
                   12
             : CGEventGetIntegerValueField(e, kCGScrollWheelEventDeltaAxis1);
    horiz +=
        fine ? CGEventGetDoubleValueField(e,
                                          kCGScrollWheelEventPointDeltaAxis2) /
                   12
             : CGEventGetIntegerValueField(e, kCGScrollWheelEventDeltaAxis2);
    if ((int)wheel) {
      [self send:frame(2, 8, (_invertScroll ? -1 : 1) * (int)wheel)];
      wheel -= (int)wheel;
    }
    if ((int)horiz) {
      [self send:frame(2, 6, (_invertScroll ? 1 : -1) * (int)horiz)];
      horiz -= (int)horiz;
    }
    break;
  }
  default: {
    unsigned b = CGEventGetIntegerValueField(e, kCGMouseEventButtonNumber);
    if (b < 5)
      [self send:frame(1, 272 + b,
                       t == kCGEventLeftMouseDown ||
                           t == kCGEventRightMouseDown ||
                           t == kCGEventOtherMouseDown)];
  }
  }
}
- (void)send:(uint64_t)packet {
  if (stopping)
    return;
  if (direct) {
    if (![direct send:packet])
      [self end:@"Bluetooth keyboard and mouse disconnected."];
    return;
  }
  // Leave room for releases and heartbeats under sustained pointer load.
  if (!KRShouldQueue(packet, pending)) return;
  if (pending >= 64) {
    [self end:@"Bluetooth interrupted. Check the receiver and reconnect."];
    return;
  }
  uint64_t *buf = malloc(8);
  *buf = packet;
  pending++;
  if ([channel writeAsync:buf length:8 refcon:buf]) {
    free(buf);
    [self end:@"Bluetooth interrupted. Check the receiver and reconnect."];
  }
}
- (void)l2capChannelWriteComplete:(IOBluetoothL2CAPChannel *)c
                           refcon:(void *)p
                           status:(IOReturn)s {
  free(p);
  if (c != channel)
    return;
  pending--;
  if (s)
    [self end:@"Bluetooth interrupted. Check the receiver and reconnect."];
}
- (void)l2capChannelClosed:(IOBluetoothL2CAPChannel *)c {
  if (c == channel)
    [self end:@"Bluetooth interrupted. Check the receiver and reconnect."];
}
- (void)l2capChannelData:(IOBluetoothL2CAPChannel *)c
                    data:(void *)p
                  length:(size_t)n {
  if (!stopping && c == channel && n == 2 && ((uint8_t *)p)[0] == 'V') {
    [self end:@"These versions don’t match. Update KeyRaft on both computers, then test again."];
    return;
  }
  if (stopping || c != channel || n != 2 || memcmp(p, "OK", 2))
    return;
  last = NSProcessInfo.processInfo.systemUptime;
  if (probe) {
    if (++acks == 4)
      [self
          end:[NSString
                  stringWithFormat:@"Receiver ready · %.0f ms last round trip",
                                   (last - started) * 1000]];
    return;
  }
  if (!ready && ![self installFilter])
    [self end:@"Bring KeyRaft to the front and check Accessibility. Secure "
              @"input must be off."];
}
- (void)tick:(NSTimer *)t {
  if (stopping)
    return;
  double now = NSProcessInfo.processInfo.systemUptime;
  if ((!direct && now - last > 1.5) || (direct && !direct.connected) ||
      (ready && (!CGEventTapIsEnabled(tap) || IsSecureEventInputEnabled()))) {
    [self end:@"Session interrupted. Your Mac has control."];
    return;
  }
  if (probe && direct && now - last >= 1.0) {
    [self end:@"Bluetooth connected. Choose Share input to try the keyboard and mouse."];
    return;
  }
  if (!direct) {
    started = now;
    [self send:frame(0, 0, 0)];
  }
}
- (void)connect:(NSString *)address test:(BOOL)test hid:(BOOL)hid {
  if (!stopping)
    return;
  stopping = NO;
  connectionTicket++;
  probe = test;
  acks = pending = 0;
  dx = dy = horiz = wheel = 0;
  if (!test && !AXIsProcessTrusted()) {
    [self end:@"Allow Accessibility first."];
    return;
  }
  IOBluetoothDevice *d = [IOBluetoothDevice deviceWithAddressString:address];
  if (!d.isPaired) {
    [self end:@"Pair this device in Bluetooth settings first."];
    return;
  }
  if (hid) {
    direct = pairing ?: [KRHID new];
    pairing = nil;
    // The synchronous Bluetooth API can pump the run loop. A lock or
    // cancellation during open must never install an input filter afterwards.
    KRHID *candidate = direct;
    BOOL opened = [candidate open:d];
    if (stopping || candidate != direct) {
      [candidate close];
      return;
    }
    if (!opened) {
      [self end:direct.failure ?: @"The device disconnected during setup. Try again."];
      return;
    }
    if (!test && ![self installFilter]) {
      [self end:@"Could not start the input filter."];
      return;
    }
  } else {
    [self openReceiver:d retry:YES];
    return;
  }
  [self beginHeartbeat];
}
- (void)openReceiver:(IOBluetoothDevice *)device retry:(BOOL)retry {
  if (stopping) return;
  if (!device.isPaired) {
    [self end:@"Pair this computer again in Bluetooth settings."];
    return;
  }
  NSUInteger ticket = connectionTicket;
  IOBluetoothL2CAPChannel *out = nil;
  IOReturn rc = device.isConnected ? kIOReturnSuccess : [device openConnection];
  if (!rc && !stopping && ticket == connectionTicket) rc = [device requestAuthentication];
  if (!rc && !stopping && ticket == connectionTicket)
    rc = [device openL2CAPChannelSync:&out withPSM:0x1009 delegate:self];
  if (rc || !out || stopping || ticket != connectionTicket) {
    [out closeChannel];
    if (stopping || ticket != connectionTicket) return;
    if (retry) {
      // A stale channel can fail on first open after idle. Never retry a
      // session that already forwarded input or was cancelled in the meantime.
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (!self->stopping && ticket == self->connectionTicket)
          [self openReceiver:device retry:NO];
      });
    } else {
      [self end:@"The other computer didn’t answer. Wake it and check that KeyRaft is running."];
    }
    return;
  }
  channel = out;
  [self beginHeartbeat];
}
- (void)beginHeartbeat {
  last = NSProcessInfo.processInfo.systemUptime;
  timer = [NSTimer scheduledTimerWithTimeInterval:0.25
                                           target:self
                                         selector:@selector(tick:)
                                         userInfo:nil
                                          repeats:YES];
  [self tick:timer];
}
@end

// The temporary setup channel is separate from the input service. It never
// sends data and accepts only a fixed-size label from a paired computer.
@interface KRDiscovery : NSObject <IOBluetoothL2CAPChannelDelegate>
@property(nonatomic) NSUInteger opening;
@property(nonatomic,strong) NSMutableSet<IOBluetoothL2CAPChannel *> *pending;
@property(nonatomic,strong) NSMutableArray<NSDictionary<NSString *,NSString *> *> *matches;
@property(nonatomic,copy) void (^finish)(NSArray *);
@end
@implementation KRDiscovery
- (void)complete {
  if (!self.finish) return;
  void (^done)(NSArray *) = self.finish;
  self.finish = nil;
  for (IOBluetoothL2CAPChannel *channel in self.pending.copy) {
    [channel setDelegate:nil];
    [channel closeChannel];
  }
  [self.pending removeAllObjects];
  done(self.matches.copy);
}
- (void)start {
  self.matches = [NSMutableArray array];
  self.pending = [NSMutableSet set];
  for (IOBluetoothDevice *peer in IOBluetoothDevice.pairedDevices) {
    if (!peer.isPaired || peer.deviceClassMajor != kBluetoothDeviceClassMajorComputer || !peer.addressString.length) continue;
    NSString *only = NSProcessInfo.processInfo.environment[@"KEYRAFT_PEER"];
    if (only.length && [only caseInsensitiveCompare:peer.addressString] != NSOrderedSame) continue;
    self.opening++;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
      IOReturn status = peer.isConnected ? kIOReturnSuccess : [peer openConnection];
      if (!status) status = [peer requestAuthentication];
      dispatch_async(dispatch_get_main_queue(),^{
        if (!self.finish) return;
        IOBluetoothL2CAPChannel *channel = nil;
        if (!status && peer.isPaired &&
            ![peer openL2CAPChannelSync:&channel withPSM:0x100f delegate:self] && channel) {
          if (!self.finish) {
            [channel setDelegate:nil];
            [channel closeChannel];
            return;
          }
          [self.pending addObject:channel];
        }
        self.opening--;
        if (!self.opening && !self.pending.count) [self complete];
      });
    });
  }
  if (!self.opening) [self complete];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6*NSEC_PER_SEC),dispatch_get_main_queue(),^{ [self complete]; });
}
- (void)l2capChannelClosed:(IOBluetoothL2CAPChannel *)channel {
  [self.pending removeObject:channel];
  if (!self.opening && !self.pending.count) [self complete];
}
- (void)l2capChannelOpenComplete:(IOBluetoothL2CAPChannel *)channel status:(IOReturn)status {
  if (status && channel) [self l2capChannelClosed:channel];
}
- (void)l2capChannelData:(IOBluetoothL2CAPChannel *)channel data:(void *)bytes length:(size_t)n {
  if (!self.finish || ![self.pending containsObject:channel]) return;
  IOBluetoothDevice *device = channel.device;
  if (n == 14 && device.isPaired && device.addressString.length) {
    NSString *label = [[NSString alloc] initWithBytes:bytes length:n encoding:NSASCIIStringEncoding];
    if (label) [self.matches addObject:@{@"label":label,@"address":device.addressString,@"name":device.name ?: @"Computer"}];
  }
  [channel setDelegate:nil];
  [channel closeChannel];
  [self l2capChannelClosed:channel];
}
@end

static KRDiscovery *activeSearch;
static NSUInteger searchGeneration;
@implementation KRBridge (SetupDiscovery)
+ (void)cancelDiscovery {
  searchGeneration++;
  [activeSearch complete];
  activeSearch = nil;
}
+ (void)findReceivers:(void (^)(NSArray<NSDictionary<NSString *,NSString *> *> *))completion {
  [self cancelDiscovery];
  NSUInteger generation = searchGeneration;
  activeSearch = [KRDiscovery new];
  activeSearch.finish = ^(NSArray *results) {
    if (generation != searchGeneration) return;
    if (results.count) {
      completion(results);
      return;
    }
    // Some adapters drop the first channel after an idle period.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
      if (generation != searchGeneration) return;
      activeSearch = [KRDiscovery new];
      activeSearch.finish = ^(NSArray *retry) {
        if (generation == searchGeneration) completion(retry);
      };
      [activeSearch start];
    });
  };
  [activeSearch start];
}
@end
