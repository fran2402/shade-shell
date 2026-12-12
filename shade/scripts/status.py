#!/usr/bin/env python3
"""One line of JSON with the system state the shade's tiles show.

Every probe is optional: a missing tool just leaves its field at the default,
and the matching tile shows "unavailable".
"""
import json
import os
import shutil
import socket
import subprocess


def run(*cmd):
    if not shutil.which(cmd[0]):
        return None
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=2).stdout.strip()
    except (subprocess.SubprocessError, OSError):
        return None


st = {"wifi": None, "ssid": "", "bt": None, "btdev": "", "night": False,
      "profile": "", "bright": -1, "up": 0, "user": os.environ.get("USER", ""), "host": ""}

out = run("nmcli", "-t", "-f", "WIFI", "general")
if out is not None:
    st["wifi"] = out == "enabled"
    for line in (run("nmcli", "-t", "-f", "ACTIVE,SSID", "device", "wifi") or "").splitlines():
        if line.startswith("yes:"):
            st["ssid"] = line[4:].replace("\\:", ":")
            break

out = run("bluetoothctl", "show")
if out is not None and "Controller" in out:
    st["bt"] = "Powered: yes" in out
    if st["bt"]:
        dev = (run("bluetoothctl", "devices", "Connected") or "").splitlines()
        if dev and dev[0].startswith("Device "):
            st["btdev"] = dev[0].split(" ", 2)[2] if dev[0].count(" ") >= 2 else "connected"

st["night"] = bool(run("pgrep", "-x", "hyprsunset"))
st["profile"] = run("powerprofilesctl", "get") or ""

out = run("brightnessctl", "-m")
if out:
    try:
        st["bright"] = int(out.splitlines()[0].split(",")[3].rstrip("%"))
    except (IndexError, ValueError):
        pass

try:
    with open("/proc/uptime") as f:
        st["up"] = int(float(f.read().split()[0]))
except OSError:
    pass

try:
    with open("/etc/hostname") as f:
        st["host"] = f.read().strip()
except OSError:
    st["host"] = socket.gethostname()

print(json.dumps(st, ensure_ascii=False))
