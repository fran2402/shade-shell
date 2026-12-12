import QtQuick
import QtQuick.Layouts

// Segmented bar (design v2 feedback: segmented · countdown): `count` cells, the first
// value × count lit in `fill` (or colorAt(i, n)), the rest on the track colour.
Item {
    id: g
    property int count: 24
    property real value: 0
    property color fill: Pal.primary
    property var colorAt: null
    property int h: 8
    property int gap: 2
    readonly property int lit: Math.round(Math.max(0, Math.min(1, value)) * count)

    Layout.fillWidth: true
    implicitHeight: h
    Repeater {
        model: g.count
        Rectangle {
            required property int index
            readonly property real w: (g.width - g.gap * (g.count - 1)) / g.count
            x: index * (w + g.gap)
            width: w; height: g.h; radius: 1
            color: index < g.lit ? (g.colorAt ? g.colorAt(index, g.count) : g.fill) : Glass.ctrl
        }
    }
}
