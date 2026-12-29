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
