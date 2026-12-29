"""Observe a fixed trial in our own full-screen guest window only."""

import os
import subprocess
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk

assert (
    Path("/sys/class/dmi/id/product_name").read_text().strip() == "KeyRaft desktop test"
)
assert os.geteuid() != 0
window = Gtk.Window()
window.set_title("KeyRaft desktop test")
window.fullscreen()
window.add_events(
    Gdk.EventMask.POINTER_MOTION_MASK
    | Gdk.EventMask.BUTTON_PRESS_MASK
    | Gdk.EventMask.BUTTON_RELEASE_MASK
    | Gdk.EventMask.SCROLL_MASK
    | Gdk.EventMask.SMOOTH_SCROLL_MASK
)
seen = set()
required = {"press", "release", "click", "up", "move", "scroll"}
positions = set()
observer = "observer" in sys.argv
mode = Path("/run/trial/mode").read_text().strip()
trial = None
passed = False


def observe(widget, event):
    if trial is None and not observer:
        return False
    kind = event.type
    if (
        kind in (Gdk.EventType.KEY_PRESS, Gdk.EventType.KEY_RELEASE)
        and event.keyval == Gdk.KEY_k
    ):
        seen.add("press" if kind == Gdk.EventType.KEY_PRESS else "release")
    if (
        kind in (Gdk.EventType.BUTTON_PRESS, Gdk.EventType.BUTTON_RELEASE)
        and event.get_button()[1] == 1
    ):
        seen.add("click" if kind == Gdk.EventType.BUTTON_PRESS else "up")
    if kind == Gdk.EventType.MOTION_NOTIFY:
        positions.add((event.x, event.y))
        if len(positions) >= 2:
            seen.add("move")
    if kind == Gdk.EventType.SCROLL:
        seen.add("scroll")
    return False


def finish():
    global passed
    if observer:
        if not Path("/home/tester/status").exists():
            return True
    elif trial.poll() != 0:
        Gtk.main_quit()
        return False
    expected = required if (mode == "seat1") == observer else set()
    passed = seen == expected and (bool(expected) or not positions)
    print(
        "Desktop result",
        sorted(seen),
        "positions",
        len(positions),
        "pass",
        passed,
        flush=True,
    )
    Gtk.main_quit()
    return False


def start():
    global trial
    print(
        "Window",
        type(window.get_display()).__name__,
        "focused",
        window.is_active(),
        "UID",
        os.geteuid(),
        flush=True,
    )
    backend = "Wayland" if mode in {"gnome", "plasma"} else "X11"
    if backend not in type(window.get_display()).__name__:
        Gtk.main_quit()
        return False
    if not window.is_active():
        return True
    if observer:
        positions.clear()
        seen.clear()
        Path.home().joinpath("ready").touch()
        GLib.timeout_add(250, finish)
        return False
    if mode.startswith("seat") and not Path("/home/observer/ready").exists():
        return True
    trial = subprocess.Popen(
        ["/probe", "--exact", "hardware::desktop_guest", "--ignored", "--nocapture"]
    )
    GLib.timeout_add(5500, finish)
    return False


window.connect("event", observe)
window.show_all()
window.present()
GLib.timeout_add(2500, start)
GLib.timeout_add_seconds(30, Gtk.main_quit)
Gtk.main()
sys.exit(0 if passed else 1)
