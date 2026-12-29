# Compatibility and next tests

KeyRaft is a source preview. A green build does not certify a particular Bluetooth radio or display.

| Component | Evidence | Remaining checks |
| --- | --- | --- |
| Apple Silicon → Linux | Original prototype delivered motion, clicks and keyboard events to a Hyprland test window. The public Rust receiver exchanged real Bluetooth packets with the prototype Mac client. | More keyboards, input layouts, long sessions and sleep recovery |
| Mac app | Native UI, local build, mapping tests and profile validation | New machines require their own Bluetooth and Accessibility grants |
| Linux | x86-64, BlueZ, Hyprland. [Virtual desktop trials](hardware-tests.md#desktop-input-delivery) on GNOME and Plasma Wayland plus Xorg with two seats | Bluetooth on these additional desktops, physical multi-seat hardware, more adapters |
| Monitor | Samsung Odyssey G61SD accepted 5, 6 and 15 in manual DDC tests | Complete automatic cycle with two live displays, docks and other firmware |
| Direct HID | The system input service refused the outgoing connection. In the [reverse direction](hardware-tests.md#direct-bluetooth-reconnect-with-a-cached-service), a diagnostic host reopened both encrypted channels but got no protocol response. The regular receiver passed. | Tablet pairing, motion, key release and reconnect on each host |

## Which roles can I use?

| System | Share its keyboard and mouse | Receive input |
| --- | --- | --- |
| macOS 14+ | Mac app. Tested on Apple silicon with macOS 27.0 | No KeyRaft receiver |
| Linux | No sender | Rust receiver. Tested on Omarchy x86-64, kernel 7.2.8, BlueZ 5.87, Hyprland |
| Windows | No sender | [Local input prototype](../experiments/README.md#windows) tested on Windows Server 2025. No Bluetooth receiver yet |
| Phones and tablets | No sender | Direct Bluetooth test only. No confirmed device yet |
| Consoles | No sender | Display switching only on a compatible monitor |

The Mac and Linux receiver completed 25 consecutive connection tests with four acknowledged heartbeats each. All 100 checks passed. The test sent no keyboard or pointer events and did not measure typing latency. The receiver also passed its adapter and virtual keyboard and mouse checks. A rebuilt Mac app signed with the same local identity retained Accessibility access. These results cover one setup.

## Repeatability

The simulated monitor backend completed 100 round trips with zero failures. Separate fixtures cover duplicate identifiers, a missing display and delayed returns. These tests cannot establish whether a physical monitor responds while another input is visible. On the Odyssey G61SD, the Apple silicon HDMI connection reported input 6. Linux detected the same screen over DisplayPort, but ddcutil 3.0.2 could not read the current input using either standard or file I/O. This result applies to that connection. [Read-only checks](../experiments/README.md#check-a-monitor-without-changing-the-picture) are available for Linux and Intel Macs.

The [ARM64 receiver](hardware-tests.md#arm64-receiver) passed native Linux input tests on a hosted Ubuntu VM. Testing with a Bluetooth radio on a small ARM computer is still pending. See [platform experiments](../experiments/README.md) and the [release checklist](release.md).

The [hardware test notes](hardware-tests.md) cover 200 Bluetooth pointer events, kernel-level disconnect releases, a native secure text field and a Bluetooth Low Energy service registration test. The optional discovery check found the paired computer while its setup listener was open and returned no matches after it closed. Some cold connection attempts failed, so keep the manual paired-device option available.

## Monitor input codes

| Example | DisplayPort | HDMI 1 | HDMI 2 |
| --- | ---: | ---: | ---: |
| Common DDC input values | 15 | 17 | 18 |
| Samsung Odyssey G61SD reporting FALCON | 15 | 5 | 6 |

These are decimal values. The current app read input 6 on the tested unit without changing the picture. In earlier manual tests the unit accepted both HDMI codes and returned to DisplayPort. Model and firmware differences can change these values. Use the [display guide](displays.md) to check your own inputs.

## Help test a setup

Use [the report form](https://github.com/JohnnyBoomKek/keyraft/issues/new/choose). Include macOS and Linux versions, desktop, transport, what worked and the first failing step. For monitors, include model, firmware, cable path, input numbers and whether switching back worked. Omit addresses, serials and private logs.

## Roadmap

First improve reconnect recovery and make a clean build reproducible on a second desk. Next test the timed return on more monitors and cable paths. For HID, prioritize paired Linux hosts, service discovery, descriptor validation, a complete control channel, and reliable all-keys-up handling. Test tablets and consoles individually before listing support. Packaging and notarization follow repeatable installation tests.
