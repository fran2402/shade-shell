#!/usr/bin/env python3
"""Recent mail for the desktop and idle widgets, as one line of JSON — and the widget's actions.

    mail.py                          list (read-only: BODY.PEEK, nothing is marked)
    mail.py seen ACCOUNT UID         mark one message read
    mail.py flag ACCOUNT UID on|off  star / unstar one message

Accounts come from Herald (~/.herald/conf.yaml, every `kind: mail` / `provider: imap`
source; ACCOUNT is its `id`), so there is nothing to set up here. Each INBOX is read
directly, so the counts are live even when Herald isn't running.

Output of the list:
    {"configured": true, "unread": 5, "checked": "14:05",
     "accounts": [{"id": "default-mail", "name": "Default Mail", "gmail": true, "unread": 3, "error": ""}, ...],
     "recent": [{"from", "subject", "time", "account" (name), "acct" (id), "uid", "msgid",
                 "flagged", "attach", "seen"}, ... read or not, the newest 5 per account, newest
                first (a widget takes the first 5, of all accounts or one)],
     "error": ""}
"""
import email.header
import email.utils
import imaplib
import json
import os
import re
import sys
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

import yaml

CONF = os.path.expanduser("~/.herald/conf.yaml")
EPOCH = datetime(1970, 1, 1, tzinfo=timezone.utc)
RECENT = 5                                 # newest messages listed per account, read or not


def accounts():
    with open(CONF) as f:
        conf = yaml.safe_load(f) or {}
    return [s for s in conf.get("sources") or []
            if s.get("kind") == "mail" and s.get("provider") == "imap"
            and (s.get("imap") or {}).get("host") and (s.get("credentials") or {}).get("username")]


def connect(src):
    imap, cred = src["imap"], src["credentials"]
    m = imaplib.IMAP4_SSL(imap["host"], int(imap.get("port") or 993), timeout=15)
    m.login(cred["username"], cred.get("password") or "")
    return m


def text(h):
    return str(email.header.make_header(email.header.decode_header(h or ""))).strip()


def parse_date(h):
    try:
        d = email.utils.parsedate_to_datetime(h)
        return d if d.tzinfo else d.replace(tzinfo=timezone.utc)
    except (TypeError, ValueError):
        return EPOCH


def headers(m, uids, name, acct):
    """Header-only fetch (BODY.PEEK: nothing gets marked read) of the given UIDs."""
    if not uids:
        return []
    _, resp = m.uid("FETCH", b",".join(uids),
                    "(FLAGS BODYSTRUCTURE BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE MESSAGE-ID)])")
    items = []
    for part in resp:
        if not isinstance(part, tuple):
            continue
        meta = part[0].decode(errors="replace")
        uid = re.search(r"UID (\d+)", meta)
        hdr = email.message_from_bytes(part[1])
        who, addr = email.utils.parseaddr(text(hdr["From"]))
        items.append({
            "from": who or addr, "subject": text(hdr["Subject"]) or "(no subject)",
            "date": parse_date(hdr["Date"]), "account": name, "acct": acct,
            "uid": uid.group(1) if uid else "", "msgid": (hdr["Message-ID"] or "").strip().strip("<>"),
            "flagged": "\\Flagged" in meta, "seen": "\\Seen" in meta,
            "attach": bool(re.search(r'"attachment"', meta, re.I))})
    return items


def unread(src):
    name = src.get("display_name") or src["credentials"]["username"]
    out = {"id": src.get("id", name), "name": name, "gmail": "gmail" in src["imap"]["host"],
           "unread": 0, "error": "", "recent": []}
    try:
        with connect(src) as m:
            m.select("INBOX", readonly=True)
            _, data = m.uid("SEARCH", None, "UNSEEN")
            out["unread"] = len(data[0].split())
            _, data = m.uid("SEARCH", None, "ALL")
            out["recent"] = headers(m, data[0].split()[-RECENT:], name, out["id"])
    except Exception as e:  # one account failing (offline, password) shouldn't hide the others
        out["error"] = str(e) or type(e).__name__
    return out


def when(d):
    if d == EPOCH:
        return ""
    d = d.astimezone()
    return d.strftime("%H:%M") if d.date() == datetime.now().date() else d.strftime("%d %b")


def listing():
    srcs = accounts()
    if not srcs:
        return {"configured": False, "error": ""}
    with ThreadPoolExecutor(len(srcs)) as pool:
        res = list(pool.map(unread, srcs))
    recent = sorted((it for r in res for it in r.pop("recent")), key=lambda it: it["date"], reverse=True)
    for it in recent:
        it["time"] = when(it.pop("date"))
    errs = [f"{r['name']}: {r['error']}" for r in res if r["error"]]
    return {"configured": True, "unread": sum(r["unread"] for r in res), "accounts": res,
            "recent": recent, "checked": datetime.now().strftime("%H:%M"), "error": "; ".join(errs)}


def act(cmd, acct, uid, arg=None):
    src = next((s for s in accounts() if s.get("id") == acct), None)
    if not src or not uid.isdigit():
        return {"ok": False, "error": "no such account / message"}
    with connect(src) as m:
        m.select("INBOX")
        if cmd == "seen":
            typ, _ = m.uid("STORE", uid, "+FLAGS", "(\\Seen)")
        else:
            typ, _ = m.uid("STORE", uid, "+FLAGS" if arg == "on" else "-FLAGS", "(\\Flagged)")
    return {"ok": typ == "OK", "error": "" if typ == "OK" else typ}


if __name__ == "__main__":
    try:
        a = sys.argv[1:]
        if a and a[0] in ("seen", "flag"):
            out = act(a[0], a[1], a[2], a[3] if len(a) > 3 else None)
        else:
            out = listing()
    except Exception as e:  # no Herald config, bad YAML, offline: the widget shows the message
        out = {"configured": True, "error": str(e) or type(e).__name__}
    print(json.dumps(out))
