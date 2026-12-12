import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Workspace switcher, like Cmd+Tab for workspaces. Hold SUPER and press Tab: it opens on the
// current workspace, every further Tab moves on (Shift+Tab back); letting go of SUPER goes there.
// Enter / a click also go, Esc stays put. Live previews (WsMap), data from workspaces.py.
//   hyprland.lua: SUPER+Tab → `qs -c shade ipc call workspaces next`, SUPER+SHIFT+Tab → prev
Scope {
    id: sw
    required property var shell
    property bool open: false
    property int sel: 0                 // index into `list`
    property var d: ({ workspaces: [], monitors: {} })
    property bool loading: false        // opened, waiting for the first data
    property int pending: 0             // Tabs pressed after opening, before that data arrived

    readonly property var list: (d.workspaces || []).slice().sort((a, b) => a.id - b.id)
    readonly property int activeIdx: Math.max(0, list.findIndex(w => w.id === d.active))
    // the wallpaper behind the previews: Popovers watches wall/config.json, so a new one shows up here too
    readonly property string wallUrl: sw.shell.popovers.wallUrl

    function step(n) {
        if (!open) {                    // the first press opens on the current workspace
            open = true;
            loading = true;
            pending = 0;
            sel = activeIdx;
            proc.running = true;        // fresh windows / geometry
            return;
        }
        if (loading) { pending += n; return; }
        if (list.length) sel = (sel + n + list.length) % list.length;
    }
    function commit() {
        if (!open) return;
        const w = list[sel];
        open = false;
        if (w && w.id !== d.active)
            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + w.id + " })"]);
    }
    function cancel() { open = false; }

    Process {
        id: proc
        command: ["python3", sw.shell.dir + "/scripts/workspaces.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { sw.d = JSON.parse(text); } catch (e) { return; }
                if (sw.loading) {
                    const n = sw.list.length;
                    sw.sel = n ? ((sw.activeIdx + sw.pending) % n + n) % n : 0;
                    sw.loading = false;
                    sw.pending = 0;
                }
            }
        }
    }

    IpcHandler {
        target: "workspaces"
        function next(): void { sw.step(1); }
        function prev(): void { sw.step(-1); }
        function commit(): void { sw.commit(); }
        function cancel(): void { sw.cancel(); }
    }

    PanelWindow {
        id: win
        visible: sw.open                         // Hyprland fades it in / out (blur included)
        screen: sw.shell.focusedScreen()
        implicitWidth: Math.min((screen ? screen.width : 1920) - 80, box.implicitWidth)
        implicitHeight: box.implicitHeight
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "shade-switcher"     // blurred by the ^shade layer rule
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: sw.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None   // so we see SUPER let go
        onVisibleChanged: if (visible) keys.forceActiveFocus()

        UiPanel {
            id: box
            anchors.fill: parent
            implicitWidth: row.implicitWidth + 40
            implicitHeight: row.implicitHeight + 40

            Item {
                id: keys
                focus: true
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab) sw.step(1);
                    else if (event.key === Qt.Key_Backtab) sw.step(-1);
                    else if (event.key === Qt.Key_Right) sw.step(1);
                    else if (event.key === Qt.Key_Left) sw.step(-1);
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) sw.commit();
                    else if (event.key === Qt.Key_Escape) sw.cancel();
                    else return;
                    event.accepted = true;
                }
                Keys.onReleased: event => {
                    if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta
                        || !(event.modifiers & Qt.MetaModifier)) {
                        sw.commit();
                        event.accepted = true;
                    }
                }
            }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 14
                Repeater {
                    model: sw.list
                    Rectangle {
                        id: card
                        required property var modelData
                        required property int index
                        readonly property bool on: index === sw.sel
                        readonly property var m: (sw.d.monitors || {})[modelData.monitor] || { lw: 1920, lh: 1080 }
                        width: 240
                        height: 240 * m.lh / m.lw + 34
                        radius: Glass.rControl
                        // design v2 + wallpaper colours: selected = soft primary with the selection outline
                        color: on ? Glass.soft(Pal.primary, 0.16) : cardArea.containsMouse ? Glass.hoverBg : Glass.rowBg
                        border.width: on ? Glass.selOutline : 0
                        border.color: Pal.primary
                        UiReveal {}
                        WsMap {
                            x: 6; y: 6
                            width: parent.width - 12
                            height: parent.height - 40
                            ws: card.modelData
                            mon: card.m
                            wallUrl: sw.wallUrl
                            captures: sw.open
                            live: sw.open
                            blurMax: 16
                        }
                        RowLayout {
                            x: 10
                            width: parent.width - 20
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            spacing: 6
                            GText { text: card.modelData.name || card.modelData.id; color: card.on ? Pal.primary : Glass.textBody; font.weight: card.on ? Font.ExtraBold : Font.DemiBold }
                            Rectangle { visible: card.modelData.id === sw.d.active; width: 6; height: 6; radius: 3; color: Pal.secondary }
                            Item { Layout.fillWidth: true }
                            GText {
                                text: card.modelData.windows.length ? card.modelData.windows.length + (card.modelData.windows.length === 1 ? " window" : " windows") : "empty"
                                color: Glass.textFaint
                                font.pixelSize: Glass.fs(11)
                            }
                        }
                        MouseArea {
                            id: cardArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { sw.sel = card.index; sw.commit(); }
                        }
                    }
                }
            }
        }
    }

    HyprlandFocusGrab {
        active: sw.open
        windows: [win]
        onCleared: sw.cancel()
    }
}
