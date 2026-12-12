import QtQuick
import QtQuick.Layouts

// A quiet wrapped line inside a card or panel: loading, errors, hints. Use UiEmpty for a
// centred empty state with an icon.
GText {
    color: Glass.textFaint
    font.pixelSize: Glass.fsBody
    wrapMode: Text.Wrap
    Layout.fillWidth: true
}
