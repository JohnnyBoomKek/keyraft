"""Windows input receiver experiment. No listener or background input capture."""

import ctypes as c
import struct
import sys

WORD, DWORD, LONG = c.c_uint16, c.c_uint32, c.c_int32


class Keyboard(c.Structure):
    _fields_ = [
        ("vk", WORD),
        ("scan", WORD),
        ("flags", DWORD),
        ("time", DWORD),
        ("extra", c.c_size_t),
    ]


class Mouse(c.Structure):
    _fields_ = [
        ("x", LONG),
        ("y", LONG),
        ("data", DWORD),
        ("flags", DWORD),
        ("time", DWORD),
        ("extra", c.c_size_t),
    ]


class Payload(c.Union):
    _fields_ = [("keyboard", Keyboard), ("mouse", Mouse)]


class Input(c.Structure):
    _fields_ = [("kind", DWORD), ("payload", Payload)]


def mouse(flags, data=0, x=0, y=0):
    return Input(0, Payload(mouse=Mouse(x, y, data, flags)))


# Extended Set 1 positions require the E0 flag. Reject unmapped positions.
EXTENDED = {
    96: 28,
    97: 29,
    98: 53,
    100: 56,
    102: 71,
    103: 72,
    104: 73,
    105: 75,
    106: 77,
    107: 79,
    108: 80,
    109: 81,
    110: 82,
    111: 83,
    125: 91,
    126: 92,
}


def decode(packet):
    if len(packet) != 8:
        raise ValueError("Expected one complete frame")
    kind, version, code, value = struct.unpack("<BBHi", packet)
    if version != 1:
        raise ValueError("Unknown protocol version")
    if kind == 3:
        x = c.c_int16(code).value
        return mouse(1, x=x, y=max(-32768, min(value, 32767)))
    if kind == 2 and code in (6, 8):
        return mouse(0x1000 if code == 6 else 0x800, 120 * max(-100, min(value, 100)))
    if kind == 1 and value in (0, 1):
        if 272 <= code <= 276:
            down = (2, 8, 32, 128, 128)[code - 272]
            return mouse(down if value else down << 1, max(0, code - 274))
        if 1 <= code <= 83 or code in (86, 87, 88) or code in EXTENDED:
            flags = 8 | (code in EXTENDED) | (0 if value else 2)
            return Input(
                1, Payload(keyboard=Keyboard(0, EXTENDED.get(code, code), flags))
            )
    raise ValueError("Unsupported input")


class Receiver:
    def __init__(self, emit):
        self.emit = emit
        self.held = {}

    def receive(self, packet):
        event = decode(packet)
        kind, _, code, value = struct.unpack("<BBHi", packet)
        if kind == 1 and not value and code not in self.held:
            return
        self.emit(event)
        if kind == 1:
            if value:
                self.held[code] = packet[:4] + bytes(4)
            else:
                self.held.pop(code)

    def close(self):
        errors = []
        for packet in reversed(list(self.held.values())):
            try:
                self.receive(packet)
            except OSError as error:
                errors.append(error)
        if errors:
            raise errors[0]


def trial():
    """Explicit foreground trial with one fixed letter and no external input."""
    import tkinter as tk

    if c.windll.shell32.IsUserAnAdmin():
        raise SystemExit("Use a standard desktop account without elevation.")
    user = c.WinDLL("user32", use_last_error=True)
    user.GetForegroundWindow.restype = c.c_void_p
    user.GetAncestor.argtypes = [c.c_void_p, DWORD]
    user.GetAncestor.restype = c.c_void_p
    user.SendInput.argtypes = [DWORD, c.POINTER(Input), c.c_int]
    user.SendInput.restype = DWORD
    window = tk.Tk()
    window.title("KeyRaft input test")
    status = tk.StringVar(value="Select Test to send one key to this window.")
    tk.Label(window, textvariable=status, padx=20, pady=12).pack()
    entry = tk.Entry(window)
    entry.pack()
    seen = []
    entry.bind("<KeyPress>", lambda e: seen.append("down"))
    entry.bind("<KeyRelease>", lambda e: seen.append("up"))

    def run():
        entry.delete(0, tk.END)
        entry.focus_set()
        seen.clear()
        batch = (Input * 2)()
        events = []
        receiver = Receiver(events.append)
        receiver.receive(struct.pack("<BBHi", 1, 1, 30, 1))
        receiver.close()
        batch[:] = events
        root = user.GetAncestor(entry.winfo_id(), 2)
        if (
            not root
            or root != user.GetForegroundWindow()
            or window.focus_get() != entry
        ):
            status.set("Click this window and try again.")
            return
        if any(user.GetAsyncKeyState(vk) & 0x8000 for vk in (16, 17, 18, 91, 92)):
            status.set("Release modifier keys and try again.")
            return
        count = user.SendInput(2, batch, c.sizeof(Input))
        if count != 2:
            if count == 1:
                user.SendInput(1, c.byref(batch[1]), c.sizeof(Input))
            status.set("Windows did not accept the complete input.")
            return

        def result():
            if seen == ["down", "up"] and len(entry.get()) == 1:
                status.set("Passed. One character arrived and the key was released.")
            else:
                status.set("Could not verify both the character and release.")

        window.after(500, result)

    tk.Button(window, text="Test", command=run).pack(pady=12)
    window.mainloop()


if __name__ == "__main__":
    if sys.platform != "win32" or sys.argv[1:] != ["--trial"]:
        raise SystemExit("Run on Windows with --trial for a foreground test.")
    trial()
