import QtQuick
import QtQuick.Layouts
import Quickshell

// Countdown (desk widget, as many as you like): the days until a date you set. Tap the name or
// the date to change it (Enter saves). Given the room: how much of the wait since you set it has
// gone; wide, the weeks and days written out too. Saved in the desk layout (label, date, from).
UiCard {
    id: c
    required property var desk
    required property string itemId
    Layout.preferredWidth: 240
    spacing: 6

    readonly property var it: desk.find(itemId) || ({})
    readonly property string label: it.label || "Countdown"
    function parse(s) { const m = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec((s || "").trim()); return m ? new Date(+m[1], +m[2] - 1, +m[3]) : null; }
    readonly property date today: new Date(desk.now.getFullYear(), desk.now.getMonth(), desk.now.getDate())
    readonly property var target: parse(it.date)
    readonly property var from: parse(it.from) || today
    readonly property int days: target ? Math.round((target - today) / 86400000) : 0
    readonly property real gone: target && target > from ? Math.max(0, Math.min(1, (today - from) / (target - from))) : 1
    readonly property bool showBar: limit <= 0 || room >= 132
    readonly property bool wide: width >= 320

    component Edit: TextInput {
        property string orig
        signal done(string v)
        visible: false
        color: Pal.primary
        selectionColor: Glass.selBg
        font.family: Glass.font; font.pixelSize: Glass.fs(13); font.weight: Font.Bold
        function open(v) { orig = v; text = v; visible = true; forceActiveFocus(); selectAll(); }
        function commit() { if (visible) { visible = false; done(text.trim()); } }
        Keys.onReturnPressed: commit()
        Keys.onEnterPressed: commit()
        Keys.onEscapePressed: visible = false
        onActiveFocusChanged: if (!activeFocus) commit()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Ph { icon: Glass.ic.flag; size: 14; color: Pal.primary; weight: "duotone" }
        Item {
            Layout.fillWidth: true
            implicitHeight: nameText.implicitHeight
            GText {
                id: nameText
                width: parent.width
                visible: !nameEdit.visible
                text: c.label
                color: Pal.primary; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold; font.letterSpacing: 1.6
                font.capitalization: Font.AllUppercase
                elide: Text.ElideRight
                MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: nameEdit.open(c.label) }
            }
            Edit { id: nameEdit; anchors.fill: parent; onDone: v => { if (v) c.desk.update(c.itemId, { label: v }); } }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        GText {
            text: !c.target ? "?" : Math.abs(c.days)
            color: Glass.textPrimary
            font.pixelSize: Glass.fs(Math.max(30, Math.min(64, Math.min(c.width / 4, (c.limit > 0 ? c.room - 40 : 60)))))
            font.weight: Font.ExtraBold
        }
        ColumnLayout {
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: 6
            spacing: 0
            GText {
                text: !c.target ? "set a date" : c.days === 0 ? "today" : (Math.abs(c.days) === 1 ? "day" : "days") + (c.days < 0 ? " ago" : " to go")
                color: Glass.textMuted; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold
            }
            GText {
                visible: c.wide && c.target && Math.abs(c.days) >= 7
                text: Math.floor(Math.abs(c.days) / 7) + " weeks " + Math.abs(c.days) % 7 + " days"
                color: Glass.textFaint; font.pixelSize: Glass.fs(11)
            }
        }
        Item { Layout.fillWidth: true }
    }
    // the date: tap to set it
    Item {
        Layout.fillWidth: true
        implicitHeight: dateText.implicitHeight
        GText {
            id: dateText
            visible: !dateEdit.visible
            text: c.target ? Qt.formatDate(c.target, "ddd d MMMM yyyy") : "tap to set the date (yyyy-mm-dd)"
            color: Glass.textBody; font.pixelSize: Glass.fs(12)
            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.IBeamCursor
                        onClicked: dateEdit.open(c.it.date || Qt.formatDate(c.today, "yyyy-MM-dd")) }
        }
        Edit {
            id: dateEdit
            anchors.fill: parent
            onDone: v => { if (c.parse(v)) c.desk.update(c.itemId, { date: v, from: Qt.formatDate(c.today, "yyyy-MM-dd") }); }
        }
    }
    ColumnLayout {
        visible: c.showBar && !!c.target
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 3
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: Glass.ctrl
            Rectangle { width: parent.width * c.gone; height: parent.height; radius: 3; color: c.days < 0 ? Glass.textFaint : Pal.primary }
        }
        GText { text: Math.round(c.gone * 100) + "% of the wait since " + Qt.formatDate(c.from, "d MMM"); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    }
    Item { Layout.fillHeight: true }
}
