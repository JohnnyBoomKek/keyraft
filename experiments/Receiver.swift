// Local receiver prototype. Decode an input frame into an unposted event.
// Never accepts network input or requires Accessibility to run the fixture.
import AppKit

struct Receiver {
  private var held = Set<CGKeyCode>()
  private var buttons = Set<UInt16>()
  private var point = CGPoint(x: 320, y: 240)
  private static let positions: [UInt16: CGKeyCode] = [
    30: 0, 48: 11, 28: 36, 42: 56, 54: 60, 29: 59, 97: 62, 56: 58, 100: 61, 125: 55, 126: 54,
  ]
  mutating func decode(_ bytes: [UInt8]) -> CGEvent? {
    guard bytes.count == 8, bytes[1] == 1 else { return nil }
    let code = UInt16(bytes[2]) | UInt16(bytes[3]) << 8
    let value = bytes[4...].reversed().reduce(Int32(0)) { ($0 << 8) | Int32($1) }
    switch bytes[0] {
    case 1:
      guard value == 0 || value == 1 else { return nil }
      if code == 272 || code == 273 {
        let left = code == 272
        if value == 1 { buttons.insert(code) } else { buttons.remove(code) }
        return CGEvent(
          mouseEventSource: nil,
          mouseType: left
            ? (value == 1 ? .leftMouseDown : .leftMouseUp)
            : (value == 1 ? .rightMouseDown : .rightMouseUp), mouseCursorPosition: point,
          mouseButton: left ? .left : .right)
      }
      guard let position = Self.positions[code] else { return nil }
      if value == 1 { held.insert(position) } else { held.remove(position) }
      let event = CGEvent(keyboardEventSource: nil, virtualKey: position, keyDown: value == 1)
      var flags: CGEventFlags = []
      if !held.isDisjoint(with: [56, 60]) { flags.insert(.maskShift) }
      if !held.isDisjoint(with: [59, 62]) { flags.insert(.maskControl) }
      if !held.isDisjoint(with: [55, 54]) { flags.insert(.maskCommand) }
      if !held.isDisjoint(with: [58, 61]) { flags.insert(.maskAlternate) }
      event?.flags = flags
      return event
    case 3:
      point.x += CGFloat(Int16(bitPattern: code))
      point.y += CGFloat(max(-32768, min(32767, value)))
      return CGEvent(
        mouseEventSource: nil, mouseType: buttons.contains(272) ? .leftMouseDragged : .mouseMoved,
        mouseCursorPosition: point, mouseButton: .left)
    default: return nil
    }
  }
}
var receiver = Receiver()
precondition(receiver.decode([1, 1, 42, 0, 1, 0, 0, 0])?.type == .flagsChanged)
precondition(receiver.decode([1, 1, 30, 0, 1, 0, 0, 0])?.flags.contains(.maskShift) == true)
precondition(receiver.decode([1, 1, 30, 0, 0, 0, 0, 0])?.type == .keyUp)
precondition(receiver.decode([1, 1, 42, 0, 0, 0, 0, 0])?.flags.isEmpty == true)
precondition(receiver.decode([1, 1, 16, 1, 1, 0, 0, 0])?.type == .leftMouseDown)
precondition(receiver.decode([3, 1, 255, 255, 1, 0, 0, 0])?.type == .leftMouseDragged)
precondition(receiver.decode([1, 1, 16, 1, 0, 0, 0, 0])?.location.x == 319)
precondition(receiver.decode([1, 2, 30, 0, 1, 0, 0, 0]) == nil)
print("Local event decoder passed. No input posted.")
