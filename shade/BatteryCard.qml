import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower

// Battery (desk widget): the laptop's charge as a ring, its state, time left and the power drawn.
// Given the height, the other devices UPower knows (headphones, mouse, phone…) with their charge.
UiCard {
    id: c
    Layout.preferredWidth: 264
    spacing: 10

    readonly property var bat: UPower.displayDevice
    readonly property int pct: Math.round((bat ? bat.percentage : 0) * 100)
    readonly property bool charging: bat && bat.state === UPowerDeviceState.Charging
    readonly property bool full: bat && bat.state === UPowerDeviceState.FullyCharged
    readonly property color tone: charging || full ? Glass.green : pct <= 15 ? Glass.red : pct <= 30 ? Glass.orange : Pal.primary
    function span(s) {
        if (!(s > 0)) return "";
        const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60);
        return h > 0 ? h + " h " + m + " min" : m + " min";
    }
    readonly property string status: full ? "fully charged"
        : charging ? (span(bat.timeToFull) ? span(bat.timeToFull) + " to full" : "charging")
        : !UPower.onBattery ? "plugged in"
        : span(bat.timeToEmpty) ? span(bat.timeToEmpty) + " left" : "on battery"
    readonly property var others: UPower.devices.values.filter(d => !d.isLaptopBattery && d.isPresent !== false
                                  && d.type !== UPowerDeviceType.LinePower && d.percentage > 0 && d !== UPower.displayDevice)
    readonly property real ringSide: Math.max(64, Math.min(180, limit > 0 ? room - 4 : 84, width * 0.45))
    readonly property int otherRows: limit > 0 ? Math.max(0, Math.floor((room - ringSide - 24) / 26)) : Math.min(3, others.length)

    Item { Layout.fillHeight: c.others.length === 0 }       // nothing under it: the ring sits in the middle
    RowLayout {
        Layout.fillWidth: true
        spacing: 16
        Canvas {
            id: ring
            Layout.preferredWidth: c.ringSide; Layout.preferredHeight: c.ringSide
            readonly property real frac: c.pct / 100
            readonly property color col: c.tone
            onFracChanged: requestPaint()
            onColChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const g = getContext("2d"), r = width / 2 - 6;
                g.reset();
                g.lineWidth = Math.max(5, width / 14); g.lineCap = "round";
                g.strokeStyle = Glass.ctrl; g.beginPath(); g.arc(width / 2, height / 2, r, 0, 2 * Math.PI); g.stroke();
                g.strokeStyle = col; g.beginPath(); g.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac); g.stroke();
            }
            Column {
                anchors.centerIn: parent
                Ph { anchors.horizontalCenter: parent.horizontalCenter; visible: c.charging; icon: Glass.ic.bolt; weight: "fill"; size: 12; color: c.tone }
                GText { anchors.horizontalCenter: parent.horizontalCenter; text: c.pct + "%"; color: Glass.textPrimary; font.pixelSize: Glass.fs(Math.max(14, ring.width / 5)); font.weight: Font.ExtraBold }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            UiTitle { icon: Glass.ic.battery; title: "Battery"; tint: c.tone }
            GText { Layout.fillWidth: true; text: c.status; color: Glass.textPrimary; font.pixelSize: Glass.fs(14); font.weight: Font.Bold; elide: Text.ElideRight }
            GText {
                Layout.fillWidth: true
                visible: BarData.hasPower && BarData.watts > 0.1
                text: BarData.watts.toFixed(1) + " W " + (c.charging ? "in" : "drawn")
                color: Glass.textMuted; font.pixelSize: Glass.fs(11)
            }
            GText {
                Layout.fillWidth: true
                visible: c.bat && c.bat.healthSupported && c.bat.healthPercentage > 0
                text: "health " + Math.round(c.bat ? c.bat.healthPercentage : 0) + "%"
                color: Glass.textFaint; font.pixelSize: Glass.fs(11)
            }
        }
    }
    UiHair { visible: c.otherRows > 0 && c.others.length > 0 }
    Repeater {
        model: c.others.slice(0, c.otherRows)
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Ph { icon: Glass.ic.bt; size: 13; color: Glass.textMuted; weight: "bold" }
            GText { Layout.fillWidth: true; text: modelData.model || "device"; color: Glass.textBody; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
            Rectangle {
                Layout.preferredWidth: 46; implicitHeight: 5; radius: 3; color: Glass.ctrl
                Rectangle { width: parent.width * modelData.percentage; height: parent.height; radius: 3; color: modelData.percentage < 0.2 ? Glass.red : Pal.primary }
            }
            GText { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: Math.round(modelData.percentage * 100) + "%"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11); font.weight: Font.Bold }
        }
    }
    Item { Layout.fillHeight: true }
}
