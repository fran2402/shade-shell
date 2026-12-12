import QtQuick

// Button for the screenshot tool bars (Shot.qml): icon, optional 9 px label, on / primary states.
// Primary (copy) is the wallpaper's primary with its ink; "on" is a step lighter, its icon in
// the primary (Pal); hover a step lighter.
Rectangle {
    id: bb
    property var icon: Glass.ic.x
    property string label: ""
    property bool on: false
    property bool primary: false
    property color tint: Glass.textBody
    property int size: 48
    signal clicked()
    width: size; height: size
    radius: Glass.rControl
    color: primary ? (bbArea.containsMouse ? Qt.lighter(Pal.primary, 1.08) : Pal.primary)
                   : on ? Glass.selBg : bbArea.containsMouse ? Glass.hoverBg : "transparent"
                   UiReveal {}
    readonly property color fg: primary ? Pal.primaryInk : on ? Pal.primary : tint
    Column {
        anchors.centerIn: parent
        spacing: 3
        Ph { anchors.horizontalCenter: parent.horizontalCenter; icon: bb.icon; size: bb.label ? 20 : 18; color: bb.fg; weight: bb.on || bb.primary ? "bold" : "regular" }
        GText { visible: !!bb.label; anchors.horizontalCenter: parent.horizontalCenter; text: bb.label; font.pixelSize: Glass.fs(9)
                font.weight: bb.on || bb.primary ? Font.Bold : Font.DemiBold; color: bb.fg }
    }
    MouseArea { id: bbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.clicked() }
}
