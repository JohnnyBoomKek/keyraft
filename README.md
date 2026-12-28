# KeyRaft

**Use your Mac’s keyboard and mouse on a nearby Linux computer over Bluetooth.** Each machine draws its own desktop. Keep both screens visible, or let a compatible monitor follow your input.

[Set up your first handoff](docs/setup.md) · [Switch one monitor](docs/displays.md) · [How it works](docs/design.md) · [Compatibility](docs/compatibility.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/desk-dark.png">
  <img src="docs/images/desk-light.png" width="824" alt="KeyRaft on the Mac with a Linux laptop selected, a connection test, and separate display controls">
</picture>

*Native Mac interface with an example profile. The displayed latency is illustrative.*

### Try it with two screens

1. Pair the Mac and Linux computer over Bluetooth Classic.
2. Start the [Linux receiver](docs/setup.md#linux) with the Mac’s Bluetooth address.
3. On the Mac, choose **Devices → Load paired devices** and select the Linux machine. Use **Test link** to verify the connection without forwarding input.
4. Open a blank document on Linux. Click **Share input** on the Mac. Wait for the sharing banner, then move, click and type.
5. Press **Control + Shift + Escape** to return to the Mac.

Set a global toggle in **Controls**. Each device profile remembers pointer speed, scroll direction and optional monitor settings. Closing the window keeps the app in the menu bar.

### Build from source

This is an early source release. You need a recent Rust toolchain on both machines, Xcode on macOS and BlueZ with user access to `/dev/uinput` on Linux. Start with the [walkthrough](docs/setup.md) for prerequisites, pairing, autostart and recovery.

**Mac** · macOS 14 or later, Apple Silicon recommended

```sh
git clone https://github.com/JohnnyBoomKek/keyraft.git
cd keyraft
./build.sh
open build/KeyRaft.app
```

**Linux** · Rust 1.88 or newer

```sh
git clone https://github.com/JohnnyBoomKek/keyraft.git
cd keyraft/linux
cargo build --release --locked
./target/release/keyraft --check
```

### What works today

| Path | Status |
| --- | --- |
| Mac → Linux receiver | Primary path. The original desk setup used Apple Silicon and Hyprland on Wayland. |
| Monitor switching | Optional and off by default. Uses [m1ddc](https://github.com/waydabber/m1ddc). Input codes and return switching vary by monitor. |
| Direct Bluetooth HID | Experimental for already paired Classic HID hosts. No verified console, tablet or phone support yet. |
| Screen, sound, clipboard and files | Stay on their respective machines. |

### Before typing anything sensitive

The receiver acts like physical input hardware. Use a trusted computer and check which screen has control. The app uses macOS Accessibility permission to suppress ordinary local events during sharing. Protected shortcuts and system gestures may behave differently. Review the [security notes](SECURITY.md) and test the escape shortcut first.

[Report a working setup or a bug](https://github.com/JohnnyBoomKek/keyraft/issues/new/choose) · [Contribute](CONTRIBUTING.md) · [MIT license](LICENSE)
