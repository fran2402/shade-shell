#!/usr/bin/env python3
"""chroncal events for a range of days, as one line of JSON for the shade.

    events.py [FROM [DAYS]]      FROM = YYYY-MM-DD (default: today), DAYS default 77

Output:
    {"from": "...", "today": "...", "calendars": [{id, name, color}],
     "days": {"YYYY-MM-DD": [{title, color, cal, allday, start, end, s, e, n, of}]},
     "recurring": bool, "error": ""}

Opens ~/.local/share/chroncal/chroncal.db read-only; DB times are UTC, output is
local time. s/e = minutes from that day's midnight (clamped to the day);
n/of = day n of a multi-day event. Recurring events need python-dateutil.
"""
import json
import os
import sqlite3
import sys
from datetime import date, datetime, time, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from today import DB, LOCAL, instances, rrulestr  # noqa: E402  shared parsing + recurrence expansion


def main():
    today = (date.fromisoformat(os.environ["SHADE_DATE"]) if os.environ.get("SHADE_DATE")
             else datetime.now(LOCAL).date())
    first = date.fromisoformat(sys.argv[1]) if len(sys.argv) > 1 else today
    ndays = int(sys.argv[2]) if len(sys.argv) > 2 else 77
    last = first + timedelta(days=ndays)               # exclusive
    win_start = datetime.combine(first, time(), LOCAL).astimezone(timezone.utc)
    win_end = datetime.combine(last, time(), LOCAL).astimezone(timezone.utc)

    out = {"from": first.isoformat(), "today": today.isoformat(), "calendars": [],
           "days": {}, "recurring": rrulestr is not None, "error": ""}

    try:
        db = sqlite3.connect(f"file:{DB}?mode=ro", uri=True, timeout=2)
        db.row_factory = sqlite3.Row
        cals = {}
        for r in db.execute("SELECT id, name, color FROM calendars ORDER BY display_order, id"):
            cals[r["id"]] = r["color"]
            out["calendars"].append({"id": r["id"], "name": r["name"], "color": r["color"]})
        overridden = {}
        for r in db.execute("SELECT uid, recurrence_id FROM events WHERE recurrence_id <> ''"):
            overridden.setdefault(r["uid"], set()).add(r["recurrence_id"])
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

    days = out["days"]

    def add(d, ev):
        if first <= d < last:
            days.setdefault(d.isoformat(), []).append(ev)

    for row in rows:
        row = dict(row)
        row["_overridden"] = overridden.get(row["uid"], set()) if row["recurrence_id"] == "" else set()
        base = {"title": row["title"], "color": cals.get(row["calendar_id"], "#7C3AED"),
                "cal": row["calendar_id"]}
        for s, e in instances(row, win_start, win_end):
            if row["all_day"]:
                d0, d1 = s.date(), e.date()          # stored as UTC midnight = plain dates
                if d1 <= d0:
                    d1 = d0 + timedelta(days=1)
                span = (d1 - d0).days
                for i in range(span):
                    add(d0 + timedelta(days=i), dict(base, allday=True, start="all day", end="",
                                                     s=-1, e=-1, n=i + 1, of=span))
                continue
            ls, le = s.astimezone(LOCAL), e.astimezone(LOCAL)
            d = ls.date()
            span = max(1, (le - timedelta(microseconds=1)).date().toordinal() - d.toordinal() + 1)
            for i in range(span):
                day = d + timedelta(days=i)
                mid = datetime.combine(day, time(), LOCAL)
                add(day, dict(base, allday=False, start=ls.strftime("%H:%M"), end=le.strftime("%H:%M"),
                              s=max(0, int((ls - mid).total_seconds() // 60)),
                              e=min(1440, int((le - mid).total_seconds() // 60)),
                              n=i + 1, of=span))

    for k, evs in days.items():
        # the source calendars contain exact duplicates (same title/time, different UID)
        seen, uniq = set(), []
        for ev in evs:
            key = (ev["cal"], ev["title"], ev["start"], ev["end"])
            if key not in seen:
                seen.add(key)
                uniq.append(ev)
        uniq.sort(key=lambda x: (not x["allday"], x["s"], x["title"].lower()))
        days[k] = uniq
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"error": str(e), "calendars": [], "days": {}}))
