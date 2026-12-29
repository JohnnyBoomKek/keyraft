import SwiftUI

// Inspect only the test window. SwiftUI can supply attributed strings for
// AppKit label selectors, so avoid coercing their results directly to String.
@MainActor
func text(_ element: NSObject, _ key: String) -> String {
  guard element.responds(to: NSSelectorFromString(key)) else { return "" }
  let value = element.value(forKey: key)
  return (value as? NSAttributedString)?.string ?? (value as? String) ?? ""
}

@MainActor
func find(_ element: AnyObject, _ role: String, _ name: String) -> AnyObject? {
  if element.accessibilityRole?()?.rawValue == role, let object = element as? NSObject {
    for key in ["accessibilityLabel", "accessibilityTitle"] {
      let label = text(object, key)
      if label == name || label.hasPrefix(name + ", ") { return element }
    }
  }
  for child in element.accessibilityChildren?() ?? [] {
    if let match = find(child as AnyObject, role, name) { return match }
  }
  return nil
}

@MainActor
func report(_ element: AnyObject) {
  let role = element.accessibilityRole?()?.rawValue ?? "?"
  let name = (element as? NSObject).map { text($0, "accessibilityLabel") } ?? ""
  FileHandle.standardError.write(Data("Test window: \(role) \(name)\n".utf8))
  for child in element.accessibilityChildren?() ?? [] { report(child as AnyObject) }
}

MainActor.assumeIsolated {
  let hosted = ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted"
  NSApplication.shared.setActivationPolicy(hosted ? .regular : .prohibited)
  NSApplication.shared.finishLaunching()
  let desk = Desk(demo: true)
  desk.firstRun = true
  desk.refreshAccessibility(false)
  let host = NSHostingView(rootView: Dashboard(d: desk))
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 824, height: 692),
    styleMask: .titled, backing: .buffered, defer: false)
  window.contentView = host
  if hosted {
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApplication.shared.activate(ignoringOtherApps: true)
  } else {
    window.alphaValue = 0
    window.orderBack(nil)
  }
  defer { window.orderOut(nil) }
  host.layoutSubtreeIfNeeded()
  window.display()
  _ = NSApplication.shared.accessibilityWindows()
  _ = window.accessibilityChildren()
  _ = host.accessibilityHitTest(window.convertPoint(toScreen: NSPoint(x: 400, y: 150)))

  // Querying children starts lazy creation of the SwiftUI accessibility tree.
  @MainActor @discardableResult
  func require(_ role: String, _ name: String) -> AnyObject {
    let deadline = Date(timeIntervalSinceNow: 4)
    repeat {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
      host.layoutSubtreeIfNeeded()
      if let match = find(host, role, name) { return match }
    } while Date() < deadline
    report(host)
    fatalError("Missing \(role) named \(name) on \(desk.page.rawValue)")
  }

  @MainActor func press(_ name: String, role: String = "AXButton") {
    let button = require(role, name)
    precondition(button.accessibilityPerformPress?() == true, "Unable to press \(name)")
  }

  @MainActor func navigate(_ digit: Int, _ page: Page) {
    let event = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: .command,
      timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: String(digit),
      charactersIgnoringModifiers: String(digit), isARepeat: false,
      keyCode: [18, 19, 20, 21, 23][digit - 1])!
    precondition(window.performKeyEquivalent(with: event), "Command-\(digit) not handled")
    require("AXHeading", page.rawValue)
    precondition(desk.page == page)
  }

  require("AXButton", "Try a tablet or phone")
  require("AXButton", "Switch to a console or another video source")
  precondition(find(host, "AXButton", "Devices") == nil)
  press("Control a second computer")
  require("AXHeading", "Devices")
  require("AXTextField", "Device name")
  require("AXButton", "Allow Accessibility")
  require("AXButton", "Test connection")
  require("AXButton", "Practice here")
  require("AXButton", "Input + display")
  press("Display only")
  require("AXButton", "Set up monitor")
  press("Set up monitor")
  press("Advanced monitor settings", role: "AXDisclosureTriangle")
  require("AXTextField", "This computer input code")
  require("AXTextField", "Other device input code")
  press("Devices")
  press("Keyboard & mouse only")
  require("AXButton", "Practice here")
  navigate(4, .input)
  require("AXSlider", "Pointer speed")
  require("AXPopUpButton", "Shortcut for This Mac")
  navigate(5, .settings)
  navigate(1, .desk)
  navigate(2, .setup)
  navigate(3, .display)
  require("AXCheckBox", "Follow input sharing")
  // Use the real practice view without attaching a modal sheet to the desktop.
  let practice = NSHostingView(rootView: Practice(d: desk))
  window.contentView = practice
  practice.layoutSubtreeIfNeeded()
  let escape = NSEvent.keyEvent(
    with: .keyDown, location: .zero,
    modifierFlags: [.control, .shift], timestamp: 0, windowNumber: window.windowNumber,
    context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
    isARepeat: false, keyCode: 53)!
  precondition(!desk.practiced)
  precondition(window.performKeyEquivalent(with: escape), "Practice shortcut not handled")
  precondition(desk.practiced)
  print("Accessibility labels, setup actions, navigation and return practice passed")
}
