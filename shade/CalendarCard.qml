import QtQuick
import QtQuick.Layouts

// Calendar widget (Desk.qml): the date and month on the left, up next (scrolls) on the right.
// A click opens the shade.
UiCard {
    required property var desk

    clickable: true
    onClicked: desk.shell.setOpen(true)
    RowLayout {
        Layout.fillWidth: true
        spacing: 16
        ColumnLayout {
            id: calLeft
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 150
            Layout.fillWidth: false     // layouts fill by default; leave the rest to up next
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
            MonthGrid { Layout.fillWidth: true; Layout.topMargin: 6; shell: desk.shell }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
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
