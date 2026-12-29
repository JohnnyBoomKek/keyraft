"""One isolated desktop test on GitHub's Windows VM. No physical input capture."""

import ctypes as c
import os
import re
import subprocess
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "experiments"))
from windows_receiver import DWORD, ForegroundTrial


def require_ordinary_process():
    """The hosted image retains high integrity even after runas drops admin."""
    if c.windll.shell32.IsUserAnAdmin():
        raise RuntimeError("Refusing to test as administrator")

    def integrity():
        groups = subprocess.check_output(["whoami.exe", "/groups"])
        return re.findall(rb"S-1-16-(\d+)", groups)

    if integrity() == [b"12288"]:
        # Limit this non-admin test process only, before creating any window.
        from ctypes import wintypes

        class Label(c.Structure):
            _fields_ = [("sid", c.c_void_p), ("attributes", DWORD)]

        api = c.WinDLL("advapi32", use_last_error=True)
        kernel = c.WinDLL("kernel32", use_last_error=True)
        token = wintypes.HANDLE()
        sid = c.c_void_p()
        token_adjust_default = 0x80
        token_integrity_level = 25
        se_group_integrity = 0x20
        if not api.OpenProcessToken(
            c.c_void_p(-1), token_adjust_default, c.byref(token)
        ):
            raise c.WinError(c.get_last_error())
        try:
            if not api.ConvertStringSidToSidW("S-1-16-8192", c.byref(sid)):
                raise c.WinError(c.get_last_error())
            label = Label(sid, se_group_integrity)
            length = c.sizeof(label) + api.GetLengthSid(sid)
            if not api.SetTokenInformation(
                token, token_integrity_level, c.byref(label), length
            ):
                raise c.WinError(c.get_last_error())
        finally:
            kernel.LocalFree(sid)
            kernel.CloseHandle(token)
    if c.windll.shell32.IsUserAnAdmin() or integrity() != [b"8192"]:
        raise RuntimeError("An ordinary medium-integrity process is required.")
    print("Confirmed non-admin, medium integrity (8192)")


def trial():
    require_ordinary_process()
    import tkinter as tk

    root = tk.Tk()
    root.title("KeyRaft desktop trial")
    root.geometry("480x180+80+80")
    field = tk.Entry(root)
    field.pack(expand=True, fill=tk.BOTH)
    target = ForegroundTrial(field)
    seen = []
    buttons = []
    scroll = []
    positions = []
    field.bind("<KeyPress>", lambda e: seen.append(("down", e.keysym)))
    field.bind("<KeyRelease>", lambda e: seen.append(("up", e.keysym)))
    field.bind("<ButtonPress-1>", lambda e: buttons.append("down"))
    field.bind("<ButtonRelease-1>", lambda e: buttons.append("up"))
    field.bind("<MouseWheel>", lambda e: scroll.append(e.delta))
    field.bind("<Motion>", lambda e: positions.append(e.x_root))
    root.update()
    root.lift()
    field.focus_force()
    root.update()
    start = field.winfo_rootx() + field.winfo_width() // 2
    middle = field.winfo_rooty() + field.winfo_height() // 2
    sent = []

    def mouse():
        positions.clear()
        error = target.send(pointer=True)
        if error:
            print(error)
            root.quit()
            return
        sent.append("mouse")
        root.after(800, root.quit)

    def keyboard():
        error = target.send()
        if error:
            print(error)
            root.quit()
            return
        sent.append("keyboard")
        if not target.user.SetCursorPos(start, middle):
            print("Could not position the pointer over the field")
            root.quit()
            return
        root.after(500, mouse)

    root.after(500, keyboard)
    root.after(5000, root.quit)
    root.mainloop()
    keys = seen == [("down", "a"), ("up", "a")] and field.get() == "a"
    clicked = buttons == ["down", "up"]
    moved = any(x > start for x in positions)
    wheel = scroll == [120]
    print("Received press, character and disconnect release", keys)
    print("Click and disconnect release", clicked, "motion", moved, "wheel", wheel)
    root.destroy()
    return sent == ["keyboard", "mouse"] and keys and clicked and moved and wheel


if __name__ == "__main__":
    report = Path(__file__).resolve().parents[1] / "desktop-result.log"
    with report.open("x", buffering=1) as stream:
        sys.stdout = sys.stderr = stream
        try:
            if os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
                raise RuntimeError("Requires a GitHub hosted runner.")
            success = trial()
        except Exception:  # noqa: BLE001 - propagate any failure through the report
            traceback.print_exc()
            success = False
        print("PASS" if success else "FAIL")
