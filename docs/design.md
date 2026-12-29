# What crosses the Bluetooth link

The Mac talks directly to one paired Linux computer at a time. Video stays on the machines. The link carries input and a heartbeat, without a network server. During optional setup the receiver listens on a separate Bluetooth channel for up to two minutes. PSM 0x100f returns a temporary six-digit label only to the approved, authenticated peer. It accepts no input commands. The label is a visual cross-check and grants no access.

## Session lifecycle

1. Choose a profile. The Mac checks its Bluetooth pairing and opens a Classic L2CAP channel on PSM 0x1009. Linux requests BT_SECURITY_HIGH and checks the peer address against the configured Mac.
2. The receiver waits for the version-one hello before creating a virtual keyboard and pointer with Linux uinput. It sends a two-byte OK. A correctly shaped hello with a different version receives V1 and the connection closes before input devices are created. **Test connection** ends after four replies.
3. During sharing the Mac uses an active session event tap. Rust translates physical key positions. Pointer motion is relative. The Mac filters the ordinary events it forwards and shows a floating return reminder. Scroll direction and speed are profile settings.
4. The Mac checks the connection every 250 ms. It releases the filter after about 1.5 seconds without a reply. The Linux read timeout is two seconds. Closing the receiver file descriptors removes the virtual devices.
5. The emergency chord is consumed locally. Control and Shift may already be down on the receiver when the final key arrives. The receiver explicitly releases held buttons and keys on exit before removing both devices.

A connection test measures one heartbeat round trip. Pointer latency also includes radio scheduling, the computer’s event queue and display refresh. High polling rates can fill the bounded write queue. The app releases control on overflow.

## Frame reference

Each frame is eight bytes in little-endian order. A Bluetooth packet may contain multiple complete frames. Byte zero is the kind, byte one is version 1, bytes 2–3 are the code and bytes 4–7 are a signed value.

| Kind | Code | Value |
| --- | --- | --- |
| 0 | 0 | 0 for hello or heartbeat. Reply is ASCII OK. |
| 1 | Linux key code or 272–276 | 1 for down, 0 for up |
| 2 | 6 horizontal or 8 vertical | Signed wheel steps |
| 3 | X as a signed 16-bit value | Signed Y |

The Mac uses SwiftUI for the desk and settings, Objective-C for Apple’s Bluetooth and Core Graphics interfaces, and Rust for the sender’s mappings and packet encoding. The receiver is Rust.

## Direct HID lab

This independent path attempts a temporary Classic SDP service, a control channel on PSM 17 and an interrupt channel on PSM 19 with an already paired host. It checks authentication and encryption before sending HID reports. Report 1 is a keyboard with up to six non-modifier keys. Report 2 is a five-button mouse with a vertical wheel.

The user can also open a two-minute incoming window for one selected paired host. Both channels must match the selected address and use encryption. Incoming connections still need hardware testing. Bluetooth LE HID, boot mode and some HID control requests remain unsupported. A device may refuse pairing with a Mac, reserve the service, cache another device class or reject the report descriptor. Test with an empty document and a second way to control the host. Never rely on it to sign in or recover a device. There is no verified PS5, iPad or Android compatibility claim.

At 48 outstanding writes, KeyRaft drops new pointer movement to leave room for button releases, keys and heartbeats. At 64 outstanding writes it ends the session. The receiver attempts to release held keys and buttons on every exit, including malformed packets and timeouts.
