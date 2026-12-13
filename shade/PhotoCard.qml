import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Photo frame (desk widget, as many as you like): a random picture from a folder (~/Pictures and
// its subfolders until you choose another), a new one every 10 minutes. Tap for the next one;
// hovering shows its name, the folder button (choose another, in shade-files) and open.
// Fills whatever size it is given, cropped. Saved in the desk layout (path).
Item {
    id: c
    required property var desk
    required property string itemId
    implicitWidth: 320
    implicitHeight: 240

    readonly property var it: desk.find(itemId) || ({})
    readonly property string folder: it.path || Quickshell.env("HOME") + "/Pictures"
    property var files: []
    property string current: ""
    function next() {
        if (!files.length) return;
        let f = files[Math.floor(Math.random() * files.length)];
        if (files.length > 1) while (f === current) f = files[Math.floor(Math.random() * files.length)];
        current = f;
    }
    property bool scanned: false
    onFolderChanged: rescan()
    Component.onCompleted: rescan()
    function rescan() { files = []; scanned = false; scan.running = false; scan.running = true; }
    Process {
        id: scan
        command: ["sh", "-c", "find -L \"$1\" -maxdepth 5 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -not -path '*/.*' 2>/dev/null | head -5000", "sh", c.folder]
        stdout: StdioCollector { onStreamFinished: { c.files = text.split("\n").filter(l => l); c.scanned = true; c.next(); } }
    }
    Timer { interval: 10 * 60000; repeat: true; running: true; onTriggered: c.next() }
    Process {
        id: chooser
        command: ["shade-files", "--choose", "folder", "--title", "Folder for the photo frame", "--accept", "Use"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const p = (JSON.parse(text).paths || [])[0]; if (p) c.desk.update(c.itemId, { path: p }); } catch (e) {}
            }
        }
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: Glass.rWindow
        color: Glass.panelSolid
        border.width: Glass.borderWidth
        border.color: Glass.border
        Image {
            id: img
            anchors.fill: parent
            source: c.current ? "file://" + c.current : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            autoTransform: true
            sourceSize.width: Math.max(320, c.width * 1.5)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 400 } }
        }
        UiEmpty {
            anchors.centerIn: parent
            width: parent.width - 32
            visible: img.status !== Image.Ready
            icon: Glass.ic.image
            text: !c.scanned ? "Looking for pictures…" : c.files.length ? "" : "No pictures in " + c.folder.replace(Quickshell.env("HOME"), "~")
        }
        // name and buttons while hovering
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 36
            visible: hover.hovered && !c.desk.editing
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.7) }
            }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 12
                GText { Layout.fillWidth: true; text: c.current.split("/").pop(); color: "white"; font.pixelSize: Glass.fs(11); elide: Text.ElideMiddle }
                DeskIcon { icon: Glass.ic.folderOpen; tint: "white"; tip: "Choose the folder"; onClicked: chooser.running = true }
                DeskIcon { icon: Glass.ic.openOut; tint: "white"; tip: "Open the picture"; onClicked: Quickshell.execDetached(["xdg-open", c.current]) }
            }
        }
    }
    HoverHandler { id: hover }
    TapHandler { onTapped: c.next() }
}
