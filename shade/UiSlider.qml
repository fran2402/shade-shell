import QtQuick
import QtQuick.Layouts

// Slider (shade design; the shade apps' Slide is the same): a framed track, the fill inset inside
// it in the wallpaper's tertiary colour, a Phosphor icon at the fill's start in its ink, and the
// readout in a box of its own on the right. Three looks:
//   continuous, above 0: the fill up to the value
//   continuous, at 0:    only a grey square around the icon
//   discrete (`steps`):  a dot per step; dots under the fill in ink, the current one a ring
// Pass `fill: Glass.tick` for muted / off. Drag, click or scroll anywhere on the track; emits
// moved(0..1). With `iconClickable` the icon is a button of its own (mute) and emits iconClicked().
Item {
    id: s
    property real value: 0
    property color fill: Pal.tertiary
    property color ink: Qt.colorEqual(fill, Pal.tertiary) ? Pal.tertiaryInk : Glass.ink   // on the fill
    property real step: steps > 1 ? 1 / (steps - 1) : 0.05
    property int steps: 0                 // > 1: discrete, a dot per step
    property var icon: null
    property color iconColor: atZero ? Pal.tertiary : ink
    property bool iconClickable: false
    property string readout: Math.round(v * 100) + "%"
    readonly property real v: Math.max(0, Math.min(1, value))
    readonly property bool discrete: steps > 1
    readonly property bool atZero: !discrete && v <= 0
    readonly property int inset: 4
    signal moved(real v)
    signal iconClicked()

    Layout.fillWidth: true
    implicitHeight: 30
    Accessible.role: Accessible.Slider

    function quant(x) { return discrete ? Math.round(x * (steps - 1)) / (steps - 1) : x; }

    Rectangle {
        id: track
        width: s.width - box.width - 6
        height: s.height
        radius: Glass.rControl
        color: Glass.well
        border.width: 1
        border.color: Glass.ctrl

        readonly property real innerW: width - 2 * s.inset
        readonly property real boxW: height - 2 * s.inset
        readonly property real dot0: s.inset + (s.icon ? boxW + 6 : 11)
        readonly property real dotN: width - s.inset - 11
        function dotX(i) { return s.steps > 1 ? dot0 + (dotN - dot0) * i / (s.steps - 1) : dot0; }
        readonly property int cur: Math.round(s.v * Math.max(0, s.steps - 1))

        Rectangle {
            id: bar
            x: s.inset
            y: s.inset
            height: track.height - 2 * s.inset
            width: s.discrete ? track.dotX(track.cur) + 7 - s.inset
                 : s.atZero ? (s.icon ? track.boxW : 0)
                 : Math.max(s.icon ? track.boxW : 4, track.innerW * s.v)
            radius: Glass.rControl - 1
            color: s.atZero ? Glass.tick : s.fill
        }
        Ph {
            id: glyph
            visible: !!s.icon
            x: s.inset + (track.boxW - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            icon: s.icon || Glass.ic.x
            size: 15
            color: s.iconColor
        }
        Repeater {
            model: s.discrete ? s.steps : 0
            delegate: Rectangle {
                required property int index
                readonly property bool here: index === track.cur
                width: here ? 8 : 4
                height: width
                radius: width / 2
                x: track.dotX(index) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: here ? s.fill : index < track.cur ? s.ink : Qt.rgba(1, 1, 1, 0.14)
                border.width: here ? 2 : 0
                border.color: s.ink
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function at(x) {
                const f = s.discrete ? (x - track.dot0) / (track.dotN - track.dot0) : (x - s.inset) / track.innerW;
                return s.quant(Math.max(0, Math.min(1, f)));
            }
            function onIcon(x) { return s.iconClickable && !!s.icon && x < s.inset + track.boxW + 2; }
            onPressed: mouse => { if (!onIcon(mouse.x)) s.moved(at(mouse.x)); }
            onClicked: mouse => { if (onIcon(mouse.x)) s.iconClicked(); }
            onPositionChanged: mouse => { if (pressed && !onIcon(mouse.x)) s.moved(at(mouse.x)); }
            onWheel: wheel => s.moved(s.quant(Math.max(0, Math.min(1, s.v + (wheel.angleDelta.y > 0 ? s.step : -s.step)))))
        }
    }
    Rectangle {
        id: box
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(44, readoutText.implicitWidth + 14)
        height: s.height - 6
        radius: Glass.rControl
        color: Glass.well
        GText {
            id: readoutText
            anchors.centerIn: parent
            text: s.readout
            font.pixelSize: Glass.fsBody
            font.weight: Glass.wStrong
        }
    }
}
