import AppKit
import CoreBluetooth

enum RadioStatus: Equatable {
  case permission, denied, restricted, missing, off, starting, ready

  var text: String {
    switch self {
    case .permission: return "Allow Bluetooth to find your devices."
    case .denied: return "Allow KeyRaft under Privacy & Security → Bluetooth."
    case .restricted: return "Bluetooth access is restricted on this Mac."
    case .missing: return "No compatible Bluetooth adapter found on this Mac."
    case .off: return "Turn on Bluetooth to share your keyboard and mouse."
    case .starting: return "Waiting for Bluetooth to start…"
    case .ready: return "Bluetooth is on"
    }
  }
  static func check(_ permission: CBManagerAuthorization, power: @autoclosure () -> Int) -> Self {
    switch permission {
    case .notDetermined: return .permission
    case .restricted: return .restricted
    case .denied: return .denied
    case .allowedAlways:
      switch power() {
      case -1: return .missing
      case 0: return .off
      case 1: return .ready
      default: return .starting
      }
    @unknown default: return .restricted
    }
  }
  static var current: Self { check(CBManager.authorization, power: KRBridge.radioPower()) }
}

struct ScreenChoice: Equatable, Identifiable {
  let name: String
  let id: String
}

extension DDC {
  static var helper: String? {
    ["/opt/homebrew/bin/m1ddc", "/usr/local/bin/m1ddc"].first {
      FileManager.default.isExecutableFile(atPath: $0)
    }
  }
  static func screens(_ listing: String) -> [ScreenChoice] {
    let items = listing.split(separator: "\n").compactMap { line -> ScreenChoice? in
      let value = line.trimmingCharacters(in: .whitespaces)
      guard value.hasPrefix("["), let end = value.firstIndex(of: "]"),
        let start = value.lastIndex(of: "("), start > end, value.last == ")"
      else { return nil }
      let id = String(value[value.index(after: start)..<value.index(before: value.endIndex)])
      let name = value[value.index(after: end)..<start].trimmingCharacters(in: .whitespaces)
      guard !name.isEmpty,
        !["", "0", "unknown", "null", "n/a", "none", "(null)"].contains(id.lowercased()),
        id == id.trimmingCharacters(in: .whitespaces), !id.contains(")")
      else { return nil }
      return ScreenChoice(name: name, id: id)
    }
    let grouped = Dictionary(grouping: items, by: { $0.id.lowercased() })
    return items.filter { grouped[$0.id.lowercased()]?.count == 1 }
  }
  static func discover(execute: ([String]) throws -> String = run) throws -> [ScreenChoice] {
    let list = screens(try execute(["display", "list", "all"]))
    guard !list.isEmpty else {
      throw Failure(
        "No monitor with a unique ID found. Connect it directly or use keyboard and mouse only.")
    }
    return list
  }
  static func requireScreen(_ serial: String, execute: ([String]) throws -> String) throws {
    guard try discover(execute: execute).contains(where: { $0.id == serial }) else {
      throw Failure("The saved monitor is missing or has a duplicate ID. Refresh the monitor list.")
    }
  }
  static func read(_ profile: Profile, execute: ([String]) throws -> String = run) throws -> String
  {
    try requireScreen(profile.serial, execute: execute)
    let raw = try execute(["display", "serial=" + profile.serial, "get", profile.control])
    guard let value = UInt8(raw), value > 0 else {
      throw Failure("The monitor did not report an input. Check its DDC/CI setting and cable.")
    }
    return String(value)
  }
}
