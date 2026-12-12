import QtQuick
import QtQuick.Layouts

// Popup title row (design v2, "popup anatomy" 1): duotone icon and the TITLE in the tool's
// identity colour, the context after it, status on the right (children go there).
RowLayout {
    id: t
    property var icon: null
    property color tint: Pal.primary
    property string title: ""
    property string context: ""
    default property alias trailing: tail.data

    Layout.fillWidth: true
    spacing: 8
    Ph { visible: !!t.icon; icon: t.icon || Glass.ic.x; weight: "duotone"; size: 15; color: t.tint }
    GText { text: t.title.toUpperCase(); color: t.tint; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold; font.letterSpacing: 12 * 0.16 }
    GText { Layout.fillWidth: true; text: t.context; color: Glass.textMuted; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold; elide: Text.ElideRight }
    RowLayout { id: tail; spacing: 8; Layout.fillWidth: false }
}
