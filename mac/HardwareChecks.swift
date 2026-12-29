import AppKit
import Carbon
import CoreBluetooth

// Developer probes never start sharing or write to the paired device.
final class PeripheralProbe: NSObject, CBPeripheralManagerDelegate {
  private var manager: CBPeripheralManager?
  private var service: CBMutableService?
  private(set) var result: String?
  func run() {
    manager = CBPeripheralManager(
      delegate: self, queue: .main, options: [CBPeripheralManagerOptionShowPowerAlertKey: false])
    let deadline = Date().addingTimeInterval(8)
    while result == nil && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    if let service { manager?.remove(service) }
    manager = nil
  }
  func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
    switch peripheral.state {
    case .poweredOn:
      guard service == nil else { return }
      let hid = CBMutableService(type: CBUUID(string: "1812"), primary: true)
      // HID Information, HID version 1.11. Probe registration only.
      hid.characteristics = [
        CBMutableCharacteristic(
          type: CBUUID(string: "2A4A"), properties: [.read], value: Data([0x11, 0x01, 0, 0]),
          permissions: [.readable])
      ]
      service = hid
      peripheral.add(hid)
    case .unknown, .resetting: break
    default: result = "Peripheral mode unavailable. State \(peripheral.state.rawValue)"
    }
  }
  func peripheralManager(
    _ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?
  ) {
    if let error = error as NSError? {
      result =
        "HID service registration rejected (\(error.domain) \(error.code)): \(error.localizedDescription)"
    } else {
      result = "HID service registration accepted. No advertising or reports sent."
    }
  }
}

@MainActor func checkSecureField() async -> Bool {
  guard !IsSecureEventInputEnabled() else {
    print("Another app already has secure input.")
    return false
  }
  let field = NSSecureTextField(frame: NSRect(x: 20, y: 20, width: 340, height: 26))
  field.placeholderString = "KeyRaft secure input check · leave empty"
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 380, height: 66), styleMask: [.titled],
    backing: .buffered, defer: false)
  window.title = "KeyRaft · Testing automatic release"
  window.contentView?.addSubview(field)
  window.center()
  window.makeKeyAndOrderFront(nil)
  NSApp.activate(ignoringOtherApps: true)
  defer {
    window.makeFirstResponder(nil)
    window.orderOut(nil)
  }
  window.makeFirstResponder(field)
  field.selectText(nil)
  let deadline = Date().addingTimeInterval(3)
  while !IsSecureEventInputEnabled() && Date() < deadline {
    try? await Task.sleep(nanoseconds: 20_000_000)
  }
  guard window.isKeyWindow, field.currentEditor() != nil, IsSecureEventInputEnabled() else {
    print(
      "Secure field focus failed. Key window \(window.isKeyWindow), editing \(field.currentEditor() != nil), protected \(IsSecureEventInputEnabled())."
    )
    return false
  }
  return KRBridge.checkSecureRelease()
}
