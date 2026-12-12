#!/usr/bin/env python3
"""Today + tomorrow from chroncal's database, as one line of JSON for the shade.

Opens ~/.local/share/chroncal/chroncal.db read-only (chroncal keeps running and
syncing; we never write). Times in the DB are UTC; output is local time.
Recurring events are expanded with python-dateutil when it is installed;
without it they are skipped and "recurring" is false in the output.
"""
import json
import os
import sqlite3
import sys
from datetime import date, datetime, time, timedelta, timezone

try:
    from zoneinfo import ZoneInfo
except ImportError:  # pragma: no cover
    ZoneInfo = None

try:
    from dateutil.rrule import rrulestr
except ImportError:
    rrulestr = None

DB = os.path.expanduser(os.environ.get("CHRONCAL_DB", "~/.local/share/chroncal/chroncal.db"))
LOCAL = datetime.now().astimezone().tzinfo


def utc(s):
    """'2026-10-12T06:30:00Z' -> aware UTC datetime."""
    return datetime.fromisoformat(s.replace("Z", "+00:00")).astimezone(timezone.utc)


def zone(name):
    if name and ZoneInfo:
        try:
            return ZoneInfo(name)
        except Exception:
            pass
    return LOCAL


def instances(row, win_start, win_end):
    """Yield (start, end) aware-UTC datetimes of this event inside the window."""
    start, end = utc(row["start_time"]), utc(row["end_time"])
    rule = (row["recurrence_rule"] or "").strip()
    if not rule:
        yield start, end
        return
    if rrulestr is None:
        return
    length = end - start
    exdates = set()
    for x in (row["exdates"] or "").split(","):
        x = x.strip()
        if x:
            try:
                exdates.add(utc(x))
            except ValueError:
                pass
    if row["all_day"]:
        # all-day: expand on calendar dates, wall-clock midnight in UTC
        dtstart = start
    else:
        dtstart = start.astimezone(zone(row["timezone"]))  # keeps wall time across DST
    try:
        rr = rrulestr(rule, dtstart=dtstart)
    except Exception:
        return
    lo = (win_start - length).astimezone(dtstart.tzinfo)
    hi = win_end.astimezone(dtstart.tzinfo)
    for occ in rr.between(lo, hi, inc=True):
        s = occ.astimezone(timezone.utc)
        if s in exdates or s.isoformat().replace("+00:00", "Z") in row["_overridden"]:
            continue
        yield s, s + length


def main():
    today = (date.fromisoformat(os.environ["SHADE_DATE"]) if os.environ.get("SHADE_DATE")
             else datetime.now(LOCAL).date())  # SHADE_DATE: for testing other days
    tomorrow = today + timedelta(days=1)
    win_start = datetime.combine(today, time(), LOCAL).astimezone(timezone.utc)
    win_end = datetime.combine(today + timedelta(days=2), time(), LOCAL).astimezone(timezone.utc)

    out = {
        "date": today.isoformat(),
        "weekday": today.strftime("%A"),
        "day": today.day,
        "allday": [],
        "today": [],
        "tomorrow": [],
        "recurring": rrulestr is not None,
        "error": "",
    }

    try:
        db = sqlite3.connect(f"file:{DB}?mode=ro", uri=True, timeout=2)
        db.row_factory = sqlite3.Row
        cals = {r["id"]: r["color"] for r in db.execute("SELECT id, color FROM calendars")}
        # instances moved by an override row are skipped in the expansion
        overridden = {}
        for r in db.execute("SELECT uid, recurrence_id FROM events WHERE recurrence_id <> ''"):
            overridden.setdefault(r["uid"], set()).add(r["recurrence_id"])
        # one-off events touching the window, plus every recurring master
        rows = db.execute(
            """SELECT * FROM events
               WHERE deleted_at IS NULL AND status <> 'CANCELLED'
                 AND ( (COALESCE(recurrence_rule, '') = '' AND start_time < ? AND end_time > ?)
                    OR  COALESCE(recurrence_rule, '') <> '' )""",
            (win_end.strftime("%Y-%m-%dT%H:%M:%SZ"), win_start.strftime("%Y-%m-%dT%H:%M:%SZ")),
        ).fetchall()
    except sqlite3.Error as e:
        out["error"] = f"chroncal db: {e}"
        print(json.dumps(out))
        return

    for row in rows:
        row = dict(row)
        row["_overridden"] = overridden.get(row["uid"], set()) if row["recurrence_id"] == "" else set()
        color = cals.get(row["calendar_id"], "#7C3AED")
        for s, e in instances(row, win_start, win_end):
            if row["all_day"]:
                # all-day dates are stored as UTC midnight; read them as plain dates
                d0, d1 = s.date(), e.date()
                if d1 <= d0:
                    d1 = d0 + timedelta(days=1)
                span = (d1 - d0).days
                if d0 <= today < d1:
                    out["allday"].append({"title": row["title"], "color": color,
                                          "n": (today - d0).days + 1, "of": span})
                if d0 <= tomorrow < d1:
                    out["tomorrow"].append({"title": row["title"], "color": color,
                                            "start": "all day", "s": -1})
                continue
            ls, le = s.astimezone(LOCAL), e.astimezone(LOCAL)
            if le <= win_start.astimezone(LOCAL) or ls >= win_end.astimezone(LOCAL):
                continue
            ev = {"title": row["title"], "color": color, "start": ls.strftime("%H:%M"),
                  "end": le.strftime("%H:%M")}
            mid = datetime.combine(today, time(), LOCAL)
            if ls < mid + timedelta(days=1) and le > mid:
                ev_t = dict(ev)
                ev_t["s"] = max(0, int((ls - mid).total_seconds() // 60))
                ev_t["e"] = min(1440, int((le - mid).total_seconds() // 60))
                if ev_t["e"] > ev_t["s"]:
                    out["today"].append(ev_t)
            if ls.date() == tomorrow:
                ev["s"] = ls.hour * 60 + ls.minute
                out["tomorrow"].append(ev)

    out["allday"].sort(key=lambda x: x["title"].lower())
    out["today"].sort(key=lambda x: (x["s"], x["title"].lower()))
    out["tomorrow"].sort(key=lambda x: (x["s"], x["title"].lower()))
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # never leave the shade with no JSON at all
        print(json.dumps({"error": str(e), "allday": [], "today": [], "tomorrow": []}))
        sys.exit(0)
