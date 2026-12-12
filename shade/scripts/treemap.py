#!/usr/bin/env python3
"""What fills your home folder, for the usage popover's treemap, as one line of JSON.

One `du` pass over ~ (one filesystem, one level deep, with each folder's newest file time).
du over a full home takes ~20 s, so the result is cached in ~/.cache/shade/treemap.json and
only redone when older than an hour (or with --fresh).

Output:
    {"root": "~", "items": [{"name": "Projects/", "size": bytes, "untouched": bool}, ... ≤ 9,
     "other" last], "total": bytes, "time": unix, "error": ""}
`untouched`: nothing inside changed in the last 30 days.
"""
import json
import os
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CACHE = os.path.expanduser("~/.cache/shade/treemap.json")
TTL = 3600
SHOWN = 9


def scan():
    r = subprocess.run(["du", "-x", "-d1", "-b", "--time", "--time-style=+%s", HOME],
                       capture_output=True, text=True, timeout=600)
    rows = []
    for line in r.stdout.splitlines():
        size, mtime, path = line.split("\t", 2)
        rows.append((int(size), int(mtime), path))
    total = next((s for s, _, p in rows if p == HOME), 0)
    kids = sorted(((s, m, p) for s, m, p in rows if p != HOME), reverse=True)
    old = time.time() - 30 * 86400
    items = [{"name": os.path.basename(p) + "/", "size": s, "untouched": m < old} for s, m, p in kids[:SHOWN]]
    rest = sum(s for s, _, _ in kids[SHOWN:]) + max(0, total - sum(s for s, _, _ in kids))
    if rest > 0:
        items.append({"name": "other", "size": rest, "untouched": False})
    return {"root": "~", "items": items, "total": total, "time": round(time.time()), "error": ""}


def main():
    if "--fresh" not in sys.argv:
        try:
            if time.time() - os.path.getmtime(CACHE) < TTL:
                with open(CACHE) as f:
                    return json.load(f)
        except (OSError, ValueError):
            pass
    out = scan()
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(out, f)
    return out


if __name__ == "__main__":
    try:
        res = main()
    except Exception as e:
        res = {"items": [], "error": str(e) or type(e).__name__}
    print(json.dumps(res))
