import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

// The widget tray (SUPER+R, `qs -c shade ipc call widgets toggle`): grows out of the bottom frame
// edge and puts the desk in edit mode (Desk.qml) while open. It holds the widgets that are off
// the desk, plus a new note and a new folder, which never run out. Drag an entry onto the desk
// (a ghost shows where it lands) or tap it to drop it at the first free spot; drag a desk widget
// onto the tray to take it off. Parked notes and folders keep their contents; the bin deletes
// them for good (tap twice). Esc, or a tap outside the tray and the desk, closes it.
EdgePopup {
    id: tray
    required property var desk

    open: desk.editing
    screen: desk.trayScreen
    edge: "bottom"
    along: fb.L + (fb.W - fb.L - fb.R) / 2
    bodyDepth: 228
    bodyLength: Math.max(480, Math.min(1100, fb.W - fb.L - fb.R - 2 * Glass.s5 - 2 * Glass.popFillet))
    pad: Glass.padX
    namespace: "shade-tray"
    exclusiveFocus: true
    grabFocus: false                         // its own grab below: the desk stays clickable
    onOpened: content.forceActiveFocus()

    HyprlandFocusGrab {
        active: tray.open
        windows: [tray].concat(tray.desk.surfaces)
        onCleared: tray.desk.setEditing(false)
    }
    // where the body is, for the desk's drops (tray screen coordinates)
    Binding { target: tray.desk; property: "trayRect"; value: Qt.rect(tray.winX, tray.winY, tray.winW, tray.winH) }

    readonly property rect area: Qt.rect(fb.L, fb.T, fb.W - fb.L - fb.R, fb.H - fb.T - fb.B)
    readonly property var parked: desk.items.filter(it => !it.on && desk.kinds[it.kind])

    // ---- one entry: a parked widget ({id}) or a new one ({kind})
    component Entry: Rectangle {
        id: en
        property var entry: ({})
        readonly property var it: entry.id ? tray.desk.find(entry.id) || ({}) : ({})
        readonly property var kind: tray.desk.kinds[entry.kind] || ({})
        readonly property bool lasting: !!entry.id && !kind.once
        readonly property string title: entry.kind === "folder" && it.name ? it.name
                                       : entry.kind === "note" && entry.id ? ((it.text || "").trim().split("\n")[0] || "Sticky note")
                                       : entry.kind === "countdown" && entry.id ? (it.label || "Countdown")
                                       : entry.kind === "photo" && entry.id ? "Photos · " + (it.path || "Pictures").split("/").pop()
                                       : entry.id ? kind.name : "New " + kind.name.toLowerCase()
        readonly property string sub: entry.kind === "folder" && it.path ? it.path.replace(Quickshell.env("HOME"), "~")
                                     : entry.kind === "note" && entry.id ? "sticky note"
                                     : entry.kind === "countdown" && entry.id ? (it.date || "countdown")
                                     : !entry.id ? (kind.about || "as many as you like")
                                     : kind.online && !tray.desk.online ? "shows when online"
                                     : kind.about || "widget"
        Layout.preferredWidth: 236
        Layout.alignment: Qt.AlignTop
        implicitHeight: 52
        radius: Glass.rControl
        color: drag.pressed ? Glass.selBg : drag.containsMouse ? Glass.hoverBg : Glass.rowBg
        UiReveal {}
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Glass.s2
            anchors.rightMargin: Glass.s2
            spacing: Glass.s3
            Rectangle {
                Layout.preferredWidth: 36; Layout.preferredHeight: 36
                radius: Glass.rControl
                readonly property color tint: en.entry.kind === "note" ? tray.desk.tintOf(en.it.color) : Glass.textPrimary
                color: Glass.soft(tint, 0.14)
                border.width: 1
                border.color: Glass.soft(tint, 0.5)
                Ph {
                    anchors.centerIn: parent
                    icon: en.entry.kind === "folder" && en.it.icon ? Glass.ic[en.it.icon] || Glass.ic.folder : Glass.ic[en.kind.icon]
                    size: 18
                    color: parent.tint
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                GText { Layout.fillWidth: true; text: en.title; color: Glass.textPrimary; font.weight: Glass.wStrong; elide: Text.ElideRight }
                GText { Layout.fillWidth: true; text: en.sub; color: Glass.textFaint; font.pixelSize: Glass.fsSmall; elide: Text.ElideMiddle }
            }
            Ph { visible: !en.entry.id; icon: Glass.ic.plus; size: 14; color: Glass.textMuted }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true            // the sideways scroller would take the drag
            cursorShape: tray.desk.drag ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point start
            property bool moved: false
            onPressed: m => { start = mapToItem(null, m.x, m.y); moved = false; }
            onPositionChanged: m => {
                if (!pressed) return;
                const p = mapToItem(null, m.x, m.y);
                if (!moved && Math.abs(p.x - start.x) + Math.abs(p.y - start.y) < 6) return;
                moved = true;
                tray.desk.drag = { entry: en.entry, x: tray.winX + p.x, y: tray.winY + p.y };
            }
            onReleased: {
                const d = tray.desk.drag;
                tray.desk.drag = null;
                if (!moved) tray.desk.placeEntry(en.entry, tray.area);
                else if (d && !tray.desk.overTray(tray.screen ? tray.screen.name : "", Qt.point(d.x, d.y)))
                    tray.desk.dropEntry(en.entry, d.x, d.y);
            }
            onCanceled: tray.desk.drag = null
        }
        // delete a parked note / folder for good: tap twice
        Rectangle {
            visible: en.lasting
            anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Glass.s2 }
            width: 30; height: 30; radius: Glass.rControl
            property bool armed: false
            color: armed ? Glass.soft(Glass.red, 0.25) : bin.containsMouse ? Glass.hoverBg : "transparent"
            Timer { id: disarm; interval: 2500; onTriggered: parent.armed = false }
            Ph { anchors.centerIn: parent; icon: Glass.ic.trash; size: 15; color: parent.armed ? Glass.red : Glass.textMuted }
            MouseArea {
                id: bin
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (parent.armed) tray.desk.remove(en.entry.id); else { parent.armed = true; disarm.restart(); } }
            }
        }
    }

    Item {
        id: content
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: tray.desk.setEditing(false)

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: Glass.padY - Glass.padX
            anchors.bottomMargin: Glass.padY - Glass.padX
            spacing: Glass.s3

            UiTitle {
                icon: Glass.ic.squaresFour; title: "Widgets"; context: "drag onto the desk or tap to place · drag a widget here to take it off"
            }
            UiHair {}
            // new ones first, then what is off the desk; scrolls sideways
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: row.implicitWidth
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                interactive: !tray.desk.drag
                RowLayout {
                    id: row
                    height: parent.height
                    spacing: Glass.s2
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        spacing: Glass.s2
                        UiSection { icon: Glass.ic.plus; label: "New" }
                        GridLayout {
                            rows: 2
                            flow: GridLayout.TopToBottom
                            rowSpacing: Glass.s2; columnSpacing: Glass.s2
                            Entry { entry: ({ kind: "note" }) }
                            Entry { entry: ({ kind: "folder" }) }
                            Entry { entry: ({ kind: "countdown" }) }
                            Entry { entry: ({ kind: "photo" }) }
                        }
                    }
                    Rectangle { Layout.preferredHeight: 132; Layout.alignment: Qt.AlignTop; Layout.preferredWidth: 1; Layout.leftMargin: Glass.s2; Layout.rightMargin: Glass.s2; color: Glass.divider }
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        spacing: Glass.s2
                        UiSection { icon: Glass.ic.stack; label: "Off the desk"; note: tray.parked.length || "" }
                        GridLayout {
                            rows: 2
                            flow: GridLayout.TopToBottom
                            rowSpacing: Glass.s2; columnSpacing: Glass.s2
                            UiNote { visible: tray.parked.length === 0; Layout.preferredWidth: 236; text: "Everything is on the desk." }
                            Repeater {
                                model: tray.parked
                                Entry { required property var modelData; entry: ({ id: modelData.id, kind: modelData.kind }) }
                            }
                        }
                    }
                }
            }
        }

        // a desk widget held over the tray: let go to take it off
        Rectangle {
            anchors.fill: parent
            anchors.margins: -Glass.s2
            visible: tray.desk.parkHover
            radius: Glass.rWindow
            color: Glass.soft(Glass.red, 0.18)
            border.width: Glass.selOutline
            border.color: Glass.red
            Column {
                anchors.centerIn: parent
                spacing: Glass.s2
                Ph { anchors.horizontalCenter: parent.horizontalCenter; icon: Glass.ic.minus; size: 28; color: Glass.textPrimary }
                GText { anchors.horizontalCenter: parent.horizontalCenter; text: "Let go to take it off the desk"; color: Glass.textPrimary; font.weight: Glass.wStrong }
            }
        }
    }
}
