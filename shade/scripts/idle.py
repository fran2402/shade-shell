#!/usr/bin/env python3
"""System stats for the idle screen (Idle.qml), as one line of JSON, every 2 s while it shows.
usage.py's sample (per-thread load, memory, top processes; 0.5 s), plus: network byte
counters (the screen turns them into rates), iGPU VRAM and package power, disks, uptime,
process count, battery draw, and sampler.py's CPU history and disk I/O when it runs.
"""
import glob
import json
import os
import time

import usage
from usage import rd

RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "shade", "metrics.json")
MOUNTS = [("/", "/"), ("/boot", "/boot")]     # local only: statvfs on sshfs/rclone can hang


def net():
    """rx/tx bytes over all real interfaces (no loopback / virtual)."""
    rx = tx = 0
    for line in (rd("/proc/net/dev") or "").splitlines()[2:]:
        name, data = line.split(":", 1)
        name = name.strip()
        if name == "lo" or not os.path.exists(f"/sys/class/net/{name}/device"):
            continue
        v = data.split()
        rx += int(v[0])
        tx += int(v[8])
    return {"rx": rx, "tx": tx, "t": time.time()}


def gpu():
    for c in sorted(glob.glob("/sys/class/drm/card[0-9]/device")):
        busy = rd(c + "/gpu_busy_percent")
        if busy is None:
            continue
        watts = None
        for h in glob.glob(c + "/hwmon/hwmon*"):
            p = rd(h + "/power1_input") or rd(h + "/power1_average")
            if p:
                watts = round(int(p) / 1e6, 1)
        return {"busy": int(busy), "vramUsed": int(rd(c + "/mem_info_vram_used") or 0),
                "vramTotal": int(rd(c + "/mem_info_vram_total") or 0), "watts": watts}
    return None


def disks():
    out = []
    for path, label in MOUNTS:
        try:
            st = os.statvfs(path)
        except OSError:
            continue
        total = st.f_blocks * st.f_frsize
        if total:
            out.append({"label": label, "pct": round(100 * (1 - st.f_bavail / st.f_blocks)), "total": total,
                        "free": st.f_bavail * st.f_frsize})
    return out


def battery_watts():
    for b in glob.glob("/sys/class/power_supply/BAT*"):
        p = rd(b + "/power_now")
        if p is None:
            cur, volt = rd(b + "/current_now"), rd(b + "/voltage_now")
            p = int(cur) * int(volt) // 10**6 if cur and volt else None
        if p is not None:
            cap = rd(b + "/capacity")
            return {"watts": round(int(p) / 1e6, 1), "status": (rd(b + "/status") or "").strip(),
                    "pct": int(cap) if cap else None}
    return None


def sampler():
    """CPU % history (last 5 min) and the latest disk read/write B/s, if sampler.py is running."""
    try:
        with open(RUN) as f:
            m = json.load(f)
        if time.time() - m.get("time", 0) > 30:
            return {}
        return {"cpuHist": [p[1] for p in m.get("load", [])][-90:],
                "io": m["disk"][-1][1:] if m.get("disk") else None}
    except (OSError, ValueError, KeyError):
        return {}


def main():
    d = usage.sample()
    d["procs"] = sorted(d["procs"], key=lambda p: -p["cpu"])[:3]
    d.update(sampler())
    d["net"] = net()
    d["gpu"] = gpu()
    d["disks"] = disks()
    d["uptime"] = int(float((rd("/proc/uptime") or "0").split()[0]))
    d["nprocs"] = sum(1 for p in os.listdir("/proc") if p.isdigit())
    d["battery"] = battery_watts()
    d["loadavg"] = (rd("/proc/loadavg") or "0 0 0").split()[:3]
    print(json.dumps(d))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"error": str(e)}))
