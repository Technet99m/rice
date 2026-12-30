"""Stream one set of Linux system readings per second for all mybar screens."""

import json
import time
from pathlib import Path


def cpu_ticks(proc):
    with (proc / "stat").open() as stat:
        # Guest time is already counted in user/nice. Treat iowait as idle.
        ticks = [int(value) for value in stat.readline().split()[1:9]]
    return sum(ticks), ticks[3] + ticks[4]


def temperature(thermal):
    for zone in thermal.glob("thermal_zone*"):
        try:
            sensor = (zone / "type").read_text().strip()
            if sensor in (
                "x86_pkg_temp",
                "cpu-thermal",
                "soc-die-thermal",
                "macsmc_soc_die",
            ):
                return round(int((zone / "temp").read_text()) / 1000)
        except (OSError, ValueError):
            continue
    return None


def memory(proc):
    fields = {}
    for line in (proc / "meminfo").read_text().splitlines():
        name, value, *_ = line.split()
        fields[name] = int(value)
    total = fields["MemTotal:"]
    used = total - fields["MemAvailable:"]
    percent = int(100 * used / total + 0.5)
    return percent, f"{used / 2**20:.1f}GB / {total / 2**20:.1f}GB ({percent}%)"


def network(proc, devices):
    # Count physical interfaces once, even when traffic also passes through a VPN.
    counters = {}
    for line in (proc / "net/dev").read_text().splitlines()[2:]:
        name, data = line.strip().split(":", 1)
        if (devices / name / "device").exists():
            fields = data.split()
            counters[name] = (int(fields[0]), int(fields[8]))
    return counters


def samples(proc=Path("/proc"), sys=Path("/sys/class")):
    previous = {}
    last_total = last_idle = last_time = 0
    while True:
        now = time.monotonic()
        total, idle = cpu_ticks(proc)
        current = network(proc, sys / "net")
        ram, text = memory(proc)
        cpu = None
        if last_total and total > last_total:
            busy = 1 - (idle - last_idle) / (total - last_total)
            cpu = round(100 * max(0, min(1, busy)))

        down = up = 0
        for name in current.keys() & previous.keys():
            rx, tx = current[name]
            old_rx, old_tx = previous[name]
            down += max(0, rx - old_rx)
            up += max(0, tx - old_tx)
        elapsed = now - last_time
        yield {
            "text": text,
            "cpu": cpu,
            "temp": temperature(sys / "thermal"),
            "ram": ram,
            "down": round(down / elapsed),
            "up": round(up / elapsed),
        }
        previous = current
        last_total, last_idle, last_time = total, idle, now


if __name__ == "__main__":
    for sample in samples():
        print(json.dumps(sample), flush=True)
        time.sleep(1)
