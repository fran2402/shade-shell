import QtQuick
import QtQuick.Layouts

// Footer: keycap hints on the left, a status line on the right.
//   hints: [[["↑", "↓"], "select"], [["↵"], "copy"], [["esc"], "close"]]
RowLayout {
    id: k
    property var hints: []
    property string status: ""
    property color statusColor: Glass.textFaint
    spacing: Glass.s4
    Repeater {
        model: k.hints
        Row {
            required property var modelData
            spacing: Glass.s1
            Repeater {
                model: modelData[0]
                Keycap { required property var modelData; text: modelData }
            }
            GText {
                text: modelData[1]
                color: Glass.textMuted
                font.pixelSize: Glass.fs(11)
                leftPadding: Glass.s1
                height: 20
            }
        }
    }
    Item { Layout.fillWidth: true }
    GText { text: k.status; color: k.statusColor; font.pixelSize: Glass.fs(11); elide: Text.ElideLeft; Layout.maximumWidth: 640 }
}
