#!/usr/bin/env python3
"""Phone status for the shade's phone popover (PopPhone.qml), as one JSON object.

KDE Connect (D-Bus, always tried): name, reachable, battery, cellular network.
adb (only when a device is connected, e.g. wireless debugging): model, temperature, storage,
RAM, Wi-Fi name and signal; its IP also gives the round-trip time (one ping).

  phone.py              print the status (the screen preview is captured by PopPhone.qml itself)
Every probe has a timeout; anything unavailable is left out (null), never an error.
"""
import json
import os
import re
import subprocess
import sys

KDC = "org.kde.kdeconnect"


def run(cmd, timeout=3):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def prop(path, iface, name):
    out = run(["busctl", "--user", "--json=short", "get-property", KDC, path, iface, name], 2)
    try:
        return json.loads(out)["data"]
    except (ValueError, KeyError, TypeError):
        return None


def kdeconnect():
    ids = run(["kdeconnect-cli", "-a", "--id-only"]).split() or run(["kdeconnect-cli", "-l", "--id-only"]).split()
    if not ids:
        return None
    # the phone chosen in Settings → Phone (settings.json "phone.device"), else the first reachable
    try:
        with open(os.path.expanduser("~/.config/shade/settings.json")) as f:
            want = json.load(f).get("phone.device") or ""
    except (OSError, ValueError):
        want = ""
    dev = want if want in ids or want in run(["kdeconnect-cli", "-l", "--id-only"]).split() else ids[0]
    base = "/modules/kdeconnect/devices/" + dev
    d = {"id": dev,
         "name": prop(base, "org.kde.kdeconnect.device", "name"),
         "reachable": bool(prop(base, "org.kde.kdeconnect.device", "isReachable"))}
    if d["reachable"]:
        charge = prop(base + "/battery", "org.kde.kdeconnect.device.battery", "charge")
        if isinstance(charge, int) and charge >= 0:
            d["battery"] = charge
            d["charging"] = bool(prop(base + "/battery", "org.kde.kdeconnect.device.battery", "isCharging"))
        net = prop(base + "/connectivity_report", "org.kde.kdeconnect.device.connectivity_report", "cellularNetworkType")
        if net:
            d["net"] = net
            d["netStrength"] = prop(base + "/connectivity_report", "org.kde.kdeconnect.device.connectivity_report",
                                    "cellularNetworkStrength")
    return d


def adb_serial():
    for line in run(["adb", "devices"], 4).splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 2 and parts[1] == "device":
            return parts[0]
    return None


def adb(serial):
    sh = ("getprop ro.product.model; echo @@; dumpsys battery | grep -m1 temperature; echo @@; "
          "grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; echo @@; df -k /data | tail -1; echo @@; "
          "dumpsys wifi | grep -m1 'mWifiInfo'; echo @@; ip -f inet addr show wlan0 | grep -m1 inet; echo @@; wm size; echo @@; "
          "dumpsys deviceidle | grep -m1 mScreenLocked")
    parts = run(["adb", "-s", serial, "shell", sh], 5).split("@@")
    # wireless: "ip:port" (adb connect) or an mDNS service name ("adb-…._adb-tls-connect._tcp")
    wireless = ":" in serial or "._tcp" in serial
    if len(parts) < 8:
        return {"serial": serial, "wireless": wireless}
    model, temp, mem, df, wifi, ip, size, lock = (p.strip() for p in parts[:8])
    a = {"serial": serial, "wireless": wireless, "model": model or None}
    if "mScreenLocked=" in lock:
        a["locked"] = "mScreenLocked=true" in lock
    sizes = re.findall(r"(\d+)x(\d+)", size)          # physical, then override if set
    if sizes:
        a["screenW"], a["screenH"] = int(sizes[-1][0]), int(sizes[-1][1])
    m = re.search(r"temperature:\s*(\d+)", temp)
    if m:
        a["temp"] = int(m.group(1)) / 10
    kb = dict(re.findall(r"(\w+):\s+(\d+)", mem))
    if "MemTotal" in kb and "MemAvailable" in kb:
        a["ramTotal"] = int(kb["MemTotal"]) * 1024
        a["ramUsed"] = (int(kb["MemTotal"]) - int(kb["MemAvailable"])) * 1024
    f = df.split()
    if len(f) >= 4 and f[1].isdigit() and f[2].isdigit():
        a["storageTotal"] = int(f[1]) * 1024
        a["storageUsed"] = int(f[2]) * 1024
    m = re.search(r'SSID: "?([^",]*)"?,', wifi)
    if m and m.group(1) and m.group(1) != "<unknown ssid>":
        a["ssid"] = m.group(1)
    m = re.search(r"RSSI: (-?\d+)", wifi)
    if m:
        a["rssi"] = int(m.group(1))
    m = re.search(r"inet (\d+\.\d+\.\d+\.\d+)", ip)
    a["ip"] = m.group(1) if m else (serial.split(":")[0] if ":" in serial else None)
    return a


def ping(ip):
    m = re.search(r"time=([\d.]+)", run(["ping", "-c", "1", "-W", "1", ip], 3))
    return round(float(m.group(1))) if m else None


def main():
    out = {"kdc": kdeconnect(), "adb": None, "ping": None}
    serial = adb_serial()
    if serial:
        out["adb"] = adb(serial)
        if out["adb"].get("ip"):
            out["ping"] = ping(out["adb"]["ip"])
    print(json.dumps(out))


if __name__ == "__main__":
    main()
