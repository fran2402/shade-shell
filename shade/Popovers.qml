import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Bar popovers (designs K, L, M, N), opened by clicking modules on the bar (Bar.qml).
//
// A bar module that opens a panel registers itself here as that panel's spot on its screen
// (spot()); the panel grows out of the frame next to it. Clicking the same module again,
// clicking outside or Esc closes the panel.
//
//   qs -c shade ipc call pop open battery   open one directly (battery|wifi|sound|workspaces|usage|calendar|music|phone)
//   qs -c shade ipc call pop toggle music   open, or close if open (keybinds)
//
// The "calendar" panel (the clock) is the shade itself.
Scope {
    id: eng            // not "pop": panels take a property named pop, and `pop: pop` inside a Component resolves to that (empty) property

    required property var shell
    readonly property string dir: shell.dir
    readonly property string home: Quickshell.env("HOME") || ""
    // the wallpaper (from the wall config), for drawing blur behind see-through windows
    readonly property string wallUrl: WallFrame.wallUrl
    readonly property var mons: WallFrame.mons

    property string current: ""       // open panel
    property bool pinned: false       // open: stays until click outside / esc
    property string justClosed: ""    // closed by the press that is now arriving as a click
    property real closedAt: 0
    property var screen: null
    property real anchorAlong: 0      // the opening module's centre along its frame edge, for placing the panel
    readonly property var names: ["battery", "wifi", "sound", "workspaces", "usage", "calendar", "music", "phone"]

    // bar modules that open a panel: "name screen" -> the module (a BarItem: screen, along())
    property var spots: ({})
    function spot(name, item) { spots[name + " " + item.screen.name] = item; }
    function unspot(name, item) {
        const k = name + " " + (item.screen ? item.screen.name : "");
        if (spots[k] === item) delete spots[k];
    }
    function focusedScreen() { return shell.focusedScreen(); }

    function close() {
        if (current === "calendar" && shell.open) shell.setOpen(false);
        if (current) { justClosed = current; closedAt = Date.now(); }
        current = ""; pinned = false;
    }
    function pin() { pinned = true; }
    // while a screenshot area is being picked (trim_screenshot.sh, Shot.qml), the bar opens nothing
    property bool suspended: false
    Timer { id: unsuspend; interval: 60000; onTriggered: eng.suspended = false }    // never stuck
    // a click on a bar module (`from`), or a keybind / ipc (no module: the one on the focused screen)
    function toggle(name, from) {
        if (suspended) return;
        if (name === current) { close(); return; }
        // the focus grab already closed this panel on the same press: don't reopen it
        if (name === justClosed && Date.now() - closedAt < 400) return;
        open(name, from);
        if (current === name) pin();
    }
    function run(cmd) { Quickshell.execDetached(cmd); }
    // Hyprland dispatch that works with both config styles: each entry is tried in order
    // until hyprctl answers "ok". Lua configs (0.55+) need hl.dsp.* expressions; the
    // classic "workspace 3" strings are the fallback for hyprlang configs.
    function dispatch(cmds) {
        Quickshell.execDetached(["sh", "-c",
            'for c in "$@"; do [ "$(hyprctl dispatch "$c" 2>/dev/null)" = ok ] && exit 0; done; exit 1', "_"].concat(cmds));
    }
    function launch(cmd) { Quickshell.execDetached(cmd); close(); }
    function open(name, from) {
        if (names.indexOf(name) < 0) return;
        if (shell.open && current !== "calendar") return;      // shade opened from the keyboard: leave it be
        if (name === "calendar") {
            current = "calendar";
            pinned = false;
            if (!shell.open) shell.setOpen(true);
            return;
        }
        if (current === "calendar" && shell.open) shell.setOpen(false);
        const s = from || spots[name + " " + (focusedScreen() ? focusedScreen().name : "")];
        screen = s ? s.screen : focusedScreen();
        anchorAlong = s ? s.along() : WallFrame.bandsFor(screen).W / 2;
        pinned = false;
        current = name;
    }

    // ---- open / close ----
    Connections {
        target: eng.shell
        function onOpenChanged() {
            if (eng.shell.open && eng.current !== "calendar" && eng.current !== "") { eng.current = ""; eng.pinned = false; }
            if (!eng.shell.open) {      // closed by esc / click outside (maybe a click on the clock itself)
                eng.justClosed = "calendar"; eng.closedAt = Date.now();
                if (eng.current === "calendar") { eng.current = ""; eng.pinned = false; }
            }
        }
    }

    // battery history keeps filling while nothing is open
    Process { id: batLog; command: ["python3", eng.dir + "/scripts/battery.py", "--log"] }
    Timer {
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!batLog.running) batLog.running = true
    }

    IpcHandler {
        target: "pop"
        function show(name: string): void { eng.open(name); eng.pin(); }
        function open(name: string): void { show(name); }    // `qs ipc call pop show x` clashes with `qs ipc show`
        function toggle(name: string): void { eng.toggle(name, null); }
        function hide(): void { eng.close(); }
        function suspend(): void { eng.close(); eng.suspended = true; unsuspend.restart(); }
        function resume(): void { eng.suspended = false; unsuspend.stop(); }
    }

    // ---- the panels ----
    PopWindow {
        pop: eng
        name: "battery"
        edge: "top"
        along: eng.anchorAlong
        content: Component { PopBattery { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "wifi"
        edge: "top"
        along: eng.anchorAlong
        content: Component { PopWifi { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "sound"
        edge: "top"
        along: eng.anchorAlong
        content: Component { PopSound { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "usage"
        edge: "bottom-right"            // in the frame's corner, out of both the bottom bar and the right edge
        content: Component { PopUsage { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "phone"
        edge: "right"                   // out of the right frame edge, centred (SUPER+W)
        along: WallFrame.bandsFor(eng.screen).H / 2
        content: Component { PopPhone { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "music"
        edge: "bottom-left"             // in the frame's corner, over the bottom bar's player
        content: Component { PopMusic { pop: eng } }
    }
    PopWindow {
        pop: eng
        name: "workspaces"
        edge: "top-left"                // in the frame's corner, out of both the top and the left bar
        content: Component { PopWorkspaces { pop: eng } }
    }
}
