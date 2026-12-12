#!/usr/bin/env python3
"""Hyprland workspaces + their windows (with geometry) for the workspaces panel.

One line of JSON: {"active": id, "monitor": {name,x,y,width,height,scale,reserved},
"workspaces": [{id, name, monitor, windows: [{address, class, title, x, y, w, h,
floating, fullscreen, focusHistoryID}]}]}. Window x/y are relative to their monitor.
"""
import json
import subprocess


def hypr(what):
    try:
        return json.loads(subprocess.run(["hyprctl", "-j", what], capture_output=True, text=True, timeout=2).stdout or "null")
    except (subprocess.SubprocessError, OSError, ValueError):
        return None


def main():
    mons = hypr("monitors") or []
    wss = hypr("workspaces") or []
    clients = hypr("clients") or []
    active = hypr("activeworkspace") or {}
    byname = {m["name"]: m for m in mons}
    out = {"active": active.get("id"), "monitors": {}, "workspaces": []}
    for m in mons:
        out["monitors"][m["name"]] = {k: m.get(k) for k in ("x", "y", "width", "height", "scale", "reserved")}
        # logical size (what windows are laid out in)
        sc = m.get("scale") or 1
        out["monitors"][m["name"]]["lw"] = round(m["width"] / sc)
        out["monitors"][m["name"]]["lh"] = round(m["height"] / sc)
    # skip special / scratchpad workspaces (negative id, or no id at all, e.g. special:shade-term)
    wss = [w for w in wss if isinstance(w.get("id"), int) and w["id"] >= 0]
    for ws in sorted(wss, key=lambda w: w["id"]):
        mon = byname.get(ws.get("monitor"), {})
        wins = []
        for c in clients:
            if c.get("workspace", {}).get("id") != ws["id"] or not c.get("mapped", True):
                continue
            wins.append({
                "address": c["address"], "class": c.get("class") or c.get("initialClass") or "?",
                "title": c.get("title") or "", "x": c["at"][0] - mon.get("x", 0), "y": c["at"][1] - mon.get("y", 0),
                "w": c["size"][0], "h": c["size"][1], "floating": c.get("floating", False),
                "fullscreen": bool(c.get("fullscreen")), "focus": c.get("focusHistoryID", 99),
            })
        wins.sort(key=lambda w: w["focus"])
        out["workspaces"].append({"id": ws["id"], "name": ws["name"], "monitor": ws.get("monitor"),
                                  "lastTitle": ws.get("lastwindowtitle", ""), "windows": wins})
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"error": str(e), "workspaces": []}))
