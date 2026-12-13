import QtQuick
import QtQuick.Layouts
import Quickshell

// Clock (desk widget): the time, the date and the week. Given room it adds an analog face
// beside the time (wide) or above it (tall), then how far the day, week and year have gone.
UiCard {
    id: c
    Layout.preferredWidth: 264
    spacing: 8

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property date now: clock.date
    function week(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const day = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - day);
        return Math.ceil(((t - new Date(Date.UTC(t.getUTCFullYear(), 0, 1))) / 86400000 + 1) / 7);
    }
    readonly property real dayFrac: (now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds()) / 86400
    readonly property real weekFrac: (((now.getDay() + 6) % 7) + dayFrac) / 7
    readonly property real yearFrac: {
        const a = new Date(now.getFullYear(), 0, 1), b = new Date(now.getFullYear() + 1, 0, 1);
        return (now - a) / (b - a);
    }

    // what fits: the face takes a square of the room left beside / above the time
    readonly property bool unlimited: limit <= 0
    // whichever gives the bigger face: beside the time, or above it
    readonly property real sideFit: unlimited ? 0 : Math.min(room - 4, width - 2 * pad - digital.implicitWidth - 20)
    readonly property real aboveFit: unlimited ? 0 : Math.min(width - 2 * pad, room - digital.implicitHeight - 12)
    readonly property bool faceBeside: sideFit >= 72 && sideFit * 1.4 >= aboveFit
    readonly property real faceSide: sideFit
    readonly property real faceAbove: faceBeside ? 0 : aboveFit
    readonly property bool showFace: faceBeside || faceAbove >= 96
    readonly property bool showBars: !unlimited && !faceBeside && !showFace && room >= digital.implicitHeight + 10 + bars.implicitHeight
                                     || faceBeside && room >= Math.max(faceSide, digital.implicitHeight) + 10 + bars.implicitHeight + 60

    component Face: Canvas {
        readonly property int sec: c.now.getSeconds()
        onSecChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"), r = Math.min(width, height) / 2 - 2, cx = width / 2, cy = height / 2;
            g.reset();
            g.strokeStyle = Glass.ctrl; g.lineWidth = 2;
            g.beginPath(); g.arc(cx, cy, r, 0, 2 * Math.PI); g.stroke();
            for (let i = 0; i < 12; i++) {
                const a = i * Math.PI / 6, l = i % 3 === 0 ? 0.80 : 0.88;
                g.strokeStyle = i % 3 === 0 ? Glass.textMuted : Glass.textFaint; g.lineWidth = i % 3 === 0 ? 2.5 : 1.5;
                g.beginPath(); g.moveTo(cx + Math.sin(a) * r * l, cy - Math.cos(a) * r * l);
                g.lineTo(cx + Math.sin(a) * r * 0.95, cy - Math.cos(a) * r * 0.95); g.stroke();
            }
            const n = c.now, h = (n.getHours() % 12 + n.getMinutes() / 60) * Math.PI / 6,
                  m = (n.getMinutes() + n.getSeconds() / 60) * Math.PI / 30, s = n.getSeconds() * Math.PI / 30;
            const hand = (a, len, w, col) => {
                g.strokeStyle = col; g.lineWidth = w; g.lineCap = "round";
                g.beginPath(); g.moveTo(cx - Math.sin(a) * r * 0.1, cy + Math.cos(a) * r * 0.1);
                g.lineTo(cx + Math.sin(a) * r * len, cy - Math.cos(a) * r * len); g.stroke();
            };
            hand(h, 0.5, Math.max(3, r / 14), Glass.textPrimary);
            hand(m, 0.75, Math.max(2, r / 20), Glass.textPrimary);
            hand(s, 0.82, 1.5, Pal.primary);
            g.fillStyle = Pal.primary; g.beginPath(); g.arc(cx, cy, 3, 0, 2 * Math.PI); g.fill();
        }
    }

    Face {
        visible: c.showFace && !c.faceBeside
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: c.faceAbove; Layout.preferredHeight: c.faceAbove
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 20
        ColumnLayout {
            id: digital
            spacing: 2
            Layout.alignment: Qt.AlignVCenter
            RowLayout {
                spacing: 4
                GText {
                    text: Qt.formatTime(c.now, "HH:mm")
                    color: Glass.textPrimary
                    font.pixelSize: Glass.fs(40); font.weight: Font.ExtraBold
                }
                GText {
                    Layout.alignment: Qt.AlignBaseline
                    text: Qt.formatTime(c.now, "ss")
                    color: Pal.primary
                    font.pixelSize: Glass.fs(16); font.weight: Font.Bold
                }
            }
            GText { text: Qt.formatDate(c.now, "dddd d MMMM"); color: Glass.textBody; font.pixelSize: Glass.fs(13); font.weight: Font.DemiBold }
            GText { text: "week " + c.week(c.now) + " · day " + Math.ceil(c.yearFrac * 365.25 + 0.0001); color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
        }
        Face {
            visible: c.faceBeside
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.preferredHeight: c.faceSide; Layout.maximumWidth: c.faceSide
        }
    }
    // the day, the week, the year: how much has gone
    ColumnLayout {
        id: bars
        visible: c.showBars
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [["day", c.dayFrac], ["week", c.weekFrac], ["year", c.yearFrac]]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                GText { Layout.preferredWidth: 36; text: modelData[0]; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 5; radius: 3; color: Glass.ctrl
                    Rectangle { width: parent.width * modelData[1]; height: parent.height; radius: 3; color: Pal.primary }
                }
                GText { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: Math.floor(modelData[1] * 100) + "%"; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
            }
        }
    }
    Item { Layout.fillHeight: true }
}
