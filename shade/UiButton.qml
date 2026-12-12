import QtQuick

// Button (design v2 controls, radius 4): kind default | primary | ok | danger | forget | ghost;
// size 28 (small) · 36 · 44. Hover: a step lighter, no border; primary is the wallpaper's
// primary (Pal), ok / danger keep their meaning.
Rectangle {
    id: b
    property string text: ""
    property var icon: null
    property string kind: "default"
    property int size: 28
    signal clicked()

    readonly property bool filled: kind === "primary" || kind === "ok" || kind === "danger"
    readonly property color accent: kind === "primary" ? Pal.primary : kind === "ok" ? Glass.green : kind === "danger" ? Glass.red : Glass.textPrimary
    readonly property color ink: kind === "primary" ? Pal.primaryInk : filled ? Glass.ink : kind === "forget" ? Glass.red : Glass.textPrimary

    implicitWidth: row.implicitWidth + (size >= 36 ? 28 : 20)
    implicitHeight: size
    radius: 4
    opacity: enabled ? 1 : 0.4
    color: filled ? (ma.pressed ? Qt.darker(accent, 1.12) : ma.containsMouse ? Qt.lighter(accent, 1.08) : accent)
                  : kind === "ghost" ? (ma.containsMouse ? Glass.hoverBg : "transparent")
                  : (ma.pressed ? Glass.well : ma.containsMouse ? Glass.hoverBg : Glass.rowBg)
    border.width: filled || kind === "ghost" || ma.containsMouse ? 0 : 1
    border.color: Glass.ctrl
    UiReveal {}
    Accessible.role: Accessible.Button
    Accessible.name: text
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Ph { visible: !!b.icon; icon: b.icon || Glass.ic.x; weight: "bold"; size: 14; color: b.ink; anchors.verticalCenter: parent.verticalCenter }
        GText { visible: b.text !== ""; text: b.text; color: b.ink; font.pixelSize: Glass.fs(12); font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
