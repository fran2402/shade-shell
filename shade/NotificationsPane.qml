import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// Notifications grouped by app, newest group first; groups fold open/closed (design v2).
// Click a notification to run its default action (or just dismiss it);
// the × on hover dismisses a single one or a whole group.
ColumnLayout {
    id: np

    required property var shell
    readonly property var list: shell.server.trackedNotifications.values
    readonly property var groups: build(list)
    property var expanded: ({})   // app -> bool (absent = auto: newest group open)

    spacing: 6

    UiSection {
        icon: Glass.ic.bell; tint: Pal.today; label: "Notifications"
        note: np.list.length > 0 ? String(np.list.length) : ""
        Row {
            visible: np.list.length === 0
            spacing: 5
            Ph { anchors.verticalCenter: parent.verticalCenter; icon: Glass.ic.checkCircle; weight: "fill"; size: 12; color: Glass.green }
            GText { anchors.verticalCenter: parent.verticalCenter; text: "all caught up"; color: Glass.green; font.pixelSize: Glass.fs(10) }
        }
        GText { font.weight: Font.Bold;
            visible: np.list.length > 0
            text: "clear"; color: clr.containsMouse ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(10)
            MouseArea { id: clr; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: np.clearAll() }
        }
    }

    function arrived(n) { return np.shell.arrived[n.id] || 0; }

    function build(list) {
        const by = {};
        const order = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const app = n.appName || "unknown";
            // Settings → Notifications → Group by app; off: each one on its own
            const key = Cfg.get("notify.group", true) ? app : app + "\u0000" + n.id;
            if (!by[key]) { by[key] = []; order.push(key); }
            by[key].push(n);
        }
        const gs = order.map(key => {
            const items = by[key].slice().sort((a, b) => arrived(b) - arrived(a));
            return { app: key.split("\u0000")[0], items: items, latest: arrived(items[0]) };
        });
        gs.sort((a, b) => b.latest - a.latest);
        return gs;
    }

    function isOpen(app, index) {
        if (!Cfg.get("notify.group", true)) return true;
        return np.expanded[app] !== undefined ? np.expanded[app] : index === 0;
    }
    function toggle(app, index) {
        const e = Object.assign({}, np.expanded);
        e[app] = !isOpen(app, index);
        np.expanded = e;
    }
    function clearAll() {
        const all = [];
        for (let i = 0; i < list.length; i++) all.push(list[i]);
        all.forEach(n => n.dismiss());
    }
    function activate(n) {
        const acts = n.actions || [];
        for (let i = 0; i < acts.length; i++) {
            if (acts[i].identifier === "default") { acts[i].invoke(); return; }
        }
        n.dismiss();
    }
    function ago(n) {
        const t = arrived(n);
        if (!t) return "";   // kept across a config reload: arrival time unknown
        const s = Math.max(0, (np.shell.now.getTime() - t) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }


    Flickable {
        id: flick
        visible: np.list.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 160)
        contentHeight: groupsCol.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: groupsCol
            width: flick.width

            Repeater {
                model: np.groups

                Column {
                    id: grp
                    required property var modelData
                    required property int index
                    readonly property bool open: np.isOpen(modelData.app, index)
                    readonly property color c: Pal.primary
                    width: groupsCol.width
                    spacing: 2

                    // group header
                    Rectangle {
                        width: parent.width
                        height: 32
                        radius: 4
                        color: headHover.hovered ? Glass.hoverBg : "transparent"
                        UiReveal {}
                        HoverHandler { id: headHover }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10
                            Ph { weight: "bold"; icon: grp.open ? Glass.ic.caretDown : Glass.ic.caretRight; color: Glass.textFaint; size: 10; Layout.preferredWidth: 10 }
                            GText { font.weight: Font.Bold; text: grp.modelData.app; color: Glass.textPrimary; font.pixelSize: Glass.fs(12) }
                            Rectangle {
                                Layout.preferredWidth: cnt.implicitWidth + 12
                                Layout.preferredHeight: cnt.implicitHeight
                                radius: 2
                                color: Glass.ctrl
                                GText { font.weight: Font.Bold; id: cnt; anchors.centerIn: parent; text: grp.modelData.items.length; color: Glass.textPrimary; font.pixelSize: Glass.fs(9) }
                            }
                            GText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                text: grp.open ? "" : grp.modelData.items[0].summary
                                color: Glass.textFaint
                                font.pixelSize: Glass.fs(11)
                                elide: Text.ElideRight
                            }
                            Ph {
                                weight: "bold"
                                visible: headHover.hovered
                                icon: Glass.ic.close
                                color: closeAll.containsMouse ? Glass.red : Glass.textFaint
                                MouseArea {
                                    id: closeAll
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: grp.modelData.items.slice().forEach(n => n.dismiss())
                                }
                            }
                        }
                        MouseArea {
                            id: head
                            anchors.fill: parent
                            z: -1
                            cursorShape: Qt.PointingHandCursor
                            onClicked: np.toggle(grp.modelData.app, grp.index)
                        }
                    }

                    // items
                    Repeater {
                        model: grp.open ? grp.modelData.items : []

                        Rectangle {
                            id: item
                            required property var modelData
                            width: grp.width
                            height: itemCol.implicitHeight + 10
                            radius: 4
                            color: itemArea.containsMouse ? Glass.hoverBg : Glass.rowBg
                            UiReveal {}

                            Rectangle { x: 10; y: 6; width: 2; height: parent.height - 12; radius: 1; color: grp.c }

                            Column {
                                id: itemCol
                                x: 22
                                y: 5
                                width: parent.width - x - 12
                                RowLayout {
                                    width: parent.width
                                    spacing: 10
                                    GText {
                                        Layout.fillWidth: true
                                        text: item.modelData.summary
                                        color: Glass.textPrimary
                                        font.pixelSize: Glass.fs(12)
                                        elide: Text.ElideRight
                                    }
                                    GText {
                                        text: itemArea.containsMouse ? Glass.ic.close[0] : np.ago(item.modelData)
                                        font.family: itemArea.containsMouse ? Glass.phBold : Glass.font
                                        color: Glass.textFaint
                                        font.pixelSize: Glass.fs(10)
                                    }
                                }
                                GText {
                                    width: parent.width
                                    visible: text !== ""
                                    text: (item.modelData.body || "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
                                    color: Glass.textMuted
                                    font.pixelSize: Glass.fs(11)
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: itemArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    // left: default action; right/middle or the × corner: dismiss
                                    if (mouse.button === Qt.LeftButton && mouse.x < width - 40) np.activate(item.modelData);
                                    else item.modelData.dismiss();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
