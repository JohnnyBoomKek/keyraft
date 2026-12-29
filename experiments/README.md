# Platform experiments

These are development probes. Only the combinations in the [compatibility table](../docs/compatibility.md) are candidates for everyday use.

## Receive on macOS

Run `swift experiments/Receiver.swift` to decode synthetic frames into local Core Graphics events. The fixture checks modifier transitions, typing, drag movement and invalid versions. It does not listen, post events or request permissions. A usable receiver still needs authenticated transport, a complete key map, disconnect releases, and user approval under Privacy & Security → Accessibility for event posting. Check with CGPreflightPostEventAccess before requesting access.

## Send from a Linux desktop

Run `python experiments/portal.py` with dbus-python and PyGObject in the graphical session. The tested desktop reported InputCapture version 1, keyboard and pointer capability. With `--ask` the prototype requests desktop approval for a session and immediately closes any granted session. No keystrokes are read. The separate foreground sender prototype below exercises the event transport and return path. Follow the [InputCapture portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.InputCapture.html) for version-specific session handling.

### Foreground sharing trial

Use a graphical session with InputCapture v1, dbus-python, PyGObject, a C compiler, pkg-config and libei development headers. Run the following from the project root. The first test uses an isolated libeis compositor fixture, with no physical input access.

```sh
cc -fPIC -shared -Wall -Werror experiments/capture.c tests/capture.c -o experiments/test-capture.so $(pkg-config --cflags --libs libei-1.0 libeis-1.0)
python3 tests/test_sender.py ./experiments/test-capture.so
cc -fPIC -shared -Wall -Werror experiments/capture.c -o experiments/capture.so $(pkg-config --cflags --libs libei-1.0)
```

To try a live session, pair a **second Linux computer** running the receiver configured to trust this sender. Replace the example with that computer’s Bluetooth address. Keep a separate way to control both computers. Avoid typing anything private.

```sh
python3 experiments/sender.py --share 02:11:22:33:44:55
```

Confirm in the foreground and approve the desktop permission request. Once the receiver answers, move through the rightmost screen edge to start sharing. Press **Control + Shift + Escape** to release. A trial ends after 15 seconds of activation, a desktop release or a lost connection. This prototype forwards physical key positions, relative movement, buttons and discrete scrolling. It stores no event log. Continuous trackpad scrolling, alternate portal versions and a live compositor handoff still need testing.

The fixture exercises libei delivery, frame encoding, local emergency release and loss of the receiver. It passed on Omarchy with libei 1.6.0. A successful fixture does not establish live desktop compatibility.

## Windows

Run `python tests/test_windows_receiver.py` to check the receiver's frame conversion and disconnect handling. The tests never post system input. The prototype accepts a subset of physical key positions, five mouse buttons, relative movement and both scroll axes. It has no Bluetooth listener.

On pushes, the Windows job also runs a [foreground test](../tests/windows_desktop.py) inside a disposable GitHub-hosted VM. It starts a basic-user process and drops any remaining high integrity before creating the test window. It refuses to send input unless it confirms non-admin membership, medium integrity and focus in its own field. The test submits a fixed letter, left click, scroll and relative movement through the receiver. The receiver must release the key and button when the simulated connection closes. The [Windows Server 2025 trial](https://github.com/JohnnyBoomKek/keyraft/actions/runs/52509321429/job/162450771844) passed. This covers local input delivery in one desktop session. Bluetooth interoperability and input across applications remain untested.

For a supervised test on a standard Windows desktop account, use Python 3 with Tk and run `python experiments/windows_receiver.py --trial`. Select a plain Latin keyboard layout, release the modifier keys and click **Test**. Keep the window focused. The trial submits one fixed key press and its disconnect release together. A pass requires the test field to receive a character and both key events. Record the Windows version, account type, layout and result. This checks the local input path only. The foreground check cannot prevent another window taking focus after the check.

[Raw Input](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerrawinputdevices) can supply sender events. Before enabling forwarding, test local suppression and the emergency return independently. Windows [Bluetooth sockets](https://learn.microsoft.com/en-us/windows/win32/bluetooth/bluetooth-and-socket) support RFCOMM. Our current Classic L2CAP endpoint needs a separate transport implementation to interoperate. For a receiver, [SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput) is limited by integrity level. Test ordinary apps as a standard user and stop at elevated prompts.

For display selection, enumerate physical monitor handles, read the current source first and test an explicitly confirmed input with [SetVCPFeature](https://learn.microsoft.com/en-us/windows/win32/api/lowlevelmonitorconfigurationapi/nf-lowlevelmonitorconfigurationapi-setvcpfeature). Preserve the original source, check the physical identity before returning and always release monitor handles. Validate each monitor and cable before claiming support.

## Bluetooth Low Energy

A separate peripheral implementation would use [Core Bluetooth service publication](https://developer.apple.com/documentation/corebluetooth/cbperipheralmanager) and the Bluetooth SIG [HID over GATT profile](https://www.bluetooth.com/specifications/specs/hid-over-gatt-profile-1-0/). Classic channel numbers have no role in this path. The [local service probe](../docs/hardware-tests.md) found that macOS 27.0 rejected registration of the standard HID service. Other systems still require publication, subscription, encryption and reconnection tests. Reuse report payloads only after checking framing and per-report characteristics. No BLE device support is claimed.

## Check a monitor without changing the picture

Connect one external screen directly. Run `python3 experiments/display.py` from the project root with one of these helpers on your path.

- Linux uses [ddcutil](https://www.ddcutil.com/command_getvcp/) to find a single external HDMI, DVI or DisplayPort connector and read the current input.
- Intel Macs use the release build of [ddcctl](https://github.com/kfix/ddcctl/tree/06c7ab6eba5b1c903678f8113a92cef990acaf90). The question mark in the input query requests the current value.

The probe prints only an input number or a short diagnostic. If it detects a screen but cannot read the input, check the monitor’s DDC/CI setting and cable. Neither result proves a switch or a return trip. Keep using the monitor buttons on these platforms. The hosted Intel check exercises discovery and allows a missing or unreadable display. Run `python3 -B tests/test_display.py` to check parsing without hardware.
