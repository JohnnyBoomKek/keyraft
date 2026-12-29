# Release checklist

**Stop the release if anyone loses local keyboard or pointer control and cannot recover.** Stop for an unintended recipient, forwarding after permission loss, a stuck modifier, or a display that cannot return by its documented recovery procedure. Reproduce the failure, fix it, and repeat the affected trials before distributing a build.

## Build and upgrade

- [ ] Record the commit, build tools, supported systems, signing identity type and artifact hashes. Run both test jobs. Inspect the light and dark screenshots including the long-name error screen.
- [ ] Verify the downloaded app on a clean account, including platform signature checks and notarization. Check the receiver archive against the release checksum before installing.
- [ ] Install over the previous version, then roll back. Verify saved shortcuts and each device, including one with no monitor. Confirm a stable signer preserves Accessibility.
- [ ] Confirm opt-in login launch, disable it, uninstall and verify that the receiver stops.

## Physical tests

- [ ] Confirm pairing numbers on both devices, reject a wrong peer, test unavailable Bluetooth and revoke permissions. Verify input stays local during a connection test.
- [ ] Practice the return shortcut. Type, click, drag and scroll. Test both sides of each modifier. Disconnect with buttons held. Repeat with a password prompt, sleep, lock and wake.
- [ ] Verify both pictures with the timed trial. Test a missing cable, duplicated monitor identifiers and return during a pending switch. Confirm recovery after a forced exit.
- [ ] Run 100 complete physical switches on each supported path. Record attempts, failures and manual returns separately. Report synthetic tests and heartbeat checks separately.
- [ ] Complete setup using keyboard navigation and VoiceOver. Observe five new users without prompting. Ask permission before collecting notes or sharing results.

## Evidence and regressions

Use a [desk report](https://github.com/JohnnyBoomKek/keyraft/issues/new/choose) per combination of hardware and software. Link its last known working build, first failing build, reproduction steps, recovery and retest result. Remove names, hardware addresses, serials and any typed content. Update [compatibility](compatibility.md) only for combinations actually tested.

## Build the Mac download

Use Xcode and a rustup toolchain with both Mac targets. On a development machine run the following from the repository root.

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
./test.sh
bash mac/package.sh --preview
```

The preview builds both architectures in a temporary directory, runs the app checks on the native architecture, archives the app, then extracts it and verifies both signatures and architectures. The ZIP in `build/packages` marked `local-only` uses ad hoc signing. Keep it out of releases and leave your installed copy in place to preserve Accessibility access.

For distribution, use a clean checkout of the reviewed commit. Select a **Developer ID Application** signing identity from `security find-identity -v -p codesigning`. Configure a Keychain profile with `xcrun notarytool store-credentials` following [Apple’s notarization guide](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Keep credentials out of scripts, Git and issue reports.

The next command signs the committed sources with hardened runtime and submits the archive to Apple. Replace both placeholders.

```sh
KEYRAFT_DEVELOPER_ID='<identity fingerprint>' \
KEYRAFT_NOTARY_PROFILE='<keychain profile name>' \
bash mac/package.sh --notarize
```

Record the submission ID. If Apple rejects the archive, inspect its log with `xcrun notarytool log` using that ID and the same profile. On acceptance the script staples the ticket to the app and creates a fresh archive. It validates the extracted ticket and distribution policy before writing the ZIP and SHA-256 file to `build/packages`. Publication remains a separate step.

## Check the downloaded candidate

The hosted packaging tests build a universal preview on fresh Apple silicon and Intel runners without uploading it. Each test rejects a damaged ZIP and the ad hoc signature for distribution, then launches the extracted preview twice on its native architecture. This checks startup without a saved profile. A real browser download and its first-open security prompts still need verification.

On a clean Mac account, download the exact release ZIP with a browser. Get the expected SHA-256 digest and Developer ID Application certificate fingerprint from the reviewed release record. From the matching checkout run the following with those values.

```sh
bash mac/verify-download.sh "$HOME/Downloads/KeyRaft-<version>-universal.zip" '<SHA-256>' '<signing certificate SHA-1>'
```

This checks the archive digest, bundle identifier, both architectures, code signature against the expected Apple identity, stapled ticket and distribution policy. It uses a temporary directory and leaves the original download intact. See [Apple’s code signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

If all checks pass, unpack the original ZIP in Finder and open the app normally. Check that macOS accepts it with no security overrides. Complete setup and return control, then install the next signed build and verify that saved devices and permissions persist. Record the OS, architecture and result for each test.
