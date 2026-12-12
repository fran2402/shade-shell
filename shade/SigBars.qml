import QtQuick

// Four rising bars for Wi-Fi signal strength (0–100 → 0–4 lit).
Row {
    id: s
    property int signal: 0
    property color lit: Glass.textBody
    property int barWidth: 3
    property int h: 12
    readonly property int level: signal >= 75 ? 4 : signal >= 50 ? 3 : signal >= 25 ? 2 : signal > 0 ? 1 : 0

    spacing: 2
    height: h

    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: s.barWidth
            height: s.h * (index + 1) / 4
            radius: 1
            color: index < s.level ? s.lit : Glass.ctrl
        }
    }
}
