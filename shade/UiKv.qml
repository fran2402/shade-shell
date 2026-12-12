import QtQuick
import QtQuick.Layouts

// Key / value row (design v2: labels left, values right in #d7dae0): ROW KEY in tracked caps.
Rectangle {
    id: k
    property string key: ""
    property string value: ""
    property color valueColor: Glass.textPrimary
    property bool filled: true

    Layout.fillWidth: true
    implicitHeight: 26
    radius: 4
    color: filled ? Glass.rowBg : "transparent"
    GText { x: 10; anchors.verticalCenter: parent.verticalCenter; text: k.key.toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1 }
    GText { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: k.value; color: k.valueColor; font.pixelSize: Glass.fs(12); font.weight: Font.Bold }
}
