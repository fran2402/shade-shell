#!/usr/bin/env python3
"""fontsize.py PX: Settings → Appearance → Default font size, for the apps outside shade.

The shade apps, the shell and the bars read it themselves (~/.config/shade/shade-apps.conf
fontSize). This sets the interface font size of GTK apps (gsettings, settings.ini) and Qt apps
(qt6ct's general font) in points, keeping each one's family: 12 px, shade's default, is 11 pt,
theirs. Apps pick it up when they start (GTK ones that follow gsettings at once).
"""
import os
import re
import subprocess
import sys

px = int(sys.argv[1])
pt = max(6, round(px * 11 / 12))
HOME = os.path.expanduser("~")

# GTK: gsettings
try:
    cur = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "font-name"],
                         capture_output=True, text=True, timeout=5).stdout.strip().strip("'")
    if cur:
        fam = re.sub(r"\s+\d+(\.\d+)?$", "", cur)
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "font-name", f"{fam} {pt}"], timeout=5)
except (OSError, subprocess.SubprocessError):
    pass

# GTK 3 / 4: settings.ini, where it names a font
for ini in (f"{HOME}/.config/gtk-3.0/settings.ini", f"{HOME}/.config/gtk-4.0/settings.ini"):
    try:
        s = open(ini).read()
    except OSError:
        continue
    n = re.sub(r"^(gtk-font-name\s*=\s*.*?)\s+\d+(\.\d+)?\s*$", lambda m: f"{m.group(1)} {pt}", s, flags=re.M)
    if n != s:
        open(ini, "w").write(n)

# Qt: qt6ct's general font ("Family,size,...")
qt = f"{HOME}/.config/qt6ct/qt6ct.conf"
try:
    s = open(qt).read()
    n = re.sub(r'^(general=")([^,]*),(\d+(\.\d+)?)', lambda m: f"{m.group(1)}{m.group(2)},{pt}", s, flags=re.M)
    if n != s:
        open(qt, "w").write(n)
except OSError:
    pass
print(pt)
