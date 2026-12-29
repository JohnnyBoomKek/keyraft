import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  var window: NSWindow!
  var desk: Desk!
  var item: NSStatusItem!
  func applicationDidFinishLaunching(_ note: Notification) {
    desk = Desk()
    let checkDirect = CommandLine.arguments.contains("--check-direct")
    if checkDirect || CommandLine.arguments.contains("--check-link") {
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
      contentRect: NSRect(x: 0, y: 0, width: 824, height: 632),
      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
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
    func add(_ name: String, _ selector: Selector, key: Int = 0) -> NSMenuItem {
      let title = desk.activeDigit(key) > 0 ? name + "    " + desk.keyLabel(key) : name
      let entry = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
      entry.target = self
      return entry
    }
    _ = add(desk.homeName, #selector(home), key: desk.homeKey)
    for (i, profile) in desk.profiles.enumerated() {
      add(
        profile.name + " · " + profile.actionTitle, #selector(selectProfile(_:)),
        key: profile.digit ?? 0
      ).tag = i
    }
    menu.addItem(.separator())
    _ = add("Open KeyRaft", #selector(show))
    _ = add("Settings…", #selector(settings))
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
    if desk.idle && !desk.busy { desk.page = .settings }
    show()
  }
  @objc func quit() {
    desk.engine.stop()
    NSApp.terminate(nil)
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    desk.engine.stop()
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
  if CommandLine.arguments.contains("--unit") {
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
    let setup = Desk(demo: true)
    setup.addDevice(.bluetooth)
    precondition(setup.p.hid && setup.p.mode == .input && !setup.p.usesDisplay)
    setup.addDevice(.linux)
    precondition(!setup.p.hid && setup.p.mode == .input)
    setup.addDevice(.video)
    precondition(setup.p.console && setup.p.away.isEmpty)
    let target = Profile(address: "02:11:22:33:44:55", serial: "demo")
    precondition(target.valid && target.validMonitor)
    precondition(!Profile(address: "invalid").valid)
    precondition(!Profile(serial: "x", home: "15", away: "15").validMonitor)
    precondition(!Profile(serial: "x", away: "0").validMonitor)
    var legacy = try! JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(target))
    precondition(legacy.attempts == 3 && legacy.keepDisplayAwake == nil)
    legacy.returnAttempts = 0
    precondition(legacy.attempts == 1)
    legacy.returnAttempts = 20
    precondition(legacy.attempts == 3)
    var writes: [String] = []
    var input = "15"
    let fake: ([String]) throws -> String = { args in
      if args.contains("set") {
        input = args.last!
        writes.append(input)
      }
      return input
    }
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
    let console = Profile(name: "Console", displayOnly: true, digit: 3, serial: "demo", away: "18")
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
    print("Profile, console routing, monitor round-trip and recovery checks passed")
    exit(0)
  }
  if CommandLine.arguments.contains("--art") {
    let d = Desk(demo: true)
    // AppKit-backed controls and scroll views need a native hosting view.
    for mode in [ColorScheme.light, .dark] {
      for page in [Page.desk, .settings, .display, .setup, .input] {
        d.page = page
        let original = d.profiles[0]
        if page == .setup {
          d.profiles[0] = Profile(name: "Tablet", hid: true)
          d.message = ""
        }
        defer { d.profiles[0] = original }
        let host = NSHostingView(rootView: Dashboard(d: d).environment(\.colorScheme, mode))
        host.appearance = NSAppearance(named: mode == .dark ? .darkAqua : .aqua)
        host.frame = NSRect(x: 0, y: 0, width: 824, height: 632)
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let prefix = page == .desk ? "docs/images/desk" : "build/" + page.rawValue
        let path = "\(prefix)-\(mode == .dark ? "dark":"light").png"
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
      }
    }
    render(Mark().frame(width: 820, height: 820).padding(102), "build/icon.png", 1)
    exit(0)
  }
  let delegate = AppDelegate()
  app.delegate = delegate
  app.setActivationPolicy(.regular)
  app.run()
}
