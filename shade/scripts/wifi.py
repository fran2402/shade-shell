#!/usr/bin/env python3
"""Wi-Fi / network state for the Wi-Fi panel, as one line of JSON (NetworkManager).

    wifi.py            current state + cached scan list
    wifi.py --rescan   ask NetworkManager for a fresh scan first (takes a few s)
"""
import json
import re
import shutil
import subprocess
import sys
import time


def nm(*args, timeout=8):
    try:
        r = subprocess.run(["nmcli", *args], capture_output=True, text=True, timeout=timeout)
        return r.stdout
    except (subprocess.SubprocessError, OSError):
        return ""


def fields(line):
    """split nmcli -t output on unescaped ':' and unescape."""
    parts = re.split(r"(?<!\\):", line)
    return [p.replace("\\:", ":").replace("\\\\", "\\") for p in parts]


def rd_int(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def main():
    out = {"available": bool(shutil.which("nmcli")), "radio": False, "iface": "", "ethernet": "unavailable",
           "current": None, "networks": [], "vpn": [], "bt": None, "error": ""}
    if not out["available"]:
        out["error"] = "nmcli not found"
        print(json.dumps(out))
        return

    out["radio"] = nm("radio", "wifi").strip() == "enabled"
    for line in nm("-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device").splitlines():
        dev, typ, st, con = (fields(line) + ["", "", "", ""])[:4]
        if typ == "wifi" and not out["iface"]:
            out["iface"] = dev
        elif typ == "ethernet" and out["ethernet"] in ("unavailable", "unplugged", "disconnected"):
            out["ethernet"] = {"connected": "connected"}.get(st, "unplugged" if "unavailable" in st else st)

    saved = set()
    for line in nm("-t", "-f", "NAME,TYPE", "connection", "show").splitlines():
        name, typ = (fields(line) + ["", ""])[:2]
        if typ == "802-11-wireless":
            saved.add(name)
    for line in nm("-t", "-f", "NAME,TYPE", "connection", "show", "--active").splitlines():
        name, typ = (fields(line) + ["", ""])[:2]
        if typ in ("vpn", "wireguard"):
            out["vpn"].append(name)

    if out["radio"]:
        args = ["-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,FREQ", "device", "wifi", "list"]
        if "--rescan" in sys.argv:
            args += ["--rescan", "yes"]
        nets = {}
        for line in nm(*args, timeout=15).splitlines():
            inuse, ssid, sig, sec, freq = (fields(line) + ["", "", "", "", ""])[:5]
            if not ssid:
                continue
            try:
                sig = int(sig)
            except ValueError:
                sig = 0
            n = nets.get(ssid)
            if n and n["signal"] >= sig and not inuse.strip():
                continue
            nets[ssid] = {"ssid": ssid, "signal": sig, "secure": sec not in ("", "--"), "security": sec,
                          "band": "5 GHz" if freq.startswith("5") else "6 GHz" if freq.startswith("6") else "2.4 GHz",
                          "saved": ssid in saved, "active": inuse.strip() == "*"}
        lst = sorted(nets.values(), key=lambda n: (not n["active"], not n["saved"], -n["signal"]))
        cur = next((n for n in lst if n["active"]), None)
        out["networks"] = [n for n in lst if not n["active"]][:8]
        if cur and out["iface"]:
            info = nm("-t", "-f", "IP4.ADDRESS,IP4.GATEWAY", "device", "show", out["iface"])
            ip = next((fields(l)[1].split("/")[0] for l in info.splitlines() if l.startswith("IP4.ADDRESS")), "")
            # throughput over 0.5 s
            base = f"/sys/class/net/{out['iface']}/statistics/"
            rx0, tx0 = rd_int(base + "rx_bytes"), rd_int(base + "tx_bytes")
            time.sleep(0.5)
            rx1, tx1 = rd_int(base + "rx_bytes"), rd_int(base + "tx_bytes")
            rate = lambda a, b: (b - a) * 2 if a is not None and b is not None else None
            cur.update({"ip": ip, "down_bps": rate(rx0, rx1), "up_bps": rate(tx0, tx1),
                        "online": nm("networking", "connectivity").strip() == "full"})
        out["current"] = cur

    if shutil.which("bluetoothctl"):
        try:
            show = subprocess.run(["bluetoothctl", "show"], capture_output=True, text=True, timeout=2).stdout
            out["bt"] = "Powered: yes" in show if "Controller" in show else None
        except (subprocess.SubprocessError, OSError):
            pass
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"available": False, "error": str(e)}))
