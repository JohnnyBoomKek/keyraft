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
        except Exception:  # noqa: BLE001 - propagate any failure through the report
            traceback.print_exc()
            success = False
        print("PASS" if success else "FAIL")
