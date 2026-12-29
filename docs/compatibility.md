# Compatibility and next tests

KeyRaft is a source preview. A green build does not certify a particular Bluetooth radio or display.

| Component | Evidence | Remaining checks |
| --- | --- | --- |
| Apple Silicon → Linux | Original prototype delivered motion, clicks and keyboard events to a Hyprland test window. The public Rust receiver exchanged real Bluetooth packets with the prototype Mac client. | More keyboards, input layouts, long sessions and sleep recovery |
| Mac app | Native UI, local build, mapping tests and profile validation | New machines require their own Bluetooth and Accessibility grants |
| Linux | x86-64, BlueZ, Hyprland, writable uinput | GNOME, KDE, multiple seats, more adapters |
| Monitor | Samsung Odyssey G61SD accepted 5, 6 and 15 in manual DDC tests | Complete automatic cycle with two live displays, docks and other firmware |
| Direct HID | Linux discovered the Mac’s keyboard and mouse service but rejected its control connection. The same computer passed the receiver test. | Tablet pairing, motion, key release and reconnect on each host |

## Which roles can I use?

| System | Share its keyboard and mouse | Receive input |
| --- | --- | --- |
| macOS 14+ | Mac app. Tested on Apple silicon with macOS 27.0 | No KeyRaft receiver |
| Linux | No sender | Rust receiver. Tested on Omarchy x86-64, kernel 7.2.8, BlueZ 5.87, Hyprland |
| Windows | No sender | No KeyRaft receiver |
| Phones and tablets | No sender | Direct Bluetooth test only. No confirmed device yet |
| Consoles | No sender | Display switching only on a compatible monitor |

The installed Mac app and Linux receiver passed a Bluetooth heartbeat test. The receiver also passed its adapter and virtual keyboard and mouse checks. A rebuilt Mac app signed with the same local identity retained Accessibility access. These results cover one setup.

## Monitor input codes

| Example | DisplayPort | HDMI 1 | HDMI 2 |
| --- | ---: | ---: | ---: |
| Common DDC input values | 15 | 17 | 18 |
| Samsung Odyssey G61SD reporting FALCON | 15 | 5 | 6 |

These are decimal values. The current app read input 6 on the tested unit without changing the picture. In earlier manual tests the unit accepted both HDMI codes and returned to DisplayPort. Model and firmware differences can change these values. Use the [display guide](displays.md) to check your own inputs.

## Help test a setup

Use [the report form](https://github.com/JohnnyBoomKek/keyraft/issues/new/choose). Include macOS and Linux versions, desktop, transport, what worked and the first failing step. For monitors, include model, firmware, cable path, input numbers and whether switching back worked. Omit addresses, serials and private logs.

## Roadmap

First improve reconnect recovery and make a clean build reproducible on a second desk. Next test guided display setup across more monitors and add automatic return during the first trial. For HID, prioritize paired Linux hosts, service discovery, descriptor validation, a complete control channel, and reliable all-keys-up handling. Test tablets and consoles individually before listing support. Packaging and notarization follow repeatable installation tests.
