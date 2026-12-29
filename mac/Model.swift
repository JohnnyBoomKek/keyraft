import AppKit
import SwiftUI

struct Profile: Codable, Identifiable {
  var id = UUID()
  var name = "Second computer"
  var address = ""
  var hid = false
  var speed = 1.0
  var invert = false
  var monitor = false
  // Missing values keep profiles from earlier releases readable.
  var keepDisplayAwake: Bool?
  var returnAttempts: Int?
  var attempts: Int { min(3, max(1, returnAttempts ?? 3)) }
  var serial = ""
  var home = "15"
  var away = "17"
  var valid: Bool {
    address.range(of: "^[0-9A-Fa-f]{2}([:-][0-9A-Fa-f]{2}){5}$", options: .regularExpression) != nil
  }
  var validMonitor: Bool {
    !serial.isEmpty && serial.count <= 100 && !serial.contains("\n") && (UInt8(home) ?? 0) > 0
      && (UInt8(away) ?? 0) > 0 && UInt8(home) != UInt8(away)
  }
}
enum Page: String, CaseIterable {
  case desk = "My desk"
  case setup = "Devices"
  case display = "Display"
  case input = "Controls"
  case settings = "Settings"
  var icon: String {
    switch self {
    case .desk: return "rectangle.on.rectangle"
    case .setup: return "laptopcomputer"
    case .display: return "display"
    case .settings: return "gearshape"
    case .input: return "slider.horizontal.3"
    }
  }
}
enum DDC {
  static let queue = DispatchQueue(label: "KeyRaft.display")
  static func run(_ arguments: [String]) throws -> String {
    let app = Process()
    let pipe = Pipe()
    guard
      let path = ["/opt/homebrew/bin/m1ddc", "/usr/local/bin/m1ddc"].first(where: {
        FileManager.default.isExecutableFile(atPath: $0)
      })
    else { throw Failure("Install m1ddc with Homebrew first.") }
    app.executableURL = URL(fileURLWithPath: path)
    app.arguments = arguments
    app.standardOutput = pipe
    app.standardError = pipe
    try app.run()
    DispatchQueue.global().asyncAfter(deadline: .now() + 5) { if app.isRunning { app.terminate() } }
    let result = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    app.waitUntilExit()
    guard app.terminationStatus == 0 else {
      throw Failure(result.isEmpty ? "Monitor unavailable. Check the cable and serial." : result)
    }
    return result
  }
  struct Failure: LocalizedError {
    let message: String
    init(_ s: String) { message = s }
    var errorDescription: String? { message }
  }
  // Access only on the serial display queue. A failed preflight must never switch inputs.
  private static var displayActivity: NSObjectProtocol?
  private static var attempted = false
  static func switchTo(
    _ p: Profile, home: Bool, execute: ([String]) throws -> String = run,
    settle: () -> Void = { Thread.sleep(forTimeInterval: 2) }
  ) throws -> String {
    guard p.validMonitor else { throw Failure("Check the serial and input numbers.") }
    let base = ["display", "serial=" + p.serial]
    let target = home ? p.home : p.away
    if home && !attempted { return "Display unchanged." }
    if !home {
      attempted = false
      let current = try execute(base + ["get", "input"])
      guard Int(current) == Int(p.home) else {
        throw Failure("Current input differs from the Mac input. No switch attempted.")
      }
      attempted = true
      if p.keepDisplayAwake ?? true {
        displayActivity = ProcessInfo.processInfo.beginActivity(
          options: .idleDisplaySleepDisabled,
          reason: "Keep the Mac video signal available during sharing")
      }
    }
    defer {
      if home {
        attempted = false
        if let activity = displayActivity { ProcessInfo.processInfo.endActivity(activity) }
        displayActivity = nil
      }
    }
    // Some displays take several seconds to accept commands on an inactive input.
    var retries = home ? p.attempts - 1 : 0
    while true {
      do {
        _ = try execute(base + ["set", "input", target])
        settle()
        let actual = try execute(base + ["get", "input"])
        guard Int(actual) == Int(target) else {
          throw Failure("Requested input \(target), display reported \(actual).")
        }
        return "Display confirmed input \(target)."
      } catch {
        guard retries > 0 else { throw error }
        retries -= 1
        settle()
      }
    }
  }
}
@MainActor final class Desk: ObservableObject {
  let engine = KRBridge()
  let demo: Bool
  @Published var page: Page = .desk
  @Published var profiles: [Profile] {
    didSet {
      if !demo, let data = try? JSONEncoder().encode(profiles) {
        UserDefaults.standard.set(data, forKey: "profiles")
      }
    }
  }
  @Published var index = 0 {
    didSet { if !demo { UserDefaults.standard.set(index, forKey: "selected") } }
  }
  @Published var phase = "idle"
  @Published var message = ""
  @Published var displayMessage = ""
  @Published var devices = [[String: String]]()
  @Published var trusted = false
  @Published var shortcut = 0
  @Published var shortcutMessage = ""
  @Published var busy = false
  @Published var askDisplay = false
  @Published var askRemove = false
  @Published var confirmDirect = false
  var p: Profile { profiles[index] }
  var active: Bool { phase == "active" }
  var idle: Bool { phase == "idle" }
  var badge: String { active ? "Sharing" : idle ? "Local control" : "Connecting" }
  var shortcutName: String { shortcut == 0 ? "Off" : "⌃ ⇧ \(shortcut)" }
  private var lastEnd = Date.distantPast
  private var switched: Profile?
  private var displayTask = 0
  private var generation = 0
  var pendingRestore: Bool { switched != nil || busy }
  init(demo: Bool = false) {
    self.demo = demo
    let loaded = UserDefaults.standard.data(forKey: "profiles").flatMap {
      try? JSONDecoder().decode([Profile].self, from: $0)
    }
    profiles =
      demo
      ? [
        Profile(name: "Work computer", address: "02:11:22:33:44:55"),
        Profile(name: "Test computer"),
      ] : ((loaded?.isEmpty == false) ? loaded! : [Profile()])
    trusted = demo || KRBridge.trusted()
    if demo {
      message = "Test the connection before you share."
      shortcut = 4
      return
    }
    engine.changed = { [weak self] phase, text in self?.transition(phase, text) }
    engine.shortcut = { [weak self] in self?.toggle() }
    index = min(max(0, UserDefaults.standard.integer(forKey: "selected")), profiles.count - 1)
    shortcut = UserDefaults.standard.integer(forKey: "hotkey")
    applyShortcut()
    NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in Task { @MainActor in self?.trusted = KRBridge.trusted() } }
  }
  func applyShortcut() {
    guard !demo else { return }
    engine.hotKey = shortcut
    if engine.registerShortcut() {
      shortcutMessage = ""
      UserDefaults.standard.set(shortcut, forKey: "hotkey")
    } else {
      shortcutMessage = "Shortcut unavailable. Pick a different number."
      shortcut = 0
      engine.hotKey = 0
      UserDefaults.standard.set(0, forKey: "hotkey")
    }
  }
  func choose(_ i: Int) {
    guard idle && !busy && profiles.indices.contains(i) else { return }
    index = i
    message = ""
    displayMessage = ""
  }
  func transition(_ state: String, _ text: String) {
    phase = state
    message = text
    if active && p.monitor {
      switched = p
      switchDisplay(p, home: false)
    }
    if idle {
      lastEnd = Date()
      if let target = switched {
        switched = nil
        switchDisplay(target, home: true)
      }
    }
  }
  func switchDisplay(_ profile: Profile, home: Bool) {
    displayMessage = home ? "Restoring Mac input…" : "Checking monitor input…"
    busy = true
    displayTask += 1
    let task = displayTask
    DDC.queue.async {
      let result = Result { try DDC.switchTo(profile, home: home) }
      DispatchQueue.main.async {
        guard task == self.displayTask else { return }
        self.busy = false
        switch result {
        case .success(let s): self.displayMessage = s
        case .failure(let e):
          self.displayMessage = e.localizedDescription + " Use the monitor controls if needed."
          if !home && self.active {
            self.engine.stop()
            self.message = e.localizedDescription
          }
        }
      }
    }
  }
  func inspect() {
    busy = true
    displayMessage = "Reading display…"
    let serial = p.serial
    DDC.queue.async {
      let result = Result {
        try DDC.run(
          serial.isEmpty
            ? ["display", "list", "all"] : ["display", "serial=" + serial, "get", "input"])
      }
      DispatchQueue.main.async {
        self.busy = false
        switch result {
        case .success(let s): self.displayMessage = serial.isEmpty ? s : "Current input · " + s
        case .failure(let e): self.displayMessage = e.localizedDescription
        }
      }
    }
  }
  func toggle() {
    if !idle {
      generation += 1
      engine.stop()
      if !idle {
        phase = "idle"
        message = "Cancelled."
      }
      return
    }
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first(where: { $0.title == "KeyRaft" })?.makeKeyAndOrderFront(nil)
    page = .desk
    if !p.valid {
      page = .setup
      return
    }
    if !trusted {
      KRBridge.requestAccess()
      return
    }
    if p.hid {
      confirmDirect = true
      return
    }
    start(test: false)
  }
  func start(test: Bool) {
    guard idle && !busy && p.valid else { return }
    if !test && p.monitor && !p.validMonitor {
      page = .display
      displayMessage = "Enter a serial and two distinct input codes."
      return
    }
    if Date().timeIntervalSince(lastEnd) < 2.5 {
      message = "Bluetooth is resetting. Try again in three seconds."
      return
    }
    engine.sensitivity = p.speed
    engine.invertScroll = p.invert
    phase = "connecting"
    message =
      test ? "Testing the connection without sharing input…" : "Waiting for the selected device…"
    generation += 1
    let ticket = generation
    let peer = p
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
      guard let self, self.generation == ticket, self.phase == "connecting" else { return }
      self.engine.connect(
        peer.address.replacingOccurrences(of: ":", with: "-"), test: test, hid: peer.hid)
    }
  }
}
