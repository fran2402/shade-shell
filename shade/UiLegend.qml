import QtQuick

// Chart legend entry (design v2: 9–10 px, a small square swatch).
Row {
    id: l
    property color swatch: Pal.primary
    property string text: ""
    property color textColor: Glass.textFaint
    spacing: 5
    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 1; color: l.swatch }
    GText { anchors.verticalCenter: parent.verticalCenter; text: l.text; color: l.textColor; font.pixelSize: Glass.fs(10) }
}
