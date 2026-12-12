import QtQuick

// Utility window (colour picker, 2FA, emoji & icon picker, clipboard, gallery): grows out of
// the wallpaper frame's bottom edge at its right end (EdgePopup), keyboard-exclusive, a click
// outside emits dismissed(). Children fill the body; give them their own Glass.padX/padY.
EdgePopup {
    property int panelWidth: 860
    property int panelHeight: 560

    edge: "bottom"
    along: -1
    bodyLength: panelWidth
    bodyDepth: panelHeight
    pad: 0
    namespace: "shade-tool"
    exclusiveFocus: true
}
