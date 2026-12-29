"""One isolated desktop test on GitHub's Windows VM. No physical input capture."""

import ctypes as c
import os
import re
import struct
import subprocess
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "experiments"))
from windows_receiver import DWORD, Input, Receiver


def trial():
    import tkinter as tk

    groups = subprocess.check_output(["whoami.exe", "/groups"])
    levels = re.findall(rb"S-1-16-(\d+)", groups)
    admin = bool(c.windll.shell32.IsUserAnAdmin())
    print("Administrator", admin, "integrity levels", levels)
    if admin or levels != [b"8192"]:
        raise RuntimeError("An ordinary medium-integrity process is required.")
    user = c.WinDLL("user32", use_last_error=True)
    user.GetForegroundWindow.restype = c.c_void_p
    user.GetAncestor.argtypes = [c.c_void_p, DWORD]
    user.GetAncestor.restype = c.c_void_p
    user.SendInput.argtypes = [DWORD, c.POINTER(Input), c.c_int]
    user.SendInput.restype = DWORD
    root = tk.Tk()
    root.title("KeyRaft desktop trial")
    root.geometry("480x180+80+80")
    field = tk.Entry(root)
    field.pack(expand=True, fill=tk.BOTH)
    seen = []
    field.bind("<KeyPress>", lambda e: seen.append(("down", e.keysym)))
    field.bind("<KeyRelease>", lambda e: seen.append(("up", e.keysym)))
    root.update()
    root.lift()
    field.focus_force()
    root.update()

    def send():
        target = user.GetAncestor(field.winfo_id(), 2)
        if (
            not target
            or target != user.GetForegroundWindow()
            or root.focus_get() != field
        ):
            print("No foreground input field")
            root.quit()
            return
        if any(user.GetAsyncKeyState(vk) & 0x8000 for vk in (16, 17, 18, 91, 92)):
            print("A modifier is active")
            root.quit()
            return
        events = []
        receiver = Receiver(events.append)
        receiver.receive(struct.pack("<BBHi", 1, 1, 30, 1))
        receiver.close()
        batch = (Input * len(events))(*events)
        count = user.SendInput(len(events), batch, c.sizeof(Input))
        if count == 1:
            user.SendInput(1, c.byref(batch[1]), c.sizeof(Input))
        print("Foreground confirmed, SendInput count", count)
        root.after(800, root.quit)

    root.after(500, send)
    root.after(5000, root.quit)
    root.mainloop()
    passed = seen == [("down", "a"), ("up", "a")] and field.get() == "a"
    print("Received press, character and disconnect release", passed)
    root.destroy()
    return passed


if __name__ == "__main__":
    report = Path(__file__).resolve().parents[1] / "desktop-result.log"
    with report.open("x", buffering=1) as stream:
        sys.stdout = sys.stderr = stream
        try:
            if os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
                raise RuntimeError("Requires a GitHub hosted runner.")
            success = trial()
        except Exception:
            traceback.print_exc()
            success = False
        print("PASS" if success else "FAIL")
