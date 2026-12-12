#!/usr/bin/env python3
"""Rain over the next 2 hours for the idle screen's rain radar (Idle.qml), as one line of JSON.
Open-Meteo's 15-minute precipitation (radar nowcast where available, model elsewhere) at
weather.py's place, interpolated to 5-minute steps.

Output:
    {"head": "dry until 15:15", "sub": "then light rain ~30 min", "wet": false,
     "mmh": [0, 0, ..., 1.4, ...] (25 values, mm/h, now .. +2 h), "step": 5, "error": ""}
"""
import json
from datetime import datetime, timedelta, timezone

from weather import fetch, place

HORIZON = 120          # minutes
STEP = 5
WET = 0.1              # mm/h counted as rain


def intensity(mmh, snow):
    word = "light" if mmh < 2.5 else "moderate" if mmh < 7.6 else "heavy"
    return f"{word} {'snow' if snow else 'rain'}"


def spell(mmh, snow, start):
    """(end index, peak mm/h, snow?) of the wet / dry run starting at `start`."""
    wet = mmh[start] >= WET
    end = start
    while end < len(mmh) and (mmh[end] >= WET) == wet:
        end += 1
    run = range(start, end)
    return end, max(mmh[i] for i in run), sum(snow[i] for i in run) > len(run) / 2


def summary(mmh, snow, now):
    clock = lambda i: (now + timedelta(minutes=i * STEP)).strftime("%H:%M")
    mins = lambda n: f"~{n * STEP} min" if n * STEP < 60 else f"~{n * STEP / 60:.1f} h".replace(".0 h", " h")
    end, peak, sn = spell(mmh, snow, 0)
    what = "snow" if sn else "rain"
    if mmh[0] >= WET:
        if end == len(mmh):
            return f"{what} for 2 h+", intensity(peak, sn)
        return f"{what} until {clock(end)}", f"{intensity(peak, sn)}, then dry"
    if end == len(mmh):
        return "dry for 2 h", "no rain expected"
    end2, peak2, sn2 = spell(mmh, snow, end)
    then = f"then {intensity(peak2, sn2)}"
    return f"dry until {clock(end)}", then + ("" if end2 == len(mmh) else " " + mins(end2 - end))


def main():
    p = place()
    d = fetch("https://api.open-meteo.com/v1/forecast?"
              f"latitude={p['lat']}&longitude={p['lon']}&timezone=auto"
              "&minutely_15=precipitation,snowfall&past_minutely_15=1&forecast_minutely_15=10")
    m = d["minutely_15"]
    # each value is the 15 min ending at its time: place it mid-interval, as mm/h
    pts = [(datetime.fromisoformat(t) - timedelta(minutes=7.5), v * 4, (s or 0) > 0)
           for t, v, s in zip(m["time"], m["precipitation"], m["snowfall"]) if v is not None]
    tz = timedelta(seconds=d.get("utc_offset_seconds", 0))
    now = (datetime.now(timezone.utc) + tz).replace(tzinfo=None, second=0, microsecond=0)
    now -= timedelta(minutes=now.minute % STEP)                  # whole 5 minutes: "until 15:15"
    mmh, snow = [], []
    for k in range(HORIZON // STEP + 1):
        t = now + timedelta(minutes=k * STEP)
        prev = max((q for q in pts if q[0] <= t), key=lambda q: q[0], default=pts[0])
        nxt = min((q for q in pts if q[0] >= t), key=lambda q: q[0], default=pts[-1])
        span = (nxt[0] - prev[0]).total_seconds()
        f = (t - prev[0]).total_seconds() / span if span else 0
        mmh.append(round(prev[1] + (nxt[1] - prev[1]) * f, 2))
        snow.append(prev[2] if f < 0.5 else nxt[2])
    head, sub = summary(mmh, snow, now)
    print(json.dumps({"head": head, "sub": sub, "wet": mmh[0] >= WET, "mmh": mmh, "step": STEP, "error": ""}))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"error": str(e) or type(e).__name__}))
