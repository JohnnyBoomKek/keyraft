"""Run with uv run --with hid-tools==0.12 tests/descriptor.py."""

from pathlib import Path
from hidtools.hid import ReportDescriptor

raw = Path("mac/HID.m").read_text().split("desc[] = {")[1].split("};")[0]
descriptor = ReportDescriptor.from_bytes(
    [int(v.strip(), 0) for v in raw.split(",") if v.strip()]
)
assert {k: v.size for k, v in descriptor.input_reports.items()} == {1: 9, 2: 5}
pressed = descriptor.format_report([1, 2, 0, 4, 0, 0, 0, 0, 0])
assert "LeftShift: 1" in pressed and "a and A" in pressed
released = descriptor.format_report([1] + [0] * 8)
assert "LeftShift: 0" in released and "a and A" not in released
mouse = " ".join(descriptor.format_report([2, 31, 129, 127, 255]).split())
assert "Button: 1 1 1 1 1" in mouse and "X: -127 | Y: 127 | Wheel: -1" in mouse
print("Independent HID descriptor, button, wheel and Shift+A release checks passed")
for code, key in [
    (100, "Non-US"),
    (103, "Keypad ="),
    (135, "Kanji1"),
    (136, "Kanji2"),
    (137, "Kanji3"),
    (139, "Kanji5"),
    (140, "Kanji6"),
]:
    assert key in descriptor.format_report([1, 0, 0, code, 0, 0, 0, 0, 0])
print("International keyboard report range passed")
