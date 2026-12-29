"""Opt-in, single-session sender for the version 1 InputCapture portal."""

import ctypes as c
import re
import signal
import socket
import struct
import sys
import time
import uuid
from pathlib import Path

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

CALLBACK = c.CFUNCTYPE(c.c_int, c.c_int, c.c_int, c.c_int)
PORTAL = "org.freedesktop.portal.Desktop"
PATH = "/org/freedesktop/portal/desktop"
CAPTURE = "org.freedesktop.portal.InputCapture"


def frame(kind, code, value):
    return struct.pack("<BBHi", kind, 1, code & 0xFFFF, value)


class Sender:
    def __init__(self, link):
        self.link = link
        self.held = set()
        self.active = False

    def emit(self, kind, code, value):
        if not self.active:
            return 0
        if kind == 1:
            if not (1 <= code <= 111 or code in (117, 124, 125, 126) or 272 <= code <= 276):
                return 0
            if value:
                self.held.add(code)
            else:
                self.held.discard(code)
            if code == 1 and value and self.held & {29, 97} and self.held & {42, 54}:
                self.active = False
                return -1
        elif kind == 3:
            code = max(-32768, min(code, 32767))
        elif not value:
            return 0
        try:
            if self.link.send(frame(kind, code, value)) == 8:
                return 0
        except OSError:
            pass
        self.active = False
        return -1


def options(**values):
    return dbus.Dictionary(values, signature="sv")


def token():
    return "keyraft_" + uuid.uuid4().hex


def barrier(zones):
    w, h, x, y = max(zones, key=lambda z: z[2] + z[0])
    return (x + w, y, x + w, y + h - 1)


class Trial:
    def __init__(self, address):
        self.address = address
        self.loop = GLib.MainLoop()
        self.bus = dbus.SessionBus()
        desktop = self.bus.get_object(PORTAL, PATH)
        self.portal = dbus.Interface(desktop, CAPTURE)
        props = dbus.Interface(desktop, "org.freedesktop.DBus.Properties")
        if (
            int(props.Get(CAPTURE, "version")) != 1
            or int(props.Get(CAPTURE, "SupportedCapabilities")) & 3 != 3
        ):
            raise RuntimeError(
                "This trial requires InputCapture v1 with keyboard and pointer."
            )
        self.lib = c.CDLL(str(Path(__file__).resolve().with_name("capture.so")))
        self.lib.capture_open.restype = c.c_void_p
        self.lib.ei_get_fd.argtypes = [c.c_void_p]
        self.lib.ei_unref.argtypes = [c.c_void_p]
        self.lib.capture_dispatch.argtypes = [c.c_void_p, CALLBACK]
        self.session = self.client = self.sender = self.link = self.activation = None

    def request(self, method, callback, extra=(), **args):
        name = token()
        path = (
            PATH
            + "/request/"
            + self.bus.get_unique_name()[1:].replace(".", "_")
            + "/"
            + name
        )

        def response(code, values):
            if code:
                self.stop("Desktop permission was declined or setup stopped.")
                return
            try:
                callback(values)
            except (
                dbus.DBusException,
                OSError,
                RuntimeError,
                ValueError,
                KeyError,
                TypeError,
            ) as exc:
                self.stop("Setup stopped. " + str(exc))

        self.bus.add_signal_receiver(
            response,
            signal_name="Response",
            dbus_interface="org.freedesktop.portal.Request",
            bus_name=PORTAL,
            path=path,
        )
        method(self.session or "", options(handle_token=name, **args), *extra)

    def created(self, values):
        self.session = values["session_handle"]
        if int(values["capabilities"]) & 3 != 3:
            self.stop("Both keyboard and pointer permission are required.")
            return
        fd = self.portal.ConnectToEIS(self.session, options()).take()
        self.client = self.lib.capture_open(fd)
        if not self.client:
            raise RuntimeError("Could not connect to the desktop event stream.")
        self.request(self.portal.GetZones, self.zones)

    def zones(self, values):
        position = dbus.Struct(barrier(values["zones"]), signature="iiii")
        barriers = dbus.Array(
            [options(barrier_id=dbus.UInt32(1), position=position)], signature="a{sv}"
        )
        self.request(
            self.portal.SetPointerBarriers, self.arm, (barriers, values["zone_set"])
        )

    def arm(self, values):
        if values.get("failed_barriers"):
            self.stop("The desktop rejected the screen edge.")
            return
        self.link = socket.socket(
            socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP
        )
        self.link.settimeout(5)
        self.link.setsockopt(274, 4, bytes([3, 0]))
        self.link.connect((self.address, 0x1009))
        if self.link.getsockopt(274, 4, 2)[0] < 3:
            raise RuntimeError("The paired link could not be secured.")
        self.link.sendall(frame(0, 0, 0))
        if self.link.recv(3) != b"OK":
            raise RuntimeError("Receiver did not accept the version.")
        self.link.setblocking(False)
        self.sender = Sender(self.link)
        self.callback = CALLBACK(self.sender.emit)
        self.last = time.monotonic()
        GLib.timeout_add(250, self.heartbeat)
        GLib.io_add_watch(
            self.lib.ei_get_fd(self.client),
            GLib.IO_IN | GLib.IO_ERR | GLib.IO_HUP,
            self.receive,
        )
        for name in ["Activated", "Deactivated", "Disabled", "ZonesChanged"]:
            self.portal.connect_to_signal(name, self.state, member_keyword="member")
        print(
            "Move through the right edge to share for up to 15 seconds. Control + Shift + Escape returns here.",
            flush=True,
        )
        self.portal.Enable(self.session, options())

    def state(self, session, values, member):
        if session != self.session:
            return
        if member != "Activated":
            self.stop("Desktop released capture.")
        elif self.activation is None:
            self.activation = values["activation_id"]
            self.sender.active = True
            print("Sharing. Control + Shift + Escape returns here.", flush=True)
            GLib.timeout_add_seconds(15, self.stop)

    def heartbeat(self):
        try:
            for _ in range(16):
                try:
                    response = self.link.recv(3)
                except BlockingIOError:
                    break
                if response != b"OK":
                    return self.stop("Connection closed.")
                self.last = time.monotonic()
            if time.monotonic() - self.last > 1.5:
                return self.stop("Receiver stopped responding.")
            self.link.sendall(frame(0, 0, 0))
            return True
        except OSError:
            return self.stop("Connection lost.")

    def receive(self, fd, condition):
        if (
            condition != GLib.IO_IN
            or self.lib.capture_dispatch(self.client, self.callback) < 0
        ):
            return self.stop()
        return True

    def stop(self, message="Returning control."):
        if self.sender:
            self.sender.active = False
            self.sender.held.clear()
        print(message, flush=True)
        self.loop.quit()
        return False

    def run(self):
        GLib.timeout_add_seconds(90, self.stop)
        for sig in (signal.SIGTERM, signal.SIGINT):
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, sig, self.stop)
        try:
            self.request(
                self.portal.CreateSession,
                self.created,
                session_handle_token=token(),
                capabilities=dbus.UInt32(3),
            )
            self.loop.run()
        finally:
            if self.link:
                self.link.close()
            if self.client:
                self.lib.ei_unref(self.client)
            if self.session:
                try:
                    if self.activation is not None:
                        self.portal.Release(
                            self.session, options(activation_id=self.activation)
                        )
                finally:
                    dbus.Interface(
                        self.bus.get_object(PORTAL, self.session),
                        "org.freedesktop.portal.Session",
                    ).Close()


if __name__ == "__main__":
    if (
        len(sys.argv) != 3
        or sys.argv[1] != "--share"
        or not re.fullmatch(r"(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}", sys.argv[2])
    ):
        sys.exit("Specify --share followed by the address of your paired receiver.")
    DBusGMainLoop(set_as_default=True)
    if (
        input(
            "Allow this paired computer to receive keyboard and mouse input for 15 seconds? Type yes to continue. "
        )
        == "yes"
    ):
        Trial(sys.argv[2]).run()
