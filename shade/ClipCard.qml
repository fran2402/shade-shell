import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Clipboard (desk widget): the latest clipse entries (pinned first), as many as fit. Tap one to
// copy it again; the title's ↗ opens the full history (SUPER+V).
UiCard {
    id: c
    Layout.preferredWidth: 320
    spacing: 8

    FileView {
        id: hist
        path: Quickshell.env("HOME") + "/.config/clipse/clipboard_history.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property var entries: {
        let all = [];
        try { all = JSON.parse(hist.text()).clipboardHistory || []; } catch (e) {}
        return all.filter(e => e.pinned).concat(all.filter(e => !e.pinned));
    }
    function isImage(e) { return !!e.filePath && e.filePath !== "null"; }
    function copy(e) {
        if (isImage(e)) Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", e.filePath]);
        else Quickshell.execDetached(["wl-copy", "--", e.value]);
        copied = e.value;
        copiedReset.restart();
    }
    property string copied: ""
    Timer { id: copiedReset; interval: 1500; onTriggered: c.copied = "" }
    readonly property int rows: limit <= 0 ? 5 : Math.max(1, Math.floor((room - 24) / 38))

    UiTitle {
        icon: Glass.ic.clipboard; title: "Clipboard"; context: c.entries.length ? c.entries.length + " saved" : ""
        DeskIcon { icon: Glass.ic.openOut; tip: "Open the history"; onClicked: Quickshell.execDetached(["qs", "-c", "shade", "ipc", "call", "clipboard", "toggle"]) }
    }
    UiNote { visible: c.entries.length === 0; text: "Nothing copied yet." }
    Repeater {
        model: c.entries.slice(0, c.rows)
        Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 32
            radius: Glass.rControl
            color: c.copied === modelData.value ? Glass.selBg : ma.containsMouse ? Glass.hoverBg : Glass.rowBg
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                spacing: 8
                Ph { visible: row.modelData.pinned || c.isImage(row.modelData); icon: c.isImage(row.modelData) ? Glass.ic.image : Glass.ic.pin; size: 12; color: Glass.textMuted; weight: "bold" }
                GText {
                    Layout.fillWidth: true
                    text: c.isImage(row.modelData) ? "image" : row.modelData.value.replace(/\s+/g, " ").trim()
                    color: Glass.textBody; font.pixelSize: Glass.fs(12); elide: Text.ElideRight
                }
                GText { visible: c.copied === row.modelData.value; text: "copied"; color: Pal.primary; font.pixelSize: Glass.fs(10); font.weight: Font.Bold }
            }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.copy(row.modelData) }
        }
    }
    Item { Layout.fillHeight: true }
}
