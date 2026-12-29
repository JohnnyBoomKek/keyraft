# Your first handoff

Use the **sender** for the computer with the keyboard and mouse and the **receiver** for the one you want to control. This guide covers the macOS sender and Linux receiver.

Keep both computers awake and leave automatic display switching off. If you share a monitor, use its physical selector to check each screen during setup. A successful test ends with the pointer moving on the sender again after **Control + Shift + Escape**.

If two people use the receiving computer at the same time with separate screens and keyboards, check where the pointer moves before you type. The computer decides which screen gets the keyboard and mouse. If the wrong person gets control, press **Control + Shift + Escape** and stop sharing.

## Set up with a keyboard

On the welcome screen, move to the kind of device you want and press Space. If Tab skips buttons, turn on [Keyboard navigation](https://support.apple.com/guide/voiceover/vo2753/mac) in System Settings → Keyboard. With VoiceOver, use your VoiceOver modifier with the arrow keys to move and with Space to activate a control.

Once you choose a device, these shortcuts open pages while KeyRaft is in front. Opening a page leaves the picture and keyboard where they are.

| Shortcut | Page |
| --- | --- |
| Command + 1 | My desk |
| Command + 2 | Devices |
| Command + 3 | Display |
| Command + 4 | Controls |
| Command + 5 | Settings |

In **Devices**, press Tab to move forward or Shift + Tab to move back. Choose **Keyboard & mouse only** if each device has its own screen. After pairing, choose **Test connection**, then **Practice here**. Type a few letters and press **Control + Shift + Escape**. Check for “You’re ready to return.” Press Return to finish practice.

## Try a tablet without installing a receiver

1. On first launch choose **Try a tablet or phone**. Otherwise choose **Devices → Add device → Tablet or Bluetooth device**. Keep **Keyboard & mouse only** selected.
2. Click **Bluetooth settings** in KeyRaft. This offers a Bluetooth keyboard and mouse service for two minutes during pairing. Open Bluetooth settings on the tablet and pair the two devices if supported.
3. Choose **Find paired devices** or **Refresh**, then select the tablet under **Choose paired device**. Click **Test connection**. The test checks for a secure Bluetooth connection and both input channels without typing, moving the pointer or switching video.
4. If the connection opens, choose **Done**. Try **Share input** with an empty note on the tablet. Verify a key press and pointer motion. Press **Control + Shift + Escape** to return.

If your paired device initiates connections, choose **Wait for this device to connect** and connect from the other device within two minutes. Use **Cancel pairing** to stop waiting. Open **Connection details** to inspect the steps.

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

The check first looks for a powered Bluetooth adapter. To check the keyboard and mouse separately while you troubleshoot Bluetooth, run `./target/release/keyraft --check-input`. You still need the full `--check` before pairing. If the full check stops at the adapter, turn on Bluetooth and check that the Bluetooth service is running. The input check creates and drops two virtual devices without pressing any keys. If it fails, check `ls -l /dev/uinput` and `test -w /dev/uinput && echo writable`. If the node is missing, your distribution may require loading the uinput module. Ask your administrator for a narrowly scoped active-seat permission if needed. Avoid granting all users access or running the receiver as root.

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

1. Open **Devices** and select **KeyRaft app**. Choose **Allow Bluetooth** if prompted. Click **Find paired devices**, then choose the computer you want to control. You can also type the **Linux controller address**.
2. In **Devices**, click **Test connection**. The app sends four heartbeats. A successful reply proves the Bluetooth path is open. It does not measure end-to-end typing latency.
3. In **Devices**, choose **Allow** and enable KeyRaft under **Privacy & Security → Accessibility**. Return to the app.
4. Choose **Practice here** and try Control + Shift + Escape locally. Leave a blank text editor open on Linux. Choose **Share input**. Confirm the banner before typing. Check pointer motion, a click, scrolling and a short word.
5. Press **Control + Shift + Escape**. Confirm you can use the Mac again. In **Controls**, assign separate Control + Shift + numbers for **This Mac** and each destination. Shortcuts default to off. Keep **Switch to the selected device and back** off unless you want an additional shortcut. See [display-only profiles](displays.md#add-a-console-or-another-video-source) for consoles.

## Find the other computer by name

1. Pair the computers in Bluetooth settings. In the graphical receiver installer, choose the paired computer you trust and approve it.
2. Choose **Show this computer**. To repeat this step later, open **Show-KeyRaft** from the extracted folder. The receiver shows a six-digit number for two minutes. This optional step uses Python 3.
3. On the sender, open **Devices → KeyRaft app → Find KeyRaft**. It asks paired computers for the temporary setup number. Select the computer that shows the same number, then confirm **Yes, use this computer**. Cancel if they differ.
4. Click **Test connection**. Sharing starts only when you choose it. If the computer doesn’t appear, close the setup window, wait a few seconds and use **Find paired devices** instead.

The matching number helps identify a screen. Bluetooth pairing and the receiver’s approved sender setting control access. Changing the saved device on the sender never changes who the receiver trusts.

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

## Graphical receiver preview

On an x86-64 Omarchy desktop with BlueZ, Zenity, systemd and writable uinput, extract the receiver archive and run **Install-KeyRaft** from your file manager. Choose the paired computer you recognize and confirm its address. Cancel if the address is unfamiliar. This installs for your account and enables login startup. If the file manager only opens text, use the manual installation above. The installer has been tested with simulated dialogs. A clean desktop walkthrough is pending. Developers can build the archive and SHA-256 file with `linux/package.sh` on Linux.

## Roll back or remove access

Stop sharing first. On Linux stop the service with `systemctl --user stop keyraft.service`. After a graphical upgrade, restore the previous receiver and configuration with the following commands if both backup files are present.

```sh
cd ~/.config/keyraft
test -f previous-receiver && test -f previous.env &&
  install -m755 previous-receiver ~/.local/bin/keyraft &&
  install -m600 previous.env receiver.env &&
  systemctl --user restart keyraft.service
```

For removal, disable the service as described above, delete the user service file and receiver, and remove the KeyRaft configuration and its backups. Run `systemctl --user daemon-reload`. Undo only uinput permissions granted specifically for KeyRaft. Keep any shared desktop input policy.

On the Mac, quit KeyRaft and replace the app with a trusted previous copy signed by the same developer. To remove access instead, turn off **Open KeyRaft at login**, forget each device, quit the app and remove its entries under **System Settings → Privacy & Security → Accessibility** and **Bluetooth**. Forget the pairing on both computers if no other app needs it.
