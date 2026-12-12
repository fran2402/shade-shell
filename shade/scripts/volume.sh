#!/bin/sh
# volume.sh up|down|mute: the volume keys (hyprland.lua) and scrolling on the bar (shade-bars.py).
# The step and the click come from Settings → Sound (~/.config/shade/settings.json: sound.step,
# sound.volumeFeedback); the shell's OSD shows the change.
set -u
cfg=$HOME/.config/shade/settings.json
read -r step click <<EOF
$(python3 -c 'import json, sys
try: s = json.load(open(sys.argv[1]))
except Exception: s = {}
print(int(s.get("sound.step", 5)), 1 if s.get("sound.volumeFeedback", False) else 0)' "$cfg" 2>/dev/null || echo "5 0")
EOF
case "${1:-}" in
    up)   wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ "${step}%+" ;;
    down) wpctl set-volume @DEFAULT_AUDIO_SINK@ "${step}%-" ;;
    mute) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; click=0 ;;
    *)    echo "usage: volume.sh up|down|mute" >&2; exit 2 ;;
esac
snd=/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga
[ "$click" = 1 ] && [ -f "$snd" ] && pw-play "$snd" >/dev/null 2>&1 &
exit 0
