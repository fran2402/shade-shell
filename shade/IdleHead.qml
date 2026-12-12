import QtQuick
import QtQuick.Layouts

// Card title on the idle screen (design v2 title row): a Phosphor icon and the TITLE in the
// wallpaper accent (Pal), the note on the right. `dot` is kept for old callers and unused.
RowLayout {
    id: h
    property string title
    property string note
    property color dot: Pal.primary
    property color noteColor: Glass.textFaint
    readonly property var icons: ({ "this week": Glass.ic.calendarDots, "cpu": Glass.ic.cpu, "memory": Glass.ic.memory,
                                     "network": Glass.ic.network, "disks": Glass.ic.drives, "cores": Glass.ic.cpu,
                                     "system": Glass.ic.gear, "mail": Glass.ic.envelope, "weather": Glass.ic.sun,
                                     "rain radar": Glass.ic.cloudRain, "word of the day": Glass.ic.book })
    Layout.fillWidth: true
    spacing: 8
    Ph { visible: !!h.icons[h.title]; icon: h.icons[h.title] || Glass.ic.x; weight: "duotone"; size: 15; color: Pal.primary }
    GText { text: h.title.toUpperCase(); color: Pal.primary; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold; font.letterSpacing: 12 * 0.16 }
    Item { Layout.fillWidth: true }
    GText { text: h.note; color: h.noteColor; font.pixelSize: Glass.fs(11); font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.maximumWidth: 260 }
}
