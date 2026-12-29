import AppKit
import Combine
import SwiftUI

struct Profile: Codable, Identifiable {
  var id = UUID()
  var name = "Second computer"
  var address = ""
  var hid = false
  var speed = 1.0
  var invert = false
  var monitor = false
  var displayOnly: Bool?
  var digit: Int?
  var console: Bool { displayOnly == true }
  var usesDisplay: Bool { monitor || console }
  enum Mode: Hashable { case input, combined, display }
  var mode: Mode {
    get { console ? .display : monitor ? .combined : .input }
    set {
      displayOnly = newValue == .display
      monitor = newValue == .combined
    }
  }
  var displayStatus: String {
    switch mode {
    case .input: return "Display switching is off. The monitor stays on its current input."
    case .combined: return "Display switching is on. The monitor switches when sharing starts."
    case .display: return "Display switching is on. The keyboard and mouse stay on this Mac."
    }
  }
  func port(_ code: String) -> String {
    code.isEmpty ? "Unassigned" : "Input " + code
  }
  var deviceLabel: String {
    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return clean.isEmpty ? "Unnamed device" : clean
  }
  var icon: String { console ? "gamecontroller" : hid ? "ipad" : "laptopcomputer" }
  var actionTitle: String {
    if console { return validMonitor ? "Switch display" : "Set up display" }
    if !valid || (monitor && !validMonitor) { return "Finish setup" }
    return monitor ? "Share & switch" : "Share input"
  }
  var detail: String {
    if console { return validMonitor ? "Display only · \(port(away))" : "Set up display" }
    if !valid { return "Set up connection" }
    return monitor ? "Keyboard and mouse · \(port(away))" : "Keyboard and mouse"
  }
  // Missing values keep profiles from earlier releases readable.
  var keepDisplayAwake: Bool?
  var returnAttempts: Int?
  var attempts: Int { min(3, max(1, returnAttempts ?? 3)) }
  var serial = ""
  var home = ""
  var away = ""
  var swapModifiers: Bool?
  var linkChecked: Date?
  var monitorChecked: Date?
  var alternateInput: Bool?
  var control: String { alternateInput == true ? "input-alt" : "input" }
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
    guard let path = helper else {
      throw Failure(
        "Monitor control needs m1ddc. See the monitor guide or use keyboard and mouse only.")
    }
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
    _ p: Profile, home: Bool, explicit: Bool = false, knownInputs: Set<Int> = [],
    execute: ([String]) throws -> String = run,
    beforeWrite: () throws -> Void = {},
    settle: () -> Void = { Thread.sleep(forTimeInterval: 2) }
  ) throws -> String {
    guard p.validMonitor else { throw Failure("Check the serial and input numbers.") }
    let base = ["display", "serial=" + p.serial]
    let target = home ? p.home : p.away
    if home && !attempted && !explicit { return "Display unchanged." }
    if !home {
      if let activity = displayActivity { ProcessInfo.processInfo.endActivity(activity) }
      displayActivity = nil
      attempted = false
      let current = try read(p, execute: execute)
      guard let code = Int(current), code == Int(p.home) || knownInputs.contains(code) else {
        throw Failure("The current input is not configured. No switch attempted.")
      }
      try beforeWrite()
      attempted = true
      if !p.console && (p.keepDisplayAwake ?? true) {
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
        if home { try requireScreen(p.serial, execute: execute) }
        _ = try execute(base + ["set", p.control, target])
        settle()
        let actual = try execute(base + ["get", p.control])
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
      for i in profiles.indices {
        guard let old = oldValue.first(where: { $0.id == profiles[i].id }) else { continue }
        let next = profiles[i]
        if old.address != next.address || old.hid != next.hid { profiles[i].linkChecked = nil }
        if old.serial != next.serial || old.control != next.control || old.home != next.home
          || old.away != next.away
        {
          profiles[i].monitorChecked = nil
        }
      }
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
  @Published var screens = [ScreenChoice]()
  @Published var detectedInput: String?
  @Published var learningOther = false
  @Published var radio: RadioStatus = .permission
  @Published var pairingUntil: Date?
  @Published private(set) var discoverySession = UUID()
  @Published var practice = false
  @Published var practiced = false
  @Published var waitingForHome = false
  @Published var verifiedHome = 0
  @Published var recovery: Profile?
  @Published var trial: Profile?
  @Published var trialReturning: Profile?
  @Published var askTrial = false
  @Published var trialConfirm = false
  @Published var seconds = 0
  @Published var lastPicture = ""
  var trialTimer: Timer?
  var trialDeadline: ContinuousClock.Instant?
  var trialSawAway = false
  var probing = false
  @Published var firstRun = false
  @Published var devices = [[String: String]]()
  @Published private(set) var trusted = false
  private var permissionMonitor: AnyCancellable?
  var accessibilityStatus: String {
    trusted ? "Accessibility allowed" : "Accessibility needed for sharing"
  }
  @Published var shortcut = 0
  @Published var homeKey = 0
  @Published var displayed: UUID?
  var displayProfile: Profile? {
    profiles.first { $0.id == displayed && $0.usesDisplay && $0.validMonitor }
      ?? (p.usesDisplay && p.validMonitor
        ? p : profiles.first { $0.usesDisplay && $0.validMonitor })
  }
  let homeName = "This Mac"
  var keys: [Int] { [homeKey, shortcut] + profiles.map { $0.digit ?? 0 } }
  func keyLabel(_ value: Int) -> String { value == 0 ? "Off" : "⌃ ⇧ \(value)" }
  @Published var shortcutMessage = ""
  @Published private(set) var registeredKeys = Set<Int>()
  func activeDigit(_ key: Int) -> Int { demo || registeredKeys.contains(key) ? key : 0 }
  @Published var busy = false
  @Published var askDisplay = false
  @Published var askLearn = false
  @Published var askRemove = false
  @Published var confirmDirect = false
  var p: Profile { profiles[index] }
  var active: Bool { phase == "active" }
  var idle: Bool { phase == "idle" }
  var badge: String {
    if active { return "Controlling " + p.deviceLabel }
    if !idle { return "Connecting" }
    if let device = profiles.first(where: { $0.id == displayed && $0.console }) {
      return "Input on Mac · Display on " + device.name
    }
    return "Local control"
  }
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
        Profile(
          name: "Work computer", address: "02:11:22:33:44:55", monitor: true, digit: 2,
          serial: "demo", home: "15", away: "17"),
        Profile(
          name: "Game console", displayOnly: true, digit: 3, serial: "demo", home: "15", away: "18"),
      ] : ((loaded?.isEmpty == false) ? loaded! : [Profile()])
    firstRun = !demo && loaded == nil
    engine.interrupted = { [weak self] in self?.interruptSetup() }
    trusted = demo || KRBridge.trusted()
    radio = demo ? .ready : (firstRun || p.console ? .permission : .current)
    if demo {
      message = "Test the connection before you share."
      homeKey = 1
      return
    }
    if let data = UserDefaults.standard.data(forKey: "restoreDisplay"),
      let saved = try? JSONDecoder().decode(Profile.self, from: data), saved.validMonitor
    {
      recovery = saved
      displayMessage =
        "A previous switch was interrupted. Use the monitor buttons for input " + saved.home
        + " or choose Restore picture."
    }
    verifiedHome = UserDefaults.standard.integer(forKey: "verifiedHome")
    engine.changed = { [weak self] phase, text in self?.transition(phase, text) }
    engine.shortcut = { [weak self] digit in self?.pressed(digit) }
    index = min(max(0, UserDefaults.standard.integer(forKey: "selected")), profiles.count - 1)
    homeKey = UserDefaults.standard.integer(forKey: "homeKey")
    shortcut = UserDefaults.standard.integer(forKey: "hotkey")
    applyShortcut()
    observeAccessibility()
  }

  // The user can change access in System Settings while KeyRaft stays in the background.
  // Only an explicit click on Allow should trigger a system permission prompt.
  func observeAccessibility(
    interval: TimeInterval = 1, read: @escaping () -> Bool = { KRBridge.trusted() }
  ) {
    let activated = NotificationCenter.default.publisher(
      for: NSApplication.didBecomeActiveNotification
    )
    .map { _ in () }
    permissionMonitor = Timer.publish(every: interval, on: .main, in: .common)
      .autoconnect().map { _ in () }.merge(with: activated)
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in self?.refreshAccessibility(read()) }
  }

  func refreshAccessibility(_ allowed: Bool) {
    if !demo && !firstRun && !p.console && (page == .setup || page == .settings || active) {
      let now = RadioStatus.current
      if radio != now {
        if message == radio.text { message = "" }
        radio = now
      }
    }
    guard allowed != trusted else { return }
    trusted = allowed
    if CommandLine.arguments.contains("--diagnose") {
      NSLog("KeyRaft accessibility changed to %d", allowed ? 1 : 0)
    }
    if !allowed && active { engine.stop() }
    if idle && message.localizedCaseInsensitiveContains("Accessibility") { message = "" }
  }

  func requestAccessibility() {
    refreshAccessibility(KRBridge.trusted())
    if !trusted { KRBridge.requestAccess() }
  }

  var pairedName: String? {
    let address = p.address.lowercased().replacingOccurrences(of: "-", with: ":")
    return devices.first {
      $0["address"]?.lowercased().replacingOccurrences(of: "-", with: ":") == address
    }?["name"]
  }
  func checkRadio() -> Bool {
    if !demo { radio = .current }
    guard radio == .ready else {
      message = radio.text
      page = .setup
      return false
    }
    return true
  }
  func applyShortcut() {
    guard !demo else { return }
    engine.removeShortcut()
    registeredKeys.removeAll()
    var failed: [String] = []
    for key in keys where key != 0 {
      if engine.registerDigit(key) {
        registeredKeys.insert(key)
      } else {
        failed.append(keyLabel(key))
      }
    }
    shortcutMessage =
      failed.isEmpty ? "" : "Shortcut unavailable: " + failed.joined(separator: ", ")
    UserDefaults.standard.set(shortcut, forKey: "hotkey")
    UserDefaults.standard.set(homeKey, forKey: "homeKey")
  }
  func pressed(_ key: Int) {
    guard key > 0 else { return }
    if practice || trial != nil || trialReturning != nil || waitingForHome || trialConfirm
      || askTrial
    {
      if key == homeKey {
        if trial != nil { finishTrial() }
        if waitingForHome {
          verifiedHome = homeKey
          waitingForHome = false
          if !demo { UserDefaults.standard.set(homeKey, forKey: "verifiedHome") }
          shortcutMessage = "Return shortcut worked. You can switch now."
        }
      }
      return
    }
    if key == homeKey {
      returnHome()
    } else if key == shortcut {
      toggle()
    } else if let i = profiles.firstIndex(where: { $0.digit == key }) {
      route(i)
    }
  }
  func returnHome() {
    guard !practice else { return }
    if !idle {
      toggle()
      return
    }
    if trial != nil {
      finishTrial()
      return
    }
    guard let target = recovery ?? displayProfile else { return }
    switchDisplay(target, home: true, explicit: true)
  }
  func route(_ i: Int) {
    guard !firstRun, !practice, trial == nil, trialReturning == nil, !busy || !idle,
      profiles.indices.contains(i)
    else { return }
    let target = profiles[i]
    if target.usesDisplay, let saved = recovery, saved.serial != target.serial {
      displayMessage = "Return to the original monitor before switching another one."
      return
    }
    if target.console {
      if !demo && activeDigit(homeKey) != 0 && verifiedHome != homeKey && target.validMonitor {
        if !idle { toggle() }
        waitingForHome = true
        page = .input
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.title == "KeyRaft" })?.makeKeyAndOrderFront(nil)
        return
      }
      if !target.validMonitor && idle && !busy {
        choose(i)
        page = .display
        return
      }
      if activeDigit(homeKey) == 0 {
        if !idle { toggle() }
        page = .input
        shortcutMessage = "Set an available shortcut for This Mac before switching to a console."
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.title == "KeyRaft" })?.makeKeyAndOrderFront(nil)
        return
      }
      guard target.validMonitor else {
        if idle && !busy {
          choose(i)
          page = .display
        }
        return
      }
      // Release the input filter before changing the picture. Avoid an intermediate
      // home write when the new destination uses the same monitor.
      if !idle {
        if switched?.serial == target.serial { switched = nil }
        toggle()
      }
      index = i
      message = ""
      switchDisplay(target, home: false, explicit: true)
    } else if idle && !busy {
      choose(i)
      toggle()
    } else if !idle && index != i {
      message = "Return control before sharing with a different computer."
    }
  }
  enum DeviceKind { case linux, bluetooth, video }
  func addDevice(_ kind: DeviceKind) {
    guard idle && !busy else { return }
    let source = displayProfile ?? p
    let device: Profile
    switch kind {
    case .linux: device = Profile(name: "Second computer")
    case .bluetooth: device = Profile(name: "Tablet", hid: true)
    case .video:
      device = Profile(
        name: "Game console", displayOnly: true,
        serial: source.serial, home: source.home, away: "", alternateInput: source.alternateInput)
    }
    if firstRun {
      profiles = [device]
      index = 0
      firstRun = false
    } else {
      profiles.append(device)
      choose(profiles.count - 1)
    }
    page = .setup
  }
  func choose(_ i: Int) {
    guard idle && !busy && profiles.indices.contains(i) else { return }
    if i != index {
      engine.cancelPairing()
      pairingUntil = nil
    }
    index = i
    detectedInput = nil
    message = ""
    displayMessage = ""
  }
  private func interruptSetup() {
    if trial != nil && recovery == nil { finishTrial() }
    // Invalidate the delayed start even if connect() has not reached the bridge.
    generation += 1
    discoverySession = UUID()
    if phase == "connecting" || pairingUntil != nil || confirmDirect {
      message = "Connection cancelled. Choose your device to try again."
    }
    if phase == "connecting" { phase = "idle" }
    pairingUntil = nil
    probing = false
    confirmDirect = false
  }
  func transition(_ state: String, _ text: String) {
    if state == "idle" && probing {
      probing = false
      if text.hasPrefix("Receiver ready") || text.hasPrefix("Bluetooth connected.") {
        profiles[index].linkChecked = Date()
      }
    }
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
  func cancelTrialRead() {
    // The serial queue may still be reading the monitor. Revoke its write
    // before allowing a new trial, even for the same profile.
    displayTask += 1
    busy = false
    displayMessage = "Test stopped before switching. Your picture stayed here."
  }

  func prepareDisplayWrite(_ profile: Profile) -> @MainActor () throws -> Void {
    let task = displayTask
    let deadline = trialDeadline
    return {
      guard self.displayTask == task else { throw DDC.Failure("Switch cancelled.") }
      if let deadline, ContinuousClock.now >= deadline {
        throw DDC.Failure("The monitor took too long to respond. No switch attempted.")
      }
      self.saveRecovery(profile)
    }
  }

  func switchDisplay(_ profile: Profile, home: Bool, explicit: Bool = false) {
    let known = Set(
      profiles.filter {
        $0.usesDisplay && $0.validMonitor && $0.serial == profile.serial && $0.home == profile.home
          && $0.control == profile.control
      }.compactMap { Int($0.away) })
    let testing = trial != nil
    let wasAway = trialSawAway
    displayMessage = home ? "Restoring Mac input…" : "Checking monitor input…"
    busy = true
    displayTask += 1
    let task = displayTask
    let prepare = prepareDisplayWrite(profile)
    DDC.queue.async {
      if home {
        let wake = Process()
        wake.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        wake.arguments = ["-u", "-t", "5"]
        try? wake.run()
      }
      let result = Result {
        try DDC.switchTo(
          profile, home: home, explicit: explicit, knownInputs: testing ? [] : known,
          beforeWrite: {
            try DispatchQueue.main.sync { try prepare() }
          })
      }
      DispatchQueue.main.async {
        guard task == self.displayTask else { return }
        self.busy = false
        switch result {
        case .success(let s):
          if home { self.saveRecovery(nil) }
          self.lastPicture =
            s.hasPrefix("Display confirmed") ? profile.port(home ? profile.home : profile.away) : ""
          if !home && self.trial != nil { self.trialSawAway = true }
          if home && self.trialReturning != nil {
            self.trialConfirm = wasAway
            self.trialReturning = nil
          }
          self.displayed = home ? nil : profile.id
          self.displayMessage = s
        case .failure(let e):
          self.lastPicture = ""
          self.displayMessage =
            e.localizedDescription + " Use the monitor buttons to choose input " + profile.home
            + "."
          if home { self.trialReturning = nil }
          if self.trial != nil {
            if self.recovery != nil {
              self.finishTrial()
            } else {
              self.clearTrial()
            }
          }
          if !home && self.active {
            self.engine.stop()
            self.message = e.localizedDescription
          }
        }
      }
    }
  }
  func inspect(read: Bool = false, delay: Int = 0) {
    guard !demo && idle && !busy else { return }
    busy = true
    displayTask += 1
    let task = displayTask
    let profile = p
    learningOther = delay > 0
    detectedInput = nil
    displayMessage =
      delay > 0
      ? "Switch using the monitor buttons now. Reading in 15 seconds…"
      : read ? "Checking the current input…" : "Finding monitors…"
    DDC.queue.asyncAfter(deadline: .now() + .seconds(delay)) {
      let result = Result { () throws -> ([ScreenChoice], String?) in
        if read { return ([], try DDC.read(profile)) }
        return (try DDC.discover(), nil)
      }
      DispatchQueue.main.async {
        guard task == self.displayTask else { return }
        self.busy = false
        guard self.p.id == profile.id else { return }
        switch result {
        case .success(let (choices, value)):
          if let value {
            self.detectedInput = value
            self.displayMessage =
              self.learningOther && value == profile.home
              ? "The monitor still reports this Mac. Try again and switch to the other device before the timer ends."
              : "The monitor reports input " + value
                + ". Switching and returning still need a test."
          } else {
            self.screens = choices
            if choices.count == 1 && self.p.serial.isEmpty {
              self.profiles[self.index].serial = choices[0].id
            }
            self.displayMessage =
              choices.contains(where: { $0.id == self.p.serial })
              ? "" : "Choose a connected monitor."
          }
        case .failure(let e):
          if !read { self.screens = [] }
          self.displayMessage = e.localizedDescription
        }
      }
    }
  }
  func toggle() {
    guard !firstRun, !practice, trial == nil, trialReturning == nil else { return }
    if !idle {
      generation += 1
      engine.stop()
      if !idle {
        phase = "idle"
        message = "Cancelled."
      }
      return
    }
    if p.console {
      route(index)
      return
    }
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first(where: { $0.title == "KeyRaft" })?.makeKeyAndOrderFront(nil)
    page = .desk
    if !p.valid {
      page = .setup
      return
    }
    guard checkRadio() else { return }
    refreshAccessibility(KRBridge.trusted())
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
    guard trial == nil, trialReturning == nil, !practice else { return }
    guard idle && !busy && !p.console && p.valid && checkRadio() else { return }
    if !test && p.monitor, let saved = recovery, saved.serial != p.serial {
      displayMessage = "Return to the original monitor first."
      return
    }
    if !test && p.monitor && !p.validMonitor {
      page = .display
      displayMessage = "Choose a monitor and save both inputs first."
      return
    }
    if Date().timeIntervalSince(lastEnd) < 2.5 {
      message = "Bluetooth is resetting. Try again in three seconds."
      return
    }
    pairingUntil = nil
    probing = test
    engine.destination = String(p.deviceLabel.prefix(24))
    engine.swapModifiers = p.swapModifiers ?? false
    engine.sensitivity = p.speed
    engine.invertScroll = p.invert
    phase = "connecting"
    message =
      test ? "Testing \(p.name) without sharing input…" : "Connecting to \(p.name)…"
    let peer = p
    scheduleConnection { [weak self] in
      guard let self else { return }
      guard self.checkRadio() else {
        self.phase = "idle"
        self.probing = false
        return
      }
      self.engine.connect(
        peer.address.replacingOccurrences(of: ":", with: "-"), test: test, hid: peer.hid)
    }
  }
  func scheduleConnection(_ connect: @escaping @MainActor () -> Void) {
    generation += 1
    let ticket = generation
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
      guard let self, self.generation == ticket, self.phase == "connecting" else { return }
      connect()
    }
  }
}
