#!/usr/bin/env python3
"""xcursor.py THEME [SIZE]: PNG previews of a cursor theme's arrow, hand, text and busy cursors.

Settings → Mouse shows them. Reads the Xcursor files (the theme's cursors/ folder, following
symlinks), takes the image nearest SIZE (48 by default) and writes
~/.cache/shade/cursors/THEME/{arrow,hand,text,busy}.png; prints them as JSON.
"""
import json
import os
import struct
import sys
import zlib

HOME = os.path.expanduser("~")
BASES = [f"{HOME}/.local/share/icons", f"{HOME}/.icons", "/usr/share/icons"]
NAMES = {"arrow": ["left_ptr", "default", "arrow"], "hand": ["pointer", "hand2", "hand1", "pointing_hand"],
         "text": ["text", "xterm", "ibeam"], "busy": ["watch", "wait", "progress", "left_ptr_watch"]}


def find(theme, names):
    for base in BASES:
        for n in names:
            p = f"{base}/{theme}/cursors/{n}"
            if os.path.exists(p):
                return p
    return None


def read(path, want):
    data = open(path, "rb").read()
    if data[:4] != b"Xcur":
        return None
    _, _, _, ntoc = struct.unpack_from("<4sIII", data, 0)
    best = None
    for i in range(ntoc):
        typ, sub, pos = struct.unpack_from("<III", data, 16 + i * 12)
        if typ != 0xFFFD0002:
            continue
        if best is None or abs(sub - want) < abs(best[0] - want):
            best = (sub, pos)
    if not best:
        return None
    _, _, _, _, w, h, _, _, _ = struct.unpack_from("<IIIIIIIII", data, best[1])
    pix = data[best[1] + 36: best[1] + 36 + w * h * 4]      # ARGB, little endian = BGRA bytes
    return w, h, pix


def png(path, w, h, bgra):
    rows = b""
    for y in range(h):
        row = bgra[y * w * 4:(y + 1) * w * 4]
        out = bytearray(len(row))
        out[0::4], out[1::4], out[2::4], out[3::4] = row[2::4], row[1::4], row[0::4], row[3::4]
        rows += b"\0" + bytes(out)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


def main():
    theme = sys.argv[1]
    size = int(sys.argv[2]) if len(sys.argv) > 2 else 48
    out_dir = f"{HOME}/.cache/shade/cursors/{theme}"
    os.makedirs(out_dir, exist_ok=True)
    out = {}
    for key, names in NAMES.items():
        p = find(theme, names)
        img = read(os.path.realpath(p), size) if p else None
        if not img:
            continue
        dest = f"{out_dir}/{key}-{size}.png"
        if not os.path.exists(dest):
            png(dest, *img)
        out[key] = dest
    print(json.dumps(out))


if __name__ == "__main__":
    main()
