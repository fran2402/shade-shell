#!/usr/bin/env python3
"""Where the text caret is, for the accent picker (Accent.qml).

    caret.py serve    for each line on stdin, one JSON line: {"x", "y", "w", "h", "src"}, the
                      character just before the caret in global logical px, or {} when the
                      focused app can't tell (Accent.qml then falls back to the pointer)
    caret.py          one answer, for testing

Wayland gives the caret only to input methods, so it is asked of the focused app itself:
  kitty   remote control (kitty.conf: allow_remote_control + `listen_on unix:@NAME`, which kitty
          makes @NAME-<pid> per process): get-text with the cursor gives the cell, ls the grid;
          the cell size follows from the window size (placement_strategy center, no padding).
          Splits in the focused tab can't be placed, so those fall back.
  others  AT-SPI: the text object that last moved its caret (or got focus), character extents
          in window coordinates + the window's position from Hyprland. Works where the app
          exposes accessibility: GTK and Qt apps; Firefox / Zen only when org.a11y.Status
          IsEnabled is on before they start (gsettings org.gnome.desktop.interface
          toolkit-accessibility true).
"""
import json
import math
import os
import re
import socket
import sys
import threading

HYPR = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid()), "hypr",
                    os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")
KITTY_CONF = os.path.expanduser("~/.config/kitty/kitty.conf")


def hypr(cmd):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(1)
    s.connect(HYPR)
    s.sendall(cmd.encode())
    buf = b""
    while chunk := s.recv(65536):
        buf += chunk
    s.close()
    return json.loads(buf)


# ---------------- kitty ----------------
def kitty_conf():
    conf = {"listen_on": "", "tab_bar_edge": "bottom", "tab_bar_min_tabs": 2}
    try:
        for line in open(KITTY_CONF):
            m = re.match(r"\s*(listen_on|tab_bar_edge|tab_bar_min_tabs)\s+(\S+)", line)
            if m:
                conf[m.group(1)] = m.group(2)
    except OSError:
        pass
    return conf


def kitty_rc(pid, cmd, payload):
    addr = kitty_conf()["listen_on"]
    if not addr.startswith("unix:"):
        return None
    addr = addr[5:]
    addr = addr.replace("{kitty_pid}", str(pid)) if "{kitty_pid}" in addr else "%s-%d" % (addr, pid)
    if addr.startswith("@"):
        addr = "\0" + addr[1:]
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(0.5)
    try:
        s.connect(addr)
        msg = {"cmd": cmd, "version": [0, 50, 0], "no_response": False, "payload": payload}
        s.sendall(b"\x1bP@kitty-cmd" + json.dumps(msg).encode() + b"\x1b\\")
        buf = b""
        while not buf.endswith(b"\x1b\\"):
            chunk = s.recv(65536)
            if not chunk:
                return None
            buf += chunk
    finally:
        s.close()
    r = json.loads(buf[len(b"\x1bP@kitty-cmd"):-2])
    return r.get("data") if r.get("ok") else None


def kitty_caret(win, scale):
    pid = win["pid"]
    oses = json.loads(kitty_rc(pid, "ls", {}) or "[]")
    osw = next((o for o in oses if o.get("is_focused")), None) or next((o for o in oses if o.get("is_active")), None)
    if not osw:
        return None
    tab = next((t for t in osw["tabs"] if t.get("is_active")), None)
    if not tab or len(tab["windows"]) != 1:
        return None                                   # splits: the pane's offset isn't known
    kw = tab["windows"][0]
    text = kitty_rc(pid, "get-text", {"match": "id:%d" % kw["id"], "extent": "screen", "cursor": True}) or ""
    cur = re.findall(r"\x1b\[(\d+);(\d+)H", text)
    if not cur:
        return None
    row, col = int(cur[-1][0]), int(cur[-1][1])       # 1-based; the caret cell, the letter is before it
    conf = kitty_conf()
    (wx, wy), (W, H) = win["at"], win["size"]
    lines, cols = kw["lines"], kw["columns"]
    # cells are whole physical px; whatever is left over is split around the grid
    cw = math.floor(W * scale / cols) / scale
    ch = math.floor(H * scale / (lines + (1 if len(osw["tabs"]) >= int(conf["tab_bar_min_tabs"]) else 0))) / scale
    bar = ch if len(osw["tabs"]) >= int(conf["tab_bar_min_tabs"]) else 0
    ox = (W - cols * cw) / 2
    oy = (H - bar - lines * ch) / 2 + (bar if conf["tab_bar_edge"] == "top" else 0)
    c = max(0, col - 2)
    return {"x": wx + ox + c * cw, "y": wy + oy + (row - 1) * ch, "w": cw, "h": ch, "src": "kitty"}


# ---------------- AT-SPI ----------------
class Atspi_:
    """Follows the text object whose caret moved last (or that got focus) on the accessibility bus."""

    def __init__(self):
        self.ok = False
        self.last = None
        try:
            import gi
            gi.require_version("Atspi", "2.0")
            from gi.repository import Atspi, GLib
        except (ImportError, ValueError):
            return
        self.A = Atspi
        Atspi.init()
        self.listener = Atspi.EventListener.new(self.event)
        for ev in ("object:text-caret-moved", "object:state-changed:focused"):
            self.listener.register(ev)
        threading.Thread(target=GLib.MainLoop().run, daemon=True).start()
        self.ok = True

    def event(self, e):
        if e.type.startswith("object:state-changed") and not e.detail1:
            return
        try:
            if e.source and e.source.get_text_iface():
                self.last = e.source
        except Exception:
            pass

    def caret(self, win):
        if not self.ok or not self.last:
            return None
        A = self.A
        try:
            obj = self.last
            if obj.get_process_id() != win["pid"]:
                return None
            t = obj.get_text_iface()
            off = t.get_caret_offset()
            if off < 0:
                return None
            for i in (off - 1, off):                  # the letter before the caret, else the caret itself
                if i < 0:
                    continue
                r = t.get_character_extents(i, A.CoordType.WINDOW)
                if r.height > 0:
                    wx, wy = win["at"]
                    return {"x": wx + r.x, "y": wy + r.y, "w": max(r.width, 1), "h": r.height, "src": "atspi"}
        except Exception:
            return None
        return None


def where(at):
    try:
        win = hypr("j/activewindow")
        if not win or not win.get("pid"):
            return {}
        mon = next((m for m in hypr("j/monitors") if m["id"] == win["monitor"]), {})
        if win.get("class") == "kitty":
            r = kitty_caret(win, mon.get("scale", 1))
        else:
            r = at.caret(win) if at else None
        return {k: (round(v, 1) if isinstance(v, float) else v) for k, v in r.items()} if r else {}
    except Exception:
        return {}


def main(argv):
    at = Atspi_()
    if argv[1:] == ["serve"]:
        for _ in sys.stdin:
            print(json.dumps(where(at)), flush=True)
    else:
        print(json.dumps(where(at)))


if __name__ == "__main__":
    main(sys.argv)
