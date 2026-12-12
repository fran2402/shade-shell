import QtQuick
import QtQuick.Layouts

// Month grid (click a day to show it in the agenda) beside the chroncal calendars, which
// switch on / off with a click (design v2: today blue, weekends red, a dot per event day).
RowLayout {
    id: row

    required property var shell
    readonly property date start: shell.gridStart(shell.viewMonth)
    // only as many week rows as the month needs (4–6)
    readonly property int weeks: {
        const m = shell.viewMonth;
        const lead = (new Date(m.getFullYear(), m.getMonth(), 1).getDay() + 6) % 7;
        const len = new Date(m.getFullYear(), m.getMonth() + 1, 0).getDate();
        return Math.ceil((lead + len) / 7);
    }
    // events per calendar in what chroncal handed over
    readonly property var counts: {
        const out = {};
        const days = shell.cal.days || {};
        for (const d in days) for (const e of days[d]) out[e.cal] = (out[e.cal] || 0) + 1;
        return out;
    }

    spacing: 16

    ColumnLayout {
        id: month
        Layout.preferredWidth: 182
        Layout.alignment: Qt.AlignTop
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            GText { Layout.fillWidth: true; text: Qt.formatDate(row.shell.viewMonth, "MMMM yyyy").toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(11); font.letterSpacing: 11 * 0.16 }
            Repeater {
                model: [[Glass.ic.caretLeft, -1], [Glass.ic.caretRight, 1]]
                Rectangle {
                    required property var modelData
                    implicitWidth: 18; implicitHeight: 18; radius: 3
                    color: cm.containsMouse ? Glass.hoverBg : "transparent"
                    UiReveal {}
                    Ph { anchors.centerIn: parent; icon: parent.modelData[0]; weight: "bold"; size: 11; color: Glass.textMuted }
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.shell.shiftMonth(parent.modelData[1]) }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 2
            rowSpacing: 2
            uniformCellWidths: true

            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                GText { font.weight: Font.DemiBold;
                    required property string modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.toUpperCase(); color: Glass.tick; font.pixelSize: Glass.fs(9); font.letterSpacing: 0.9
                }
            }
            Repeater {
                model: row.weeks * 7
                Rectangle {
                    id: cell
                    required property int index
                    readonly property date day: row.shell.addDays(row.start, index)
                    readonly property bool inMonth: day.getMonth() === row.shell.viewMonth.getMonth()
                    readonly property bool isToday: row.shell.sameDay(day, row.shell.now)
                    readonly property bool isSel: row.shell.sameDay(day, row.shell.sel)
                    readonly property var evs: row.shell.eventsOn(day)

                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    radius: 3
                    color: isToday ? Pal.primary : (area.containsMouse ? Glass.hoverBg : "transparent")
                    border.width: isSel && !isToday ? 1 : 0
                    border.color: Pal.primary

                    UiReveal {}
                    GText { font.weight: Font.Bold;
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        text: cell.day.getDate()
                        font.pixelSize: Glass.fs(11)
                        color: cell.isToday ? Pal.primaryInk : !cell.inMonth ? Glass.tick
                             : (cell.index % 7 >= 5 ? Pal.secondary : Glass.textPrimary)
                    }
                    Rectangle {   // a dot in the first event's calendar colour
                        visible: cell.evs.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 3; height: 3; radius: 1.5
                        color: cell.isToday ? Pal.primaryInk : cell.evs.length ? cell.evs[0].color : "transparent"
                        opacity: cell.inMonth ? 1 : 0.4
                    }
                    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.shell.select(cell.day) }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        Layout.preferredHeight: month.height
        spacing: 6
        GText { text: "CALENDARS"; color: Glass.textMuted; font.pixelSize: Glass.fs(11); font.letterSpacing: 11 * 0.16; Layout.preferredHeight: 18 }
        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: list.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: list
                width: flick.width
                spacing: 1
                Repeater {
                    model: row.shell.cal.calendars || []
                    Rectangle {
                        id: c
                        required property var modelData
                        readonly property bool shown: !row.shell.hiddenCals[modelData.id]
                        width: list.width
                        height: 22
                        radius: 3
                        color: ca.containsMouse ? Glass.hoverBg : "transparent"
                        UiReveal {}
                        Rectangle {
                            x: 4; anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8; radius: 2
                            color: c.shown ? c.modelData.color : "transparent"
                            border.width: 1
                            border.color: c.modelData.color
                        }
                        GText { font.weight: Font.Bold;
                            x: 18; width: c.width - 44; anchors.verticalCenter: parent.verticalCenter
                            text: c.modelData.name; color: c.shown ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(11); elide: Text.ElideRight
                        }
                        GText { font.weight: Font.DemiBold;
                            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                            text: row.counts[c.modelData.id] || ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10)
                        }
                        MouseArea { id: ca; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.shell.toggleCal(c.modelData.id) }
                    }
                }
            }
        }
    }
}
