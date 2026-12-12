import QtQuick

// A Phosphor icon from Glass.ic. Every icon in shade draws Bold (fill stays fill); `exact: true`
// keeps the asked weight — "regular" | "bold" | "fill" | "light" | "thin" | "duotone" (back layer
// at 20 % + front layer, the same way Phosphor's web font draws it) — for weight previews.
Item {
    id: ph
    property var icon: Glass.ic.x
    property string weight: "regular"
    property bool exact: false
    readonly property string shape: exact ? weight : weight === "fill" ? "fill" : "bold"
    property int size: 16
    property color color: Glass.textBody
    // Text.NativeRendering: FreeType's crisper, heavier strokes (the bar, matching its text); the default
    // scales smoothly in animated popups
    property int renderType: Text.QtRendering
    // emboldened once more (Qt's synthetic bold over the Bold face): as heavy as waybar drew Phosphor-Bold
    property bool heavy: false
    implicitWidth: size
    implicitHeight: size

    readonly property string family: ({ regular: Glass.phRegular, bold: Glass.phBold, fill: Glass.phFill,
                                        light: Glass.phLight, thin: Glass.phThin, duotone: Glass.phDuotone })[shape]
    Text {
        anchors.centerIn: parent
        visible: ph.shape === "duotone"
        text: ph.icon ? ph.icon[1] : ""
        color: ph.color
        opacity: 0.2
        font.family: Glass.phDuotone
        font.styleName: ""          // else qt6ct's "Regular" blocks the emboldening
        font.weight: ph.heavy ? Font.Bold : Font.Normal
        font.pixelSize: ph.size
        renderType: ph.renderType
    }
    Text {
        anchors.centerIn: parent
        text: !ph.icon ? "" : ph.shape === "duotone" ? ph.icon[2] : ph.icon[0]
        color: ph.color
        font.family: ph.family
        font.styleName: ""          // else qt6ct's "Regular" blocks the emboldening
        font.weight: ph.heavy ? Font.Bold : Font.Normal
        font.pixelSize: ph.size
        renderType: ph.renderType
    }
}
