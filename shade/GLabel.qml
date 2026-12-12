import QtQuick
import QtQuick.Layouts

// Section header: duotone icon tinted with an accent, 11 px UPPERCASE label tracked 0.16 em,
// and an optional quiet note on the right ("click to copy").
RowLayout {
    id: l
    property var icon: null
    property color tint: Glass.blue
    property string text: ""
    property string note: ""
    spacing: Glass.s2
    Ph { visible: !!l.icon; icon: l.icon || Glass.ic.x; weight: "duotone"; size: 16; color: l.tint }
    GText {
        text: l.text.toUpperCase()
        color: Glass.textMuted
        font.pixelSize: Glass.fs(11)
        font.weight: Font.Bold
        font.letterSpacing: 11 * 0.16
    }
    Item { Layout.fillWidth: true }
    GText { visible: !!l.note; text: l.note; color: Glass.textFaint; font.pixelSize: Glass.fs(11); font.weight: Font.DemiBold }
}
