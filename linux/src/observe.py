"""Read only the two disposable, exclusively grabbed devices passed by the test."""
import fcntl
import os
import select
import struct

handles = []
for path, expected in [("/keyboard", b"KeyRaft Keyboard"), ("/mouse", b"KeyRaft Mouse")]:
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    name = bytearray(256)
    fcntl.ioctl(fd, 0x81004506, name)  # EVIOCGNAME(256)
    if name.split(b"\0")[0] != expected:
        raise RuntimeError("Unexpected device")
    fcntl.ioctl(fd, 0x40044590, 1)  # EVIOCGRAB
    handles.append(fd)
print("exclusive")
event = struct.Struct("@llHHi")
while True:
    readable, _, _ = select.select(handles, [], [], 60)
    if not readable:
        raise TimeoutError("No test traffic")
    for fd in readable:
        try:
            packet = os.read(fd, event.size * 64)
        except OSError as error:
            if error.errno == 19:  # ENODEV after the fixture closes
                raise SystemExit(0)
            raise
        for _, _, kind, code, value in event.iter_unpack(packet):
            if kind:
                print(kind, code, value)
