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
      ("Open KeyRaft", #selector(show)), ("Toggle sharing", #selector(toggle)),
      ("Quit KeyRaft", #selector(quit)),
    ] {
      let entry = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
      entry.target = self
    }
    item.menu = menu
    show()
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
    print("Profile and monitor round-trip checks passed")
    exit(0)
  }
  if CommandLine.arguments.contains("--art") {
    let d = Desk(demo: true)
    for mode in [ColorScheme.light, .dark] {
      render(
        Dashboard(d: d).environment(\.colorScheme, mode),
        "docs/images/desk-\(mode == .dark ? "dark":"light").png", 2)
    }
    render(Mark().frame(width: 820, height: 820).padding(102), "build/icon.png", 1)
    exit(0)
  }
  let delegate = AppDelegate()
  app.delegate = delegate
  app.setActivationPolicy(.regular)
  app.run()
}
