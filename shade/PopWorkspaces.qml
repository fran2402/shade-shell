import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Workspaces popover (design v2; identity: orange). Every workspace is drawn like the real screen: the
// wallpaper, and each window at its real position as a live capture over a blurred,
// darkened slice of the wallpaper (what Hyprland's blur shows behind see-through
// windows like kitty). Captures stream only while the panel is open.
// Fixed size: the selected workspace in the well, one thumbnail row (scrolls sideways past 5),
// window list 4 rows tall.
ColumnLayout {
    id: wsp

    required property var pop
    readonly property bool active: pop.current === "workspaces"
    property var d: ({ workspaces: [], monitors: {} })
    property int sel: -1
    property bool again: false

    readonly property var list: d.workspaces || []
    readonly property var selWs: {
        for (const w of list) if (w.id === sel) return w;
        for (const w of list) if (w.id === d.active) return w;
        return list.length ? list[0] : null;
    }
    readonly property int windowCount: list.reduce((n, w) => n + w.windows.length, 0)
    readonly property int urgentCount: list.filter(w => isUrgent(w)).length
    // existing workspaces + empty slots up to 5 (always one free slot)
    readonly property var slots: {
        const ids = list.map(w => w.id);
        const out = list.map(w => ({ id: w.id, ws: w }));
        const target = Math.max(5, list.length + 1);
        let next = 1;
        while (out.length < target && next < 100) {
            while (ids.indexOf(next) >= 0) next++;
            out.push({ id: next, ws: null });
            ids.push(next);
        }
        return out.sort((a, b) => a.id - b.id);
    }
    readonly property int rowH: 30

    width: 440
    spacing: 12

    function refresh() { if (!proc.running) proc.running = true; else again = true; }
    function mon(w) { return (w && d.monitors && d.monitors[w.monitor]) || { lw: 1920, lh: 1080 }; }
    function norm(a) { return String(a || "").replace(/^0x/, "").toLowerCase(); }
    function toplevel(addr) {               // Hyprland's view (urgent)
        const a = norm(addr), ts = Hyprland.toplevels.values;
        for (let i = 0; i < ts.length; i++) if (norm(ts[i].address) === a) return ts[i];
        return null;
    }
    function captureHandle(addr) {          // the Wayland toplevel to capture
        const a = norm(addr), ts = ToplevelManager.toplevels.values;
        for (let i = 0; i < ts.length; i++) {
            const h = ts[i].HyprlandToplevel;
            if (h && norm(h.address) === a) return ts[i];
        }
        const t = toplevel(addr);
        return t && t.wayland ? t.wayland : null;
    }
    function winUrgent(x) { const t = toplevel(x.address); return !!(t && t.urgent); }
    function isUrgent(w) { return !!w && w.windows.some(x => winUrgent(x)); }
    function go(id) {
        pop.dispatch(["hl.dsp.focus({ workspace = " + id + " })", "workspace " + id]);
        pop.close();
    }
    function sendHere(id) {
        pop.dispatch(["hl.dsp.window.move({ workspace = " + id + " })", "movetoworkspacesilent " + id]);
        refresh();
    }
    function focusWindow(w, wsId) {
        pop.dispatch(['hl.dsp.focus({ window = "address:' + w.address + '" })', "focuswindow address:" + w.address,
                      "hl.dsp.focus({ workspace = " + wsId + " })", "workspace " + wsId]);
        pop.close();
    }
    function initial(c) { return (c || "?").replace(/^org\.[a-z]+\./i, "").charAt(0); }

    Process {
        id: proc
        command: ["python3", wsp.pop.dir + "/scripts/workspaces.py"]
        stdout: StdioCollector {
            id: out
            onStreamFinished: { try { wsp.d = JSON.parse(out.text); } catch (e) {} }
        }
        onExited: if (wsp.again) { wsp.again = false; wsp.refresh(); }
    }
    Timer { id: debounce; interval: 150; onTriggered: wsp.refresh() }
    Connections {
        target: Hyprland
        enabled: wsp.active
        function onRawEvent(event) {
            if (["openwindow", "closewindow", "movewindow", "movewindowv2", "workspace", "workspacev2",
                 "createworkspace", "destroyworkspace", "windowtitle", "windowtitlev2", "urgent"].includes(event.name))
                debounce.restart();
        }
    }
    onActiveChanged: if (active) { sel = -1; refresh(); }

    readonly property var focusedWin: {
        for (const w of list) for (const x of w.windows) if (x.focus === 0) return x;
        return null;
    }

    UiTitle {
        icon: Glass.ic.squaresFour; tint: Pal.workspaces; title: "Workspaces"
        context: wsp.list.length + " in use · " + wsp.windowCount + (wsp.windowCount === 1 ? " window" : " windows")
                 + (wsp.urgentCount > 0 ? " · " + wsp.urgentCount + " urgent" : "")
        UiBadge { visible: !!wsp.d.active; text: String(wsp.d.active || ""); tint: Glass.red }
        GText { visible: !!wsp.focusedWin; text: wsp.focusedWin ? wsp.focusedWin.class : ""; color: Glass.textMuted; font.pixelSize: Glass.fs(12) }
    }

    // ── hero: the selected workspace, drawn like the screen ──
    UiWell {
        id: big
        readonly property bool isActive: !!wsp.selWs && wsp.selWs.id === wsp.d.active
        pad: 6
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 262
            WsMap {
                anchors.fill: parent
                ws: wsp.selWs
                mon: wsp.mon(wsp.selWs)
                wallUrl: wsp.pop.wallUrl
                captures: wsp.active
                live: wsp.active
                blurMax: 48
            }
            UiEmpty {
                visible: !!wsp.selWs && wsp.selWs.windows.length === 0
                anchors.centerIn: parent
                width: parent.width
                icon: Glass.ic.appWindow; text: "empty"
            }
            Row {   // live / go, on the well's top-right corner
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 6
                spacing: 6
                UiBadge { visible: big.isActive; text: "live"; tint: Glass.red; solid: false }
                UiButton { visible: !big.isActive && !!wsp.selWs; size: 24; kind: "primary"; text: "Go"; onClicked: wsp.go(wsp.selWs.id) }
            }
            MouseArea {   // click the preview to switch to it
                anchors.fill: parent
                z: -1
                cursorShape: Qt.PointingHandCursor
                onClicked: if (wsp.selWs) wsp.go(wsp.selWs.id)
            }
        }
    }

    // ── thumbnails: one row, scrolls sideways past 5 ───────
    ListView {
        id: strip
        Layout.fillWidth: true
        Layout.preferredHeight: 52
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        interactive: contentWidth > width
        boundsBehavior: Flickable.StopAtBounds
        model: wsp.slots

        delegate: Rectangle {
            id: th
            required property var modelData
            readonly property bool empty: !modelData.ws
            readonly property bool on: !!wsp.selWs && wsp.selWs.id === modelData.id
            readonly property bool isActive: modelData.id === wsp.d.active
            width: (strip.width - 4 * strip.spacing) / 5
            height: 52
            radius: 4
            color: on ? Glass.selBg : tha.containsMouse ? Glass.hoverBg : Glass.rowBg
            border.width: 1
            border.color: on ? Pal.primary : "transparent"
            UiReveal {}
            clip: true
            Accessible.role: Accessible.Button
            Accessible.name: "Workspace " + modelData.id

            WsMap {
                visible: !th.empty
                anchors.fill: parent
                anchors.margins: 4
                anchors.topMargin: 14
                ws: th.modelData.ws
                mon: wsp.mon(th.modelData.ws)
                wallUrl: wsp.pop.wallUrl
                captures: wsp.active
                live: wsp.active
                blurMax: 12
            }
            GText { font.weight: Font.Bold; x: 5; y: 2; text: th.modelData.id; color: th.isActive ? Glass.red : th.on ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(9) }
            GText { font.weight: Font.DemiBold; visible: th.empty; anchors.centerIn: parent; anchors.verticalCenterOffset: 4; text: "+"; color: Glass.tick; font.pixelSize: Glass.fs(12) }
            Rectangle {
                visible: !th.empty && wsp.isUrgent(th.modelData.ws)
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                width: 6; height: 6; radius: 3
                color: Glass.yellow
            }
            MouseArea {
                id: tha
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse && !th.empty) wsp.sel = th.modelData.id
                onClicked: wsp.go(th.modelData.id)        // click = switch to that workspace
            }
        }
    }

    UiHair {}

    // ── windows on the selected workspace: always 4 rows tall ──
    UiSection { icon: Glass.ic.appWindow; tint: Pal.workspaces; label: "Windows on " + (wsp.selWs ? wsp.selWs.id : "") }
    Flickable {
        id: winList
        Layout.fillWidth: true
        Layout.preferredHeight: 4 * (wsp.rowH + 2)
        contentHeight: rows.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        GText { font.weight: Font.DemiBold;
            visible: !wsp.selWs || wsp.selWs.windows.length === 0
            x: 10; y: 6
            text: "no windows"; color: Glass.textFaint; font.pixelSize: Glass.fs(11)
        }
        ColumnLayout {
            id: rows
            width: winList.width
            spacing: 2
            Repeater {
                model: wsp.selWs ? wsp.selWs.windows : []
                UiRow {
                    id: row
                    required property var modelData
                    readonly property bool focused: modelData.focus === 0
                    implicitHeight: wsp.rowH
                    selected: focused
                    onClicked: wsp.focusWindow(row.modelData, wsp.selWs.id)
                    Rectangle {
                        implicitWidth: 20; implicitHeight: 20; radius: 3
                        color: Glass.appColor(row.modelData.class)
                        GText { anchors.centerIn: parent; text: wsp.initial(row.modelData.class); color: Glass.ink; font.pixelSize: Glass.fs(11) }
                    }
                    GText { font.weight: Font.Bold; Layout.preferredWidth: 80; text: row.modelData.class; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                    GText { Layout.fillWidth: true; text: row.modelData.title; color: Glass.textMuted; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                    UiBadge { visible: wsp.winUrgent(row.modelData); text: "urgent"; tint: Glass.yellow }
                    GText { visible: row.focused; text: "focused"; color: Pal.primary; font.pixelSize: Glass.fs(10) }
                }
            }
        }
    }

    // keys: ←/→ pick · Enter go · m send the focused window here · Esc closes (PopWindow)
    function key(k) {
        const ids = list.map(w => w.id);
        const i = selWs ? ids.indexOf(selWs.id) : -1;
        if (k === Qt.Key_Left && i > 0) { sel = ids[i - 1]; return true; }
        if (k === Qt.Key_Right && i >= 0 && i < ids.length - 1) { sel = ids[i + 1]; return true; }
        if ((k === Qt.Key_Return || k === Qt.Key_Enter) && selWs) { go(selWs.id); return true; }
        if (k === Qt.Key_M && selWs) { sendHere(selWs.id); return true; }
        return false;
    }
}
