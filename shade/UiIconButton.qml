import QtQuick

// Icon button (design v2 controls: 32, radius 4); `on` = a toggled one (primary), `tint` colours
// the glyph (red for power).
Rectangle {
    id: b
    property var icon: null
    property color tint: Glass.textBody
    property bool on: false
    property int size: 32
    property string tip: ""
    signal clicked()

    implicitWidth: size
    implicitHeight: size
    radius: 4
    color: on ? Glass.soft(Pal.primary, 0.16) : ma.containsMouse ? Glass.hoverBg : Glass.rowBg
    border.width: on ? Glass.selOutline : ma.containsMouse ? 0 : 1
    border.color: on ? Pal.primary : Glass.ctrl
    UiReveal {}
    Accessible.role: Accessible.Button
    Accessible.name: tip
    Ph { anchors.centerIn: parent; icon: b.icon || Glass.ic.x; weight: "regular"; size: Math.round(b.size / 2); color: b.on ? Pal.primary : b.tint }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
