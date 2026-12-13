import QtQuick
import QtQuick.Layouts

// Calendar widget (Desk.qml): the date and month on the left, up next (scrolls) on the right.
// A click opens shade organizer's calendar.
UiCard {
    id: cal
    required property var desk

    // resized (UiCard.limit): up next beside the month when wide, under it when narrow and tall
    // enough, else left out; the month grid goes when even that is too tall
    readonly property bool wide: width >= 340
    readonly property bool showMonth: room >= head.implicitHeight + 6 + month.implicitHeight
    readonly property real leftH: head.implicitHeight + (showMonth ? 6 + month.implicitHeight : 0)
    readonly property bool showNext: wide || room >= leftH + 16 + 70

    clickable: true
    onClicked: desk.openCalendar()
    GridLayout {
        Layout.fillWidth: true
        Layout.fillHeight: cal.limit > 0
        columns: cal.wide ? 2 : 1
        columnSpacing: 16
        rowSpacing: 16
        ColumnLayout {
            id: calLeft
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: cal.wide && cal.showNext ? 150 : -1
            Layout.fillWidth: !(cal.wide && cal.showNext)     // beside up next: leave it the rest
            spacing: 0
            ColumnLayout {
                id: head
                spacing: 0
                GText { text: Qt.formatDate(desk.now, "dddd").toUpperCase(); color: Pal.primary; font.pixelSize: Glass.fs(11); font.letterSpacing: 11 * 0.16 }
                RowLayout {
                    spacing: 8
                    GText { text: desk.now.getDate(); color: Glass.textPrimary; font.pixelSize: Glass.fs(34); font.weight: Font.ExtraBold }
                    GText {
                        Layout.fillWidth: true
                        text: desk.todayCount === 0 ? "No events today" : desk.todayCount + (desk.todayCount === 1 ? " event today" : " events today")
                        color: Glass.textMuted
                        font.pixelSize: Glass.fs(11)
                        wrapMode: Text.Wrap
                    }
                }
            }
            MonthGrid { id: month; visible: cal.showMonth; Layout.fillWidth: true; Layout.topMargin: 6; shell: desk.shell }
        }
        ColumnLayout {
            visible: cal.showNext
            Layout.fillWidth: true
            Layout.fillHeight: true
            // stacked under the month without a fixed height: a few events' worth
            Layout.preferredHeight: !cal.wide && cal.limit <= 0 ? 150 : -1
            spacing: 6
            UiNote { visible: !!desk.events.error; text: desk.events.error || ""; color: Glass.red }
            UiNote { visible: !desk.events.error && desk.upNext.length === 0; text: "Nothing in the next week" }
            ListView {
                id: upNextList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: desk.upNext
                delegate: ColumnLayout {
                    required property var modelData
                    required property int index
                    width: upNextList.width
                    spacing: 2
                    GText {
                        visible: index === 0 || desk.upNext[index - 1].day !== modelData.day
                        text: desk.dayLabel(modelData.day).toUpperCase()
                        color: Glass.textMuted
                        font.pixelSize: Glass.fs(10)
                        font.letterSpacing: 1
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle { Layout.preferredWidth: 2; Layout.fillHeight: true; radius: 1; color: modelData.color }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            GText { font.weight: Font.Bold; Layout.fillWidth: true; text: modelData.title; color: Glass.textPrimary; elide: Text.ElideRight; font.pixelSize: Glass.fs(12) }
                            GText { font.weight: Font.DemiBold;
                                text: modelData.allday ? "all day" : modelData.start + " – " + modelData.end
                                color: Glass.textFaint
                                font.pixelSize: Glass.fs(10)
                            }
                        }
                    }
                }
            }
        }
    }
}
