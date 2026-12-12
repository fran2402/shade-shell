#!/bin/sh
# Pending updates for the bar (checkupdates: no root, its own db copy), and the AUR's through
# paru / yay when Settings → Updates includes it. BarData.qml runs it every updates.every s.
# Prints {"text": count, "tooltip": …}; nothing to update -> empty text (the bar hides it).
# A notification when there are more than last time, if Settings → Updates asks for one.
cfg=$HOME/.config/shade/settings.json
last=${XDG_RUNTIME_DIR:-/tmp}/shade-updates-count
read -r aur notify <<EOF
$(python3 -c 'import json, sys
try: s = json.load(open(sys.argv[1]))
except Exception: s = {}
print(1 if s.get("updates.aur", True) else 0, 1 if s.get("updates.notify", True) else 0)' "$cfg" 2>/dev/null || echo "1 1")
EOF
list=$(checkupdates 2>/dev/null)
if [ "$aur" = 1 ]; then
    helper=$(command -v paru || command -v yay)
    [ -n "$helper" ] && list=$(printf '%s\n%s' "$list" "$("$helper" -Qua 2>/dev/null | sed 's/$/ (AUR)/')")
fi
list=$(printf '%s\n' "$list" | grep .)
n=$(printf '%s' "$list" | grep -c .)
prev=$(cat "$last" 2>/dev/null || echo 0)
echo "$n" > "$last"
if [ "$notify" = 1 ] && [ "$n" -gt "$prev" ]; then
    notify-send -a Updates "$n updates" "$(printf '%s\n' "$list" | head -5)" 2>/dev/null &
fi
if [ "$n" -eq 0 ]; then echo '{"text": ""}'; exit 0; fi
tip=$(printf '%s\n' "$list" | head -20 | sed 's/"/\\"/g' | awk 'BEGIN{ORS="\\n"} {print}')
[ "$n" -gt 20 ] && tip="${tip}… and $((n - 20)) more"
printf '{"text": "%s", "tooltip": "%s updates\\n%s", "class": "pending"}\n' "$n" "$n" "$tip"
