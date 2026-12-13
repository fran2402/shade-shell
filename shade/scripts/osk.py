#!/usr/bin/env python3
"""Key injection for the on-screen keyboard (Osk.qml), stdlib only.

Creates a uinput keyboard ("shade-osk"; /dev/uinput is the seat user's through logind's uaccess ACL),
so the compositor sees a real keyboard with the configured layout (us): modifiers, Super binds and
Ctrl shortcuts behave exactly like the hardware ones. One JSON object per stdin line:

    {"key": "c", "mods": ["ctrl"]}      a character (US layout; capitals and symbols add Shift)
    {"key": "F5"} / {"key": "Left"}     a named key, see NAMED
    {"key": "é"}                        anything the US layout can't type goes through wtype (no mods)

Runs until stdin closes (the keyboard's Process stops), then destroys the device.
"""
import fcntl, json, os, struct, subprocess, sys, time

UI_SET_EVBIT, UI_SET_KEYBIT = 0x40045564, 0x40045565
UI_DEV_CREATE, UI_DEV_DESTROY = 0x5501, 0x5502
EV_SYN, EV_KEY, BUS_VIRTUAL = 0, 1, 0x06

MODS = {"ctrl": 29, "shift": 42, "alt": 56, "super": 125, "altgr": 100}
NAMED = {
    "Esc": 1, "BackSpace": 14, "Tab": 15, "Enter": 28, "Space": 57, "Delete": 111, "Insert": 110,
    "Home": 102, "End": 107, "PgUp": 104, "PgDn": 109, "Up": 103, "Down": 108, "Left": 105, "Right": 106,
    "Print": 99, "Menu": 127,
    **{f"F{i}": 58 + i for i in range(1, 11)}, "F11": 87, "F12": 88,
}
# US layout: unshifted and shifted characters per evdev code
ROWS = [
    (2, "1234567890-=", "!@#$%^&*()_+"),
    (16, "qwertyuiop[]", "QWERTYUIOP{}"),
    (30, "asdfghjkl;'`", 'ASDFGHJKL:"~'),
    (43, "\\zxcvbnm,./", "|ZXCVBNM<>?"),
]
CHARS = {" ": (57, False), "\n": (28, False), "\t": (15, False)}
for start, lo, hi in ROWS:
    for i, (a, b) in enumerate(zip(lo, hi)):
        CHARS[a] = (start + i, False)
        CHARS[b] = (start + i, True)


def main():
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    for code in set(MODS.values()) | set(NAMED.values()) | {c for c, _ in CHARS.values()}:
        fcntl.ioctl(fd, UI_SET_KEYBIT, code)
    # legacy uinput_user_dev: name[80], input_id, ff_effects_max, abs{max,min,fuzz,flat}[64]
    os.write(fd, struct.pack("80sHHHHI", b"shade-osk", BUS_VIRTUAL, 0x5348, 0x4f53, 1, 0) + bytes(4 * 256))
    fcntl.ioctl(fd, UI_DEV_CREATE)

    def emit(code, value):
        t = time.time()
        sec, usec = int(t), int((t % 1) * 1e6)
        os.write(fd, struct.pack("llHHi", sec, usec, EV_KEY, code, value)
                 + struct.pack("llHHi", sec, usec, EV_SYN, 0, 0))

    def tap(code, mods):
        for m in mods: emit(m, 1)
        emit(code, 1); emit(code, 0)
        for m in reversed(mods): emit(m, 0)

    try:
        for line in sys.stdin:
            try:
                msg = json.loads(line)
                key = msg.get("key", "")
                mods = [MODS[m] for m in msg.get("mods", []) if m in MODS]
                if key in NAMED:
                    tap(NAMED[key], mods)
                elif key in CHARS:
                    code, shift = CHARS[key]
                    tap(code, mods + ([MODS["shift"]] if shift and MODS["shift"] not in mods else []))
                elif key:
                    subprocess.Popen(["wtype", "--", key])
            except (ValueError, KeyError, OSError) as e:
                print("osk:", e, file=sys.stderr, flush=True)
    finally:
        fcntl.ioctl(fd, UI_DEV_DESTROY)
        os.close(fd)


if __name__ == "__main__":
    main()
