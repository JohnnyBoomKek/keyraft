import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  var window: NSWindow!
  var desk: Desk!
  var item: NSStatusItem!
  func applicationDidFinishLaunching(_ note: Notification) {
    desk = Desk()
    if CommandLine.arguments.contains("--check-link") {
      guard let address = ProcessInfo.processInfo.environment["KEYRAFT_PEER"] else { exit(2) }
      desk.engine.changed = { _, text in
        print(text)
        exit(text.hasPrefix("Receiver ready") ? 0 : 1)
      }
      desk.engine.connect(address, test: true, hid: false)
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
    for (title, selector) in [
      ("Open KeyRaft", #selector(show)), ("Settings…", #selector(settings)),
      ("Toggle sharing", #selector(toggle)),
      ("Quit KeyRaft", #selector(quit)),
    ] {
      let entry = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
      entry.target = self
    }
    item.menu = menu
    if CommandLine.arguments.contains("--settings") { settings() } else { show() }
  }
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
    app.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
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
  @objc func toggle() { desk.toggle() }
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
      _ = try DDC.switchTo(target, home: true, execute: { _ in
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
      _ = try DDC.switchTo(legacy, home: true, execute: { _ in
        attempts += 1
        throw DDC.Failure("Disconnected")
      }, settle: {})
      fatalError("Unexpected restoration")
    } catch { precondition(attempts == 1) }
    print("Profile, monitor round-trip and recovery checks passed")
    exit(0)
  }
  if CommandLine.arguments.contains("--art") {
    let d = Desk(demo: true)
    for mode in [ColorScheme.light, .dark] {
      render(
        Dashboard(d: d).environment(\.colorScheme, mode),
        "docs/images/desk-\(mode == .dark ? "dark":"light").png", 2)
    }
    // AppKit-backed controls and scroll views need a native hosting view.
    for mode in [ColorScheme.light, .dark] {
      for page in [Page.settings, .display, .setup, .input] {
        d.page = page
        let host = NSHostingView(rootView: Dashboard(d: d).environment(\.colorScheme, mode))
        host.appearance = NSAppearance(named: mode == .dark ? .darkAqua : .aqua)
        host.frame = NSRect(x: 0, y: 0, width: 824, height: 632)
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let path = "build/\(page.rawValue)-\(mode == .dark ? "dark":"light").png"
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
