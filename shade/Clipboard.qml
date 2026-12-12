import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Clipboard history (SUPER+V → `qs -c shade ipc call clipboard toggle`). clipse keeps
// recording in the background (`clipse -listen` in hyprland.lua); this reads and edits its
// history (~/.config/clipse/clipboard_history.json) and shows real previews: images as
// pictures, text in full.
//   type to filter · ↑↓ pick · Enter copy and close · Del remove · Ctrl+P pin · Esc close
Scope {
    id: cb
    required property var shell
    property bool open: false
    property string query: ""
    property int sel: 0

    readonly property string file: Quickshell.env("HOME") + "/.config/clipse/clipboard_history.json"
    readonly property var all: store.clipboardHistory || []
    // pinned first, then newest first (clipse keeps the newest at the top)
    readonly property var shown: {
        const q = query.toLowerCase();
        const hit = all.filter(e => !q || (isImage(e) ? "image " + e.value : e.value).toLowerCase().includes(q));
        return hit.filter(e => e.pinned).concat(hit.filter(e => !e.pinned));
    }
    readonly property var current: shown[Math.min(sel, shown.length - 1)] || null

    function isImage(e) { return !!e && !!e.filePath && e.filePath !== "null"; }
    function ago(rec) {
        const t = new Date(String(rec).slice(0, 19).replace(" ", "T"));
        const s = (Date.now() - t.getTime()) / 1000;
        return isNaN(s) ? "" : s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + " min"
             : s < 86400 ? Math.floor(s / 3600) + " h" : Math.floor(s / 86400) + " d";
    }
    function toggle() { open ? close() : show(); }
    function show() { query = ""; sel = 0; storeFile.reload(); open = true; }
    function close() { open = false; }
    function copy(e) {
        if (!e) return;
        if (isImage(e)) Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", e.filePath]);
        else Quickshell.execDetached(["wl-copy", "--", e.value]);
        close();
    }
    function edit(e, change) {          // change: null = remove, else fields to set
        const list = all.filter(x => x !== e || change);
        store.clipboardHistory = change ? list.map(x => x === e ? Object.assign({}, x, change) : x) : list;
        sel = Math.min(sel, Math.max(0, shown.length - 1));
    }

    FileView {
        id: storeFile
        path: cb.file
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: store
            property var clipboardHistory: []
        }
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { cb.toggle(); }
        function show(): void { cb.show(); }
        function hide(): void { cb.close(); }
    }

    GlassWindow {
        id: win
        open: cb.open
        namespace: "shade-clip"
        screen: cb.shell.focusedScreen()
        onDismissed: cb.close()                  // a click outside closes it
        onOpened: search.forceActiveFocus()

        Item {
            id: panel
            anchors.fill: parent

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // search
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Ph { weight: "bold"; icon: Glass.ic.search; color: Glass.textFaint; size: 16}
                    TextInput {
                        id: search
                        Layout.fillWidth: true
                        color: Glass.textPrimary
                        font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                        font.pixelSize: Glass.fsLarge + 2
                        selectionColor: Glass.soft(Pal.primary, 0.12)
                        text: cb.query
                        onTextChanged: { cb.query = text; cb.sel = 0; }
                        GText { visible: !search.text; text: "Search clipboard…"; color: Glass.tick; font.pixelSize: Glass.fsLarge + 2 }
                        Keys.onPressed: event => {
                            const n = cb.shown.length;
                            if (event.key === Qt.Key_Escape) cb.close();
                            else if (event.key === Qt.Key_Down) cb.sel = Math.min(n - 1, cb.sel + 1);
                            else if (event.key === Qt.Key_Up) cb.sel = Math.max(0, cb.sel - 1);
                            else if (event.key === Qt.Key_PageDown) cb.sel = Math.min(n - 1, cb.sel + 8);
                            else if (event.key === Qt.Key_PageUp) cb.sel = Math.max(0, cb.sel - 8);
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) cb.copy(cb.current);
                            else if (event.key === Qt.Key_Delete) cb.edit(cb.current, null);
                            else if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier))
                                cb.edit(cb.current, { pinned: !cb.current.pinned });
                            else return;
                            event.accepted = true;
                        }
                    }
                    GText { text: cb.shown.length + " / " + cb.all.length; color: Glass.tick; font.pixelSize: Glass.fs(12) }
                }
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 16

                    // the list: a thumbnail or the first line, with age and pin
                    ListView {
                        id: list
                        Layout.preferredWidth: 330
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: cb.shown
                        currentIndex: cb.sel
                        highlightMoveDuration: 0
                        boundsBehavior: Flickable.StopAtBounds
                        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool img: cb.isImage(modelData)
                            width: list.width
                            height: img ? 64 : 40
                            radius: Glass.rControl
                            color: index === cb.sel ? Glass.soft(Pal.primary, 0.12) : (rowArea.containsMouse ? Glass.hoverBg : "transparent")
                            UiReveal {}
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10
                                Image {
                                    visible: row.img
                                    Layout.preferredWidth: 72
                                    Layout.preferredHeight: 52
                                    source: row.img ? "file://" + row.modelData.filePath : ""
                                    sourceSize.width: 144
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                }
                                GText {
                                    Layout.fillWidth: true
                                    text: row.img ? "image" : row.modelData.value.replace(/\s+/g, " ").trim()
                                    color: row.img ? Glass.textFaint : Glass.textBody
                                    elide: Text.ElideRight
                                    font.pixelSize: Glass.fs(12)
                                }
                                Ph { weight: "bold"; visible: !!row.modelData.pinned; icon: Glass.ic.pin; color: Glass.yellow; size: 11}
                                GText { text: cb.ago(row.modelData.recorded); color: Glass.tick; font.pixelSize: Glass.fs(11) }
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { if (cb.sel === row.index) cb.copy(row.modelData); else cb.sel = row.index; }
                                onDoubleClicked: cb.copy(row.modelData)
                            }
                        }
                    }

                    Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

                    // the preview: the picture itself, or the whole text
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Image {
                                anchors.fill: parent
                                visible: cb.isImage(cb.current)
                                source: visible ? "file://" + cb.current.filePath : ""
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                                mipmap: true
                            }
                            Flickable {
                                anchors.fill: parent
                                visible: !!cb.current && !cb.isImage(cb.current)
                                contentHeight: full.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                GText {
                                    id: full
                                    width: parent.width
                                    text: cb.current && !cb.isImage(cb.current) ? cb.current.value : ""
                                    color: Glass.textPrimary
                                    wrapMode: Text.Wrap
                                }
                            }
                            UiNote { anchors.centerIn: parent; width: implicitWidth; visible: !cb.current; text: cb.all.length ? "Nothing matches" : "Clipboard history is empty" }
                        }
                        GText {
                            Layout.fillWidth: true
                            text: !cb.current ? "" : cb.isImage(cb.current)
                                  ? cb.current.value.replace(/^\S+\s/, "") + " · " + cb.ago(cb.current.recorded)
                                  : cb.current.value.length + " characters · " + cb.ago(cb.current.recorded)
                            color: Glass.tick
                            font.pixelSize: Glass.fs(11)
                            elide: Text.ElideMiddle
                        }
                    }
                }

            }
        }
    }
}
