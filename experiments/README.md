# Platform experiments

These are development probes. Only the combinations in the [compatibility table](../docs/compatibility.md) are candidates for everyday use.

## Receive on macOS

Run `swift experiments/Receiver.swift` to decode synthetic frames into local Core Graphics events. The fixture checks modifier transitions, typing, drag movement and invalid versions. It does not listen, post events or request permissions. A usable receiver still needs authenticated transport, a complete key map, disconnect releases, and user approval under Privacy & Security → Accessibility for event posting. Check with CGPreflightPostEventAccess before requesting access.

## Send from a Linux desktop

Run `python experiments/portal.py` with dbus-python and PyGObject in the graphical session. The tested desktop reported InputCapture version 1, keyboard and pointer capability. With `--ask` the prototype requests desktop approval for a session and immediately closes any granted session. No keystrokes are read. For a full sender, connect libei, install barriers, forward only during activation, and release capture on the emergency chord or connection loss. Follow the [InputCapture portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.InputCapture.html) for version-specific session handling.

## Windows

[Raw Input](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerrawinputdevices) can supply sender events. Before enabling forwarding, test local suppression and the emergency return independently. Windows [Bluetooth sockets](https://learn.microsoft.com/en-us/windows/win32/bluetooth/bluetooth-and-socket) support RFCOMM. Our current Classic L2CAP endpoint needs a separate transport implementation to interoperate. For a receiver, [SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput) is limited by integrity level. Test ordinary apps as a standard user and stop at elevated prompts.

For display selection, enumerate physical monitor handles, read the current source first and test an explicitly confirmed input with [SetVCPFeature](https://learn.microsoft.com/en-us/windows/win32/api/lowlevelmonitorconfigurationapi/nf-lowlevelmonitorconfigurationapi-setvcpfeature). Preserve the original source, check the physical identity before returning and always release monitor handles. Validate each monitor and cable before claiming support.

## Bluetooth Low Energy

A separate peripheral implementation would use [Core Bluetooth service publication](https://developer.apple.com/documentation/corebluetooth/cbperipheralmanager) and the Bluetooth SIG [HID over GATT profile](https://www.bluetooth.com/specifications/specs/hid-over-gatt-profile-1-0/). Classic channel numbers have no role in this path. The [local service probe](../docs/hardware-tests.md) found that macOS 27.0 rejected registration of the standard HID service. Other systems still require publication, subscription, encryption and reconnection tests. Reuse report payloads only after checking framing and per-report characteristics. No BLE device support is claimed.
