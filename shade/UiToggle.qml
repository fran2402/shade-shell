import QtQuick

// Toggle (design v2 controls: 34 × 20, radius 4, square knob). Item.enabled disables it.
Rectangle {
    id: t
    property bool on: false
    property color onColor: Pal.primary
    property color knobInk: Pal.primaryInk          // the knob on the fill
    signal toggled()

    implicitWidth: 34
    implicitHeight: 20
    radius: 4
    color: on ? onColor : Glass.rowBg
    border.width: 1
    border.color: on ? onColor : Glass.ctrl
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.CheckBox
    Accessible.checked: on
    Rectangle {
        width: 12; height: 12; radius: 2
        anchors.verticalCenter: parent.verticalCenter
        x: t.on ? t.width - width - 4 : 4
        color: t.on ? t.knobInk : Glass.tick
        Behavior on x { NumberAnimation { duration: Glass.motionMs; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: t.toggled() }
}
