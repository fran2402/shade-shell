import QtQuick
import QtQuick.Layouts

// A desktop / idle card: a UiPanel whose children stack in a padded column; `limit` fixes its height.
// Start it with a UiTitle; `clickable` makes the whole card a button.
UiPanel {
    id: card
    default property alias content: col.data
    property alias spacing: col.spacing
    property int pad: Glass.s4
    property bool clickable: false
    signal clicked()

    // a fixed height (a resized desk widget): 0 = as tall as the content. Content reads `room`
    // (the height inside the padding) to choose what fits; whatever still overflows is clipped
    property real limit: 0
    readonly property real room: limit > 0 ? limit - 2 * pad : Infinity

    Layout.preferredWidth: 372
    implicitHeight: limit > 0 ? limit : col.implicitHeight + 2 * pad
    clip: limit > 0

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: card.pad
        spacing: 10
    }
    // under the content: a button inside the card keeps its own clicks
    MouseArea {
        anchors.fill: parent
        z: -1
        enabled: card.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }
}
