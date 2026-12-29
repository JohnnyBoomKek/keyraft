# Your first handoff

Use the **sender** for the computer with the keyboard and mouse and the **receiver** for the one you want to control. This guide covers the macOS sender and Linux receiver.

Keep both computers awake and leave automatic display switching off. If you share a monitor, use its physical selector to check each screen during setup. A successful test ends with the pointer moving on the sender again after **Control + Shift + Escape**.

## Try a tablet without installing a receiver

1. On first launch choose **Try a tablet or phone**. Otherwise choose **Devices → Add device → Tablet or Bluetooth device**. Keep **Keyboard & mouse only** selected.
2. Click **Bluetooth settings** in KeyRaft. This offers a Bluetooth keyboard and mouse service for two minutes during pairing. Open Bluetooth settings on the tablet and pair the two devices if supported.
3. Choose **Find paired devices** or **Refresh**, then select the tablet under **Choose paired device**. Click **Test connection**. The test checks for a secure Bluetooth connection and both input channels without typing, moving the pointer or switching video.
4. If the connection opens, choose **Done**. Try **Share input** with an empty note on the tablet. Verify a key press and pointer motion. Press **Control + Shift + Escape** to return.

Some devices pair with a Mac without accepting it as a keyboard. If the connection fails, check that the tablet is awake and supports Bluetooth keyboards. The Linux receiver uses a different connection and can still work on a computer that rejects this test.

## Pair the computers

Turn on Bluetooth on both machines. Both adapters need Bluetooth Classic. In macOS **System Settings → Bluetooth**, keep the panel open. On Linux, use your desktop’s Bluetooth panel or run these commands inside `bluetoothctl`.

```text
power on
agent DisplayYesNo
default-agent
show
scan bredr
```

The controller address in **show** belongs to Linux. Find the Mac in the discovery list and note its address. In the next example replace `02:11:22:33:44:55` with the Mac’s address.

```text
scan off
pair 02:11:22:33:44:55
info 02:11:22:33:44:55
quit
```

Compare the numbers on both computers before accepting. Check for **Paired: yes**. An idle connection can show **Connected: no**.

## Linux

Install Git, a C linker, BlueZ (including `bluetoothctl`), GNU coreutils (including `timeout`) and [Rust](https://rustup.rs/) 1.88 or newer. Use your normal desktop account.

```sh
git clone https://github.com/JohnnyBoomKek/keyraft.git
cd keyraft/linux
cargo build --release --locked
./target/release/keyraft --check
```

The check first looks for a powered Bluetooth adapter. If it fails there, turn on Bluetooth and check that the Bluetooth service is running. Then KeyRaft creates and drops two virtual devices without pressing any keys. If it fails, check `ls -l /dev/uinput` and `test -w /dev/uinput && echo writable`. If the node is missing, your distribution may require loading the uinput module. Ask your administrator for a narrowly scoped active-seat permission if needed. Avoid granting all users access or running the receiver as root.

Start the receiver in the foreground. Replace the example address with **the Mac’s address**.

```sh
./target/release/keyraft 02:11:22:33:44:55
```

Leave the terminal open. Look for the waiting message. If a second connection fails after a quick switch, wait a few seconds. The optional `--disconnect-on-exit` flag asks BlueZ to disconnect this peer after each session. That can interrupt other Bluetooth services between these two computers.

## Mac

Use macOS 14 or later. Install a current Xcode with command line tools and Rust. Clone the repository on the sender too.

```sh
git clone https://github.com/JohnnyBoomKek/keyraft.git
cd keyraft
./build.sh
mkdir -p ~/Applications
ditto build/KeyRaft.app ~/Applications/KeyRaft.app
open ~/Applications/KeyRaft.app
```

Use one installed copy. If you rebuild often, configure [a stable signing identity](#keep-accessibility-access-across-mac-builds) before granting Accessibility access.

On first launch choose **Control a second computer**. For a console, go straight to the [monitor guide](displays.md).

Open **Settings** in the sidebar or the keyboard menu in the menu bar. With KeyRaft active, **Command + comma** opens the same page. Choose the destination at the top. Profile changes save automatically.

1. Open **Devices** and select **Linux with KeyRaft**. Choose **Allow Bluetooth** if prompted. Click **Find paired devices**, then choose the computer you want to control. You can also type the **Linux controller address**.
2. From **My desk**, click **Test connection**. The app sends four heartbeats. A successful reply proves the Bluetooth path is open. It does not measure end-to-end typing latency.
3. In **Devices**, choose **Allow** and enable KeyRaft under **Privacy & Security → Accessibility**. Return to the app.
4. Leave a blank text editor open on Linux. Choose **Share input**. Confirm the banner before typing. Check pointer motion, a click, scrolling and a short word.
5. Press **Control + Shift + Escape**. Confirm you can use the Mac again. In **Controls**, assign separate Control + Shift + numbers for **This Mac** and each destination. Shortcuts default to off. Keep **Toggle selected device** off unless you want an additional shortcut. See [display-only profiles](displays.md#add-a-console-or-another-video-source) for consoles.

## Keep Accessibility access across Mac builds

By default, a build without a configured identity uses ad hoc signing. Its identity changes when the executable changes. macOS uses the [designated requirement](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/) to recognize an updated app.

1. Run `security find-identity -p codesigning` on the Mac. Use an existing Apple Development identity, or create a dedicated local identity in Keychain Access using **Certificate Assistant → Create a Certificate**. Choose **Self Signed Root** and **Code Signing**. Keep its private key in your login keychain. A local certificate is for development on your Mac.
2. Copy the 40-character fingerprint beside the identity name. Save it in the file below, replacing the example text. This file contains only the public fingerprint.
3. Rebuild and install at the same location. Quit the old copy before installing. The change from ad hoc signing may require one fresh approval in **System Settings → Privacy & Security → Accessibility**.

```sh
mkdir -p "$HOME/Library/Application Support/KeyRaft"
printf '%s\n' 'REPLACE_WITH_YOUR_CERTIFICATE_FINGERPRINT' > "$HOME/Library/Application Support/KeyRaft/signing-identity"
./build.sh
codesign -dr- build/KeyRaft.app
ditto build/KeyRaft.app ~/Applications/KeyRaft.app
open ~/Applications/KeyRaft.app
```

Keep the same certificate and bundle identifier across builds. The designated requirement should identify the signer and app, even when the executable hash changes. If the configured signer is missing, the build stops. Restore access to that identity before trying again. For a single build, `KEYRAFT_SIGN_IDENTITY` overrides the file. Use `KEYRAFT_SIGN_IDENTITY=-` only for a disposable ad hoc build.

## Start at login on Linux

First stop the foreground receiver with Control + C on Linux. For desktops using the systemd graphical session target, run the following from the repository’s linux directory. Replace the example address before starting.

```sh
install -Dm755 target/release/keyraft ~/.local/bin/keyraft
install -Dm644 keyraft.service ~/.config/systemd/user/keyraft.service
mkdir -p ~/.config/keyraft
printf 'KEYRAFT_MAC=02:11:22:33:44:55\nKEYRAFT_OPTIONS=\n' > ~/.config/keyraft/receiver.env
systemctl --user daemon-reload
systemctl --user enable --now keyraft.service
systemctl --user status keyraft.service
```

To opt into link teardown, set `KEYRAFT_OPTIONS=--disconnect-on-exit` and restart the service. To stop autostart, run `systemctl --user disable --now keyraft.service`.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Receiver missing from the device list | Confirm Classic pairing in the OS and Bluetooth permission for the installed app. |
| Address already in use | Stop the other receiver on PSM 0x1009. Run only one copy. |
| Connects once | Wait for the previous channel to close. Try the optional disconnect flag. |
| Test works but sharing fails | Check Accessibility, bring KeyRaft to the front and leave any secure password entry. |
| Wrong letters | Match keyboard layouts. KeyRaft sends key positions. Media keys and gestures have limited support. |
| Mac appears stuck | Press Control + Shift + Escape, or stop the receiver from Linux. For a monitor on the wrong input use its physical selector. |

For a full uninstall, disable the user service, remove the installed receiver and unit, quit the menu bar app and remove KeyRaft from Applications and Accessibility. Unpair the computers if you no longer need their Bluetooth relationship.
