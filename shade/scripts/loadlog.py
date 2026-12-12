#!/usr/bin/env python3
"""Record one CPU / RAM / power sample (every 5 min, from shell.qml) for the 24 h graphs.

Run every few minutes by the shade (shell.qml). CPU % is the average since the previous
sample (from /proc/stat counters kept in the file), RAM is used bytes now. Keeps 24 h in
~/.local/share/shade/load.json:

    {"total": <RAM bytes>, "last": [idle, all],
     "samples": [[unix time, cpu %, ram bytes, apu W, battery W, charging 0/1], ...]}

apu W: the APU package (CPU + iGPU, amdgpu power1_input); battery W: what the battery gives
the laptop when discharging, or takes in when charging.
"""
import json
import os
import time

FILE = os.path.expanduser("~/.local/share/shade/load.json")
DAY = 24 * 3600


def cpu_counters():
    with open("/proc/stat") as f:
        v = [int(x) for x in f.readline().split()[1:]]
    return v[3] + v[4], sum(v)                       # idle + iowait, all


def mem():
    info = {}
    with open("/proc/meminfo") as f:
        for line in f:
            k, v = line.split(":", 1)
            info[k] = int(v.split()[0]) * 1024
    return info["MemTotal"] - info["MemAvailable"], info["MemTotal"]


def watts(path):
    try:
        with open(path) as f:
            return round(int(f.read()) / 1e6, 2)
    except (OSError, ValueError):
        return None


def battery():
    try:
        with open("/sys/class/power_supply/BAT0/status") as f:
            charging = f.read().strip() == "Charging"
    except OSError:
        charging = False
    return watts("/sys/class/power_supply/BAT0/power_now"), int(charging)


def apu():
    for h in os.listdir("/sys/class/hwmon"):
        try:
            with open(f"/sys/class/hwmon/{h}/name") as f:
                if f.read().strip() == "amdgpu":
                    return watts(f"/sys/class/hwmon/{h}/power1_input")
        except OSError:
            pass
    return None


def main():
    try:
        with open(FILE) as f:
            log = json.load(f)
    except (OSError, ValueError):
        log = {"samples": []}
    now = time.time()
    idle, total = cpu_counters()
    used, ram_total = mem()
    last = log.get("last")
    if last and total > last[1]:
        cpu = round(100 * (1 - (idle - last[0]) / (total - last[1])), 1)
        bat, charging = battery()
        log["samples"].append([round(now), cpu, used, apu(), bat, charging])
    log["last"] = [idle, total]
    log["total"] = ram_total
    log["samples"] = [s for s in log["samples"] if s[0] > now - DAY]
    os.makedirs(os.path.dirname(FILE), exist_ok=True)
    tmp = FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(log, f)
    os.replace(tmp, FILE)                            # the popover never reads half a file


if __name__ == "__main__":
    main()
