# Trust and recovery

KeyRaft handles input with the same reach as a physical keyboard. Pair only computers you control, verify the Bluetooth numbers, and check the selected device before sharing. A compromised paired Mac can send input whenever the Linux receiver is listening. A compromised destination can read anything you type while sharing.

- The Mac needs Bluetooth access. Accessibility enables an active session event filter during sharing. A Bluetooth test does not install the filter. Secure input, a disabled tap, sleep and lock notifications trigger release. System-reserved events, gestures and other software can still see or handle input.
- Linux uses an authenticated Bluetooth Classic channel and an explicit sender address. There is no separate application-level pairing key. Protect the operating system’s pairing database. Stop the user service when it is unnecessary.
- Access to uinput permits synthetic input. Run as an ordinary user. Avoid global writable device nodes, broad input groups and running this program as root. Lock-screen behavior depends on the desktop.
- Profiles, addresses and optional display serials are stored in local preferences. The application does not save typed text or collect analytics. System Bluetooth logs can contain identifying information.
- Press **Control + Shift + Escape** to release. If the Mac stalls, stop the receiver on Linux or disconnect the peer. Use the monitor’s own source selector if needed. Revoke Accessibility in System Settings and remove the pairing on both machines to tear down trust.

For a sensitive report, use GitHub private vulnerability reporting when available. Otherwise open an issue requesting a private channel without including exploit details or identifying logs.
