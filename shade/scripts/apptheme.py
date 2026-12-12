#!/usr/bin/env python3
"""Material You theme for the terminal side of the desktop, from the wallpaper.

    apptheme.py [IMAGE]      IMAGE defaults to the one in ~/.config/quickshell/wall/config.json

Run by Pal.qml whenever the wallpaper changes and by waybar's theme-toggle.sh (light/dark is
read from ~/.cache/waybar-theme-mode). Same source colour as the shade popups (wallcolors.py),
then a tonal-spot scheme in OKLCH: tinted neutrals for surfaces and text, primary/secondary/
tertiary from the source hue, and red/green/yellow/cyan/orange "harmonized" (turned up to 15°
towards the source, like Material's harmonize) so they still mean what they mean.

Writes and live-reloads:
  kitty   ~/.config/kitty/current-theme.conf        (every kitty, via its remote-control socket)
  neovim  ~/.config/nvim/lua/themes/wallpaper.lua   (NvChad base46 theme; open nvims reload it)
  rofi    ~/.config/rofi/colors/wallpaper.rasi      (read on the next launch)
  elio    ~/.config/elio/theme.toml                 (read on the next launch)
  waybar  ~/.config/waybar/themes/default/colors.css (imported by style.css; bars reload)
  chroncal  each local calendar's colour, from kitty's accents in display order, via
            `chroncal calendar update` (the shade's calendar views read it from chroncal)
Everything else (zsh prompt + syntax highlighting, bat, btop, eza, fzf) uses the 16 ANSI
colours, so it changes with kitty, in already-open shells too.
"""
import glob
import json
import os
import re
import sqlite3
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wallcolors import HUES, STYLES, choice, harmonize, hex_oklch, oklab, oklch, seed, source  # noqa: E402

HOME = os.path.expanduser("~")
WALL_CFG = f"{HOME}/.config/quickshell/wall/config.json"
MODE_FILE = f"{HOME}/.cache/waybar-theme-mode"
KITTY = f"{HOME}/.config/kitty/current-theme.conf"
NVIM = f"{HOME}/.config/nvim/lua/themes/wallpaper.lua"
ROFI = f"{HOME}/.config/rofi/colors/wallpaper.rasi"
ELIO = f"{HOME}/.config/elio/theme.toml"
WAYBAR = f"{HOME}/.config/waybar/themes/default/colors.css"
CHRONCAL_DB = f"{HOME}/.local/share/chroncal/chroncal.db"
# the scheme's accents (kitty's palette) handed out to calendars in display order; not red, it
# reads as an error
CAL_KEYS = ["primary", "tertiary", "green", "cyan", "yellow", "blue", "magenta", "orange"]

def palette(path, dark):
    # the colour and style chosen in Settings → Appearance (wallcolors.choice; tonal spot by default)
    src, style = choice()
    L, C, h = seed(path, src)
    st = STYLES[style]
    pc = min(st["hi"], max(st["lo"], C * st["k"]))
    hp, ht = (h + st["dp"]) % 360, (h + st["dt"]) % 360
    sc = (pc * st["sec"] if style == "neutral" else max(0.05, pc * st["sec"])) if pc else 0.0
    tc = (pc * st["ter"] if style == "neutral" else max(0.08, pc * st["ter"])) if pc else 0.0
    nk = st["n"]

    def n(t, c=0.012):                       # tinted neutral; t is the dark-mode tone
        return hex_oklch(t if dark else min(0.985, 1.17 - t), c * nk, h)

    def acc(c, hue, t=0.0):                  # accent, lighter in dark mode, deeper in light
        return hex_oklch((0.78 if dark else 0.52) + t * (1 if dark else -1), c, hue)

    p = {
        "bg": n(0.20), "bg_low": n(0.17), "bg_hi": n(0.23), "c1": n(0.25), "c2": n(0.29),
        "c3": n(0.32), "line": n(0.27), "status": n(0.22),
        "outline": n(0.40, 0.02), "outline2": n(0.47, 0.02), "outline3": n(0.55, 0.02),
        "fg_var": n(0.80, 0.02), "fg": n(0.90, 0.015), "fg_hi": n(0.95, 0.01),
        "primary": acc(pc, hp), "primary_hi": acc(pc, hp, 0.08),
        "on_primary": hex_oklch(0.26 if dark else 0.98, 0.05 * (pc > 0), hp),
        "secondary": acc(sc, h), "secondary_hi": acc(sc, h, 0.08),
        "tertiary": acc(tc, ht),
        "tertiary_hi": acc(tc, ht, 0.08),
        "tertiary_lo": acc(tc, ht, -0.06),
        "primary_container": hex_oklch(0.34 if dark else 0.90, pc * 0.5, hp),
        "hue": h, "dark": dark,
    }
    # containers (Material: a tonal fill + the text that sits on it), for waybar's warning pills
    ct, ot = (0.34, 0.90) if dark else (0.90, 0.30)
    p["on_primary_container"] = hex_oklch(ot, pc * 0.4, hp)
    p["secondary_container"] = hex_oklch(ct, max(0.04, pc * 0.3), h)
    p["on_secondary_container"] = hex_oklch(ot, 0.03, h)
    for name, hue in (("error", HUES["red"]), ("warning", HUES["orange"])):
        hh = harmonize(hue, h)
        p[name + "_container"] = hex_oklch(ct, 0.09, hh)
        p["on_" + name + "_container"] = hex_oklch(ot, 0.05, hh)
    for name, hue in HUES.items():
        hh = harmonize(hue, h)
        p[name] = acc(0.13, hh)
        p[name + "_hi"] = acc(0.14, hh, 0.07)
        p[name + "_lo"] = acc(0.11, hh, -0.08)
    return p


def kitty(p, dark):
    ansi = [p["c1"], p["red"], p["green"], p["yellow"], p["primary"], p["tertiary"], p["cyan"], p["fg_var"],
            p["outline2"], p["red_hi"], p["green_hi"], p["yellow_hi"], p["primary_hi"], p["tertiary_hi"],
            p["cyan_hi"], p["fg_hi"]]
    # light mode needs no swap: the neutrals' tones flip, so "white" (7/15) is the dark text
    lines = ["# vim:ft=kitty", "# Generated from the wallpaper by ~/.config/quickshell/shade/scripts/apptheme.py",
             "# (Material You, " + ("dark" if dark else "light") + "). Edits are overwritten on the next wallpaper change.", "",
             f"foreground {p['fg']}", f"background {p['bg']}",
             f"selection_foreground {p['on_primary']}", f"selection_background {p['primary']}",
             f"cursor {p['primary']}", f"cursor_text_color {p['on_primary']}", f"url_color {p['primary']}",
             f"active_border_color {p['primary']}", f"inactive_border_color {p['outline']}",
             f"active_tab_foreground {p['on_primary']}", f"active_tab_background {p['primary']}",
             f"inactive_tab_foreground {p['fg_var']}", f"inactive_tab_background {p['bg']}",
             f"mark1_background {p['primary']}", f"mark2_background {p['tertiary']}", f"mark3_background {p['secondary']}",
             ""]
    lines += [f"color{i} {c}" for i, c in enumerate(ansi)]
    # dark: fully see-through over the frosted wallpaper; light: a milky pane, as before
    lines += ["", f"background_opacity {'0.0' if dark else '0.75'}", ""]
    return "\n".join(lines)


def nvim(p, dark):
    b30 = {
        "white": p["fg"], "darker_black": p["bg_low"], "black": p["bg"], "black2": p["bg_hi"],
        "one_bg": p["c1"], "one_bg2": p["c2"], "one_bg3": p["c3"], "grey": p["outline"],
        "grey_fg": p["outline2"], "grey_fg2": p["outline3"], "light_grey": p["outline3"],
        "red": p["red"], "baby_pink": p["red_hi"], "pink": p["tertiary_hi"], "line": p["line"],
        "green": p["green"], "vibrant_green": p["green_hi"], "nord_blue": p["secondary"],
        "blue": p["primary"], "yellow": p["yellow"], "sun": p["yellow_hi"], "purple": p["tertiary"],
        "dark_purple": p["tertiary_lo"], "teal": p["cyan_lo"], "orange": p["orange"], "cyan": p["cyan"],
        "statusline_bg": p["status"], "lightbg": p["c1"], "pmenu_bg": p["primary"], "folder_bg": p["primary"],
    }
    b16 = {
        "base00": p["bg"], "base01": p["c1"], "base02": p["c2"], "base03": p["outline"],
        "base04": p["outline2"], "base05": p["fg"], "base06": p["fg_hi"], "base07": p["fg_hi"],
        "base08": p["red"], "base09": p["orange"], "base0A": p["yellow"], "base0B": p["green"],
        "base0C": p["cyan"], "base0D": p["primary"], "base0E": p["tertiary"], "base0F": p["red_lo"],
    }
    tbl = lambda d: "\n".join(f'  {k} = "{v}",' for k, v in d.items())
    return (f"-- Generated from the wallpaper by ~/.config/quickshell/shade/scripts/apptheme.py\n"
            f"-- (Material You). Edits are overwritten on the next wallpaper change.\nlocal M = {{}}\n\n"
            f"M.base_30 = {{\n{tbl(b30)}\n}}\n\nM.base_16 = {{\n{tbl(b16)}\n}}\n\n"
            f'M.type = "{"dark" if dark else "light"}"\n\n'
            f'M = require("base46").override_theme(M, "wallpaper")\n\nreturn M\n')


def rofi(p, dark):
    return ("/* Generated from the wallpaper by ~/.config/quickshell/shade/scripts/apptheme.py */\n* {\n"
            f"    background:     {p['bg']}cc;\n    background-alt: #00000000;\n"
            f"    foreground:     {p['fg']}ff;\n    selected:       {p['primary']}55;\n"
            f"    active:         {p['primary']}ff;\n    urgent:         {p['red']}ff;\n}}\n")


def recolor(hexc, p, spread=0.0):
    """A brand colour from elio's defaults (Python blue, Rust orange…) moved into the scheme:
    hue harmonized towards the source, tone and chroma those of the accents; greys go neutral."""
    r, g, b = (int(hexc[i:i + 2], 16) / 255 for i in (1, 3, 5))
    _, C, hue = oklch((r, g, b))
    if C < 0.03:
        return p["fg_var"]
    L = oklab((r, g, b))[0]
    # spread > 0 keeps part of the colour's own lightness, so two reds stay two reds
    shift = max(-0.12, min(0.10, (L - 0.62) * spread))
    return hex_oklch((0.78 + shift) if p["dark"] else (0.52 - shift), min(C, 0.13), harmonize(hue, p["hue"]))


def elio(p, dark):
    q = lambda s: json.dumps(s, ensure_ascii=False)        # TOML basic strings == JSON strings
    pal = {
        # see-through like before, so kitty's own (transparent) background shows
        "bg": "none", "chrome": "none", "panel": "none", "panel_alt": "none", "surface": "none",
        "elevated": "none", "button_bg": "none", "button_disabled_bg": "none",
        "sidebar_active": "none", "accent_soft": "none",
        # opaque: popups and the path bar sit over image previews
        "chrome_alt": p["bg_hi"], "path_bg": p["bg_low"],
        "chip_text": p["on_primary"], "border": p["outline"], "text": p["fg"], "muted": p["outline3"],
        "accent": p["primary"], "accent_text": p["fg_hi"], "selected_bg": p["primary_container"],
        "selected_border": p["primary_hi"], "selection_bar": p["yellow"], "yank_bar": p["green"],
        "cut_bar": p["red"], "progress_bar": p["primary"], "trash_bar": p["red_lo"],
        "restore_bar": p["secondary"],
    }
    code = {
        "fg": p["fg"], "bg": "none", "selection_bg": p["primary_container"], "selection_fg": p["fg_hi"],
        "caret": p["primary"], "line_highlight": "none", "line_number": p["outline2"],
        "comment": p["outline3"], "string": p["green"], "constant": p["orange"], "keyword": p["tertiary"],
        "function": p["primary"], "type": p["secondary_hi"], "parameter": p["yellow"], "tag": p["cyan"],
        "operator": p["cyan_hi"], "macro": p["orange_hi"], "invalid": p["red_hi"],
    }
    classes = {
        "directory": p["primary"], "symlink_directory": p["primary"], "broken_symlink": p["red"],
        "code": p["cyan"], "config": p["tertiary"], "document": p["green"], "license": p["yellow"],
        "image": p["cyan_hi"], "audio": p["yellow_hi"], "video": p["tertiary_hi"], "archive": p["orange"],
        "font": p["tertiary_lo"], "data": p["green_hi"], "file": p["fg_var"],
    }
    out = ["# Generated from the wallpaper by ~/.config/quickshell/shade/scripts/apptheme.py",
           "# (Material You, " + ("dark" if dark else "light") + "). Edits are overwritten on the next wallpaper change.",
           "", "[palette]"] + [f"{k} = {q(v)}" for k, v in pal.items()]
    out += ["", "[preview.code]"] + [f"{k} = {q(v)}" for k, v in code.items()]
    for k, v in classes.items():
        out += ["", f"[classes.{k}]", f"color = {q(v)}"]
    # elio's per-extension / per-name colours (snapshot of its 1.15 defaults), recoloured
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "elio-colors.json")) as f:
        brands = json.load(f)
    for section, entries in brands.items():
        for name, hexc in entries.items():
            out += ["", f"[{section}.{q(name)}]", f"color = {q(recolor(hexc, p))}"]
    return "\n".join(out) + "\n"


def waybar(p, dark):
    roles = {
        "surface": p["bg"], "on_surface": p["fg"], "on_surface_variant": p["fg_var"], "outline": p["outline3"],
        "primary": p["primary"], "on_primary": p["on_primary"],
        "primary_container": p["primary_container"], "on_primary_container": p["on_primary_container"],
        "secondary_container": p["secondary_container"], "on_secondary_container": p["on_secondary_container"],
        "error": p["red"], "error_container": p["error_container"], "on_error_container": p["on_error_container"],
        "warning": p["yellow"], "warning_container": p["warning_container"],
        "on_warning_container": p["on_warning_container"], "success": p["green"],
    }
    out = ["/* Generated from the wallpaper by ~/.config/quickshell/shade/scripts/apptheme.py",
           " * (Material You, " + ("dark" if dark else "light") + "). Edits are overwritten on the next wallpaper change. */"]
    out += [f"@define-color {k} {v};" for k, v in roles.items()]
    # the names style.css was written with; dark: glass pills over the wallpaper, light: milky pills
    pill = "alpha(@surface, 0.0)" if dark else "alpha(@surface, 0.85)"
    pill2 = "alpha(@surface, 0.0)" if dark else "alpha(@surface, 0.9)"
    out += ["", f"@define-color backgroundlight {pill};", f"@define-color backgrounddark {pill2};",
            "@define-color workspacesbackground1 @on_surface;",
            "@define-color workspacesbackground2 alpha(@on_surface, 0);",
            "@define-color bordercolor alpha(@outline, 0);",
            "@define-color textcolor1 @on_surface;", "@define-color textcolor2 @on_surface;",
            "@define-color textcolor3 @outline;", "@define-color iconcolor @on_surface;", ""]
    return "\n".join(out)


def chroncal(p):
    """Recolour chroncal's calendars with the scheme: the n-th calendar (chroncal's display
    order) gets the n-th of CAL_KEYS. Calendars linked to a CalDAV server are left alone:
    chroncal would push the colour to the server."""
    try:
        con = sqlite3.connect(f"file:{CHRONCAL_DB}?mode=ro", uri=True, timeout=5)
        rows = con.execute("SELECT id, color FROM calendars WHERE IFNULL(remote_url, '') = '' "
                           "ORDER BY display_order, id").fetchall()
        con.close()
    except sqlite3.Error:
        return
    for i, (cid, color) in enumerate(rows):
        want = p[CAL_KEYS[i % len(CAL_KEYS)]]
        if want.lower() != color.lower():
            try:
                subprocess.run(["chroncal", "calendar", "update", str(cid), "--color", want],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
            except (OSError, subprocess.TimeoutExpired):
                pass


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def run(cmd, timeout=10):
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        pass


def reload_kitty():
    try:
        with open("/proc/net/unix") as f:
            socks = sorted({m.group(1) for m in re.finditer(r"@(fran-kitty\S*)", f.read())})
    except OSError:
        socks = []
    for s in socks:
        run(["kitty", "@", "--to", "unix:@" + s, "set-colors", "--all", "--configured", KITTY])


NVIM_RELOAD = 'package.loaded["themes.wallpaper"] = nil; require("base46").load_all_highlights()'


def reload_nvim():
    # rebuild base46's cache so new nvims start in the new colours, then repaint open ones
    run(["nvim", "--headless", "+lua " + NVIM_RELOAD, "+qa"], timeout=30)
    rt = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    for s in glob.glob(f"{rt}/nvim.*.0"):
        run(["nvim", "--server", s, "--remote-expr", f"execute('lua {NVIM_RELOAD}')"])


def main():
    if len(sys.argv) > 1:
        img = sys.argv[1]
    else:
        with open(WALL_CFG) as f:
            img = json.load(f).get("image", "")
    img = os.path.expanduser(img.removeprefix("file://"))
    try:
        with open(MODE_FILE) as f:
            dark = f.read().strip() != "light"
    except OSError:
        dark = True

    p = palette(img, dark)
    write(KITTY, kitty(p, dark))
    write(NVIM, nvim(p, dark))
    write(ROFI, rofi(p, dark))
    write(ELIO, elio(p, dark))
    write(WAYBAR, waybar(p, dark))
    chroncal(p)
    reload_kitty()
    run(["pkill", "-SIGUSR2", "-x", "waybar"])      # waybar re-reads its style
    reload_nvim()
    print(json.dumps({"dark": dark, "primary": p["primary"]}))


if __name__ == "__main__":
    main()
