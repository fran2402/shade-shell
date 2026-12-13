import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// A terminal app as a popup that grows out of the wallpaper frame (EdgePopup), like the phone's
// screen: the real window (kitty) sits behind a see-through, click-through hole in the popup and
// takes the keyboard. Closing never ends it: scripts/termpop.sh parks the window on a hidden
// special workspace and brings it back on the next open, so the session is as it was left. It is
// started detached, so it also outlives shade reloads. Exiting it (the shell, or Claude Code)
// closes the popup; the next open starts a new one.
//   SUPER+L  quake terminal, from the top edge       qs -c shade ipc call quake toggle
//   SUPER+S  Claude Code, from the right edge        qs -c shade ipc call claude toggle
EdgePopup {
    id: tp

    required property var shell
    required property string cls            // the window's class (kitty --class), also the IPC target
    required property var command           // what starts it when there is none
    readonly property string script: Quickshell.shellDir + "/scripts/termpop.sh"

    screen: shell.focusedScreen()
    namespace: "shade-" + cls
    exclusiveFocus: false                    // the keyboard belongs to the window in the hole
    grabFocus: false                         // a terminal stays until its key closes it
    pad: Glass.s2
    bodyLength: spanHi - spanLo - 2 * fillet  // the whole edge, corner to corner
    along: (spanLo + spanHi) / 2

    cutout: hole
    cutoutRadius: Glass.rControl
    cutoutOpen: placed !== ""                 // see-through once the window sits in the hole
    property string placed: ""                // where it was put: x,y,w,h,workspace

    property bool prewarm: false              // start it hidden with shade, so the first open is instant
    Component.onCompleted: if (prewarm) Quickshell.execDetached([script, "launch", cls, "--"].concat(command))

    function toggle() { open = !open; }

    Item { id: hole; anchors.fill: parent }
    GText {
        anchors.centerIn: parent
        visible: tp.placed === ""
        text: "starting…"
        color: Glass.tick
        font.pixelSize: Glass.fsSmall
    }

    // put the window in the hole once it is fully out, and again if the hole or the workspace moves
    Process {
        id: shower
        property string want: ""
        onExited: code => {
            if (!tp.open) tp.hide();                    // closed meanwhile: park it again
            else if (code === 0) tp.placed = want;
        }
    }
    Process { id: hider }
    function hide() {
        hider.command = [script, "hide", cls];
        hider.running = true;
    }
    function place() {
        const r = cutoutScreen;
        if (!open || reveal < 1 || cutoutRect.width <= 0 || shower.running) return;
        const ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : "";
        const key = [r.x, r.y, r.width, r.height, ws].join(",");
        if (key === placed) return;
        shower.want = key;
        shower.command = [script, "show", cls, String(r.x), String(r.y), String(r.width), String(r.height), "--"].concat(command);
        shower.running = true;
    }
    Timer { interval: 150; repeat: true; triggeredOnStart: true; running: tp.open && tp.reveal >= 1; onTriggered: tp.place() }
    onOpenChanged: if (!open) { placed = ""; hide(); }

    // exited (the shell's `exit`, Claude Code's /exit): close the popup rather than show a hole
    Process {
        id: alive
        onExited: code => { if (code !== 0 && tp.open && tp.placed !== "") tp.open = false; }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "closewindow" && tp.open && tp.placed !== "" && !alive.running) {
                alive.command = ["sh", "-c", 'hyprctl clients -j | jq -e --arg c "$1" \'any(.[]; .class == $c)\' >/dev/null', "_", tp.cls];
                alive.running = true;
            }
        }
    }

    IpcHandler {
        target: tp.cls.replace(/^shade-/, "")
        function toggle(): void { tp.toggle(); }
        function show(): void { tp.open = true; }
        function hide(): void { tp.open = false; }
    }
}
