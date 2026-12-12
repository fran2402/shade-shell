import QtQuick
import QtQuick.Layouts

// A desktop / idle card: a UiPanel whose children stack in a padded column.
// Start it with a UiTitle; `clickable` makes the whole card a button.
UiPanel {
    id: card
    default property alias content: col.data
    property alias spacing: col.spacing
    property int pad: Glass.s4
    property bool clickable: false
    signal clicked()

    Layout.preferredWidth: 372
    implicitHeight: col.implicitHeight + 2 * pad

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: card.pad
        spacing: 10
    }
    MouseArea {
        anchors.fill: parent
        enabled: card.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }
}
