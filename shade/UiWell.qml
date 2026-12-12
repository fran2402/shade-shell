import QtQuick
import QtQuick.Layouts

// The well: the one hero surface per view (design v2, anatomy 2), and the stage of a chart —
// styled like the 2FA code card: see-through white on the glass, no border, window rounding.
Rectangle {
    id: w
    default property alias content: col.data
    property int pad: 12
    property alias spacing: col.spacing

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 2 * pad
    radius: Glass.rControl
    color: Glass.well
    ColumnLayout { id: col; x: w.pad; y: w.pad; width: w.width - 2 * w.pad; spacing: 8 }
}
