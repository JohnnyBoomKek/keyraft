# Hardware test notes

These checks run separately from the standard test suite. They use temporary KeyRaft devices and synthetic events. Run them only on your own test machines. The regular receiver can stay running.

## Disconnect during a drag

On Linux, use the normal desktop account with uinput access, Docker and the local `rust:1.100` image. Run this from the linux directory.

```sh
cargo test hardware::disconnect -- --ignored --nocapture
```

The observer receives read-only access to exactly the two temporary virtual event nodes. It checks their names and claims exclusive access before the test emits anything. No physical input devices are mounted. The test sends left and right Shift, Control, Alt and Meta, all five buttons and two scroll axes. It disconnects without sending key-up packets, then reads the kernel events to verify the releases.

On the tested x86-64 desktop, all eight modifier and five button releases arrived. Scrolling previously set two entries in the held-key table and could generate spurious releases at disconnect. The test exercises that regression.

## Input delivery timing

Use a paired test desk. On the receiver, from the linux directory, run the following with the approved sender address. The timeout closes an unattended listener.

```sh
KEYRAFT_MAC=02:11:22:33:44:55 timeout 50s cargo test --release hardware::latency -- --ignored --nocapture
```

After the ready message, run the following from the project root on the sender with the receiver address.

```sh
KEYRAFT_PEER=02-11-22-33-44-66 bash tests/latency.sh
```

This test uses a separate authenticated Classic Bluetooth channel, PSM 0x100d. Each synthetic pointer step is decoded by the receiver, written into uinput and observed through evdev. Only then does the receiver acknowledge the step. The sender measures from sending to acknowledgement on its own clock. A second timer measures just the receiver path, including observer scheduling and the pipe back to the test. The observer runs inside a container.

One completed 200-event session on Apple silicon and an x86-64 Omarchy desktop produced these nearest-rank percentiles.

| Measurement | Median | 95th percentile | 99th percentile |
| --- | ---: | ---: | ---: |
| Pointer event through acknowledgement | 10.44 ms | 15.20 ms | 34.95 ms |
| Receiver read through observer | 341 µs | 521 µs | 590 µs |

Early development attempts failed during connection setup. The numbers describe an established session only. They exclude physical mouse polling, screen refresh and initial connection time. The app’s normal connection check times heartbeat replies separately.

## Secure typing and Bluetooth Low Energy

On the Mac, build the app and run these probes one at a time.

```sh
open -n -W --stdout "$PWD/build/secure-check.log" build/KeyRaft.app --args --verify-secure
cat build/secure-check.log
build/KeyRaft.app/Contents/MacOS/KeyRaft --check-peripheral
```

The first check opens a temporary password field. Leave it empty. Once macOS reports secure input and the field has focus, an unposted synthetic event is passed into the app’s filter. It returned the event locally and ended the simulated session synchronously. Verify third-party password prompts during a physical sharing trial separately.

The second check asks Core Bluetooth to register a temporary HID service with an information characteristic. It neither advertises nor sends input. On the tested Mac, macOS 27.0 rejected the standard service UUID 1812 with CBErrorDomain code 8. This blocks that publication method here. It says nothing about a different operating system or the Classic connection.

## International keyboard tests

The sender maps key positions, so select the same layout on both computers. Update the receiver before trying Japanese keys or keypad equals. Older builds reject some of those positions. The Eisu key maps to Muhenkan and Kana to Hiragana/Katakana on Linux. Which text mode they select depends on the desktop input method.

The sender tests cover the ISO extra key, keypad equals and keypad 7–9, plus the Japanese yen, underscore, keypad comma, Eisu and Kana keys. The hardware disconnect fixture checks the new key-down and key-up events on the virtual keyboard. Physical keyboards still need separate tests.

On Linux with libxkbcommon development files, XKB layouts, Fcitx 5, dbus-python and dbus-run-session installed, run these tests in the repository root.

```sh
mkdir -p build
cc -Wall -Werror tests/layout.c -o build/keyraft-layout $(pkg-config --cflags --libs xkbcommon)
build/keyraft-layout
bash tests/input-methods.sh
```

The keyboard map test composed **é** using a dead acute accent and checked the German umlaut, ISO key and Japanese layout keys. The input method check started a private Fcitx instance and switched its focused test context between German, Japanese and US keyboards. The test leaves the current desktop input method alone.
