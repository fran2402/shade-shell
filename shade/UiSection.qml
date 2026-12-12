import QtQuick
import QtQuick.Layouts

// Section label (design v2, anatomy 3): icon + tracked caps, a note or controls on the right.
RowLayout {
    id: s
    property var icon: null
    property color tint: Glass.textMuted
    property string label: ""
    property string note: ""
    property color noteColor: Glass.textFaint
    default property alias trailing: tail.data

    Layout.fillWidth: true
    spacing: 8
    Ph { visible: !!s.icon; icon: s.icon || Glass.ic.x; weight: "duotone"; size: 15; color: s.tint }
    GText { text: s.label.toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(11); font.weight: Font.Bold; font.letterSpacing: 11 * 0.16 }
    Item { Layout.fillWidth: true }
    GText { visible: s.note !== ""; text: s.note; color: s.noteColor; font.pixelSize: Glass.fs(10); font.weight: Font.DemiBold; font.letterSpacing: 1 }
    RowLayout { id: tail; spacing: 6; Layout.fillWidth: false }
}
