import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  var window: NSWindow!
  var desk: Desk!
  var item: NSStatusItem!
  func applicationDidFinishLaunching(_ note: Notification) {
    if CommandLine.arguments.contains("--verify-secure") {
      Task { @MainActor in
        if await checkSecureField() {
          print("Secure field released the filter synchronously.")
          exit(0)
        }
        exit(1)
      }
      return
    }
    if CommandLine.arguments.contains("--check-peripheral") {
      let probe = PeripheralProbe()
      probe.run()
      print(probe.result ?? "Peripheral registration timed out.")
      exit(probe.result == nil ? 1 : 0)
    }
    desk = Desk()
    if CommandLine.arguments.contains("--check-discovery") {
      guard desk.checkRadio() else { exit(2) }
      KRBridge.findReceivers { records in
        let found = records.compactMap(ReceiverChoice.init)
        print("Nearby receivers: " + String(found.count))
        exit(found.isEmpty ? 1 : 0)
      }
      return
    }
    let checkDirect = CommandLine.arguments.contains("--check-direct")
    if checkDirect || CommandLine.arguments.contains("--check-link") {
      guard desk.checkRadio() else {
        print(desk.radio.text)
        exit(1)
      }
      guard let address = ProcessInfo.processInfo.environment["KEYRAFT_PEER"] else { exit(2) }
      desk.engine.changed = { _, text in
        print(text)
        exit(text.hasPrefix(checkDirect ? "Bluetooth connected." : "Receiver ready") ? 0 : 1)
      }
      desk.engine.connect(address, test: true, hid: checkDirect)
      return
    }
    installMenus()
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 824, height: 692),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.contentMinSize = NSSize(width: 824, height: 610)
    window.title = "KeyRaft"
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Dashboard(d: desk))
    window.center()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "KeyRaft")
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    if CommandLine.arguments.contains("--diagnose") {
      NSLog("Bluetooth status %@", desk.radio.text)
      NSLog(
        "KeyRaft shortcuts %d, conflicts %@, accessibility %d", desk.keys.filter { $0 > 0 }.count,
        desk.shortcutMessage, desk.trusted ? 1 : 0)
    }
    if CommandLine.arguments.contains("--test-profile"),
      desk.p.valid && !desk.p.console && !desk.p.hid
    {
      desk.start(test: true)
    }
    if CommandLine.arguments.contains("--background") { return }
    if CommandLine.arguments.contains("--devices") { desk.page = .setup }
    if CommandLine.arguments.contains("--settings") { settings() } else { show() }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.autoenablesItems = false
    func add(_ name: String, _ selector: Selector, key: Int = 0) -> NSMenuItem {
      let title = desk.activeDigit(key) > 0 ? name + "    " + desk.keyLabel(key) : name
      let entry = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
      entry.target = self
      return entry
    }
    if !desk.firstRun {
      _ = add(desk.homeName, #selector(home), key: desk.homeKey)
      for (i, profile) in desk.profiles.enumerated() {
        let entry = add(
          profile.deviceLabel + " · " + profile.actionTitle, #selector(selectProfile(_:)),
          key: profile.digit ?? 0
        )
        entry.tag = i
        entry.state = (desk.active && desk.index == i) || desk.displayed == profile.id ? .on : .off
        entry.isEnabled = desk.idle && !desk.busy && !desk.practice && desk.trial == nil
      }
      menu.addItem(.separator())
    }
    _ = add("Open KeyRaft", #selector(show))
    add("Settings…", #selector(settings)).isEnabled = !desk.firstRun && desk.idle && !desk.busy
    _ = add("Quit KeyRaft", #selector(quit))
  }
  @objc func home() { desk.returnHome() }
  @objc func selectProfile(_ item: NSMenuItem) { desk.route(item.tag) }
  private func installMenus() {
    let root = NSMenu()
    func submenu(_ title: String) -> NSMenu {
      let entry = root.addItem(withTitle: title, action: nil, keyEquivalent: "")
      let child = NSMenu(title: title)
      entry.submenu = child
      return child
    }
    let app = submenu("KeyRaft")
    app.addItem(withTitle: "Show KeyRaft", action: #selector(show), keyEquivalent: "0").target =
      self
    app.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target =
      self
    app.addItem(.separator())
    app.addItem(
      withTitle: "Hide KeyRaft", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(.separator())
    app.addItem(withTitle: "Quit KeyRaft", action: #selector(quit), keyEquivalent: "q").target =
      self
    let edit = submenu("Edit")
    for (name, action, key) in [
      ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: NSSelectorFromString(action), keyEquivalent: key)
    }
    let windows = submenu("Window")
    windows.addItem(
      withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    windows.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.windowsMenu = windows
    NSApp.mainMenu = root
  }
  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  @objc func settings() {
    if !desk.firstRun && desk.trial == nil && desk.idle && !desk.busy { desk.page = .settings }
    show()
  }
  @objc func quit() {
    desk.engine.stop()
    NSApp.terminate(nil)
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    desk.engine.stop()
    if desk.trial != nil { desk.finishTrial() }
    if desk.pendingRestore {
      DDC.queue.async {
        DispatchQueue.main.async { sender.reply(toApplicationShouldTerminate: true) }
      }
      return .terminateLater
    }
    return .terminateNow
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
}
@MainActor func render(_ view: some View, _ file: String, _ scale: CGFloat) {
  let image = ImageRenderer(content: view)
  image.scale = scale
  let rep = NSBitmapImageRep(cgImage: image.cgImage!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
MainActor.assumeIsolated {
  let app = NSApplication.shared
  if CommandLine.arguments.contains("--check-display") {
    do {
      let screens = try DDC.discover()
      for screen in screens {
        let input = try DDC.read(Profile(serial: screen.id))
        print("Monitor replied with input " + input + ". No writes attempted.")
      }
      exit(0)
    } catch {
      print(error.localizedDescription)
      exit(1)
    }
  }
  if CommandLine.arguments.contains("--unit") {
    precondition(ReceiverChoice(["address": "peer", "label": "KeyRaft 000123"])?.code == "000123")
    for invalid in ["KeyRaft 123", "KeyRaft 1234567", "KeyRaft 12345a", "Other 000123"] {
      precondition(ReceiverChoice(["address": "peer", "label": invalid]) == nil)
    }
    precondition(KRBridge.testReports())
    print("Direct input report boundaries passed")
    precondition(KRBridge.testInterruption())
    let interrupted = Desk(demo: true)
    var staleStarts = 0
    var freshStarts = 0
    for event in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                  NSWorkspace.sessionDidResignActiveNotification] {
      let session = interrupted.discoverySession
      interrupted.phase = "connecting"
      interrupted.probing = true
      interrupted.confirmDirect = true
      interrupted.pairingUntil = Date().addingTimeInterval(120)
      interrupted.scheduleConnection { staleStarts += 1 }
      // In-process delivery only. No change to system power or login state.
      NSWorkspace.shared.notificationCenter.post(name: event, object: nil)
      precondition(interrupted.idle && !interrupted.probing && !interrupted.confirmDirect)
      precondition(interrupted.pairingUntil == nil && interrupted.discoverySession != session)
    }
    // Restore the phase without scheduling anything. A stale callback must
    // remain cancelled even when a new connection has the same UI state.
    interrupted.phase = "connecting"
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    precondition(staleStarts == 0)
    interrupted.scheduleConnection { freshStarts += 1 }
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    precondition(staleStarts == 0 && freshStarts == 1)
    print("Sleep, lock and user-switch cancellation checks passed")
    let permissions = Desk(demo: true)
    var allowed = false
    var updates: [Bool] = []
    let observation = permissions.$trusted.dropFirst().sink { updates.append($0) }
    permissions.observeAccessibility(interval: 0.01, read: { allowed })
    @MainActor func waitForPermission(_ expected: Bool) {
      let deadline = Date().addingTimeInterval(1)
      while permissions.trusted != expected && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.025))
      }
      precondition(permissions.trusted == expected && permissions.idle)
    }
    waitForPermission(false)
    permissions.message = "Allow Accessibility first."
    allowed = true
    waitForPermission(true)
    precondition(
      permissions.accessibilityStatus == "Accessibility allowed" && permissions.message.isEmpty)
    allowed = false
    waitForPermission(false)
    precondition(updates == [false, true, false])
    observation.cancel()
    print("Live Accessibility grant and revocation checks passed")
    var tablet = Profile(hid: true)
    precondition(tablet.mode == .input && !tablet.usesDisplay)
    tablet.mode = .combined
    precondition(tablet.monitor && !tablet.console)
    tablet.mode = .display
    precondition(tablet.console && !tablet.monitor)
    tablet.mode = .input
    precondition(
      !tablet.console && !tablet.monitor && tablet.hid && tablet.displayStatus.contains("off"))
    let exercise = Desk(demo: true)
    let device = exercise.p
    exercise.moveDevice(1)
    precondition(
      exercise.p.id == device.id && exercise.index == 1 && exercise.p.digit == device.digit)
    precondition(
      !exercise.diagnostics.contains(device.address) && !exercise.diagnostics.contains(device.name))
    exercise.profiles[1].linkChecked = Date()
    exercise.profiles[1].address = ""
    precondition(exercise.p.linkChecked == nil)
    exercise.profiles[1].monitorChecked = Date()
    exercise.profiles[1].away = "18"
    precondition(exercise.p.monitorChecked == nil)
    exercise.saveRecovery(device)
    precondition(exercise.recovery?.home == device.home)
    exercise.saveRecovery(nil)
    exercise.waitingForHome = true
    exercise.pressed(1)
    precondition(exercise.verifiedHome == 1 && !exercise.waitingForHome && !exercise.busy)
    exercise.forget()
    exercise.forget()
    precondition(exercise.firstRun && exercise.p.address.isEmpty)
    exercise.addDevice(.bluetooth)
    precondition(exercise.profiles.count == 1 && exercise.p.hid && !exercise.firstRun)
    let setup = Desk(demo: true)
    setup.addDevice(.bluetooth)
    precondition(setup.p.hid && setup.p.mode == .input && !setup.p.usesDisplay)
    setup.addDevice(.linux)
    precondition(!setup.p.hid && setup.p.mode == .input)
    setup.addDevice(.video)
    precondition(setup.p.console && setup.p.away.isEmpty)
    precondition(Profile().home.isEmpty && Profile().away.isEmpty)
    precondition(RadioStatus.check(.denied, power: 1) == .denied)
    precondition(RadioStatus.check(.notDetermined, power: 1) == .permission)
    precondition(RadioStatus.check(.restricted, power: 1) == .restricted)
    precondition(RadioStatus.check(.allowedAlways, power: -1) == .missing)
    precondition(RadioStatus.check(.allowedAlways, power: 0) == .off)
    precondition(RadioStatus.check(.allowedAlways, power: 1) == .ready)
    precondition(RadioStatus.check(.allowedAlways, power: 255) == .starting)
    let listing = "[1] Work screen (demo) "
    precondition(DDC.screens(listing) == [ScreenChoice(name: "Work screen", id: "demo")])
    precondition(DDC.screens("[1] A (abc)\n[2] B (ABC)\n[3] C ()").isEmpty)
    precondition(DDC.screens("No displays found").isEmpty)
    let target = Profile(address: "02:11:22:33:44:55", serial: "demo", home: "15", away: "17")
    var alt = target
    alt.alternateInput = true
    for raw in ["", "0", "256", "no reply", "-1"] {
      let invalid = try? DDC.read(alt) { args in
        if args.contains("list") { return listing }
        precondition(args.suffix(2) == ["get", "input-alt"])
        return raw
      }
      precondition(invalid == nil)
    }
    for response in ["", listing + "\n[2] Copy (demo)", "[1] Other (other)"] {
      let result = try? DDC.switchTo(
        target, home: false,
        execute: { args in
          precondition(args.contains("list"))
          return response
        }, settle: {})
      precondition(result == nil)
    }
    print("Bluetooth states, monitor identity and read-only checks passed")
    precondition(target.valid && target.validMonitor)
    precondition(!Profile(address: "invalid").valid)
    precondition(!Profile(serial: "x", home: "15", away: "15").validMonitor)
    precondition(!Profile(serial: "x", away: "0").validMonitor)
    let historical = """
      {"id":"11111111-1111-1111-1111-111111111111","name":"Test","address":"","hid":false,"speed":1,"invert":false,"monitor":false,"serial":"","home":"","away":"","futureField":23}
      """
    let prior = try! JSONDecoder().decode(Profile.self, from: Data(historical.utf8))
    precondition(prior.swapModifiers == nil && prior.linkChecked == nil)
    struct OldReader: Decodable {
      var name: String
      var speed: Double
      var hid: Bool
    }
    let old = try! JSONDecoder().decode(OldReader.self, from: JSONEncoder().encode(prior))
    precondition(old.name == "Test" && old.speed == 1 && !old.hid)
    var legacy = try! JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(target))
    precondition(legacy.attempts == 3 && legacy.keepDisplayAwake == nil)
    legacy.returnAttempts = 0
    precondition(legacy.attempts == 1)
    legacy.returnAttempts = 20
    precondition(legacy.attempts == 3)
    var writes: [String] = []
    var input = "15"
    let fake: ([String]) throws -> String = { args in
      if args.contains("list") { return listing }
      if args.contains("set") {
        input = args.last!
        writes.append(input)
      }
      return input
    }
    // Drive a delayed input read with a controlled clock. No display helper
    // runs, even if the machine running the tests has a configured monitor.
    let trialDesk = Desk(demo: true)
    let start = ContinuousClock.now
    trialDesk.armTrial(now: start)
    trialDesk.busy = true
    let cancelled = trialDesk.prepareDisplayWrite(trialDesk.p)
    trialDesk.tickTrial(now: start + .milliseconds(12_100))
    precondition(trialDesk.seconds == 3)
    trialDesk.tickTrial(now: start + .seconds(23))
    precondition(!trialDesk.busy && trialDesk.trial == nil && trialDesk.trialTimer == nil)
    trialDesk.armTrial()
    let stopped = trialDesk.prepareDisplayWrite(trialDesk.p)
    trialDesk.pressed(trialDesk.homeKey)
    precondition(trialDesk.trial == nil && trialDesk.trialReturning == nil)
    trialDesk.armTrial()
    let slept = trialDesk.prepareDisplayWrite(trialDesk.p)
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
    precondition(trialDesk.trial == nil)
    trialDesk.armTrial(now: start - .seconds(30))
    let expired = trialDesk.prepareDisplayWrite(trialDesk.p)
    for stale in [cancelled, stopped, slept, expired] {
      do {
        _ = try DDC.switchTo(trialDesk.p, home: false, execute: fake,
                             beforeWrite: { try stale() }, settle: {})
        fatalError("A cancelled or expired trial reached the display")
      } catch {
        precondition(writes.isEmpty && trialDesk.recovery == nil && input == "15")
      }
    }
    trialDesk.clearTrial()
    trialDesk.armTrial()
    let allowedWrite = trialDesk.prepareDisplayWrite(trialDesk.p)
    _ = try! DDC.switchTo(trialDesk.p, home: false, execute: fake,
                          beforeWrite: { try allowedWrite() }, settle: {})
    precondition(trialDesk.recovery?.id == trialDesk.p.id && input == "17")
    _ = try! DDC.switchTo(trialDesk.p, home: true, execute: fake, settle: {})
    trialDesk.clearTrial()
    trialDesk.saveRecovery(nil)
    precondition(writes == ["17", "15"])
    writes = []
    print("Expired, cancelled and interrupted monitor reads blocked before switching")
    func change(_ home: Bool) throws {
      _ = try DDC.switchTo(target, home: home, execute: fake, settle: {})
    }
    try! change(false)
    try! change(true)
    precondition(writes == ["17", "15"])
    input = "6"
    do {
      try change(false)
      fatalError("Unexpected change from an unknown input")
    } catch {}
    try! change(true)
    precondition(writes.count == 2)
    input = "15"
    try! change(false)
    var attempts = 0
    let delayed: ([String]) throws -> String = { args in
      if args.contains("set") {
        attempts += 1
        if attempts == 1 { throw DDC.Failure("No signal") }
        if attempts == 2 { return "" }
      }
      return try fake(args)
    }
    _ = try! DDC.switchTo(target, home: true, execute: delayed, settle: {})
    precondition(attempts == 3 && input == "15")
    try! change(false)
    attempts = 0
    do {
      _ = try DDC.switchTo(
        target, home: true,
        execute: { _ in
          attempts += 1
          throw DDC.Failure("Disconnected")
        }, settle: {})
      fatalError("Unexpected restoration")
    } catch { precondition(attempts == 3) }
    try! change(true)
    precondition(input == "17")
    legacy.returnAttempts = 1
    legacy.keepDisplayAwake = false
    input = "15"
    _ = try! DDC.switchTo(legacy, home: false, execute: fake, settle: {})
    attempts = 0
    do {
      _ = try DDC.switchTo(
        legacy, home: true,
        execute: { _ in
          attempts += 1
          throw DDC.Failure("Disconnected")
        }, settle: {})
      fatalError("Unexpected restoration")
    } catch { precondition(attempts == 1) }
    let console = Profile(
      name: "Console", displayOnly: true, digit: 3, serial: "demo", home: "15", away: "18")
    precondition(console.console && console.usesDisplay && !console.valid && console.validMonitor)
    input = "15"
    writes = []
    func select(_ profile: Profile, home: Bool = false) {
      _ = try! DDC.switchTo(
        profile, home: home, explicit: true, knownInputs: [17, 18], execute: fake, settle: {})
    }
    select(console)
    select(target)
    select(console)
    select(console, home: true)
    precondition(writes == ["18", "17", "18", "15"])
    input = "18"
    select(console, home: true)
    precondition(input == "15")
    writes = []
    let alternate: ([String]) throws -> String = { args in
      if !args.contains("list") { precondition(args.contains("input-alt")) }
      return try fake(args)
    }
    _ = try! DDC.switchTo(alt, home: false, execute: alternate, settle: {})
    _ = try! DDC.switchTo(alt, home: true, execute: alternate, settle: {})
    precondition(writes == ["17", "15"])
    // A release can arrive before the outgoing command finishes settling.
    let returned = DispatchSemaphore(value: 0)
    DDC.queue.async {
      _ = try! DDC.switchTo(
        target, home: false, execute: fake,
        settle: {
          DDC.queue.async {
            _ = try! DDC.switchTo(target, home: true, execute: fake, settle: {})
            returned.signal()
          }
        })
    }
    precondition(returned.wait(timeout: .now() + 3) == .success)
    precondition(input == "15")
    writes = []
    for _ in 1...100 {
      try! change(false)
      try! change(true)
      precondition(input == "15")
    }
    precondition(writes.count == 200)
    print("100 simulated display round trips, 0 failures")
    print("Profile, console routing, monitor round-trip and recovery checks passed")
    exit(0)
  }
  let screensOnly = CommandLine.arguments.contains("--screens")
  if screensOnly || CommandLine.arguments.contains("--art") {
    let d = Desk(demo: true)
    d.screens = [ScreenChoice(name: "Desk monitor", id: "demo")]
    // AppKit-backed controls and scroll views need a native hosting view.
    for mode in [ColorScheme.light, .dark] {
      let pages: [Page] = [.desk, .settings, .display, .setup, .setup, .input, .desk, .desk]
      for (index, page) in pages.enumerated() {
        d.firstRun = index == pages.count - 1
        d.page = page
        let long = index == pages.count - 2
        let original = d.profiles[0]
        let savedMessage = d.message
        if long {
          d.profiles[0].name = String(repeating: "Büro am großen Fenster ", count: 4)
          d.message = "Bluetooth is off. Turn it on in Settings."
        }
        let receiver = page == .setup && pages[index - 1] == .setup
        if page == .setup {
          d.profiles[0] = receiver ? Profile() : Profile(name: "Tablet", hid: true)
          d.message = ""
        }
        defer {
          d.profiles[0] = original
          d.message = savedMessage
        }
        NSLog("Rendering %@ %@ (%d)", String(describing: mode), page.rawValue, index)
        let host = NSHostingView(
          rootView: Dashboard(d: d).environment(\.colorScheme, mode).font(
            long ? .system(size: 20) : .body))
        host.appearance = NSAppearance(named: mode == .dark ? .darkAqua : .aqua)
        host.frame = NSRect(x: 0, y: 0, width: 824, height: 692)
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let prefix =
          receiver
          ? "build/Receiver"
          : long
            ? "build/Long"
            : d.firstRun
              ? "build/Welcome" : page == .desk ? "docs/images/desk" : "build/" + page.rawValue
        let path = "\(prefix)-\(mode == .dark ? "dark":"light").png"
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
      }
    }
    if screensOnly { exit(0) }
    render(Mark().frame(width: 820, height: 820).padding(102), "build/icon.png", 1)
    exit(0)
  }
  let delegate = AppDelegate()
  app.delegate = delegate
  app.setActivationPolicy(.regular)
  app.run()
}
