# KeyRaft

**One keyboard and mouse for two computers.** Press a shortcut to send your input to a nearby computer over Bluetooth. Press it again to take control back. Each computer runs its own desktop, so there’s no video stream or Wi-Fi connection to set up.

[Get started](docs/setup.md) · [Check compatibility](docs/compatibility.md) · [Share a monitor](docs/displays.md) · [How it works](docs/design.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/desk-dark.png">
  <img src="docs/images/desk-light.png" width="824" alt="KeyRaft showing which computer has control, the selected destination, and options to test the connection or share input">
</picture>

## Choose how you switch

- **Two screens.** Keep a reference open on one computer while you work on the other. Switch the keyboard and mouse without moving a cable or changing either screen.
- **One shared monitor.** Connect each computer to a separate video input. On a compatible display, [let KeyRaft switch the monitor](docs/displays.md) when you switch control.
- **Several destinations.** Save a profile for each device. Choose one at a time, with its own pointer speed, scroll direction and display settings.

## What you need

The **sender** is the computer your keyboard and mouse are connected to. The **receiver** is the computer you want to control.

| Role | Supported in this preview |
| --- | --- |
| Sender | macOS 14 or later with Bluetooth Classic and Accessibility permission |
| Receiver | Linux with Bluetooth Classic, BlueZ and access to `/dev/uinput` |
| Optional display switching | A DDC/CI monitor and [m1ddc](https://github.com/waydabber/m1ddc) on the sender |

**Direct HID** is an experimental alternative for already paired Bluetooth Classic hosts. It aims to work without a receiver app. Compatibility with phones, tablets and consoles is unverified. See the [hardware test notes](docs/compatibility.md) before choosing this mode.

## Make your first switch

This is a source preview. Follow the [build and pairing guide](docs/setup.md) to install the app and receiver. Start with automatic display switching off.

1. In **Devices**, select the paired receiver. On **My desk**, choose **Test link**. Your input stays local during the test.
2. Open a blank document on the receiver. Click **Share input** on the sender and wait for the sharing banner.
3. Move the pointer and type a few words. Press **Control + Shift + Escape** to return control to the sender.
4. In **Controls**, choose a shortcut to toggle sharing. The emergency shortcut stays available even if you change the toggle.

Only keyboard and pointer events cross the link during normal use, along with connection checks. Screens, audio, files and clipboards stay on their respective computers. Use trusted devices and confirm which computer has control before typing anything sensitive.

[Security and recovery](SECURITY.md) · [Report a setup or bug](https://github.com/JohnnyBoomKek/keyraft/issues/new/choose) · [Contribute](CONTRIBUTING.md) · [MIT license](LICENSE)
