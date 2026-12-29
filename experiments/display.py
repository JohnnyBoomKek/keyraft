"""Check one external monitor without switching inputs or logging device IDs."""
import os
import platform
import re
import subprocess
import sys


class ProbeError(Exception):
    pass


def run(*args):
    try:
        result = subprocess.run(args, capture_output=True, timeout=20,
                                env=dict(os.environ, LC_ALL="C"))
    except subprocess.TimeoutExpired:
        raise ProbeError("Monitor check timed out. Try a direct cable.")
    except OSError:
        raise ProbeError(f"Could not start {args[0]}. Check the installation.")
    return result.returncode, result.stdout.decode(errors="replace")


def unique(values):
    if len(values) != 1:
        raise ProbeError("Connect exactly one external monitor and try again.")
    return values[0]


def linux():
    status, listing = run("ddcutil", "detect", "--terse")
    blocks = re.split(r"(?m)^(?:Invalid display|Display [0-9]+)\s*$", listing)[1:]
    block = unique(blocks)
    connector = unique(re.findall(r"(?m)^\s*DRM connector:\s*(\S+)\s*$", block))
    if not re.fullmatch(r"card\d+-(?:DP|HDMI-A|DVI-[DI])-\d+(?:-\d+)*", connector):
        raise ProbeError("Could not identify an external video connector.")
    bus = unique(re.findall(r"(?m)^\s*I2C bus:\s*/dev/i2c-([0-9]+)\s*$", block))
    if status:
        raise ProbeError("Display detected. Check ddcutil access and the monitor’s DDC/CI setting.")
    status, reply = run("ddcutil", "--bus", bus, "--terse", "getvcp", "60")
    match = re.fullmatch(r"VCP 60 SNC x([0-9a-fA-F]{2})", reply.strip())
    return int(match[1], 16) if not status and match else None


def intel():
    # ddcctl lists screens and exits 1 for an out-of-range display.
    status, listing = run("ddcctl", "-d", "0")
    pattern = r"(?m)^I: found (\d+) external displays?$"
    counts = re.findall(pattern, listing)
    if status != 1 or not counts:
        raise ProbeError("Could not list displays with ddcctl.")
    if counts != ["1"]:
        raise ProbeError("Connect exactly one external monitor and try again.")
    status, reply = run("ddcctl", "-d", "1", "-i", "?")
    values = re.findall(r"(?m)^I: VCP control #96 \(0x60\) = current: (\d{1,3}), max: \d+$", reply)
    if not status and re.findall(pattern, reply) == ["1"] and len(values) == 1:
        return int(values[0])


def check():
    if sys.platform == "linux":
        value = linux()
    elif sys.platform == "darwin" and platform.machine() == "x86_64" and "Intel" in run(
            "sysctl", "-n", "machdep.cpu.brand_string")[1]:
        value = intel()
    else:
        raise ProbeError("This experiment is for Linux and Intel Macs.")
    if not value or value > 255:
        raise ProbeError("Display detected. Input unreadable. Check DDC/CI and the cable.")
    print(f"Read input {value}. Switching and return remain untested.")


if __name__ == "__main__":
    try:
        check()
    except ProbeError as error:
        sys.exit(str(error))
