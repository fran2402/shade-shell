import QtQuick

// The glass surface: every window, popover, dialog and desktop card is one of these.
// Clear over Hyprland's blur (`^shade` layer rule), Hyprland's outline colour and rounding.
// `solid` is for surfaces over a frozen screenshot, where nothing blurs behind them.
Rectangle {
    property bool solid: false
    color: solid ? Glass.panelSolid : Glass.panel
    radius: Glass.rWindow
    border.width: Glass.borderWidth
    border.color: Glass.border
}
