# Switch one monitor between computers and consoles

For computers, start with a working [keyboard and mouse handoff](setup.md). For a console, choose **Devices → Add device → Console or video source** and give it a name. Skip Bluetooth setup for display-only devices. Keep both computers awake during setup. Connect each computer directly to a different input on the monitor. KeyRaft sends an input selection command over the sender’s video cable. Each computer still renders its own desktop.

For a tablet or a computer with its own screen, choose **Devices → Keyboard & mouse only**. The status below the selector confirms display switching is off. You can skip the monitor setup below. Choose **Input + display** to switch both, or **Display only** for video without input sharing.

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

**Test connection** never changes the display. A disconnect can prevent an automatic return. Some docks block DDC/CI, and some monitors accept commands only from the visible input. The software cannot guarantee recovery after power loss or a forced quit.

## Add a console or another video source

1. In **Devices**, choose **Add device → Console or video source**. Give the profile a name and select **Configure display**. You can also enable **Display only** on an existing profile.
2. Confirm the serial and Mac input, then enter the source’s decimal input code. Use the same serial and Mac code for every profile on that monitor. The firmware determines which codes work.
3. In **Controls**, assign a shortcut to **This Mac** before assigning one to the console. Choose different numbers for all destinations. The app must be running to receive the shortcuts.
4. Choose the console in **My desk** or the menu bar. KeyRaft ends any active sharing session and sends a monitor command. Use the console’s controller to play. Use the **This Mac** shortcut to restore the picture, even after relaunching KeyRaft.

Display-only mode controls video selection. It does not route sound or send controller, keyboard or mouse events to the console. **Control + Shift + Escape** ends a live input sharing session. Use the assigned **This Mac** shortcut for a display-only source.

## Planned work

- Add a calibration assistant with a timed return and explicit picture confirmation. Never scan by blindly cycling inputs.
- Record separate read, write and return results for each monitor, firmware and cable path. Exclude serials.
- Add a Linux-side return command for displays that ignore inactive inputs.
- Support multiple monitors per desk after testing partial failure and rollback.
