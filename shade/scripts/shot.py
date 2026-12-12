#!/usr/bin/env python3
"""Screenshot helper for Shot.qml / ShotEdit.qml.

  shot.py crop  FRAMES SEL OUT [--poly x,y;x,y;...]
        FRAMES: JSON list of {"file", "x", "y", "w", "h"} — one frozen frame per output,
                geometry in global logical px. SEL: "x,y,w,h" in global logical px.
        Writes the selection at full physical resolution (frames spanning outputs are
        stitched; a freeform polygon masks everything outside it to transparent).
  shot.py copy  FILE            PNG → clipboard (wl-copy, image/png)
  shot.py save  FILE DEST       copy FILE to DEST (format from DEST's extension; .pdf too)
  shot.py notify FILE TITLE     toast with thumbnail + action "open"
  shot.py ocr   FILE            tesseract → text on stdout (one line per text line)

Prints a JSON line {"ok": true, ...} or {"ok": false, "error": "..."}.
"""
import json
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw


def out(**kw):
    print(json.dumps(kw), flush=True)


def crop(frames, sel, dest, poly=None):
    sx, sy, sw, sh = sel
    if sw < 1 or sh < 1:
        raise ValueError("empty selection")
    # physical scale = the highest among the outputs touched
    parts = []
    scale = 1.0
    for f in frames:
        ix0, iy0 = max(sx, f["x"]), max(sy, f["y"])
        ix1, iy1 = min(sx + sw, f["x"] + f["w"]), min(sy + sh, f["y"] + f["h"])
        if ix1 <= ix0 or iy1 <= iy0:
            continue
        im = Image.open(f["file"])
        k = im.width / f["w"]
        scale = max(scale, k)
        parts.append((f, im, k, (ix0, iy0, ix1, iy1)))
    if not parts:
        raise ValueError("selection is off-screen")
    W, H = round(sw * scale), round(sh * scale)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for f, im, k, (ix0, iy0, ix1, iy1) in parts:
        box = (round((ix0 - f["x"]) * k), round((iy0 - f["y"]) * k),
               round((ix1 - f["x"]) * k), round((iy1 - f["y"]) * k))
        piece = im.crop(box).convert("RGBA")
        if k != scale:
            piece = piece.resize((round((ix1 - ix0) * scale), round((iy1 - iy0) * scale)), Image.LANCZOS)
        canvas.paste(piece, (round((ix0 - sx) * scale), round((iy0 - sy) * scale)))
    if poly:
        mask = Image.new("L", (W, H), 0)
        ImageDraw.Draw(mask).polygon([((x - sx) * scale, (y - sy) * scale) for x, y in poly], fill=255)
        canvas.putalpha(mask)
    else:
        canvas = canvas.convert("RGB")
    canvas.save(dest)
    return W, H


def copy(path):
    with open(path, "rb") as fh:
        subprocess.run(["wl-copy", "--type", "image/png"], stdin=fh, check=True)


def save(src, dest):
    os.makedirs(os.path.dirname(dest) or ".", exist_ok=True)
    ext = os.path.splitext(dest)[1].lower()
    if ext == os.path.splitext(src)[1].lower():
        shutil.copyfile(src, dest)
    else:
        im = Image.open(src)
        if ext in (".jpg", ".jpeg", ".pdf"):
            bg = Image.new("RGB", im.size, (255, 255, 255))
            bg.paste(im, mask=im.getchannel("A") if im.mode == "RGBA" else None)
            im = bg
        im.save(dest, **({"quality": 92} if ext in (".jpg", ".jpeg", ".webp") else {}))
    return dest


def notify(path, title):
    # runs detached: waits for the toast's answer, then acts on it
    script = r'''
a=$(notify-send -a Screenshot -i "$1" -A open=open "$2" "$(basename "$1")")
[ "$a" = open ] && xdg-open "$1"'''
    subprocess.Popen(["sh", "-c", script, "sh", path, title], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def ocr(path):
    r = subprocess.run(["tesseract", path, "-", "--psm", "3"], capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "tesseract failed")
    return [ln.strip() for ln in r.stdout.splitlines() if ln.strip()]


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    try:
        if cmd == "crop":
            poly = None
            if "--poly" in argv:
                raw = argv[argv.index("--poly") + 1]
                poly = [tuple(map(float, p.split(","))) for p in raw.split(";") if p]
            w, h = crop(json.loads(argv[2]), [float(v) for v in argv[3].split(",")], argv[4], poly)
            out(ok=True, file=argv[4], w=w, h=h, bytes=os.path.getsize(argv[4]))
        elif cmd == "copy":
            copy(argv[2]); out(ok=True)
        elif cmd == "save":
            out(ok=True, file=save(argv[2], argv[3]))
        elif cmd == "notify":
            notify(argv[2], argv[3]); out(ok=True)
        elif cmd == "ocr":
            out(ok=True, lines=ocr(argv[2]))
        else:
            out(ok=False, error="usage: " + __doc__.strip().splitlines()[2])
    except Exception as e:  # report, never crash silently
        out(ok=False, error=str(e))


if __name__ == "__main__":
    main(sys.argv)
