import QtQuick
import QtQuick.Layouts

// A row (side bar: column) of bar modules by id (Bar.qml); a module that isn't `wanted` right
// now (an empty title, no updates, nothing playing) takes no space.
GridLayout {
    id: row
    required property var bar              // the bar window: side, module(id)
    property var ids: []
    flow: bar.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
    rowSpacing: 0
    columnSpacing: 0
    Repeater {
        model: row.ids
        Loader {
            required property string modelData
            sourceComponent: row.bar.module(modelData)
            visible: !!item && item.wanted !== false
            Layout.alignment: Qt.AlignCenter
        }
    }
}
