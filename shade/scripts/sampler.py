#!/usr/bin/env python3
"""Live metrics for the popovers, kept in memory and written as JSON every 2 s to
$XDG_RUNTIME_DIR/shade/metrics.json (tmpfs, so no disk writes). Started by shell.qml; a lock
keeps it to one copy however often the shade restarts.

    load   — last 5 min, every 2 s:        [[t, cpu %, ram bytes], ...]
    cores  — last 10 min, 10 s columns:    [[MHz per thread], ...] (average of the column)
    disk   — last 60 min, 30 s buckets:    [[t, read B/s, write B/s], ...]  (nvme0n1)
             io_top: the process that moved the most bytes in that hour
    temps  — last 60 min, 30 s buckets:    [[t, cpu °C, gpu °C, ssd °C], ...]
    lat    — last 30 min, every 30 s:      {host label: [[t, ms or null], ...]}  (TCP connect)
"""
import fcntl
import glob
import json
import os
import socket
import threading
import time
from collections import deque

RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "shade")
OUT = os.path.join(RUN, "metrics.json")
DISK = "nvme0n1"
HOSTS = [("habrok", "gpu1.hb.hpc.rug.nl", 22), ("virgo", "kapteyn.astro.rug.nl", 22),
         ("nextcloud", "nextcloud.stimac.eu", 443)]


def read(path, default=None):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def hwmon(name, want=None):
    """temp1_input path of the hwmon called `name` (for nvme: the one belonging to `want`)."""
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        if read(h + "/name") != name:
            continue
        if want and want not in os.path.realpath(h + "/device"):
            continue
        return h + "/temp1_input"
    return None


TEMP = {"cpu": hwmon("k10temp"), "gpu": hwmon("amdgpu"), "ssd": hwmon("nvme", DISK[:5])}
CPUS = sorted(glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq"),
              key=lambda p: int(p.split("/cpu")[2].split("/")[0]))


def cpu_counters():
    v = [int(x) for x in read("/proc/stat").splitlines()[0].split()[1:]]
    return v[3] + v[4], sum(v)


def ram():
    m = {}
    for line in read("/proc/meminfo").splitlines():
        k, v = line.split(":", 1)
        m[k] = int(v.split()[0]) * 1024
    return m["MemTotal"] - m["MemAvailable"], m["MemTotal"]


def disk_bytes():
    for line in read("/proc/diskstats").splitlines():
        f = line.split()
        if f[2] == DISK:
            return int(f[5]) * 512, int(f[9]) * 512
    return 0, 0


def proc_io():
    """bytes read + written so far per process name (only processes we may read)."""
    out = {}
    for d in glob.glob("/proc/[0-9]*"):
        io = read(d + "/io")
        if not io:
            continue
        vals = dict(l.split(": ") for l in io.splitlines())
        name = read(d + "/comm", "?")
        out[d] = (name, int(vals.get("read_bytes", 0)) + int(vals.get("write_bytes", 0)))
    return out


def temp(path):
    v = read(path) if path else None
    return round(int(v) / 1000, 1) if v else None


class Pinger(threading.Thread):
    """TCP connect time to each host every 30 s (gets through firewalls that drop ping)."""
    def __init__(self):
        super().__init__(daemon=True)
        self.lat = {label: deque(maxlen=60) for label, _, _ in HOSTS}

    def run(self):
        addrs, resolved = {}, 0
        while True:
            if time.time() - resolved > 600:     # DNS once per 10 min, so only the connect is timed
                for label, host, port in HOSTS:
                    try:
                        addrs[label] = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)[0]
                    except OSError:
                        addrs.pop(label, None)
                resolved = time.time()
            for label, host, port in HOSTS:
                ms = None
                if label in addrs:
                    fam, typ, proto, _, sa = addrs[label]
                    s = socket.socket(fam, typ, proto)
                    s.settimeout(3)
                    t0 = time.monotonic()
                    try:
                        s.connect(sa)
                        ms = round((time.monotonic() - t0) * 1000, 1)
                    except OSError:
                        resolved = 0                 # maybe the address moved: look it up again
                    finally:
                        s.close()
                self.lat[label].append([round(time.time()), ms])
            time.sleep(30)


def main():
    os.makedirs(RUN, exist_ok=True)
    lock = open(os.path.join(RUN, "sampler.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return                                   # already running

    pinger = Pinger()
    pinger.start()
    load, cores, disk, temps = deque(maxlen=150), deque(maxlen=60), deque(maxlen=120), deque(maxlen=120)
    io_buckets = deque(maxlen=120)               # per 30 s: {name: bytes}
    col, col_n = [0.0] * len(CPUS), 0
    last_cpu, last_disk, last_io = cpu_counters(), disk_bytes(), proc_io()
    tick = 0
    total = ram()[1]
    while True:
        time.sleep(2)
        tick += 1
        now = round(time.time())

        idle, all_ = cpu_counters()
        cpu = 100 * (1 - (idle - last_cpu[0]) / max(1, all_ - last_cpu[1]))
        last_cpu = (idle, all_)
        load.append([now, round(cpu, 1), ram()[0]])

        for i, p in enumerate(CPUS):
            col[i] += int(read(p, "0")) / 1000
        col_n += 1
        if tick % 5 == 0:                        # a 10 s column
            cores.append([round(c / col_n) for c in col])
            col, col_n = [0.0] * len(CPUS), 0

        if tick % 15 == 0:                       # a 30 s bucket
            r, w = disk_bytes()
            disk.append([now, round((r - last_disk[0]) / 30), round((w - last_disk[1]) / 30)])
            last_disk = (r, w)
            io = proc_io()
            moved = {}
            for pid, (name, b) in io.items():
                prev = last_io.get(pid)
                if prev and b > prev[1]:
                    moved[name] = moved.get(name, 0) + b - prev[1]
            last_io = io
            io_buckets.append(dict(sorted(moved.items(), key=lambda kv: -kv[1])[:5]))
            temps.append([now, temp(TEMP["cpu"]), temp(TEMP["gpu"]), temp(TEMP["ssd"])])

        hour = {}
        for b in io_buckets:
            for k, v in b.items():
                hour[k] = hour.get(k, 0) + v
        snap = {"time": now, "ramTotal": total, "load": list(load), "cores": list(cores),
                "coreMin": 400, "coreMax": int(read("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", "5000000")) // 1000,
                "disk": list(disk), "ioTop": max(hour, key=hour.get) if hour else "",
                "temps": list(temps), "lat": {k: list(v) for k, v in pinger.lat.items()}}
        tmp = OUT + ".tmp"
        with open(tmp, "w") as f:
            json.dump(snap, f)
        os.replace(tmp, OUT)


if __name__ == "__main__":
    main()
