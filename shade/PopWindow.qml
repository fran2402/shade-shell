import QtQuick

// One bar popover (Popovers.qml): grows out of the wallpaper frame edge next to the bar
// module that opened it (EdgePopup), holding one panel (design v2). Esc closes; the panel may
// define key(k, text, modifiers) for its own keys (return true when handled).
EdgePopup {
    id: pw

    required property var pop
    required property string name
    property Component content
    readonly property var panel: loader.item
    readonly property bool shown: pop.current === name

    open: shown
    screen: pop.screen
    namespace: "shade-pop"
    // a panel that hands input to a window behind its cutout keeps the popover open on that click
    grabFocus: pop.pinned && !(panel && panel.holdsFocus)
    cutout: panel && panel.cutout ? panel.cutout : null
    cutoutRadius: panel && panel.cutoutRadius ? panel.cutoutRadius : 0
    cutoutOpen: !!panel && panel.cutoutOpen !== false
    pad: Glass.padX
    bodyLength: (vertical ? (panel ? panel.implicitHeight : 100) : (panel ? panel.width : 300)) + 2 * pad
    bodyDepth: (vertical ? (panel ? panel.width : 300) : (panel ? panel.implicitHeight : 100)) + 2 * pad

    onDismissed: pop.close()
    onOpened: keys.forceActiveFocus()

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { pw.pop.close(); event.accepted = true; return; }
            if (pw.panel && pw.panel.key && pw.panel.key(event.key, event.text, event.modifiers)) event.accepted = true;
        }
        Loader {
            id: loader
            sourceComponent: pw.content
            onLoaded: if (item.hasOwnProperty("host")) item.host = pw     // panels that need their window
        }
    }
}
