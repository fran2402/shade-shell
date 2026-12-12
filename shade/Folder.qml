import QtQuick
import QtQuick.Shapes
import Quickshell

// A desktop folder (Desk.qml, top right): folder outline like the cards', frosted glass inside
// (blurred by the shade-blur layer rule like the cards), its own icon in the middle and the
// name below, all tinted in one of the wallpaper's accents. A click opens it in shade-files (like SUPER+E).
Item {
    id: f
    property string name
    property string path
    property var icon: null
    property color tint: Pal.primary

    implicitWidth: 76
    implicitHeight: 72

    readonly property bool hot: area.containsMouse

    Shape {
        id: shape
        width: 54
        height: 42
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        preferredRendererType: Shape.CurveRenderer
        // back with the tab
        ShapePath {
            strokeColor: f.hot ? Qt.lighter(f.tint, 1.25) : f.tint
            strokeWidth: Glass.borderWidth
            fillColor: Qt.rgba(f.tint.r, f.tint.g, f.tint.b, f.hot ? 0.28 : 0.14)
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M 5 1 H 18 Q 21 1 22 3 L 24 6 H 48 Q 52 6 52 10 V 37 Q 52 41 48 41 H 5 Q 1 41 1 37 V 5 Q 1 1 5 1 Z" }
        }
        // front flap
        ShapePath {
            strokeColor: f.hot ? Qt.lighter(f.tint, 1.25) : f.tint
            strokeWidth: Glass.borderWidth
            fillColor: "transparent"
            PathSvg { path: "M 1 15 Q 1 11 5 11 H 48 Q 52 11 52 15" }
        }
    }
    Ph {
        weight: "bold"
        anchors.horizontalCenter: shape.horizontalCenter
        y: shape.y + 17
        icon: f.icon
        color: f.hot ? Qt.lighter(f.tint, 1.25) : f.tint
        size: 16
    }
    GText {
        anchors.top: shape.bottom
        anchors.topMargin: 5
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: f.name
        color: Glass.textPrimary
        font.pixelSize: Glass.fs(11)
        elide: Text.ElideRight
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached(["shade-files", f.path])
    }
}
