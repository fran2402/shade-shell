#!/usr/bin/env python3
"""Material You–style accent colours from the wallpaper, for the bar popups (Pal.qml).

    wallcolors.py IMAGE      one JSON line: {"source", "primary", "onPrimary", "secondary",
                             "onSecondary", "tertiary", "onTertiary", "primaryDim",
                             "secondaryDim", "tertiaryDim",
                             "red", "orange", "yellow", "green", "cyan", "blue", "magenta",
                             text/line/surface neutrals (see scheme)} as #rrggbb, or {"error"}

Like Material's "tonal spot" dark scheme, done in OKLCH: the image is quantized, every colour
is scored by how much of the picture sits near its hue (± 15°) plus how colourful it is
(Material's Score), the best one is the source; primary keeps its hue at tone ~80, secondary is
the same hue toned down, tertiary turns the hue by 60°. The *Dim colours are the same three a
tone deeper (~65), for telling many things apart (apps, senders, treemap boxes). The "on" colours are tone ~25 for text
on a fill. A grey wallpaper falls back to One Dark blue as the source.
"""
import json
import math
import os
import sys

from PIL import Image

FALLBACK = (0x61 / 255, 0xAF / 255, 0xEF / 255)


# ---- sRGB ↔ OKLab ----
def to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def from_lin(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def oklab(rgb):
    r, g, b = (to_lin(c) for c in rgb)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def lin_from_oklab(L, a, b):
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)


def oklch(rgb):
    L, a, b = oklab(rgb)
    return L, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360


def hex_oklch(L, C, h):
    """OKLCH → #rrggbb, chroma reduced until it fits sRGB (keeps lightness and hue)."""
    def lin(c):
        return lin_from_oklab(L, c * math.cos(math.radians(h)), c * math.sin(math.radians(h)))
    lo, hi = 0.0, C
    if not all(-1e-5 <= v <= 1 + 1e-5 for v in lin(C)):
        for _ in range(24):
            mid = (lo + hi) / 2
            if all(-1e-5 <= v <= 1 + 1e-5 for v in lin(mid)):
                lo = mid
            else:
                hi = mid
        C = lo
    return "#" + "".join("%02x" % round(255 * min(1, max(0, from_lin(min(1, max(0, v)))))) for v in lin(C))


# OKLCH hues of the colours that carry a meaning (error, ok, warning…)
HUES = {"red": 25, "orange": 55, "yellow": 90, "green": 145, "cyan": 200, "blue": 255, "magenta": 320}


def harmonize(hue, toward):
    """Material's harmonize: turn a hue towards the source, by at most 15°."""
    d = (toward - hue + 180) % 360 - 180
    return (hue + max(-15, min(15, d * 0.5))) % 360


# ---- source colour (Material's Score, on OKLCH) ----
def candidates(path, n=4):
    """The wallpaper's seed colours, best first (Material's Score), hues at least 25° apart: the
    "wallpaper colours" a Material You phone offers. A grey picture gives one (its most colourful
    bit, else blue)."""
    img = Image.open(path).convert("RGB")
    img.thumbnail((160, 160))
    q = img.quantize(colors=32, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()
    clusters = []
    for count, i in q.getcolors():
        rgb = tuple(c / 255 for c in pal[3 * i:3 * i + 3])
        clusters.append((count, rgb, oklch(rgb)))
    total = sum(c for c, _, _ in clusters) or 1
    hues = [0.0] * 360
    for count, _, (L, C, h) in clusters:
        if C > 0.02:
            hues[int(h) % 360] += count / total
    excited = [sum(hues[(i + d) % 360] for d in range(-15, 16)) for i in range(360)]
    scored = []
    for count, rgb, (L, C, h) in clusters:
        chroma = C * 370                      # ≈ HCT chroma
        if chroma < 8 or not 0.12 < L < 0.97:
            continue
        score = excited[int(h) % 360] * 100 * 0.7 + (chroma - 48) * (0.1 if chroma < 48 else 0.3)
        # Material's filter for the first pick; the other options may be quieter bits of the picture
        scored.append((score - (0 if chroma >= 15 and excited[int(h) % 360] >= 0.01 else 1000), (L, C, h)))
    out = []
    for _, lch in sorted(scored, key=lambda x: -x[0]):
        if all(abs((lch[2] - o[2] + 180) % 360 - 180) >= 25 for o in out):
            out.append(lch)
        if len(out) == n:
            break
    if not out:                               # grey picture: the most colourful bit, else blue
        chromatic = [c for c in clusters if c[2][1] > 0.015]
        out = [max(chromatic, key=lambda c: c[2][1])[2] if chromatic else oklch(FALLBACK)]
    return out


def source(path):
    return candidates(path, 1)[0]


# Colour choice, as Settings → Appearance writes it into ~/.config/shade/settings.json:
#   "colors.source": "wallpaper" | "wallpaper:N" (the Nth candidate) | "#rrggbb" (a basic colour)
#   "colors.style":  one of STYLES
SETTINGS = os.path.expanduser("~/.config/shade/settings.json")
# Material You's basic colours (seeds a phone offers when not taking them from the wallpaper)
BASIC = {"blue": "#4a90e2", "teal": "#2fa89a", "green": "#5c9e3f", "yellow": "#c9a227",
         "orange": "#d9772b", "red": "#d24b4b", "pink": "#d0569b", "purple": "#8a63d2"}
# per style: primary chroma (from the seed's), secondary / tertiary chroma as parts of it, the hue
# turns of primary / tertiary, and the chroma of the neutrals (text, lines, surfaces)
STYLES = {
    "tonal":      dict(lo=0.10, hi=0.16, k=1.0, sec=0.45, ter=0.75, dp=0, dt=60, n=1.0),    # tonal spot
    "vibrant":    dict(lo=0.16, hi=0.21, k=1.3, sec=0.70, ter=0.85, dp=0, dt=40, n=1.6),
    "expressive": dict(lo=0.12, hi=0.17, k=1.1, sec=0.60, ter=0.90, dp=-40, dt=120, n=1.4),
    "neutral":    dict(lo=0.04, hi=0.06, k=0.5, sec=0.60, ter=0.80, dp=0, dt=60, n=0.5),
    "mono":       dict(lo=0.0, hi=0.0, k=0.0, sec=0.0, ter=0.0, dp=0, dt=0, n=0.0),
}


def choice():
    try:
        with open(SETTINGS) as f:
            c = json.load(f)
    except (OSError, ValueError):
        c = {}
    style = c.get("colors.style", "tonal")
    return str(c.get("colors.source", "wallpaper")), style if style in STYLES else "tonal"


def seed(path, src):
    if src.startswith("#") and len(src) == 7:
        return oklch(tuple(int(src[i:i + 2], 16) / 255 for i in (1, 3, 5)))
    n = int(src.split(":")[1]) if src.startswith("wallpaper:") and src.split(":")[1].isdigit() else 0
    c = candidates(path)
    return c[min(n, len(c) - 1)]


def scheme(path, src=None, style=None):
    if src is None or style is None:
        s, st = choice()
        src, style = src or s, style or st
    L, C, h = seed(path, src)
    p = STYLES[style]
    pc = min(p["hi"], max(p["lo"], C * p["k"]))   # primary: lively but readable on the glass
    hp, ht = (h + p["dp"]) % 360, (h + p["dt"]) % 360
    sc = max(0.05, pc * p["sec"]) if pc else 0.0
    tc = max(0.08, pc * p["ter"]) if pc else 0.0
    if style == "neutral":
        sc, tc = pc * p["sec"], pc * p["ter"]
    n = p["n"]
    sat = 0.13 if style != "mono" else 0.10    # status colours stay recognisable even in mono
    return {
        "source": hex_oklch(L, C, h),
        "style": style,
        "primary": hex_oklch(0.82, pc, hp),
        "onPrimary": hex_oklch(0.26, 0.05 * (pc > 0), hp),
        "secondary": hex_oklch(0.82, sc, h),
        "onSecondary": hex_oklch(0.26, 0.03 * (pc > 0), h),
        "tertiary": hex_oklch(0.82 if pc else 0.70, tc, ht),
        "onTertiary": hex_oklch(0.26, 0.04 * (pc > 0), ht),
        "primaryDim": hex_oklch(0.68, pc, hp),
        "secondaryDim": hex_oklch(0.68, sc, h),
        "tertiaryDim": hex_oklch(0.68 if pc else 0.56, tc, ht),
        # status colours, harmonized so they sit with the accents (same as apptheme.py's)
        **{name: hex_oklch(0.78, sat, harmonize(hue, h)) for name, hue in HUES.items()},
        # neutrals for shade's text, lines and opaque surfaces (Glass.qml): greys tinted with the
        # source hue; same tones as apptheme.py's dark scheme, so textPrimary is kitty's foreground
        "textPrimary": hex_oklch(0.90, 0.015 * n, h), "textBody": hex_oklch(0.80, 0.02 * n, h),
        "textMuted": hex_oklch(0.72, 0.02 * n, h), "textFaint": hex_oklch(0.62, 0.02 * n, h),
        "tick": hex_oklch(0.50, 0.02 * n, h), "divider": hex_oklch(0.42, 0.02 * n, h),
        "line": hex_oklch(0.36, 0.015 * n, h), "base": hex_oklch(0.20, 0.012 * n, h),
        "solidBase": hex_oklch(0.19, 0.012 * n, h), "solidRaised": hex_oklch(0.23, 0.012 * n, h),
        "passBg": hex_oklch(0.32, 0.06, harmonize(HUES["green"], h)),
        "failBg": hex_oklch(0.32, 0.07, harmonize(HUES["red"], h)),
    }


def options(path):
    """What Settings → Appearance offers: the wallpaper's seeds and the basic colours, each with
    its accents in the current style (a swatch), plus the styles in the current colour."""
    src, style = choice()
    def sw(s, st):
        d = scheme(path, s, st)
        return {"source": s, "primary": d["primary"], "secondary": d["secondary"], "tertiary": d["tertiary"],
                "base": d["solidRaised"]}
    wall = [sw("wallpaper" if i == 0 else "wallpaper:%d" % i, style) for i in range(len(candidates(path)))]
    return {"current": {"source": src, "style": style},
            "wallpaper": wall,
            "basic": [dict(sw(hexc, style), name=name) for name, hexc in BASIC.items()],
            "styles": [dict(sw(src, st), style=st) for st in STYLES]}


if __name__ == "__main__":
    try:
        if sys.argv[1] == "--options":         # wallcolors.py --options IMAGE: Settings' choices
            print(json.dumps(options(sys.argv[2])))
        else:
            print(json.dumps(scheme(sys.argv[1])))
    except Exception as e:  # missing file, unreadable image: the popups keep their colours
        print(json.dumps({"error": str(e) or type(e).__name__}))
