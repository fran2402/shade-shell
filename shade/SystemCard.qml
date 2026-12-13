import QtQuick
import QtQuick.Layouts
import Quickshell

// System (desk widget): processor, memory, CPU temperature and disk as bars (BarData's readings,
// every 5 s). Given the height it adds the last 10 minutes of processor and memory as lines;
// wide, the bars go into two columns.
UiCard {
    id: c
    Layout.preferredWidth: 300
    spacing: 8

    readonly property var rows: [
        { label: "cpu", icon: Glass.ic.cpu, value: BarData.cpu, text: BarData.cpu + "%", color: Pal.primary },
        { label: "memory", icon: Glass.ic.memory, value: BarData.mem, text: BarData.mem + "%", color: Glass.cyan },
        { label: "temp", icon: Glass.ic.thermometer, value: Math.max(0, (BarData.temp - 30) / 70 * 100), text: BarData.temp + "°", color: BarData.hot ? Glass.red : Glass.orange },
        { label: "disk", icon: Glass.ic.drives, value: BarData.disk, text: BarData.disk + "%", color: Glass.blue }
    ]
    readonly property bool twoCols: width >= 440
    readonly property real graphH: Math.min(160, room - title.implicitHeight - grid.implicitHeight - 2 * spacing - 22)
    readonly property bool showGraph: limit > 0 && graphH >= 56

    // the last 10 minutes
    property var samples: []
    Timer {
        interval: 5000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            const t = Date.now() / 1000;
            c.samples = c.samples.filter(s => s[0] > t - 600).concat([[t, BarData.cpu, BarData.mem]]);
        }
    }

    UiTitle {
        id: title
        icon: Glass.ic.gauge; title: "System"
        context: BarData.hasPower && BarData.watts >= 0.1 ? BarData.watts.toFixed(1) + " W" : ""
    }
    GridLayout {
        id: grid
        Layout.fillWidth: true
        columns: c.twoCols ? 2 : 1
        columnSpacing: 18
        rowSpacing: 7
        Repeater {
            model: c.rows
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                Ph { icon: modelData.icon; size: 13; color: modelData.color; weight: "bold" }
                GText { Layout.preferredWidth: 52; text: modelData.label; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: Glass.ctrl
                    Rectangle {
                        width: parent.width * Math.min(1, modelData.value / 100); height: parent.height; radius: 3; color: modelData.color
                        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                    }
                }
                GText { Layout.preferredWidth: 38; horizontalAlignment: Text.AlignRight; text: modelData.text; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); font.weight: Font.Bold }
            }
        }
    }
    ColumnLayout {
        visible: c.showGraph
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            spacing: 10
            GText { text: "LAST 10 MIN"; color: Glass.textFaint; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.5 }
            Item { Layout.fillWidth: true }
            UiLegend { swatch: Pal.primary; text: "cpu" }
            UiLegend { swatch: Glass.cyan; text: "memory" }
        }
        LinesGraph {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(40, c.graphH)
            samples: c.samples
            colors: [Pal.primary, Glass.cyan]
            window: 600; lo: 0; hi: 100
        }
    }
    Item { Layout.fillHeight: true }
}
