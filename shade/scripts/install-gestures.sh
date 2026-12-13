#!/bin/sh
# Turns on shade's gestures (run as yourself; asks for sudo once). `--remove` turns them off.
#   swipes in from the edges of a touchpad or a tablet's touchscreen (scripts/gestures.py, started
#   by the shell): it needs read access to those devices, from a udev rule (70-shade-touch.rules)
#   window gestures, hold to move, double tap a top corner to close / fullscreen (hypr/gestures.lua):
#   linked into ~/.config/hypr and loaded from hyprland.lua (Hyprland's Lua config)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
shade=$(dirname "$here")
hypr=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
rule=/etc/udev/rules.d/70-shade-touch.rules
line='dofile(os.getenv("HOME") .. "/.config/hypr/gestures.lua")'

if [ "${1:-}" = "--remove" ]; then
    sudo rm -f "$rule"
    sudo udevadm control --reload
    sudo udevadm trigger --subsystem-match=input --action=change
    if [ -f "$hypr/hyprland.lua" ]; then
        grep -vF "$line" "$hypr/hyprland.lua" > "$hypr/hyprland.lua.tmp" && mv "$hypr/hyprland.lua.tmp" "$hypr/hyprland.lua"
    fi
    rm -f "$hypr/gestures.lua"
    echo "gestures off (the swipe helper stops on its next restart of the shell)"
    exit 0
fi

# the edge swipes: read access to touchpads and touchscreens for the seat user
sudo install -m644 "$here/70-shade-touch.rules" "$rule"
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=input --action=change
echo "edge swipes: on (the shell picks them up within 30 s)"

# the window gestures, for a Hyprland Lua config
if [ -f "$hypr/hyprland.lua" ]; then
    ln -sf "$shade/hypr/gestures.lua" "$hypr/gestures.lua"
    if ! grep -qF "$line" "$hypr/hyprland.lua"; then
        cp "$hypr/hyprland.lua" "$hypr/hyprland.lua.before-gestures"
        printf '\n-- shade window gestures: hold to move, double tap a top corner to close / fullscreen\n%s\n' "$line" >> "$hypr/hyprland.lua"
    fi
    echo "window gestures: on ($hypr/gestures.lua)"
else
    echo "window gestures: skipped (no $hypr/hyprland.lua; they need Hyprland's Lua config)"
fi
