#!/usr/bin/env python3
"""GitHub widget data, as one line of JSON.

    github.py [USER]          default fran2402

Repositories: the 4 most recently committed git repos in ~/Projects and ~/Documents/thesis,
with branch and local state (modified, untracked, ahead / behind the upstream as of the last
fetch — this never fetches). Contributions: the last 26 weeks from GitHub (`gh api graphql`,
using gh's login), total and current streak.

Output:
    {"user": "...", "repos": [{"name", "branch", "mod", "untracked", "ahead", "behind"}],
     "weeks": [[level 0..4 × 7 days], ...26], "total": 412, "streak": 9, "error": ""}
"""
import json
import os
import subprocess
import sys
from datetime import date, timedelta

ROOTS = [os.path.expanduser("~/Projects")]
EXTRA = [os.path.expanduser("~/Documents/thesis")]
LEVEL = {"NONE": 0, "FIRST_QUARTILE": 1, "SECOND_QUARTILE": 2, "THIRD_QUARTILE": 3, "FOURTH_QUARTILE": 4}
QUERY = """query($login: String!) { user(login: $login) { contributionsCollection { contributionCalendar {
  weeks { contributionDays { date contributionCount contributionLevel } } } } } }"""


def git(path, *args):
    r = subprocess.run(["git", "-C", path, *args], capture_output=True, text=True, timeout=10)
    return r.stdout.strip() if r.returncode == 0 else ""


def repos():
    found = [os.path.join(r, d) for r in ROOTS if os.path.isdir(r) for d in os.listdir(r)] + EXTRA
    found = [p for p in found if os.path.exists(os.path.join(p, ".git"))]
    recent = sorted(found, key=lambda p: int(git(p, "log", "-1", "--format=%ct") or 0), reverse=True)[:4]
    out = []
    for p in recent:
        status = git(p, "status", "--porcelain").splitlines()
        ahead = behind = 0
        counts = git(p, "rev-list", "--left-right", "--count", "HEAD...@{u}").split()
        if len(counts) == 2:
            ahead, behind = int(counts[0]), int(counts[1])
        out.append({"name": os.path.basename(p), "branch": git(p, "branch", "--show-current") or "detached",
                    "mod": sum(1 for l in status if not l.startswith("??")),
                    "untracked": sum(1 for l in status if l.startswith("??")),
                    "ahead": ahead, "behind": behind})
    return out


def contributions(user):
    r = subprocess.run(["gh", "api", "graphql", "-f", "query=" + QUERY, "-F", "login=" + user],
                       capture_output=True, text=True, timeout=20)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "gh api failed")
    weeks = json.loads(r.stdout)["data"]["user"]["contributionsCollection"]["contributionCalendar"]["weeks"][-26:]
    days = [d for w in weeks for d in w["contributionDays"]]
    counts = {d["date"]: d["contributionCount"] for d in days}
    streak, day = 0, date.today()
    if not counts.get(day.isoformat()):
        day -= timedelta(days=1)                 # today not started yet doesn't break it
    while counts.get(day.isoformat()):
        streak += 1
        day -= timedelta(days=1)
    return {"weeks": [[LEVEL.get(d["contributionLevel"], 0) for d in w["contributionDays"]] for w in weeks],
            "total": sum(counts.values()), "streak": streak}


def main():
    user = sys.argv[1] if len(sys.argv) > 1 else "fran2402"
    out = {"user": user, "repos": [], "weeks": [], "total": 0, "streak": 0, "error": ""}
    try:
        out["repos"] = repos()
    except Exception as e:
        out["error"] = "repos: " + (str(e) or type(e).__name__)
    try:
        out.update(contributions(user))
    except Exception as e:  # offline / gh logged out: the repos still show
        out["error"] = "GitHub: " + (str(e) or type(e).__name__)
    return out


if __name__ == "__main__":
    print(json.dumps(main()))
