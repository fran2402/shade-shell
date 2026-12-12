import QtQuick
import QtQuick.Layouts

// This month as a grid (calendar widget in Desk.qml): weeks from Monday, today in red, a dot
// under days with events (the shade's calendar data).
ColumnLayout {
    id: mc
    required property var shell
    spacing: 2

    readonly property date today: shell.today()
    readonly property date first: new Date(today.getFullYear(), today.getMonth(), 1)
    readonly property date start: shell.addDays(first, -((first.getDay() + 6) % 7))
    readonly property int weeks: Math.ceil(((first.getDay() + 6) % 7 + new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate()) / 7)

    GText { text: Qt.formatDate(mc.today, "MMMM").toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1 }

    GridLayout {
        Layout.fillWidth: true
        columns: 7
        rowSpacing: 0
        columnSpacing: 0
        Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]
            GText { font.weight: Font.DemiBold;
                required property string modelData
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: Glass.textFaint
                font.pixelSize: Glass.fs(10)
            }
        }
        Repeater {
            model: mc.weeks * 7
            Item {
                id: cell
                required property int index
                readonly property date d: mc.shell.addDays(mc.start, index)
                readonly property bool inMonth: d.getMonth() === mc.today.getMonth()
                readonly property bool isToday: mc.shell.sameDay(d, mc.today)
                readonly property bool busy: inMonth && ((mc.shell.cal.days || {})[mc.shell.iso(d)] || []).length > 0
                Layout.fillWidth: true
                implicitHeight: 18
                Rectangle {
                    anchors.centerIn: parent
                    width: 17; height: 17; radius: 3
                    visible: cell.isToday
                    color: Pal.primary
                }
                GText {
                    anchors.centerIn: parent
                    text: cell.inMonth ? cell.d.getDate() : ""
                    color: cell.isToday ? Pal.primaryInk : Glass.textBody
                    font.pixelSize: Glass.fs(10)
                }
                Rectangle {
                    visible: cell.busy && !cell.isToday
                    width: 3; height: 3; radius: 1.5
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    color: Glass.textMuted
                }
            }
        }
    }
}
