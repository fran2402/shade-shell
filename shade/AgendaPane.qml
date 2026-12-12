import QtQuick
import QtQuick.Layouts

// Upcoming days with events, from the day selected in the month grid (design v2 rows: time,
// a bar in the calendar's colour, the title; what's over is dimmed). Takes whatever height is
// left in the shade and scrolls inside it.
ColumnLayout {
    id: ag

    required property var shell
    readonly property int nowMin: shell.now.getHours() * 60 + shell.now.getMinutes()

    readonly property var groups: {
        const out = [];
        const t = shell.today();
        const _dep = shell.cal;   // re-evaluate when new data arrives
        for (let i = 0; i < 35 && out.length < 21; i++) {
            const d = shell.addDays(shell.sel, i);
            const evs = shell.eventsOn(d);
            if (!evs.length) continue;
            const diff = Math.round((d - t) / 86400000);
            const rel = diff === 0 ? "Today · " : diff === 1 ? "Tomorrow · " : "";
            out.push({ head: rel + Qt.formatDate(d, diff <= 1 ? "ddd d" : "ddd d MMM"), today: diff === 0, past: diff < 0, evs: evs });
        }
        return out;
    }

    spacing: 8

    UiSection {
        icon: Glass.ic.list; tint: Pal.today; label: "Agenda"
        note: ag.shell.sameDay(ag.shell.sel, ag.shell.now) ? "" : "from " + Qt.formatDate(ag.shell.sel, "d MMM")
        GText { font.weight: Font.Bold;
            visible: !ag.shell.sameDay(ag.shell.sel, ag.shell.now)
            text: "today"; color: tm.containsMouse ? Glass.textPrimary : Pal.primary; font.pixelSize: Glass.fs(10)
            MouseArea { id: tm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ag.shell.goToday() }
        }
        GText { font.weight: Font.Bold;
            text: "chroncal ›"; color: cm.containsMouse ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(10)
            MouseArea { id: cm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: ag.shell.launch(["kitty", "--class", "chroncal", "-e", "chroncal"]) }
        }
    }
    GText {
        visible: !!ag.shell.cal.error
        Layout.fillWidth: true
        text: ag.shell.cal.error || ""; color: Glass.red; font.pixelSize: Glass.fs(11); wrapMode: Text.Wrap
    }
    UiEmpty { visible: ag.groups.length === 0 && !ag.shell.cal.error; icon: Glass.ic.calendar; text: "nothing in the next five weeks" }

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
            spacing: 10

            Repeater {
                model: ag.groups
                Column {
                    id: grp
                    required property var modelData
                    width: list.width
                    spacing: 2

                    GText {
                        bottomPadding: 2
                        text: grp.modelData.head.toUpperCase()
                        color: grp.modelData.today ? Pal.primary : Glass.textMuted
                        font.pixelSize: Glass.fs(10); font.letterSpacing: 1
                    }
                    Repeater {
                        model: grp.modelData.evs
                        Rectangle {
                            id: ev
                            required property var modelData
                            readonly property bool over: grp.modelData.past
                                || (grp.modelData.today && !modelData.allday && modelData.e <= ag.nowMin)
                            width: grp.width
                            height: 24
                            radius: 4
                            color: Glass.rowBg
                            GText { font.weight: Font.DemiBold;
                                x: 8; width: 44; anchors.verticalCenter: parent.verticalCenter
                                text: ev.modelData.allday ? "all day" : ev.modelData.start
                                color: ev.over ? Glass.tick : Glass.textFaint; font.pixelSize: Glass.fs(10)
                            }
                            Rectangle { x: 56; anchors.verticalCenter: parent.verticalCenter; width: 2; height: 14; radius: 1; color: ev.modelData.color; opacity: ev.over ? 0.4 : 1 }
                            GText { font.weight: Font.Bold;
                                x: 66; width: parent.width - 74; anchors.verticalCenter: parent.verticalCenter
                                text: ev.modelData.title + (ev.modelData.of > 1 ? " · day " + ev.modelData.n + " of " + ev.modelData.of : "")
                                color: ev.over ? Glass.tick : Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
