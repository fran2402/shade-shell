#!/usr/bin/env python3
"""Swipes in from the edges of a touchpad, or of a tablet's touchscreen, one finger, open the
shade's panels from the edge they grow out of:
    from the bottom edge           spotlight search      (qs ipc call search show)
    from the bottom-left corner    the music player      (pop open music)
    from the right edge, top half  Claude Code           (claude show)
    from the right edge, low half  the phone             (pop open phone)
The window gestures (hold to move, double tap a corner) are Hyprland's: ~/.config/hypr/gestures.lua.

Reads every touchpad's and touchscreen's raw events (it doesn't grab them: the pointer still
moves, the touch still reaches the app). That needs read access to their /dev/input nodes, which
the seat user gets from the udev rule beside this script (70-shade-touch.rules, uaccess; install
it with install-gestures.sh). Without it this exits with 2; shell.qml tries again every 30 s.
A touchscreen's edges are its raw axes: on a screen rotated by Hyprland they turn with it.
Started by shell.qml; a lock keeps it to one copy.
"""
import fcntl, glob, os, select, struct, subprocess, sys

EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SYN_REPORT = 0
ABS_X, ABS_Y = 0x00, 0x01
ABS_MT_SLOT, ABS_MT_TRACKING_ID = 0x2f, 0x39
BTN_TOUCH = 0x14a
FINGERS = {0x145: 1, 0x14d: 2, 0x14e: 3, 0x14f: 4, 0x148: 5}   # BTN_TOOL_FINGER … QUINTTAP
EVENT = struct.Struct("llHHi")

EDGE = 0.07          # a swipe starts this close to an edge (fraction of the pad or screen)
CORNER = 0.16        # the bottom-left corner: this far along both edges
TRAVEL = 0.16        # and goes this far inwards
WITHIN = 0.8         # seconds

QS = ["qs", "-c", "shade", "ipc", "call"]


def where(nx, ny):
    """The edge a touch starting at (nx, ny) (0..1, y down) comes in from, if any."""
    if nx < CORNER and ny > 1 - CORNER and (nx < EDGE or ny > 1 - EDGE):
        return "corner"
    if ny > 1 - EDGE:
        return "bottom"
    if nx > 1 - EDGE:
        return "right-top" if ny < 0.5 else "right-low"
    return None


def swiped(edge, sx, sy, nx, ny):
    """Whether moving from (sx, sy) to (nx, ny) is the swipe in from that edge."""
    up, left = sy - ny, sx - nx
    if edge == "bottom":
        return up >= TRAVEL and up > 1.5 * abs(left)
    if edge == "corner":
        return max(up, -left) >= TRAVEL * 0.8
    if edge in ("right-top", "right-low"):
        return left >= TRAVEL and left > 1.5 * abs(up)
    return False


def act(edge):
    if edge == "bottom":
        cmd = QS + ["search", "show"]
    elif edge == "corner":
        cmd = QS + ["pop", "open", "music"]
    elif edge == "right-low":
        cmd = QS + ["pop", "open", "phone"]
    elif edge == "right-top":
        cmd = QS + ["claude", "show"]
    else:
        return
    subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class Tracker:
    """One finger's touch, frame by frame: fires an edge's action once when its swipe is made."""
    def __init__(self, fire):
        self.fire = fire
        self.down = False
        self.edge = None

    def frame(self, t, touching, fingers, nx, ny):
        if touching and not self.down:
            self.down, self.t0, self.sx, self.sy = True, t, nx, ny
            self.edge = where(nx, ny) if fingers <= 1 else None
        elif not touching:
            self.down, self.edge = False, None
            return
        if self.edge and (fingers > 1 or t - self.t0 > WITHIN):
            self.edge = None
        if self.edge and swiped(self.edge, self.sx, self.sy, nx, ny):
            self.fire(self.edge)
            self.edge = None


def touch_devices():
    """The touchpads' and touchscreens' event nodes (udev's classification)."""
    found = []
    for node in sorted(glob.glob("/dev/input/event*")):
        try:
            with open("/run/udev/data/c13:%d" % os.minor(os.stat(node).st_rdev)) as f:
                props = f.read()
        except OSError:
            continue
        if "E:ID_INPUT_TOUCHPAD=1" in props or "E:ID_INPUT_TOUCHSCREEN=1" in props:
            found.append(node)
    return found


def absinfo(fd, code):
    buf = fcntl.ioctl(fd, 0x80184540 + code, bytes(24))   # EVIOCGABS(code)
    _, lo, hi, _, _, _ = struct.unpack("iiiiii", buf)
    return lo, max(hi, lo + 1)


class Device:
    """One touch device's state, a frame at a time, into its own Tracker."""
    def __init__(self, fd):
        self.fd = fd
        (self.x0, self.x1), (self.y0, self.y1) = absinfo(fd, ABS_X), absinfo(fd, ABS_Y)
        self.x, self.y = self.x0, self.y0
        self.touching = False
        self.tool = 0                # fingers by BTN_TOOL_* (touchpads)
        self.slot, self.slots = 0, {}  # fingers by multitouch slots (touchscreens report no tools)
        self.tracker = Tracker(act)

    def read(self):
        data = os.read(self.fd, EVENT.size * 64)
        for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
            sec, usec, typ, code, val = EVENT.unpack_from(data, i)
            if typ == EV_ABS:
                if code == ABS_X: self.x = val
                elif code == ABS_Y: self.y = val
                elif code == ABS_MT_SLOT: self.slot = val
                elif code == ABS_MT_TRACKING_ID:
                    if val < 0: self.slots.pop(self.slot, None)
                    else: self.slots[self.slot] = val
            elif typ == EV_KEY and code == BTN_TOUCH:
                self.touching = val != 0
            elif typ == EV_KEY and code in FINGERS:
                if val: self.tool = FINGERS[code]
                elif self.tool == FINGERS[code]: self.tool = 0
            elif typ == EV_SYN and code == SYN_REPORT:
                self.tracker.frame(sec + usec / 1e6, self.touching, max(self.tool, len(self.slots)),
                                   (self.x - self.x0) / (self.x1 - self.x0), (self.y - self.y0) / (self.y1 - self.y0))


def main():
    run = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "shade")
    os.makedirs(run, exist_ok=True)
    lock = open(os.path.join(run, "gestures.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0
    nodes = touch_devices()
    if not nodes:
        print("gestures: no touchpad or touchscreen", file=sys.stderr)
        return 2
    devices = {}
    for node in nodes:
        try:
            fd = os.open(node, os.O_RDONLY)
            devices[fd] = Device(fd)
        except PermissionError:
            print("gestures: can't read %s; run scripts/install-gestures.sh" % node, file=sys.stderr)
        except OSError:
            pass
    if not devices:
        return 2
    while True:
        ready, _, _ = select.select(list(devices), [], [])
        for fd in ready:
            try:
                devices[fd].read()
            except OSError:          # unplugged: carry on with the rest, or start over
                os.close(fd)
                del devices[fd]
                if not devices:
                    return 1


if __name__ == "__main__":
    sys.exit(main())
