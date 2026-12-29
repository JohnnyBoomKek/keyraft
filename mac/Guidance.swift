import ServiceManagement
import SwiftUI

extension Desk {
  var diagnostics: String {
    let os = ProcessInfo.processInfo.operatingSystemVersion
    return """
      KeyRaft · macOS \(os.majorVersion).\(os.minorVersion)
      Bluetooth: \(radio.text)
      Accessibility: \(trusted ? "allowed" : "off")
      Monitor helper: \(DDC.helper == nil ? "missing" : "installed")
      Mode: \(p.mode)
      Connection: \(p.console ? "none" : p.hid ? "direct" : "receiver")
      Shortcut conflicts: \(!shortcutMessage.isEmpty)
      """
  }
  func moveDevice(_ offset: Int) {
    let to = index + offset
    guard idle, !busy, profiles.indices.contains(to) else { return }
    profiles.swapAt(index, to)
    index = to
  }
  func forget() {
    guard idle, !busy else { return }
    engine.cancelPairing()
    pairingUntil = nil
    let old = index
    index = 0
    if profiles.count == 1 {
      profiles = [Profile()]
      firstRun = true
      page = .desk
      if !demo { UserDefaults.standard.removeObject(forKey: "profiles") }
    } else {
      profiles.remove(at: old)
    }
    choose(0)
    devices = []
    applyShortcut()
  }
  func saveRecovery(_ value: Profile?) {
    recovery = value
    guard !demo else { return }
    // Only display routing data is needed after a restart.
    if var copy = value {
      copy.address = ""
      copy.name = ""
      UserDefaults.standard.set(try? JSONEncoder().encode(copy), forKey: "restoreDisplay")
    } else {
      UserDefaults.standard.removeObject(forKey: "restoreDisplay")
    }
  }
  func clearTrial() {
    trialTimer?.invalidate()
    trialTimer = nil
    trialDeadline = nil
    trial = nil
    seconds = 0
  }
  func finishTrial() {
    guard let profile = trial else { return }
    clearTrial()
    guard recovery != nil else {
      cancelTrialRead()
      return
    }
    trialReturning = profile
    switchDisplay(profile, home: true)
  }
  func beginTrial() {
    guard !demo, idle, !busy, p.usesDisplay, p.validMonitor, trial == nil, recovery == nil else {
      return
    }
    armTrial()
    switchDisplay(p, home: false)
  }
  func tickTrial(now: ContinuousClock.Instant = .now) {
    guard let deadline = trialDeadline else { return }
    guard now < deadline else {
      finishTrial()
      return
    }
    let left = (deadline - now).components
    let remaining = Int(left.seconds) + (left.attoseconds > 0 ? 1 : 0)
    if seconds != remaining { seconds = remaining }
  }
  func armTrial(now: ContinuousClock.Instant = .now) {
    trial = p
    seconds = 15
    trialDeadline = now + .seconds(seconds)
    trialSawAway = false
    let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] timer in
      MainActor.assumeIsolated {
        guard let self else {
          timer.invalidate()
          return
        }
        self.tickTrial()
      }
    }
    trialTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
}

struct Practice: View {
  @ObservedObject var d: Desk
  @State private var sample = ""
  @State private var clicked = false
  @FocusState private var focused: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Practice returning").font(.title2.bold())
      Text(
        "Type a few letters, then press Control + Shift + Escape. To try the mouse too, click the target. Nothing you type is saved."
      )
      TextField("Try typing here", text: $sample).textFieldStyle(.roundedBorder).focused($focused)
        .accessibilityLabel("Practice typing")
      Button(clicked ? "Target clicked ✓" : "Click this target") {
        clicked = true
        focused = true
      }
      if d.practiced { Label("You’re ready to return.", systemImage: "checkmark.circle") }
      Button("Return control here") {
        d.practiced = true
        sample = ""
      }
      .keyboardShortcut(.escape, modifiers: [.control, .shift])
      Button("Done") { d.practice = false }.keyboardShortcut(.defaultAction)
    }.frame(width: 380).padding(24).onAppear { focused = true }

  }
}

struct LocalSettings: View {
  @ObservedObject var d: Desk
  @State private var login = SMAppService.mainApp.status == .enabled
  @State private var status = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Toggle(
        "Open KeyRaft at login",
        isOn: Binding(
          get: { login },
          set: { on in
            do {
              if on {
                try SMAppService.mainApp.register()
              } else {
                try SMAppService.mainApp.unregister()
              }
              status = ""
            } catch { status = error.localizedDescription }
            refresh()
          })
      ).onAppear { refresh() }
      if !status.isEmpty { Text(status).font(.callout) }
      Button("Save troubleshooting summary…") {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "KeyRaft.txt"
        if panel.runModal() == .OK, let url = panel.url {
          do { try d.diagnostics.write(to: url, atomically: true, encoding: .utf8) } catch {
            status = error.localizedDescription
          }
        }
      }
      Text(
        "Saves settings and permission status locally. Excludes device names, addresses, serial numbers and typed text."
      ).font(.caption)
    }.card()
  }
  func refresh() {
    let state = SMAppService.mainApp.status
    login = state == .enabled || state == .requiresApproval
    if state == .requiresApproval {
      status = "Allow KeyRaft in System Settings → General → Login Items."
    }
  }
}
