from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

from scripts.vitals import samples


class VitalsTest(TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.proc = Path(directory.name) / "proc"
        (self.proc / "net").mkdir(parents=True)
        self.sys = Path(directory.name) / "sys"
        (self.sys / "net/eth0/device").mkdir(parents=True)
        (self.proc / "meminfo").write_text(
            "MemTotal: 8388608 kB\nMemAvailable: 2097152 kB\n"
        )
        (self.proc / "stat").write_text("cpu 100 0 20 80 0 0 0 0 0 0\n")
        self.network(eth0=(100, 200), wg0=(100, 200))
        self.readings = samples(self.proc, self.sys)

    def network(self, **interfaces):
        rows = ["Inter-| Receive | Transmit", " face |bytes ..."]
        for name, (rx, tx) in interfaces.items():
            rows.append(f"  {name}: {rx} 0 0 0 0 0 0 0 {tx} 0 0 0 0 0 0 0")
        (self.proc / "net/dev").write_text("\n".join(rows))

    @patch("scripts.vitals.time.monotonic", side_effect=[10, 12])
    def test_usage_and_rates(self, clock):
        first = next(self.readings)
        self.assertEqual(first["text"], "6.0GB / 8.0GB (75%)")
        self.assertEqual(first["ram"], 75)
        self.assertIsNone(first["cpu"])
        self.assertIsNone(first["temp"])
        self.assertEqual(first["down"], 0)

        zone = self.sys / "thermal/thermal_zone1"
        zone.mkdir(parents=True)
        (zone / "type").write_text("soc-die-thermal\n")
        (zone / "temp").write_text("50600\n")
        (self.proc / "stat").write_text("cpu 120 0 25 145 10 0 0 0 10 0\n")
        self.network(eth0=(1100, 400), wg0=(1100, 400))
        second = next(self.readings)
        self.assertEqual(second["cpu"], 25)
        self.assertEqual(second["temp"], 51)
        self.assertEqual(second["down"], 500)
        self.assertEqual(second["up"], 100)

    def test_device_changes_and_counter_resets(self):
        next(self.readings)
        (self.sys / "net/wlan0/device").mkdir(parents=True)
        self.network(eth0=(0, 0), wlan0=(5000000, 1000000))
        second = next(self.readings)
        self.assertEqual(second["down"], 0)
        self.assertEqual(second["up"], 0)

    @patch("scripts.vitals.time.monotonic", side_effect=[10, 11, 12, 13])
    def test_missing_counters_leave_ram_live_and_reset_baselines(self, clock):
        next(self.readings)
        (self.proc / "net/dev").unlink()
        (self.proc / "stat").unlink()
        (self.proc / "meminfo").write_text("MemTotal: 100 kB\nMemAvailable: 40 kB\n")
        missing = next(self.readings)
        self.assertEqual(missing["ram"], 60)
        self.assertIsNone(missing["cpu"])
        self.assertIsNone(missing["down"])

        self.network(eth0=(20000, 30000))
        (self.proc / "stat").write_text("cpu 200 0 20 180 0 0 0 0 0 0\n")
        recovered = next(self.readings)
        self.assertIsNone(recovered["cpu"])
        self.assertEqual(recovered["down"], 0)
        self.network(eth0=(20100, 30000))
        self.assertEqual(next(self.readings)["down"], 100)
