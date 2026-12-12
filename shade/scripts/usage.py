#!/usr/bin/env python3
"""CPU / memory / disk / GPU usage + top processes, as one line of JSON (usage panel).

Samples /proc over 0.5 s: per-thread load, and per-process CPU from the same
window (not ps's lifetime average). Processes are grouped by name.
"""
import glob
import json
import os
import time

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")


def rd(path, default=None):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return default


def cpu_times():
    out = []
    for line in (rd("/proc/stat") or "").splitlines():
        if line.startswith("cpu") and line[3:4].isdigit():
            v = [int(x) for x in line.split()[1:]]
            idle = v[3] + (v[4] if len(v) > 4 else 0)
            out.append((sum(v), idle))
    return out


def proc_times():
    out = {}
    for d in glob.glob("/proc/[0-9]*"):
        s = rd(d + "/stat")
        if not s:
            continue
        try:
            r = s.rindex(")")
            name = s[s.index("(") + 1:r]
            f = s[r + 2:].split()
            out[int(d[6:])] = (name, int(f[11]) + int(f[12]), int(f[21]) * PAGE)  # utime+stime, rss
        except (ValueError, IndexError):
            pass
    return out


def meminfo():
    m = {}
    for line in (rd("/proc/meminfo") or "").splitlines():
        k, _, v = line.partition(":")
        try:
            m[k] = int(v.split()[0]) * 1024
        except (ValueError, IndexError):
            pass
    return m


def temp():
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        name = (rd(h + "/name") or "").strip()
        if name in ("k10temp", "coretemp", "zenpower", "cpu_thermal"):
            t = rd(h + "/temp1_input")
            if t:
                return round(int(t) / 1000)
    for z in glob.glob("/sys/class/thermal/thermal_zone*"):
        if "x86_pkg" in (rd(z + "/type") or "") or "cpu" in (rd(z + "/type") or "").lower():
            t = rd(z + "/temp")
            if t:
                return round(int(t) / 1000)
    return None


def gpu():
    for c in sorted(glob.glob("/sys/class/drm/card[0-9]/device")):
        busy = rd(c + "/gpu_busy_percent")
        if busy is not None:
            return {"busy": int(busy), "name": (rd(c + "/product_name") or "").strip()}
    return None


def cpu_model():
    for line in (rd("/proc/cpuinfo") or "").splitlines():
        if line.startswith("model name"):
            m = line.split(":", 1)[1].strip()
            for junk in ("AMD ", "Intel(R) ", "Core(TM) ", " with Radeon Graphics", " CPU", "(R)", "(TM)"):
                m = m.replace(junk, "")
            return " ".join(m.split())
    return ""


def sample():
    c0, p0, t0 = cpu_times(), proc_times(), time.time()
    time.sleep(0.5)
    c1, p1, t1 = cpu_times(), proc_times(), time.time()
    dt = t1 - t0

    threads = []
    for (a_tot, a_idle), (b_tot, b_idle) in zip(c0, c1):
        tot = b_tot - a_tot
        threads.append(round(100 * (1 - (b_idle - a_idle) / tot)) if tot > 0 else 0)
    total = round(sum(threads) / len(threads)) if threads else 0

    freqs = [int(x) for x in (rd(f) for f in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq")) if x]
    ghz = round(sum(freqs) / len(freqs) / 1e6, 2) if freqs else None

    groups = {}
    for pid, (name, ticks, rss) in p1.items():
        if rss == 0:          # kernel threads
            continue
        prev = p0.get(pid)
        cpu = 100 * (ticks - prev[1]) / HZ / dt if prev and prev[0] == name else 0.0
        g = groups.setdefault(name, {"name": name, "cpu": 0.0, "mem": 0, "pids": []})
        g["cpu"] += cpu
        g["mem"] += rss
        g["pids"].append(pid)
    gl = list(groups.values())
    top = {g["name"]: g for g in sorted(gl, key=lambda g: -g["cpu"])[:12] + sorted(gl, key=lambda g: -g["mem"])[:12]}
    procs = [{"name": g["name"], "cpu": round(g["cpu"], 1), "mem": g["mem"], "pids": g["pids"][:64]} for g in top.values()]

    m = meminfo()
    st = os.statvfs("/")
    fstype = next((l.split()[2] for l in (rd("/proc/mounts") or "").splitlines() if l.split()[1:2] == ["/"]), "")
    host = (rd("/sys/class/dmi/id/product_family") or rd("/sys/class/dmi/id/product_name") or "").strip()
    distro = next((l.split("=", 1)[1].strip('"') for l in (rd("/etc/os-release") or "").splitlines() if l.startswith("ID=")), "")

    return {
        "cpu": {"total": total, "threads": threads, "ghz": ghz, "temp": temp(),
                "load": (rd("/proc/loadavg") or "0").split()[0], "model": cpu_model(), "count": len(threads)},
        "mem": {"used": m.get("MemTotal", 0) - m.get("MemAvailable", 0), "total": m.get("MemTotal", 0),
                # where it goes, like free(1): apps = the rest after free, buffers and page cache
                "free": m.get("MemFree", 0), "buffers": m.get("Buffers", 0),
                "cache": m.get("Cached", 0) + m.get("SReclaimable", 0) - m.get("Shmem", 0),
                "apps": m.get("MemTotal", 0) - m.get("MemFree", 0) - m.get("Buffers", 0)
                        - (m.get("Cached", 0) + m.get("SReclaimable", 0) - m.get("Shmem", 0))},
        "swap": {"used": m.get("SwapTotal", 0) - m.get("SwapFree", 0), "total": m.get("SwapTotal", 0)},
        "disk": {"used": (st.f_blocks - st.f_bfree) * st.f_frsize, "total": st.f_blocks * st.f_frsize, "fs": fstype},
        "gpu": gpu(),
        "host": host, "distro": distro,
        "procs": procs,
    }


def main():
    print(json.dumps(sample()))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"error": str(e)}))
