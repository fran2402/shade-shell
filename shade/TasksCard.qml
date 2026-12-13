import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Task list (Desk.qml, bottom right). Type a task and press Enter; click the box to tick
// it off, the × to delete it. Saved in ~/.local/share/shade/tasks.json (watched, so edits
// there show up here too).
UiCard {
    id: tl
    Layout.preferredWidth: 320

    readonly property string file: Quickshell.env("HOME") + "/.local/share/shade/tasks.json"
    readonly property var tasks: store.tasks || []
    readonly property int todo: tasks.filter(t => !t.done).length

    function save(list) { store.tasks = list; }
    function add(text) {
        const t = text.trim();
        if (t) save(tasks.concat([{ text: t, done: false }]));
    }
    function toggle(i) { save(tasks.map((t, k) => k === i ? { text: t.text, done: !t.done } : t)); }
    function remove(i) { save(tasks.filter((t, k) => k !== i)); }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.local/share/shade"])

    FileView {
        path: tl.file
        watchChanges: true
        printErrors: false            // no file yet until the first task
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: store
            property var tasks: []
        }
    }

    UiTitle {
        icon: Glass.ic.listChecks; title: "Tasks"
        context: tl.tasks.length === 0 ? "" : tl.todo === 0 ? "all done" : tl.todo + " to do"
        GText {
            visible: tl.tasks.some(t => t.done)
            text: "clear done"; font.weight: Font.DemiBold
            color: clr.containsMouse ? Pal.primary : Glass.textFaint; font.pixelSize: Glass.fs(10)
            MouseArea { id: clr; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: tl.save(tl.tasks.filter(t => !t.done)) }
        }
    }

    // new task: a well, its border the primary while typing
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: 4
        color: Glass.well
        border.width: 1
        border.color: input.activeFocus ? Pal.primary : Glass.ctrl
        Ph { id: plus; x: 10; anchors.verticalCenter: parent.verticalCenter; icon: Glass.ic.plus; weight: "bold"; size: 12; color: input.activeFocus ? Pal.primary : Glass.textFaint }
        TextInput {
            id: input
            anchors.left: plus.right
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: Glass.textPrimary
            selectionColor: Glass.selBg
            font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
            font.pixelSize: Glass.fs(12)
            clip: true
            Keys.onReturnPressed: { tl.add(text); text = ""; }
            Keys.onEnterPressed: { tl.add(text); text = ""; }
            Keys.onEscapePressed: { text = ""; focus = false; }
            GText {
                visible: !input.text && !input.activeFocus
                anchors.verticalCenter: parent.verticalCenter
                text: "Add a task…"; color: Glass.textFaint; font.weight: Font.DemiBold
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
    }

    // resized (UiCard.limit): the list scrolls in what is left
    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: tl.limit > 0
        Layout.preferredHeight: tl.limit > 0 ? -1 : taskList.implicitHeight
        contentHeight: taskList.implicitHeight
        clip: tl.limit > 0
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: taskList
            width: parent.width
            spacing: 2
            Repeater {
                model: tl.tasks
                Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: Math.max(30, label.implicitHeight + 12)
                    radius: 4
                    color: hover.hovered ? Glass.hoverBg : "transparent"
                    UiReveal {}
                    HoverHandler { id: hover }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10
                        Rectangle {   // checkbox (design v2: radius 2)
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            radius: 2
                            color: row.modelData.done ? Pal.primary : "transparent"
                            border.width: row.modelData.done ? 0 : 1
                            border.color: box.containsMouse ? Pal.primary : Glass.ctrl
                            Ph { anchors.centerIn: parent; visible: row.modelData.done; icon: Glass.ic.check; weight: "bold"; size: 11; color: Pal.primaryInk }
                            MouseArea { id: box; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tl.toggle(row.index) }
                        }
                        GText {
                            id: label
                            Layout.fillWidth: true
                            text: row.modelData.text
                            color: row.modelData.done ? Glass.textFaint : Glass.textPrimary
                            font.weight: row.modelData.done ? Font.DemiBold : Font.DemiBold
                            font.strikeout: row.modelData.done
                            wrapMode: Text.Wrap
                        }
                        Ph {
                            opacity: hover.hovered ? 1 : 0
                            icon: Glass.ic.x; weight: "bold"; size: 12
                            color: rm.containsMouse ? Glass.red : Glass.textFaint
                            MouseArea { id: rm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tl.remove(row.index) }
                        }
                    }
                }
            }
        }
    }
}
