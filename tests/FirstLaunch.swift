import AppKit

// Run only on a disposable hosted desktop, never on the developer's desk.
let env = ProcessInfo.processInfo.environment
guard env["RUNNER_ENVIRONMENT"] == "github-hosted", env["RUNNER_OS"] == "macOS",
  CommandLine.arguments.count == 2
else { exit(2) }
let id = "io.github.johnnyboomkek.keyraft"
let target = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
precondition(Bundle(url: target)?.bundleIdentifier == id)
precondition(NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty)

func waitFor(_ condition: () -> Bool) {
  let end = Date(timeIntervalSinceNow: 20)
  while !condition() {
    precondition(Date() < end, "Launch or termination timed out")
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
  }
}

func showsWindow(_ app: NSRunningApplication) -> Bool {
  guard app.isFinishedLaunching, !app.isTerminated,
    let windows = CGWindowListCopyWindowInfo(
      [.optionOnScreenOnly, .excludeDesktopElements],
      kCGNullWindowID) as? [[String: Any]]
  else { return false }
  return windows.contains { item in
    guard item[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
      item[kCGWindowLayer as String] as? Int == 0,
      let bounds = item[kCGWindowBounds as String] as? [String: CGFloat],
      let width = bounds["Width"], let height = bounds["Height"]
    else { return false }
    return width >= 824 && height >= 610
  }
}

let preferences = UserDefaults.standard
let initial = preferences.persistentDomain(forName: id) ?? [:]
for key in ["profiles", "homeKey", "selected", "restoreDisplay", "hotkey"] {
  precondition(initial[key] == nil, "Runner already has KeyRaft preferences")
}
for attempt in 1...2 {
  var launched: NSRunningApplication?
  NSWorkspace.shared.openApplication(at: target, configuration: .init()) { app, error in
    guard let app else { fatalError("Launch failed: \(String(describing: error))") }
    launched = app
  }
  waitFor { launched != nil }
  let app = launched!
  precondition(app.bundleURL?.resolvingSymlinksInPath().path == target.path)
  waitFor { showsWindow(app) }
  RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
  precondition(showsWindow(app), "Window disappeared")
  precondition(app.terminate())
  waitFor { app.isTerminated }
  let saved = preferences.persistentDomain(forName: id) ?? [:]
  precondition(saved["profiles"] == nil && saved["restoreDisplay"] == nil)
  print("Packaged app launch \(attempt) opened its main window and quit normally.")
}
