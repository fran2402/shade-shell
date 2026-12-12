#!/usr/bin/env python3
"""A preview picture for a file Qt can't show itself, for Spotlight's preview (SearchPreview.qml).

    thumb.py PATH      one JSON line: {"path": PATH, "png": THUMBNAIL} or {"path": PATH, "error": …}

Freedesktop thumbnail spec, x-large (512 px): ~/.cache/thumbnails/x-large/<md5 of the URI>.png,
tagged with Thumb::URI / Thumb::MTime, so file managers share them and a thumbnail is made once
and remade only when the file changes.
  PDF                    first page (pdftoppm)
  video                  a frame 10 % in (ffmpeg)
  HEIC AVIF TIFF PSD XCF camera RAW …   ImageMagick
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import urllib.parse

from PIL import Image
from PIL.PngImagePlugin import PngInfo

SIZE = 512
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "thumbnails", "x-large")
VIDEO = {"mp4", "mkv", "webm", "mov", "avi", "m4v", "wmv", "flv", "mpg", "mpeg", "ts", "3gp"}


def make(path, ext, out):
    if ext == "pdf":
        base = out[:-4]                                   # pdftoppm appends .png
        subprocess.run(["pdftoppm", "-png", "-singlefile", "-f", "1", "-l", "1", "-scale-to", str(SIZE), path, base],
                       check=True, capture_output=True, timeout=10)
    elif ext in VIDEO:
        dur = 0.0
        try:
            dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                                       capture_output=True, text=True, timeout=5).stdout.strip() or 0)
        except (ValueError, subprocess.TimeoutExpired):
            pass
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{dur * 0.1:.2f}", "-i", path, "-frames:v", "1",
                        "-vf", f"scale={SIZE}:{SIZE}:force_original_aspect_ratio=decrease", out],
                       check=True, capture_output=True, timeout=15)
    else:
        subprocess.run(["magick", path + "[0]", "-auto-orient", "-thumbnail", f"{SIZE}x{SIZE}", "-flatten", out],
                       check=True, capture_output=True, timeout=15)


def thumb(path):
    path = os.path.abspath(path)
    mtime = int(os.stat(path).st_mtime)
    uri = "file://" + urllib.parse.quote(path)
    dest = os.path.join(CACHE, hashlib.md5(uri.encode()).hexdigest() + ".png")
    try:
        with Image.open(dest) as im:
            if im.text.get("Thumb::URI") == uri and im.text.get("Thumb::MTime") == str(mtime):
                return dest
    except (OSError, ValueError):
        pass
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    ext = path.rsplit(".", 1)[-1].lower()
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, "t.png")
        make(path, ext, raw)
        with Image.open(raw) as im:
            im.thumbnail((SIZE, SIZE))
            info = PngInfo()
            info.add_text("Thumb::URI", uri)
            info.add_text("Thumb::MTime", str(mtime))
            part = dest + f".{os.getpid()}.part"
            im.save(part, "PNG", pnginfo=info)
    os.chmod(part, 0o600)                                 # spec: thumbnails are private
    os.replace(part, dest)
    return dest


if __name__ == "__main__":
    p = sys.argv[1]
    try:
        print(json.dumps({"path": p, "png": thumb(p)}))
    except Exception as e:  # unreadable, unsupported, tool missing, timed out: the preview keeps its icon
        print(json.dumps({"path": p, "error": str(e) or type(e).__name__}))
