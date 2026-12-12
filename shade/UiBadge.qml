import QtQuick

// Badge (design v2: radius 2, caps): solid = colour fill with ink text, else a soft tint.
Rectangle {
    id: b
    property string text: ""
    property color tint: Glass.green
    property bool solid: true

    implicitWidth: t.implicitWidth + 10
    implicitHeight: 16
    radius: 2
    color: solid ? tint : Glass.soft(tint, 0.18)
    GText { id: t; anchors.centerIn: parent; text: b.text.toUpperCase(); color: b.solid ? Glass.ink : b.tint; font.pixelSize: Glass.fs(9); font.weight: Font.ExtraBold; font.letterSpacing: 0.9 }
}
