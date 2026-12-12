import QtQuick

// A small clickable icon for the desktop widgets (mail actions, refresh). Lights up on hover.
Item {
    id: b
    property var icon: null
    property color tint: Pal.primary
    property bool filledIcon: false
    property string tip
    signal clicked()

    implicitWidth: glyph.implicitWidth
    implicitHeight: glyph.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: tip

    Ph {
        id: glyph
        anchors.centerIn: parent
        icon: b.icon
        weight: (b.filledIcon) ? "fill" : "bold"
        color: area.containsMouse ? b.tint : Glass.textFaint
        size: 13
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -5
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
