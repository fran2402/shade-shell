import QtQuick
import QtQuick.Layouts

// One module on the bar (Bar.qml): its content in a row (a column on the side bar), the hover
// surface with reveal (DESIGN.md rule 2), and the clicks. `pop` names the popover it opens
// (Popovers.qml): a left click toggles it, and the panel grows out of the frame next to it.
// Box model as waybar's: `pad` inside the hover surface, `margin` outside it.
Item {
    id: it

    required property var bar              // the bar window (Bar.qml: screen, side, pops, offset)
    property string pop: ""
    property bool interactive: true
    property bool wanted: true              // false: takes no space on the bar (Bar.qml ModuleRow)
    property bool alert: false              // a red pill, blinking (the battery when nearly empty)
    property real padX: bar.side ? 0 : Glass.fs(12)
    property real padY: bar.side ? Glass.fs(7) : Glass.fs(5)
    property real marginX: bar.side ? 0 : Glass.fs(4)
    property real marginY: bar.side ? Glass.fs(2) : 0
    property real spacing: Glass.fs(8)      // between icon and text (waybar: a space)
    default property alias content: box.data
    readonly property var screen: bar.screen
    readonly property bool hovered: ma.containsMouse

    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal scrolled(int steps)              // + up, - down

    // the side bar's modules are as wide as the bar
    implicitWidth: (bar.side ? Math.max(box.implicitWidth + 2 * padX, bar.thick) : box.implicitWidth + 2 * padX) + 2 * marginX
    implicitHeight: box.implicitHeight + 2 * padY + 2 * marginY

    // the popover's spot: this module's centre along the frame edge it sits on
    function along() {
        const p = it.mapToItem(null, width / 2, height / 2);
        return bar.offset + (bar.side ? p.y : p.x);
    }
    Component.onCompleted: if (pop) bar.pops.spot(pop, it)
    Component.onDestruction: if (pop) bar.pops.unspot(pop, it)

    Item {
        id: pill
        anchors.fill: parent
        anchors.leftMargin: it.marginX
        anchors.rightMargin: it.marginX
        anchors.topMargin: it.marginY
        anchors.bottomMargin: it.marginY

        Rectangle {
            anchors.fill: parent
            radius: Glass.rControl
            color: it.interactive && ma.containsMouse ? Glass.hoverBg : "transparent"
            Behavior on color { ColorAnimation { duration: Glass.motionMs } }
            UiReveal { enabled: Glass.reveal && it.interactive }
        }
        Rectangle {
            anchors.fill: parent
            radius: Glass.rControl
            visible: it.alert
            color: Glass.soft(Glass.red, 0.35)
            SequentialAnimation on opacity {
                running: it.alert && !Glass.reducedMotion
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 500 }
                NumberAnimation { to: 1; duration: 500 }
            }
        }

        GridLayout {
            id: box
            anchors.centerIn: parent
            flow: it.bar.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
            rowSpacing: it.spacing
            columnSpacing: it.spacing
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            enabled: it.interactive
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) it.rightClicked();
                else if (mouse.button === Qt.MiddleButton) it.middleClicked();
                else {
                    if (it.pop) it.bar.pops.toggle(it.pop, it);
                    it.clicked();
                }
            }
            onWheel: wheel => { if (wheel.angleDelta.y) it.scrolled(wheel.angleDelta.y > 0 ? 1 : -1); }
        }
    }
}
