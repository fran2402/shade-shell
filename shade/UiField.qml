import QtQuick
import QtQuick.Layouts

// Text field (design v2: well colour, 1 px control border, the primary border while focused).
// `input` is the TextInput itself (input.onAccepted, input.forceActiveFocus()); `icon` puts a
// Phosphor glyph in front (search fields).
Rectangle {
    id: f
    property alias input: ti
    property alias text: ti.text
    property string placeholder: ""
    property bool secret: false
    property var icon: null
    property int fontSize: Glass.fsLarge

    Layout.fillWidth: true
    implicitHeight: 34
    radius: Glass.rControl
    color: Glass.well
    border.width: 1
    border.color: ti.activeFocus ? Pal.primary : Glass.ctrl

    Ph {
        id: glyph
        visible: !!f.icon
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        icon: f.icon || Glass.ic.x
        size: f.fontSize + 2
        color: Glass.textFaint
    }
    TextInput {
        id: ti
        anchors.fill: parent
        anchors.leftMargin: f.icon ? glyph.x + glyph.width + 8 : 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: Glass.textPrimary
        selectionColor: Glass.soft(Pal.primary, 0.35)
        selectedTextColor: Glass.textPrimary
        font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
        font.pixelSize: f.fontSize
        echoMode: f.secret ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        selectByMouse: true
        activeFocusOnTab: true
        clip: true
        GText {
            visible: !ti.text
            anchors.verticalCenter: parent.verticalCenter
            text: f.placeholder
            color: Glass.textFaint
            font.pixelSize: f.fontSize
            font.weight: Font.DemiBold
        }
    }
}
