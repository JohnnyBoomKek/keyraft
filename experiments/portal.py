"""Probe the desktop-approved sender path. No background capture or forwarding."""
import sys
import uuid
import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
service = "org.freedesktop.portal.Desktop"
path = "/org/freedesktop/portal/desktop"
interface = "org.freedesktop.portal.InputCapture"
desktop = bus.get_object(service, path)
portal = dbus.Interface(desktop, interface)
props = dbus.Interface(desktop, "org.freedesktop.DBus.Properties")
version = int(props.Get(interface, "version"))
caps = int(props.Get(interface, "SupportedCapabilities"))
print(f"InputCapture v{version}, keyboard {bool(caps & 1)}, pointer {bool(caps & 2)}")
if caps & 3 != 3:
    sys.exit("Desktop does not offer both devices.")
if sys.argv[1:] != ["--ask"]:
    sys.exit(0)
if version != 1:
    sys.exit("This trial supports the version 1 permission flow only.")
loop = GLib.MainLoop()
token = "keyraft_" + uuid.uuid4().hex
request = path + "/request/" + bus.get_unique_name()[1:].replace(".", "_") + "/" + token
accepted = False

def result(code, values):
    global accepted
    if code == 0:
        session = bus.get_object(service, values["session_handle"])
        try:
            accepted = int(values.get("capabilities", 0)) & 3 == 3
        finally:
            dbus.Interface(session, "org.freedesktop.portal.Session").Close()
    loop.quit()

bus.add_signal_receiver(result, signal_name="Response", dbus_interface="org.freedesktop.portal.Request",
                        bus_name=service, path=request)
options = dbus.Dictionary({"handle_token": token, "session_handle_token": token + "_session",
                           "capabilities": dbus.UInt32(3)}, signature="sv")
portal.CreateSession("", options)
GLib.timeout_add_seconds(60, loop.quit)
loop.run()
print("Permission granted and session released." if accepted else "No session active.")
