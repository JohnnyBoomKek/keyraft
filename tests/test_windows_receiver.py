import ctypes as c
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "experiments"))
from windows_receiver import Input, Receiver, decode


def packet(kind, code, value):
    return struct.pack("<BBHi", kind, 1, code & 65535, value)


class WindowsReceiver(unittest.TestCase):
    def test_structure(self):
        self.assertEqual(c.sizeof(Input), 40 if c.sizeof(c.c_void_p) == 8 else 28)
        if sys.platform == "win32":
            self.assertTrue(c.windll.user32.SendInput)

    def test_packet_boundaries(self):
        for data in (
            b"",
            bytes(8),
            bytes(9),
            packet(1, 84, 1),
            packet(1, 30, 2),
            packet(2, 1, 10),
        ):
            with self.assertRaises(ValueError):
                decode(data)
        move = decode(packet(3, -10, 40000)).payload.mouse
        self.assertEqual((move.x, move.y, move.flags), (-10, 32767, 1))
        wheel = decode(packet(2, 8, -1)).payload.mouse
        self.assertEqual((wheel.flags, c.c_int32(wheel.data).value), (2048, -120))

    def test_disconnect(self):
        events = []
        session = Receiver(events.append)
        session.receive(packet(1, 30, 0))
        for code in (97, 30, 276):
            session.receive(packet(1, code, 1))
        session.close()
        session.close()
        self.assertEqual(len(events), 6)
        self.assertEqual(
            [e.payload.keyboard.flags for e in events if e.kind], [9, 8, 10, 11]
        )
        self.assertEqual(
            [
                (e.payload.mouse.flags, e.payload.mouse.data)
                for e in events
                if not e.kind
            ],
            [(128, 2), (256, 2)],
        )

    def test_retry_failed_release(self):
        def emit(event):
            if event.kind and event.payload.keyboard.flags == 10:
                raise OSError("unavailable")

        session = Receiver(emit)
        session.receive(packet(1, 272, 1))
        session.receive(packet(1, 30, 1))
        with self.assertRaises(OSError):
            session.close()
        self.assertEqual(list(session.held), [30])
        session.emit = lambda e: None
        session.close()
        self.assertFalse(session.held)


if __name__ == "__main__":
    unittest.main()
