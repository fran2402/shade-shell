#!/usr/bin/env python3
"""Build the emoji & Phosphor datasets for Picker.qml.

Sources (fetched once with `npm pack` into ~/.local/share/picker/src):
  emojibase-data 18 (labels, groups, tags, skins) + its GitHub shortcodes
  @phosphor-icons/core 2.1 (1,512 icons: SVG per weight, categories, tags, codepoints)
  @phosphor-icons/web 2.1 duotone CSS (the two glyphs each duotone icon is drawn from)
Writes ~/.local/share/picker/emoji.json, icons.json and phosphor/<weight>/*.svg.

Emoji the system emoji font cannot draw are left out: single code points are checked
against the font's cmap, sequences (ZWJ, flags, keycaps, skin tones) against its GSUB
ligatures. Re-run after installing or changing the emoji font; with --if-stale it only
rebuilds when the font or the sources changed.

  picker_data.py [--if-stale] [--font PATH]
"""
import json
import os
import re
import shutil
import subprocess
import sys

BASE = os.path.expanduser("~/.local/share/picker")
SRC = os.path.join(BASE, "src")


def find(prefix):
    for d in sorted(os.listdir(SRC), reverse=True):
        if d.startswith(prefix) and os.path.isdir(os.path.join(SRC, d)):
            return os.path.join(SRC, d, "package")
    raise SystemExit(f"missing {prefix}* in {SRC} — run: cd {SRC} && npm pack emojibase-data @phosphor-icons/core @phosphor-icons/web")


def emoji_font():
    if "--font" in sys.argv:
        path = sys.argv[sys.argv.index("--font") + 1]
        if os.path.isfile(path):
            return path
    for pat in ("Noto Color Emoji", "emoji"):
        r = subprocess.run(["fc-match", "-f", "%{file}", pat], capture_output=True, text=True)
        if r.returncode == 0 and r.stdout and "emoji" in r.stdout.lower():
            return r.stdout
    return ""


def coverage(path):
    """(set of single code points, set of ligature code point tuples) the font can draw."""
    from fontTools.ttLib import TTFont
    f = TTFont(path, fontNumber=0, lazy=True)
    cmap = f.getBestCmap()
    singles = set(cmap)
    rev = {}
    for cp, g in cmap.items():
        rev.setdefault(g, cp)
    ligs = set()
    if "GSUB" in f:
        for lk in f["GSUB"].table.LookupList.Lookup:
            for st in lk.SubTable:
                if lk.LookupType == 7:
                    st = st.ExtSubTable
                if getattr(st, "LookupType", lk.LookupType) != 4 or not hasattr(st, "ligatures"):
                    continue
                for first, lst in st.ligatures.items():
                    for lig in lst:
                        seq = [first] + list(lig.Component)
                        cps = [rev.get(g) for g in seq]
                        if None not in cps:
                            ligs.add(tuple(c for c in cps if c != 0xFE0F))
    return singles, ligs


def drawable(hexcode, singles, ligs):
    cps = tuple(int(h, 16) for h in hexcode.split("-"))
    core = tuple(c for c in cps if c != 0xFE0F)
    if len(core) == 1:
        return core[0] in singles
    return core in ligs


GROUPS = {0: "smileys", 1: "people", 3: "nature", 4: "food", 5: "travel", 6: "activities", 7: "objects", 8: "symbols", 9: "flags"}
ICON_CATS = {"system": "system", "technology & development": "development", "editor": "editor", "design": "design",
             "media": "media", "communications": "communication", "office": "office", "nature": "nature",
             "weather": "nature", "maps & travel": "maps", "objects": "objects"}


def build():
    eb, core, web = find("emojibase-data"), find("phosphor-icons-core"), os.path.join(SRC, "web", "package")
    font = emoji_font()
    singles, ligs = coverage(font) if font else (None, None)

    data = json.load(open(os.path.join(eb, "en", "data.json")))
    gh = json.load(open(os.path.join(eb, "en", "shortcodes", "github.json")))
    sc = lambda h: [gh[h]] if isinstance(gh.get(h), str) else list(gh.get(h, []))
    out, hidden = [], 0
    for e in sorted(data, key=lambda x: x.get("order", 1e9)):
        g = e.get("group")
        if g not in GROUPS:
            continue
        if singles is not None and not drawable(e["hexcode"], singles, ligs):
            hidden += 1
            continue
        item = {"e": e["emoji"], "n": e["label"], "g": GROUPS[g], "h": e["hexcode"],
                "s": sc(e["hexcode"]), "t": e.get("tags", [])}
        if e.get("type") == 0:
            item["x"] = 1                                  # text presentation by default
        skins = [s for s in e.get("skins", []) if isinstance(s.get("tone"), int)]
        if len(skins) == 5 and (singles is None or all(drawable(s["hexcode"], singles, ligs) for s in skins)):
            item["k"] = [[s["emoji"], s["hexcode"]] for s in sorted(skins, key=lambda s: s["tone"])]
        out.append(item)

    # Phosphor: metadata from core's bundle, duotone glyph pairs from the web CSS
    js = open(os.path.join(core, "dist", "index.mjs")).read()
    enums = {}
    for m in re.finditer(r'i\.(\w+) = "([^"]+)"', js[:3000]):
        enums.setdefault(m.group(1), m.group(2))
    duo = {}
    css = open(os.path.join(web, "src", "duotone", "style.css")).read()
    for m in re.finditer(r'\.ph-duotone\.ph-([\w-]+):(before|after)\s*\{\s*content:\s*"\\(\w+)"', css):
        duo.setdefault(m.group(1), {})[m.group(2)] = int(m.group(3), 16)
    icons = []
    for m in re.finditer(r'\{\s*name: "([\w-]+)",\s*pascal_name: "(\w+)",(.*?)codepoint: (\d+)', js, re.S):
        name, pascal, body, cp = m.group(1), m.group(2), m.group(3), int(m.group(4))
        cats = re.search(r"categories: \[([^\]]*)\]", body)
        cats = [enums.get(c.strip().split(".")[-1], "") for c in cats.group(1).split(",")] if cats else []
        tags = re.search(r"tags: \[([^\]]*)\]", body, re.S)
        tags = [t for t in re.findall(r'"([^"]+)"', tags.group(1)) if not t.startswith("*")] if tags else []
        d = duo.get(name, {})
        icons.append({"n": name, "p": pascal, "cp": cp, "c": sorted({ICON_CATS[c] for c in cats if c in ICON_CATS}),
                      "t": tags, "d": [d.get("before", cp), d.get("after", cp)]})
    icons.sort(key=lambda i: i["n"])

    # SVGs, one folder per weight
    for w in ("thin", "light", "regular", "bold", "fill", "duotone"):
        dst = os.path.join(BASE, "phosphor", w)
        if not os.path.isdir(dst):
            shutil.copytree(os.path.join(core, "assets", w), dst)

    json.dump(out, open(os.path.join(BASE, "emoji.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    json.dump(icons, open(os.path.join(BASE, "icons.json"), "w"), separators=(",", ":"))
    stamp = {"font": font, "font_mtime": os.path.getmtime(font) if font else 0, "emoji": len(out),
             "hidden": hidden, "icons": len(icons)}
    json.dump(stamp, open(os.path.join(BASE, "stamp.json"), "w"))
    print(json.dumps(stamp))


def stale():
    try:
        st = json.load(open(os.path.join(BASE, "stamp.json")))
    except Exception:
        return True
    font = emoji_font()
    return st.get("font") != font or (font and os.path.getmtime(font) != st.get("font_mtime")) \
        or not os.path.exists(os.path.join(BASE, "emoji.json"))


if __name__ == "__main__":
    if "--if-stale" in sys.argv and not stale():
        print(json.dumps({"stale": False}))
    else:
        build()
