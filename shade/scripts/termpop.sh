#!/bin/bash
# The real windows behind TermPopup.qml's hole (the quake terminal, Claude Code). They are never
# closed by the popup: hiding parks them on a special workspace that is never shown, so the shell,
# its scrollback and whatever runs in it are there again on the next show. Launched detached
# (setsid), so they also outlive shade reloads; a window that was exited is simply started again.
#
#   termpop.sh show CLASS X Y W H -- CMD…   start CMD if no CLASS window exists, then put it on the
#                                           active workspace at X Y (global px), W×H, and focus it
#   termpop.sh hide CLASS                   park it on special:shade-term (no-op if there is none)
#   termpop.sh launch CLASS -- CMD…         start it parked, if not running (prewarm at login)
# hyprland.lua's "shade-term" rule floats them, unstyled, and opens new ones on special:shade-term.
# Glass: on show, kitty's background image becomes the part of the frame's frosted wallpaper
# (~/.cache/bootsplash/bg.png, what the band and the popup body draw) under the window, so the
# terminal shows the shell's glass instead of Hyprland's blur of whatever is behind it.
set -u
PARK="special:shade-term"
act="$1" cls="$2"; shift 2
win="class:^${cls}\$"

exists() { hyprctl clients -j | jq -e --arg c "$cls" 'any(.[]; .class == $c)' >/dev/null; }
dsp() { hyprctl dispatch "$1" >/dev/null; }

start() {   # start() CMD… : launch detached, wait (≤ 5 s) for its window
    exists && return 0
    setsid -f "$@" >/dev/null 2>&1
    for _ in $(seq 100); do exists && return 0; sleep 0.05; done
    return 1
}

frost() {   # frost X Y W H: the frosted wallpaper under that rect as the window's background
    local pid
    pid=$(hyprctl clients -j | jq -r --arg c "$cls" 'first(.[] | select(.class == $c) | .pid) // empty')
    [ -n "$pid" ] || return 0
    local mon img
    mon=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | "\(.x) \(.y) \(.width) \(.height) \(.scale)"')
    # shellcheck disable=SC2086  # $mon: five numbers
    img=$(python3 -I - "$cls" "$@" $mon <<'PY'
import json, os, sys
from PIL import Image
cls, (x, y, w, h, mx, my, mw, mh, sc) = sys.argv[1], map(float, sys.argv[2:11])
home = os.path.expanduser("~")
bg, key = home + "/.cache/bootsplash/bg.png", home + "/.cache/bootsplash/key"
out = home + "/.cache/shade/term-bg/" + cls + ".png"
try:   # only the frost of the current wallpaper, at this monitor's resolution (as WallFrame.frostUrl)
    k = open(key).read().split(" ")
    want = os.path.expanduser(json.load(open(home + "/.config/quickshell/wall/config.json"))["image"])
    if " ".join(k[4:]).strip() != want or k[1] != "%dx%d" % (mw, mh):
        sys.exit()
    box = tuple(round(v * sc) for v in (x - mx, y - my, x - mx + w, y - my + h))
    tag = "%s %d" % (box, os.stat(bg).st_mtime_ns)
    if not (os.path.exists(out) and os.path.exists(out + ".tag") and open(out + ".tag").read() == tag):
        os.makedirs(os.path.dirname(out), exist_ok=True)
        Image.open(bg).crop(box).save(out)
        open(out + ".tag", "w").write(tag)
    print(out)
except Exception:
    pass
PY
    )
    kitty @ --to "unix:@fran-kitty-$pid" set-background-image --layout clamped "${img:-none}" >/dev/null 2>&1
}

case "$act" in
show)
    x=$1 y=$2 w=$3 h=$4; shift 4; [ "${1:-}" = "--" ] && shift
    start "$@" || exit 1
    ws=$(hyprctl activeworkspace -j | jq -r .id)
    dsp "hl.dsp.window.move({ workspace = \"$ws\", follow = false, window = \"$win\" })"
    dsp "hl.dsp.window.resize({ x = $w, y = $h, window = \"$win\" })"
    dsp "hl.dsp.window.move({ x = $x, y = $y, window = \"$win\" })"
    frost "$x" "$y" "$w" "$h"
    dsp "hl.dsp.focus({ window = \"$win\" })"
    ;;
hide)
    exists && dsp "hl.dsp.window.move({ workspace = \"$PARK\", follow = false, window = \"$win\" })"
    ;;
launch)
    [ "${1:-}" = "--" ] && shift
    start "$@"
    ;;
esac
