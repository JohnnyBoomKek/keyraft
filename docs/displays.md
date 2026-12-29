# Let one monitor follow two computers

Start with a working [keyboard and mouse handoff](setup.md). Keep both computers awake during setup. Connect each computer directly to a different input on the monitor. KeyRaft sends an input selection command over the sender’s video cable. Each computer still renders its own desktop.

## 1. Identify the display

Install [m1ddc](https://github.com/waydabber/m1ddc) on a supported Mac. The app checks the normal Homebrew locations in /opt/homebrew/bin and /usr/local/bin.

```sh
brew install m1ddc
m1ddc display list all
```

Select the correct profile in **Display**. With the serial field empty, **List displays** runs the same query. Copy the exact serial into the field and choose **Read input**. Save the result as **Mac input**. If more than one display reports the same serial or no serial is available, leave switching off.

## 2. Find the other input

Find the physical input selector before testing. Wake the second computer and use the monitor’s own selector to show it. If the Mac can still query the display, read the new value using a delayed Terminal command started before switching.

```sh
sleep 8
m1ddc display serial=YOUR_SERIAL get input
```

Return with the monitor controls and inspect Terminal. If the display disappears or the read fails, keep manual switching until you have confirmed a reliable return path.

Enter **decimal** input codes. For example, if the monitor reports 15 while showing the sender and 17 while showing the receiver, use 15 for **Mac input** and 17 for **Destination input**. Choose **Swap inputs** if the cables are reversed. This edits the saved codes without changing the picture.

Input codes can vary by firmware. Check the [tested monitor examples](compatibility.md#monitor-input-codes) if a preset does not work. Always confirm the picture on screen as well as the reported value.

## 3. Configure recovery

Open **Settings** with **Command + comma** and choose the same destination. **Keep the Mac display awake while sharing** is enabled by default. It temporarily prevents idle display sleep during automatic switching and releases the hold after the return attempt, even if the monitor fails to respond. It leaves system power settings unchanged.

KeyRaft tries to restore the Mac input up to three times, checking the reported input after each write. Choose one or two attempts for a shorter wait. A confirmed input code cannot guarantee a visible picture. Keep the physical selector accessible.

## 4. Test a round trip

1. Return the monitor to the Mac. Enter **Destination input** and enable **Follow input sharing**. Check the confirmation message.
2. Choose **My desk → Share input**. Wait for the second desktop. The first handoff checks the current Mac input, attempts a write, then reads it back.
3. Press **Control + Shift + Escape**. KeyRaft releases input and requests the Mac source. Allow several seconds for the video signal to settle.
4. If the monitor stays dark, use its physical selector. Turn off automatic switching and verify the port, cable, and DDC/CI setting in the monitor menu.

**Test link** never changes the display. A disconnect can prevent an automatic return. Some docks block DDC/CI, and some monitors accept commands only from the visible input. The software cannot guarantee recovery after power loss or a forced quit.

## Planned work

- Add a calibration assistant with a timed return and explicit picture confirmation. Never scan by blindly cycling inputs.
- Record separate read, write and return results for each monitor, firmware and cable path. Exclude serials.
- Add independent display-only profiles for consoles and a Linux-side return command for displays that ignore inactive inputs.
- Support multiple monitors per desk after testing partial failure and rollback.
