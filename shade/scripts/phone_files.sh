#!/bin/sh
# Open the phone's files (KDE Connect's sftp mount) in elio — the phone popover's files button.
#   phone_files.sh DEVICE_ID
# The mount goes stale when the phone sleeps or the connection drops (every access then fails with
# "Input/output error", and elio would quit at once): test it, and mount it again when it is dead.
id="$1"
[ -n "$id" ] || exit 1

mounted() { kdeconnect-cli -d "$id" --get-mount-point 2>/dev/null; }
readable() { [ -n "$1" ] && timeout 3 ls "$1" >/dev/null 2>&1; }

kdeconnect-cli -d "$id" --mount >/dev/null 2>&1
p=$(mounted)
if ! readable "$p"; then
    [ -n "$p" ] && { fusermount3 -u -z "$p" 2>/dev/null || fusermount -u -z "$p" 2>/dev/null; }
    kdeconnect-cli -d "$id" --mount >/dev/null 2>&1
    i=0
    while [ $i -lt 10 ]; do
        p=$(mounted)
        readable "$p" && break
        i=$((i + 1)); sleep 0.5
    done
fi
if ! readable "$p"; then
    notify-send -a shade "Phone files" "Couldn't reach the phone's files (is KDE Connect connected?)"
    exit 1
fi
# straight into internal storage
[ -d "$p/storage/emulated/0" ] && p="$p/storage/emulated/0"
exec kitty -e elio "$p"
