#!/usr/bin/env python3
"""Weather for the desktop widgets, as one line of JSON (Open-Meteo, no API key).

Output:
    {"place": "...", "temp": 7, "code": "partly", "word": "Partly cloudy", "hi": 9, "lo": 3,
     "steps": [{"time": "Now", "temp": 6.4}, {"time": "19:15", "temp": 6.1}, ... 49],
     "marks": [{"kind": "sunset", "time": "16:43", "at": 7.2}, ...],
     "days": [{"day": "Sun", "code": "rain", "hi": 8, "lo": 2}, ... 5],
     "sunrise": "07:58", "sunset": "16:43", "uv": 1.2, "uvWord": "Low", "pressure": 1018,
     "wind": 12, "windDir": "NW", "precip": 0.4, "aqi": 23, "aqiWord": "Fair",
     "moonrise": "13:02", "moonset": "23:40", "moonUp": true, "moonFrac": 0.6,
     "moonPhase": 0.31, "moonLit": 72, "moonName": "Waxing gibbous", "error": ""}

`steps` is the next 12 hours' temperature in Open-Meteo's finest (15-minute) steps, unrounded,
for the graphs: the first is the slot we're in now. `marks` are the sunrises, sunsets, moonrises
and moonsets inside those 12 hours; `at` is where, in steps from the first (fractional).
`code` is an icon key (sun, moon, partly, partlyNight, cloud, fog, rain, snow, storm).
The location is looked up once from your connection (ipapi.co) and cached in
~/.cache/shade/place.json; edit that file ({"lat", "lon", "name"}) to pin another place.
`weather.py --relocate` looks it up again (the weather widget's locate button).
"""
import json
import math
import os
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

STEPS = 48                                      # 15-minute steps graphed: 12 hours
COMPASS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
CACHE = os.path.expanduser("~/.cache/shade/place.json")
WORDS = {0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Cloudy", 45: "Fog", 48: "Fog",
         51: "Drizzle", 53: "Drizzle", 55: "Drizzle", 56: "Freezing drizzle", 57: "Freezing drizzle",
         61: "Light rain", 63: "Rain", 65: "Heavy rain", 66: "Freezing rain", 67: "Freezing rain",
         71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Snow grains", 80: "Showers", 81: "Showers",
         82: "Heavy showers", 85: "Snow showers", 86: "Snow showers", 95: "Thunderstorm",
         96: "Thunderstorm", 99: "Thunderstorm"}


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "shade-widgets"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def place():
    if "--relocate" in sys.argv:
        try:
            os.remove(CACHE)
        except OSError:
            pass
    try:
        with open(CACHE) as f:
            return json.load(f)
    except (OSError, ValueError):
        pass
    d = fetch("https://ipapi.co/json/")
    p = {"lat": d["latitude"], "lon": d["longitude"], "name": d.get("city", "")}
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(p, f)
    return p


def icon(code, day=True):
    if code in (0, 1):
        return "sun" if day else "moon"
    if code == 2:
        return "partly" if day else "partlyNight"
    if code == 3:
        return "cloud"
    if code in (45, 48):
        return "fog"
    if code in (71, 73, 75, 77, 85, 86):
        return "snow"
    if code >= 95:
        return "storm"
    return "rain"


# ---- the moon: a small port of SunCalc (github.com/mourner/suncalc, BSD-2) — accurate to a
# few minutes, which is plenty for a widget.
RAD = math.pi / 180
OBLIQ = RAD * 23.4397


def _days(t):                                   # days since J2000 for a unix time
    return t / 86400 - 0.5 + 2440588 - 2451545


def _ra(l, b):
    return math.atan2(math.sin(l) * math.cos(OBLIQ) - math.tan(b) * math.sin(OBLIQ), math.cos(l))


def _dec(l, b):
    return math.asin(math.sin(b) * math.cos(OBLIQ) + math.cos(b) * math.sin(OBLIQ) * math.sin(l))


def _sun(d):
    m = RAD * (357.5291 + 0.98560028 * d)
    c = RAD * (1.9148 * math.sin(m) + 0.02 * math.sin(2 * m) + 0.0003 * math.sin(3 * m))
    l = m + c + RAD * 102.9372 + math.pi
    return _ra(l, 0), _dec(l, 0)


def _moon(d):
    l = RAD * (218.316 + 13.176396 * d)
    m = RAD * (134.963 + 13.064993 * d)
    f = RAD * (93.272 + 13.229350 * d)
    lon, lat = l + RAD * 6.289 * math.sin(m), RAD * 5.128 * math.sin(f)
    return _ra(lon, lat), _dec(lon, lat), 385001 - 20905 * math.cos(m)


def moon_altitude(t, lat, lon):
    d = _days(t)
    ra, dec, _ = _moon(d)
    h = RAD * (280.16 + 360.9856235 * d) - RAD * -lon - ra
    phi = RAD * lat
    alt = math.asin(math.sin(phi) * math.sin(dec) + math.cos(phi) * math.cos(dec) * math.cos(h))
    a = max(alt, 0)
    return alt + 0.0002967 / math.tan(a + 0.00312536 / (a + 0.08901179))


def moon_phase(t):
    """0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter; and the lit fraction."""
    d = _days(t)
    sra, sdec = _sun(d)
    mra, mdec, mdist = _moon(d)
    sdist = 149598000
    phi = math.acos(math.sin(sdec) * math.sin(mdec) + math.cos(sdec) * math.cos(mdec) * math.cos(sra - mra))
    inc = math.atan2(sdist * math.sin(phi), mdist - sdist * math.cos(phi))
    angle = math.atan2(math.cos(sdec) * math.sin(sra - mra),
                       math.sin(sdec) * math.cos(mdec) - math.cos(sdec) * math.sin(mdec) * math.cos(sra - mra))
    return 0.5 + 0.5 * inc * (-1 if angle < 0 else 1) / math.pi, (1 + math.cos(inc)) / 2


def moon_events(day_start, lat, lon):
    """[(unix time, "rise"|"set"), ...] in the 24 h from day_start (SunCalc's getMoonTimes)."""
    hc = 0.133 * RAD
    alt = lambda h: moon_altitude(day_start + h * 3600, lat, lon) - hc
    out, h0 = [], alt(0)
    for i in range(1, 25, 2):
        h1, h2 = alt(i), alt(i + 1)
        a = (h0 + h2) / 2 - h1
        b = (h2 - h0) / 2
        if a == 0:
            h0 = h2
            continue
        xe = -b / (2 * a)
        ye = (a * xe + b) * xe + h1
        disc = b * b - 4 * a * h1
        if disc >= 0:
            dx = math.sqrt(disc) / (abs(a) * 2)
            for x in (xe - dx, xe + dx):
                if abs(x) <= 1:
                    # going up through the horizon is a rise
                    rising = (2 * a * x + b) > 0
                    out.append((day_start + (i + x) * 3600, "rise" if rising else "set"))
        h0 = h2
    return out


PHASES = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon",
          "Waning gibbous", "Last quarter", "Waning crescent"]


def moon(lat, lon):
    """The moon's current (or next) pass: rise, set, where it is on it now, and its phase."""
    now = datetime.now().astimezone()
    midnight = now.replace(hour=0, minute=0, second=0, microsecond=0)
    ev = sorted(e for k in (-1, 0, 1, 2) for e in moon_events((midnight + timedelta(days=k)).timestamp(), lat, lon))
    t = now.timestamp()
    rise = next((r for r, kind in reversed(ev) if kind == "rise" and r <= t), None)
    set_after = lambda r: next((s for s, kind in ev if kind == "set" and s > r), None)
    if rise is None or (set_after(rise) or 0) <= t:          # not up now: the next pass
        rise = next((r for r, kind in ev if kind == "rise" and r > t), None)
    sett = set_after(rise) if rise else None
    hm = lambda x: datetime.fromtimestamp(x).astimezone().strftime("%H:%M") if x else ""
    up = bool(rise and sett and rise <= t < sett)
    phase, lit = moon_phase(t)
    return {"moonrise": hm(rise), "moonset": hm(sett), "moonUp": up,
            "moonFrac": (t - rise) / (sett - rise) if up else -1,
            "moonPhase": round(phase, 3), "moonLit": round(lit * 100),
            "moonName": PHASES[int((phase * 8) + 0.5) % 8]}


def uv_word(uv):
    return "Low" if uv < 3 else "Moderate" if uv < 6 else "High" if uv < 8 else "Very high" if uv < 11 else "Extreme"


def aqi_word(a):
    return ("Good" if a <= 20 else "Fair" if a <= 40 else "Moderate" if a <= 60 else "Poor" if a <= 80
            else "Very poor" if a <= 100 else "Extremely poor")


def air(lat, lon):
    try:
        d = fetch("https://air-quality-api.open-meteo.com/v1/air-quality?" + urllib.parse.urlencode(
            {"latitude": lat, "longitude": lon, "current": "european_aqi"}))
        a = d["current"]["european_aqi"]
        return {"aqi": a, "aqiWord": aqi_word(a)} if a is not None else {}
    except Exception:                       # air quality is extra; the weather still shows
        return {}


def marks(t0, n, daily, lat, lon, utc_offset):
    """Sun and moon rises / sets between step 0 (t0, the place's local time) and step n."""
    off = timedelta(seconds=utc_offset)
    evs = [(datetime.fromisoformat(t), kind) for kind in ("sunrise", "sunset") for t in daily[kind]]
    for k in (0, 1):                     # the moon, over the days the window touches
        midnight = datetime.combine(t0.date() + timedelta(days=k), datetime.min.time())
        start = (midnight - off).replace(tzinfo=timezone.utc).timestamp()
        evs += [(datetime.fromtimestamp(t, timezone.utc).replace(tzinfo=None) + off, "moon" + kind)
                for t, kind in moon_events(start, lat, lon)]
    step = timedelta(minutes=15)
    return sorted(({"kind": kind, "time": t.strftime("%H:%M"), "at": round((t - t0) / step, 2)}
                   for t, kind in evs if t0 <= t <= t0 + n * step), key=lambda m: m["at"])


def main():
    p = place()
    d = fetch("https://api.open-meteo.com/v1/forecast?" + urllib.parse.urlencode({
        "latitude": p["lat"], "longitude": p["lon"], "timezone": "auto", "forecast_days": 6,
        "current": "temperature_2m,weather_code,is_day,uv_index,pressure_msl,wind_speed_10m,wind_direction_10m,relative_humidity_2m",
        "minutely_15": "temperature_2m",
        "past_minutely_15": 1, "forecast_minutely_15": STEPS + 1,
        "daily": "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_sum",
    }))
    cur, m, dl = d["current"], d["minutely_15"], d["daily"]
    # each slot is labelled by its start; begin at the one we're in now
    start = max((i for i, t in enumerate(m["time"]) if t <= cur["time"]), default=0)
    steps = [{"time": "Now" if i == start else m["time"][i][11:16], "temp": m["temperature_2m"][i]}
             for i in range(start, min(start + STEPS + 1, len(m["time"])))]
    days = [{"day": "Today" if i == 0 else datetime.fromisoformat(dl["time"][i]).strftime("%a"),
             "code": icon(dl["weather_code"][i]), "hi": round(dl["temperature_2m_max"][i]),
             "lo": round(dl["temperature_2m_min"][i]),
             # unrounded, for WeatherCard's range bars (the labels stay rounded)
             "hiX": round(dl["temperature_2m_max"][i], 1), "loX": round(dl["temperature_2m_min"][i], 1)}
            for i in range(len(dl["time"]))]
    uv = cur.get("uv_index") or 0
    out = {"place": p.get("name", ""), "temp": round(cur["temperature_2m"]),
           "code": icon(cur["weather_code"], cur["is_day"]), "word": WORDS.get(cur["weather_code"], ""),
           "hi": days[0]["hi"], "lo": days[0]["lo"], "steps": steps,
           "marks": marks(datetime.fromisoformat(m["time"][start]), len(steps) - 1, dl, p["lat"], p["lon"],
                          d.get("utc_offset_seconds", 0)), "days": days[1:],
           "sunrise": dl["sunrise"][0][11:16], "sunset": dl["sunset"][0][11:16],
           "uv": round(uv, 1), "uvWord": uv_word(uv), "pressure": round(cur["pressure_msl"]),
           "wind": round(cur["wind_speed_10m"]), "windDir": COMPASS[round(cur["wind_direction_10m"] / 45) % 8],
           "precip": dl["precipitation_sum"][0],
           "humidity": cur.get("relative_humidity_2m"), "error": ""}
    out.update(air(p["lat"], p["lon"]))
    out.update(moon(p["lat"], p["lon"]))
    return out


if __name__ == "__main__":
    try:
        out = main()
    except Exception as e:  # network down, API change: the widget shows the message
        out = {"error": str(e) or type(e).__name__}
    print(json.dumps(out))
