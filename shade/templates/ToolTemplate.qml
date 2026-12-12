import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// TEMPLATE — a keyboard-first tool window (like the picker, 2FA, colour picker).
// 1. Copy to shade/MyTool.qml and rename `mytool` / "MyTool" below.
// 2. Register it in shell.qml:   MyTool { shell: root }
// 3. Bind a key in hyprland.lua: qs -c shade ipc call mytool toggle
// Everything you need is in DESIGN.md; `qs -c shade ipc call gallery toggle` shows it live.
Scope {
    id: tool
    required property var shell
    property bool open: false
    property string query: ""

    IpcHandler {
        target: "mytool"
        function toggle(): void { tool.open = !tool.open; }
        function hide(): void { tool.open = false; }
    }

    GlassWindow {
        open: tool.open
        namespace: "shade-mytool"           // must start with "shade" (blur layer rule)
        panelWidth: 520
        panelHeight: 360
        screen: tool.shell.focusedScreen()
        onDismissed: tool.open = false
        onOpened: field.input.forceActiveFocus()

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: Glass.padX
            anchors.rightMargin: Glass.padX
            anchors.topMargin: Glass.padY
            anchors.bottomMargin: Glass.padY
            spacing: Glass.s3

            UiTitle {
                icon: Glass.ic.sparkle; title: "My tool"; context: "what it does"
                UiBadge { text: "new"; solid: false; tint: Pal.primary }
            }

            UiField {
                id: field
                icon: Glass.ic.search
                placeholder: "type to filter"
                input.onTextChanged: tool.query = field.text
                input.Keys.onEscapePressed: tool.open = false
            }

            UiSection { icon: Glass.ic.list; label: "Results"; note: "3 items" }
            Repeater {
                model: ["first", "second", "third"]
                UiRow {
                    required property string modelData
                    required property int index
                    selected: index === 0
                    Ph { icon: Glass.ic.file; size: 14; color: Glass.textFaint }
                    GText { text: modelData; Layout.fillWidth: true }
                    GText { text: "detail"; color: Glass.textFaint; font.pixelSize: Glass.fsCaption }
                }
            }

            Item { Layout.fillHeight: true }
            UiHair {}
            Keycaps {
                Layout.fillWidth: true
                hints: [[["↑", "↓"], "select"], [["↵"], "run"], [["esc"], "close"]]
                status: tool.query ? "filter: " + tool.query : ""
            }
        }
    }
}
