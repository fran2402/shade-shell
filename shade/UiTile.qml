import QtQuick
import QtQuick.Layouts

// Tile (design v2: radius 4, row colour): quick settings, power profiles, links. On: a step
// lighter with a Glass.selOutline border and the icon in `tint`. `centered` stacks icon, label, sub.
Rectangle {
    id: t
    property var icon: null
    property string label: ""
    property string sub: ""
    property bool on: false
    property bool available: true
    property bool centered: false
    property color tint: Pal.primary
    property color iconColor: on ? tint : Glass.textFaint
    signal clicked()
    signal rightClicked()

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 16
    radius: 4
    opacity: available ? 1 : 0.4
    color: on ? Glass.selBg : ma.containsMouse ? Glass.hoverBg : Glass.rowBg
    border.width: on ? Glass.selOutline : 0
    border.color: t.tint
    UiReveal { enabled: Glass.reveal && t.available }

    ColumnLayout {
        id: col
        x: t.centered ? 6 : 10
        y: 8
        width: t.width - 2 * x
        spacing: 1
        Ph { Layout.alignment: t.centered ? Qt.AlignHCenter : Qt.AlignLeft; Layout.bottomMargin: 4; visible: !!t.icon; icon: t.icon || Glass.ic.x; weight: "duotone"; size: 15; color: t.iconColor }
        GText { Layout.fillWidth: true; horizontalAlignment: t.centered ? Text.AlignHCenter : Text.AlignLeft; text: t.label; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); font.weight: Font.Bold; elide: Text.ElideRight }
        GText { Layout.fillWidth: true; visible: t.sub !== ""; horizontalAlignment: t.centered ? Text.AlignHCenter : Text.AlignLeft; text: t.sub; color: Glass.textFaint; font.pixelSize: Glass.fs(10); font.weight: Font.DemiBold; elide: Text.ElideRight }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: t.available
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? t.rightClicked() : t.clicked()
    }
}
