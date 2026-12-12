#!/usr/bin/env python3
"""Battery state + 12 h charge history, as one line of JSON for the battery panel.

Reads /sys/class/power_supply. Every run also appends a sample to
~/.cache/shade/battery-history.json (at most one per 5 min, kept 24 h), so the
history fills in as long as the shade is running (it calls this every 5 min).

    battery.py            state + history
    battery.py --log      only record a sample (quiet)
"""
import glob
import json
import os
import shutil
import subprocess
import sys
import time

PS = "/sys/class/power_supply"
HIST = os.path.expanduser("~/.cache/shade/battery-history.json")


def rd(path, conv=str):
    try:
        with open(path) as f:
            return conv(f.read().strip())
    except (OSError, ValueError):
        return None


def find_battery():
    for p in sorted(glob.glob(PS + "/BAT*")) + sorted(glob.glob(PS + "/*")):
        if rd(p + "/type") == "Battery" and rd(p + "/scope") != "Device":
            return p
    return None


def on_ac():
    for p in glob.glob(PS + "/*"):
        if rd(p + "/type") == "Mains" and rd(p + "/online", int) == 1:
            return True
    return False


def conservation():
    """Lenovo ideapad 'conservation mode' (caps at ~80 %), or a generic end threshold."""
    for p in glob.glob("/sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode"):
        v = rd(p, int)
        if v is not None:
            return {"available": True, "on": v == 1, "path": p, "kind": "ideapad", "cap": 80}
    for p in glob.glob(PS + "/BAT*/charge_control_end_threshold"):
        v = rd(p, int)
        if v is not None:
            return {"available": True, "on": v < 100, "path": p, "kind": "threshold", "cap": 80}
    return {"available": False, "on": False, "path": "", "kind": "", "cap": 80}


def state():
    bat = find_battery()
    out = {"present": bat is not None, "ac": on_ac()}
    if not bat:
        return out
    cap = rd(bat + "/capacity", int)
    status = rd(bat + "/status") or "Unknown"
    # energy in µWh, or charge in µAh × voltage
    volt = (rd(bat + "/voltage_now", int) or 0) / 1e6
    def wh(name):
        e = rd(f"{bat}/energy_{name}", int)
        if e is not None:
            return e / 1e6
        c = rd(f"{bat}/charge_{name}", int)
        return c / 1e6 * volt if c is not None and volt else None
    now, full, design = wh("now"), wh("full"), wh("full_design")
    pw = rd(bat + "/power_now", int)
    if pw is None:
        cur = rd(bat + "/current_now", int)
        pw = cur * volt if cur is not None else None
    watts = abs(pw) / 1e6 if pw is not None else None
    charging = status == "Charging"
    cons = conservation()
    target = cons["cap"] if cons["on"] else 100
    eta = None
    if watts and watts > 0.1 and now is not None and full:
        if charging:
            eta = max(0.0, (full * target / 100 - now) / watts) * 60
        elif status == "Discharging":
            eta = now / watts * 60
    out.update({
        "capacity": cap, "status": status, "charging": charging,
        "now_wh": now, "full_wh": full, "design_wh": design,
        "health": round(full / design * 100) if full and design else None,
        "watts": round(watts, 1) if watts is not None else None,
        "cycles": rd(bat + "/cycle_count", int),
        "eta_min": round(eta) if eta is not None else None,
        "target": target,
        "conservation": cons,
        "model": rd(bat + "/model_name") or "",
    })
    return out


def log_sample(st):
    if not st.get("present") or st.get("capacity") is None:
        return []
    try:
        hist = json.load(open(HIST))
    except (OSError, ValueError):
        hist = []
    t = int(time.time())
    hist = [h for h in hist if t - h["t"] < 24 * 3600]
    if not hist or t - hist[-1]["t"] >= 300 or hist[-1]["cap"] != st["capacity"]:
        hist.append({"t": t, "cap": st["capacity"], "chg": bool(st["charging"] or st["ac"])})
        os.makedirs(os.path.dirname(HIST), exist_ok=True)
        tmp = HIST + ".tmp"
        with open(tmp, "w") as f:
            json.dump(hist, f)
        os.replace(tmp, HIST)
    return hist


def bins(hist, hours=12, n=24):
    """n bars over the last `hours`: last sample in each slot (None where no data)."""
    t = int(time.time())
    step = hours * 3600 / n
    out = []
    for i in range(n):
        lo, hi = t - hours * 3600 + i * step, t - hours * 3600 + (i + 1) * step
        inside = [h for h in hist if lo <= h["t"] < hi or (i == n - 1 and h["t"] >= lo)]
        out.append({"cap": inside[-1]["cap"], "chg": any(h["chg"] for h in inside)} if inside else None)
    return out


def main():
    st = state()
    hist = log_sample(st)
    if "--log" in sys.argv:
        return
    st["history"] = bins(hist)
    st["history_start"] = time.strftime("%H:%M", time.localtime(time.time() - 12 * 3600))
    st["history_mid"] = time.strftime("%H:%M", time.localtime(time.time() - 6 * 3600))
    prof = ""
    if shutil.which("powerprofilesctl"):
        try:
            prof = subprocess.run(["powerprofilesctl", "get"], capture_output=True, text=True, timeout=2).stdout.strip()
        except (subprocess.SubprocessError, OSError):
            pass
    st["profile"] = prof
    print(json.dumps(st))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"present": False, "error": str(e)}))
