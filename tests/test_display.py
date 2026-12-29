import sys
import unittest
from pathlib import Path
from unittest.mock import call, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "experiments"))
import display

SCREEN = "Display 1\n   I2C bus: /dev/i2c-2\n   DRM connector: card1-DP-1\n"
ONE = "I: found 1 external display\n"
READ = "I: VCP control #96 (0x60) = current: 15, max: 255\n"


class Monitor(unittest.TestCase):
    @patch("display.run")
    def test_linux(self, run):
        run.side_effect = [(0, SCREEN), (0, "VCP 60 SNC x0f\n")]
        self.assertEqual(display.linux(), 15)
        self.assertEqual(run.call_args_list, [
            call("ddcutil", "detect", "--terse"),
            call("ddcutil", "--bus", "2", "--terse", "getvcp", "60")])

    def test_unknown_or_duplicate(self):
        for listing in ["", SCREEN * 2, SCREEN.replace("DP", "eDP"),
                        SCREEN.replace("i2c-2", "i2c-x")]:
            with patch("display.run", return_value=(0, listing)) as run:
                with self.assertRaises(display.ProbeError):
                    display.linux()
                run.assert_called_once()

    @patch("display.sys.platform", "linux")
    def test_failed_read(self):
        for response in [(1, "VCP 60 SNC x01"), (0, "VCP 60 ERR"),
                         (0, "VCP 10 SNC x03"), (0, "VCP 60 SNC x00")]:
            with patch("display.run", side_effect=[(0, SCREEN), response]):
                with self.assertRaisesRegex(display.ProbeError, "Input unreadable"):
                    display.check()

    @patch("display.run")
    def test_intel(self, run):
        run.side_effect = [(1, ONE), (0, ONE + READ)]
        self.assertEqual(display.intel(), 15)
        self.assertEqual(run.call_args_list, [
            call("ddcctl", "-d", "0"), call("ddcctl", "-d", "1", "-i", "?")])

    def test_intel_disconnect_or_error(self):
        for reply in [READ, ONE + READ * 2, ONE + READ.replace("I:", "E:"),
                      ONE.replace("1", "0") + READ]:
            with patch("display.run", side_effect=[(1, ONE), (0, reply)]):
                self.assertIsNone(display.intel())


if __name__ == "__main__":
    unittest.main()
