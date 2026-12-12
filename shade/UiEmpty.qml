import QtQuick
import QtQuick.Layouts

// Empty state (design v2: 30–36 px icon in the control-border grey, a quiet line under it),
// centred across the row.
Item {
    id: e
    property var icon: null
    property string text: ""
    property string sub: ""
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Ph { anchors.horizontalCenter: parent.horizontalCenter; visible: !!e.icon; icon: e.icon || Glass.ic.x; weight: "duotone"; size: 32; color: Glass.ctrl }
        GText { anchors.horizontalCenter: parent.horizontalCenter; text: e.text; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
        GText { anchors.horizontalCenter: parent.horizontalCenter; visible: e.sub !== ""; text: e.sub; color: Glass.tick; font.pixelSize: Glass.fs(10); font.weight: Font.DemiBold }
    }
}
