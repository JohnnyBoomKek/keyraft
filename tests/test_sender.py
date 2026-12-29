"""Linux-only sender smoke test. Link the fixture with capture.c first."""

import ctypes as c
import socket
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "experiments"))
from sender import CALLBACK, Sender, barrier, frame

assert barrier([(1920, 1080, -1920, 0), (1280, 720, 0, 20)]) == (1280, 20, 1280, 739)
lib = c.CDLL(sys.argv[1])
lib.trial.argtypes = [CALLBACK]
offline, closed = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
closed.close()
with offline:
    inactive = Sender(offline)
    assert inactive.emit(1, 30, 1) == 0 and not inactive.held
    inactive.active = True
    assert inactive.emit(1, 30, 1) == -1 and not inactive.active
tx, rx = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
with tx, rx:
    trial = Sender(tx)
    trial.active = True
    assert lib.trial(CALLBACK(trial.emit)) == 1
    assert not trial.active
    tx.shutdown(socket.SHUT_WR)
    packets = []
    while packet := rx.recv(16):
        packets.append(packet)
    assert packets == [
        frame(3, 3, -4),
        frame(1, 272, 1),
        frame(1, 272, 0),
        frame(1, 29, 1),
        frame(1, 42, 1),
    ], packets
print("EIS motion, click, modifiers and emergency release passed")
