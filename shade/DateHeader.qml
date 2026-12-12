import QtQuick
import QtQuick.Layouts

// The shade's title row and hero (design v2; identity: blue "TODAY"): week and time, then the
// date as a calendar page with the month, today's all-day events and how many events today.
ColumnLayout {
    id: hdr

    required property var shell
    readonly property date now: shell.now
    readonly property var todays: shell.eventsOn(shell.today())
    readonly property var allday: todays.filter(e => e.allday)

    spacing: 12

    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const day = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - day);
        const y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - y0) / 86400000 + 1) / 7);
    }

    UiTitle {
        icon: Glass.ic.calendar; tint: Pal.today; title: "Today"; context: "week " + hdr.isoWeek(hdr.now)
        GText { text: Qt.formatTime(hdr.now, "hh:mm"); color: Glass.textPrimary; font.pixelSize: Glass.fs(14); font.weight: Font.ExtraBold }
    }

    UiWell {
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {   // calendar page: weekday strip over the day number
                implicitWidth: 44; implicitHeight: 50; radius: 3
                color: Glass.rowBg
                Rectangle { id: strip; width: parent.width; height: 15; radius: 3; color: Pal.primary }
                Rectangle { y: strip.height - 3; width: parent.width; height: 3; color: Pal.primary }
                GText { anchors.horizontalCenter: strip.horizontalCenter; anchors.verticalCenter: strip.verticalCenter
                        text: Qt.formatDate(hdr.now, "ddd").toUpperCase(); color: Pal.primaryInk; font.pixelSize: Glass.fs(9); font.weight: Font.ExtraBold; font.letterSpacing: 0.9 }
                GText { anchors.horizontalCenter: parent.horizontalCenter; y: strip.height + 4
                        text: hdr.now.getDate(); color: Glass.textPrimary; font.pixelSize: Glass.fs(22); font.weight: Font.ExtraBold }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5
                GText { font.weight: Font.Bold; text: Qt.formatDate(hdr.now, "MMMM yyyy"); color: Glass.textPrimary; font.pixelSize: Glass.fs(16) }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: hdr.allday
                        Row {
                            required property var modelData
                            spacing: 5
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 12; radius: 1; color: modelData.color }
                            GText { font.weight: Font.Bold; text: modelData.title; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
                        }
                    }
                    GText { font.weight: Font.DemiBold;
                        text: (hdr.allday.length ? "· " : "") + (hdr.todays.length === 0 ? "nothing today"
                              : hdr.todays.length + (hdr.todays.length === 1 ? " event today" : " events today"))
                        color: hdr.todays.length ? Pal.primary : Glass.textFaint
                        font.pixelSize: Glass.fs(11)
                    }
                }
            }
        }
    }
}
