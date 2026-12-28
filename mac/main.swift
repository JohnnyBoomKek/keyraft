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
    print("Profile checks passed")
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
