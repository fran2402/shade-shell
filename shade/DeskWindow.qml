import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// A desktop-widget window (Desk.qml): transparent, on the wallpaper under windows,
// input only where the cards are. Cards go straight inside; they stack in a column.
PanelWindow {
    property bool typing: false             // true: a click can give it the keyboard (notes)
    default property alias content: col.data
    exclusionMode: ExclusionMode.Normal      // stay clear of the bars
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight
    mask: Region { item: col }
    WlrLayershell.namespace: "shade-desk"   // blurred via hyprland's shade-blur rule
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    ColumnLayout { id: col; spacing: 16 }
}
