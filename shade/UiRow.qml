import QtQuick
import QtQuick.Layouts

// A list row (design v2, anatomy 4): flat, hover and the selected one a step lighter.
Rectangle {
    id: r
    default property alias content: row.data
    property bool selected: false
    property bool interactive: true
    property int pad: 10
    property alias spacing: row.spacing
    readonly property bool hovered: ma.containsMouse
    signal clicked()
    signal rightClicked()

    Layout.fillWidth: true
    implicitHeight: 30
    radius: 4
    color: selected ? Glass.selBg : (interactive && ma.containsMouse ? Glass.hoverBg : "transparent")
    UiReveal { enabled: Glass.reveal && r.interactive }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: r.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? r.rightClicked() : r.clicked()
    }
    RowLayout { id: row; anchors.fill: parent; anchors.leftMargin: r.pad; anchors.rightMargin: r.pad; spacing: 10 }
}
