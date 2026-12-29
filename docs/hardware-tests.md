# Hardware test notes

These checks run separately from the standard test suite. They use temporary KeyRaft devices and synthetic events. Run them only on your own test machines. The regular receiver can stay running.

## Keyboard navigation and VoiceOver

On macOS, `./test.sh` opens an invisible test window with temporary device data. The test requests an accessibility tree only for its SwiftUI views. On the hosted runner it also mounts the same page sections outside their scroll view, since a clean account can omit nested SwiftUI elements. The local run requires the complete window tree. It reads accessibility labels, activates setup controls, expands the monitor settings and checks the five page shortcuts and the practice return shortcut. Key events go straight to that window. The test has no event tap and makes no Bluetooth connection.

For the live test, use a clean account with VoiceOver and Keyboard navigation on. Keep the pointer untouched. Follow [the keyboard steps](setup.md#set-up-with-a-keyboard) and pair an actual receiver. Check that VoiceOver reads each device choice, the selected mode, the connection result and both permission prompts. Practice returning, share to a blank document, type a short sample and return. Verify that typing stays local afterwards. Record the first unclear label, unexpected focus change or step needing a pointer. Repeat the display path with a compatible screen and a supervised return. Keep the automated and live results separate.

## Disconnect during a drag

On Linux, use the normal desktop account with uinput access, Docker and the local `rust:1.100` image. Run this from the linux directory.

```sh
cargo test hardware::disconnect -- --ignored --nocapture
```

The observer receives read-only access to exactly the two temporary virtual event nodes. It checks their names and claims exclusive access before the test emits anything. No physical input devices are mounted. The test sends left and right Shift, Control, Alt and Meta, all five buttons and two scroll axes. It disconnects without sending key-up packets, then reads the kernel events to verify the releases.

On the tested x86-64 desktop, all eight modifier and five button releases arrived. Scrolling previously set two entries in the held-key table and could generate spurious releases at disconnect. The test exercises that regression.

## Input delivery timing

For an offline conversion check, run `bash tests/latency.sh --offline` on the sender. It constructs events in memory without posting them to the desktop. The paired trial below sends those same 12 frames before starting its timer. Use matching test sources on both computers.

The receiver confirmed vertical and horizontal scrolling in both directions, scroll inversion, press and release on both side buttons, and movement at half and double sensitivity. The test caught a dropped wheel click after a partial trackpad gesture. It now checks that first click on both axes. This covers event conversion and Bluetooth delivery. Physical gestures, device firmware and desktop pointer acceleration still need separate checks.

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

## Desktop input delivery

Run `bash tests/desktop.sh` on x86-64 Linux with Docker, KVM, 4 GB of available memory and at least 10 GB of free disk space. The temporary container downloads the Debian desktop packages and builds a private guest disk. Run only the top-level script. The other scripts configure the disposable image and its test accounts.

Each trial boots an offline QEMU guest from a clean snapshot. The test process has a regular account with write access to the guest’s virtual input interface. A local socket carries fixed frames through the Rust receiver’s session handler. The test checks the handshake, waits for device discovery, then looks for motion at two positions, a left click and release, scrolling, and a K press and release in a focused GTK window. The Wayland checks require the native GTK Wayland backend. The VM has no host input devices, Bluetooth adapter or desktop connection.

| Debian 13 guest | Focused window | Setup detail |
| --- | --- | --- |
| GNOME Shell 48.7, Wayland | All six event types | Escape dismissed the overview before the trial. To allow for pointer entry, the check sends four movements and requires two distinct positions. |
| Plasma 6.3.6, Wayland | All six event types | A minimal workspace opened the window but the shell failed to start. The trial requires the full desktop, KWin and the Plasma shell. |
| Xorg 21.1.16, Openbox | All six event types | Checked both a single display and two independently assigned seats. |

The two-seat runs use two separate X servers, virtual graphics cards, accounts and windows. The first run leaves the virtual keyboard and mouse on the default seat. The second assigns both to the other seat with a guest-only udev rule. On Xorg 21.1.16, the selected window received all six event types in each run. The other received none.

**On shared computers, check which screen receives input before typing anything private.** Device assignment follows the system’s seat rules. Running the receiver under a particular user account does not select that user’s screen. The trial checks routing between seats, not isolation between accounts that can write to the virtual input interface.

## Direct Bluetooth reconnect with a cached service

**Result on macOS 27.0 and BlueZ 5.87 — failed.** The diagnostic host found one 100-byte keyboard and mouse descriptor. It opened both encrypted channels, closed them and opened them again from the same in-memory service record. KeyRaft's listener never reported either incoming channel. Neither attempt returned the expected protocol reply. Earlier trials also saw a connection reset and a host timeout. The regular receiver passed its heartbeat check before and after the final run.

This checks the host-initiated direction. The diagnostic host keeps its own cache and leaves the system's saved Bluetooth devices alone. The separate device-initiated attempt against the system input service was refused because that service had no saved input record. These results establish no tablet compatibility.

To reproduce, use a pair of your own already bonded computers and stop any active sharing. Run from the repository root on both. Substitute the other computer's Bluetooth address in each command. Prepare the Linux host first with a C compiler and the BlueZ development headers.

```sh
mkdir -p build
cc -Wall -Wextra -Werror tests/hid-host.c -lbluetooth -o build/hid-host
```

Start the listener on the Mac. It runs for up to 22 seconds. It never captures physical input.

```sh
KEYRAFT_PEER=02-11-22-33-44-66 bash tests/hid-listen.sh
```

When the listener says it is waiting, run the host on Linux.

```sh
KEYRAFT_MAC=02:11:22:33:44:55 build/hid-host
```

The host issues one SDP query and reuses that record for the second connection. It requires authenticated, encrypted links to ports 17 and 19. Both processes must exit successfully. Look for two confirmed protocol replies on Linux and both incoming channels in each Mac session. The expected reply to GET_PROTOCOL is a DATA header of type Other followed by the report-mode byte, as defined in the [Bluetooth HID Profile, sections 3.1.2.5 and 3.1.2.9](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/hid_v1-1-2_1761240898/HID_v1.1.2/out/en/index-en.html). Even a pass would require a separate text and pointer trial before claiming input support.

## ARM64 receiver

The [native ARM64 trial](https://github.com/JohnnyBoomKek/keyraft/actions/runs/52509725876/job/162452153356) ran on an Ubuntu 24.04 ARM virtual machine with kernel 7.0.0-1020-azure. The extracted aarch64 binary created both virtual devices as an ordinary user. The kernel observer saw all eight modifier and five button releases on disconnect. The guest had no test radio. A small physical computer still needs the following checks.

1. Confirm that `uname -m` prints `aarch64`. Download the **arm64-receiver-preview** artifact from a successful [ARM64 workflow run](https://github.com/JohnnyBoomKek/keyraft/actions/workflows/arm64.yml). Extract the outer ZIP and open a terminal in that folder.
2. Check the archive before extracting it. Stop if the checksum fails.

   ```sh
   sha256sum -c KeyRaft-aarch64.tar.gz.sha256 &&
     tar -xzf KeyRaft-aarch64.tar.gz
   ```

3. Run `./KeyRaft-aarch64/keyraft --check-input` as the desktop user. This checks virtual devices only. If the system reports an incompatible C library, [build from source](setup.md) on the computer.
4. Run `./KeyRaft-aarch64/keyraft --check` with Bluetooth enabled. Pair the sender and use the [setup guide](setup.md) to test typing, motion and return in a blank document. Keep another local input device available.
5. Record the board model, OS, desktop, adapter, test build, first switch and return result. Omit device addresses and typed text.

## Lock, sleep and switching users

The Mac unit checks exercise the interruption handler and in-process workspace notifications. They cover a pending connection, an active bridge, an idle pairing listener, repeated interruption, and an explicit new start. They do not put the computer to sleep.

For a supervised trial, keep a local keyboard available on the receiving computer. Start with display switching off. Test each event separately during discovery, while waiting for a paired device, and while sharing in a blank document.

1. Lock the sending computer, then unlock it. Repeat for display sleep, full sleep and wake, switching users, and closing and reopening a laptop lid where available.
2. Confirm the receiver stops getting input. Check the pointer and a harmless key locally after return. Check that no keys remain held on the receiving computer.
3. Verify that no earlier connection or pairing countdown resumes. Start a new connection deliberately and verify the emergency return.
4. Record the machine, OS, event, initial state, observed return and any manual recovery. Stop on any stuck input or unintended recipient.
