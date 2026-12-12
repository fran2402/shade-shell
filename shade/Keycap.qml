import QtQuick

// One key: rounded cap with a 2 px bottom edge, Maple Mono Bold.
Rectangle {
    id: cap
    property string text: ""
    implicitWidth: Math.max(20, t.implicitWidth + 12)
    implicitHeight: 20
    radius: 4
    color: Glass.line
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottomMargin: 2 }
        height: parent.height - 2
        radius: 4
        color: Qt.rgba(0x30 / 255, 0x34 / 255, 0x3c / 255, 1)
        border.width: 1
        border.color: Glass.line
        GText {
            id: t
            anchors.centerIn: parent
            text: cap.text
            color: Glass.textPrimary
            font.pixelSize: Glass.fs(10)
            font.weight: Font.ExtraBold
        }
    }
}
