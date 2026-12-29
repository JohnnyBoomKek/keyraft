# Share a monitor

If each device has its own screen, choose **Keyboard & mouse only** in **Devices**. Both pictures stay where they are. You can skip this guide.

For a shared monitor, plug each device into a different video input. Wake both devices. Use the monitor’s own buttons to switch to the second device and back to the Mac before you try the app. **Keep those buttons within reach.** Some monitors stop accepting commands from a computer once its picture disappears.

## What you need

The preview uses [m1ddc](https://github.com/waydabber/m1ddc) on a Mac with Apple silicon. Your monitor must accept input changes over the video cable. If its settings include **DDC/CI**, turn that on. Try a direct cable first, since some docks block these commands.

Install the helper once using [Homebrew](https://brew.sh/).

```sh
brew install m1ddc
```

## Add a console or another video source

Choose **Switch to a console or another video source** on first launch, or **Devices → Add device → Console or video source** later. Give it a familiar name. Leave **Display only** selected and choose **Set up monitor**. The keyboard and mouse stay on the Mac. Use the console controller to play. KeyRaft doesn’t route audio. You can skip Bluetooth pairing and Accessibility permission.

For a second computer, [test keyboard and mouse sharing](setup.md) first. Choose **Input + display** in **Devices** and open **Set up monitor**.

## Teach KeyRaft which picture belongs to each device

1. Choose the monitor by name. Use **Find monitors** or **Refresh** if needed. If the app can’t identify it uniquely, use the monitor buttons instead.
2. While you see the Mac, click **Check current input**, then **Save for this Mac**.
3. Choose **Learn the other input…** and **Start 15-second timer**. Use the **monitor buttons** to show the other device within 15 seconds.
4. Wait 20 seconds on that picture. Use the monitor buttons to return to the Mac. KeyRaft only reads the input during this step.
5. If you saw the right picture and KeyRaft found a different input, click **Save input … for** your device. Check the two saved entries and choose **Done**.

If the reading fails or stays the same, try again with the other device awake. Some displays can only be read while showing the Mac. Leave automatic switching off if you can’t confirm both inputs. You can still share the keyboard and mouse.

## Test the return trip

In **Controls**, give **This Mac** and the other device different shortcuts. Write down both and keep KeyRaft running. In **Display**, choose **Test both pictures…**. KeyRaft attempts to return after 15 seconds. Choose **Return now** to end the test early. If the monitor is still responding to the initial check when you cancel or time runs out, KeyRaft skips the switch. If a switch is already underway, the return waits for that command to finish. Confirm only if you saw both pictures. For a console, the first switch asks you to press the return shortcut while still on the original input. Then try switching to the device and back with those shortcuts. A successful reading alone cannot confirm that the monitor will accept both changes.

**Control + Shift + Escape** stops active keyboard and mouse sharing. For a display-only device use the **This Mac** shortcut. If the picture doesn’t return, use the monitor buttons, then turn off **Follow input sharing** for a computer or stop using the display-only shortcut.

## Advanced monitor settings

Input numbers vary by model and firmware. Only enter manual values that you have confirmed on your own monitor. Some LG models use alternate input commands. Changing that option clears the saved inputs, so learn both again. See the [hardware notes](compatibility.md) for examples.
