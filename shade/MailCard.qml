import QtQuick
import QtQuick.Layouts

// Mail widget (Desk.qml): account tabs, the newest (read or not; unread in bold): 5, or as
// many as fit when resized; hover a row for mark read / star / open.
UiCard {
    id: mc
    required property var desk
    // rows that fit under the title (and tabs) when resized
    readonly property int rows: limit > 0
        ? Math.max(1, Math.floor((room - title.implicitHeight - 10 - (tabs.visible ? tabs.implicitHeight + 10 : 0) + 6) / (36 + 6)))
        : 5
    readonly property var items: desk.mailItems.slice(0, rows)

    UiTitle {
        id: title
        icon: Glass.ic.envelope; title: "Mail"
        context: desk.mail.unread === undefined ? "" : desk.mail.unread === 0 ? "no unread" : desk.mail.unread + " unread"
        GText { font.weight: Font.DemiBold; text: desk.mail.checked ? "checked " + desk.mail.checked : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        DeskIcon { icon: Glass.ic.refresh; tip: "Check now"; onClicked: desk.mailCheck() }
        DeskIcon { icon: Glass.ic.openOut; tip: "Open mail"; onClicked: desk.openMail() }
    }
    UiNote { visible: desk.mail.configured === false; text: "No IMAP accounts in Herald (~/.herald/conf.yaml)." }
    // account tabs: All, then each account with its unread count
    Flow {
        id: tabs
        visible: (desk.mail.accounts || []).length > 1
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [{ id: "", name: "All", unread: desk.mail.unread, error: "" }].concat(desk.mail.accounts || [])
            Rectangle {
                id: tab
                required property var modelData
                readonly property bool on: desk.mailFilter === modelData.id
                implicitWidth: tabTxt.implicitWidth + 16
                implicitHeight: tabTxt.implicitHeight + 6
                radius: 3
                color: on ? Glass.selBg : (tabArea.containsMouse ? Glass.hoverBg : "transparent")
                border.width: 1
                border.color: on ? Pal.primary : Glass.ctrl
                UiReveal {}
                GText { font.weight: Font.Bold;
                    id: tabTxt
                    anchors.centerIn: parent
                    text: tab.modelData.name.replace(/\s*\(.*\)$/, "") + " " + (tab.modelData.error ? "offline" : tab.modelData.unread)
                    color: tab.modelData.error ? Glass.red : tab.on ? Glass.textPrimary : Glass.textFaint
                    font.pixelSize: Glass.fs(11)
                }
                MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: desk.mailFilter = tab.modelData.id }
            }
        }
    }
    UiNote { visible: !!desk.mail.error; text: desk.mail.error || ""; color: Glass.red }
    UiNote { visible: mc.items.length === 0 && desk.mail.unread !== undefined && !desk.mail.error; text: "No mail." }
    ListView {
        id: mailList
        readonly property int rowH: 36
        visible: count > 0
        Layout.fillWidth: true
        Layout.preferredHeight: count * rowH + (count - 1) * spacing
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: mc.items
        delegate: Item {
            id: row
            required property var modelData
            width: mailList.width
            height: mailList.rowH
            HoverHandler { id: rowHover }
            Rectangle { anchors.fill: parent; anchors.leftMargin: -6; anchors.rightMargin: -6; radius: 4; color: rowHover.hovered ? Glass.hoverBg : "transparent"; UiReveal { area: row } }
            // a click on the mail opens it in shade organizer (the buttons on the right keep theirs)
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: desk.mailOpen(row.modelData) }
            RowLayout {
                anchors.fill: parent
                spacing: 10
                // sender initials
                Rectangle {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 3
                    color: Glass.appColor(row.modelData.from)
                    GText {
                        anchors.centerIn: parent
                        text: row.modelData.from.split(/[\s@.]+/).filter(w => w).slice(0, 2).map(w => w[0].toUpperCase()).join("")
                        color: Glass.ink
                        font.pixelSize: Glass.fs(11)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        GText { font.weight: row.modelData.seen ? Font.DemiBold : Font.ExtraBold; Layout.fillWidth: true; text: row.modelData.from; color: row.modelData.seen ? Glass.textBody : Glass.textPrimary; elide: Text.ElideRight; font.pixelSize: Glass.fs(12) }
                        Ph { weight: "bold"; visible: row.modelData.attach; icon: Glass.ic.clip; color: Glass.textMuted; size: 11}
                        Ph { visible: row.modelData.flagged; icon: Glass.ic.star; weight: "fill"; color: Pal.primary; size: 11}
                        GText { font.weight: Font.DemiBold; visible: !rowHover.hovered; text: row.modelData.time; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        GText { Layout.fillWidth: true; text: row.modelData.subject; color: row.modelData.seen ? Glass.textFaint : Glass.textMuted; elide: Text.ElideRight; font.pixelSize: Glass.fs(11) }
                        GText { font.weight: Font.DemiBold; visible: desk.mailFilter === "" && (desk.mail.accounts || []).length > 1; text: row.modelData.account.replace(/\s*\(.*\)$/, ""); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                    }
                }
                // actions on hover
                Row {
                    visible: rowHover.hovered
                    spacing: 10
                    DeskIcon { visible: !row.modelData.seen; icon: Glass.ic.check; tip: "Mark read"; onClicked: desk.mailSeen(row.modelData) }
                    DeskIcon { icon: Glass.ic.star; filledIcon: row.modelData.flagged; tip: row.modelData.flagged ? "Unstar" : "Star"; onClicked: desk.mailFlag(row.modelData) }
                    DeskIcon { icon: Glass.ic.openOut; tip: "Open"; onClicked: desk.mailOpen(row.modelData) }
                }
            }
        }
    }
    Item { Layout.fillHeight: true }       // resized taller than the content: the rest stays at the bottom
}
