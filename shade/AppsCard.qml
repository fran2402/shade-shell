import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Apps (desk widget): your most launched apps (the launcher's counts, ~/.local/share/shade/search.json),
// as many as the size fits, in a grid. Tap one to start it.
UiCard {
    id: c
    Layout.preferredWidth: 336
    spacing: 8

    FileView {
        id: stats
        path: Quickshell.env("HOME") + "/.local/share/shade/search.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    // full-colour icon files the theme lookup misses (the launcher's map: search.py icons)
    property var iconMap: ({})
    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/search.py", "icons"]
        stdout: StdioCollector { onStreamFinished: { try { c.iconMap = JSON.parse(text); } catch (e) {} } }
    }
    function iconOf(name) {
        if (!name) return Quickshell.iconPath("application-x-executable", true);
        if (name.startsWith("/")) return "file://" + name;
        if (iconMap[name]) return "file://" + iconMap[name];
        return Quickshell.iconPath(name, true) || Quickshell.iconPath("application-x-executable", true);
    }
    readonly property var ranked: {
        let l = {};
        try { l = JSON.parse(stats.text()).launches || {}; } catch (e) {}
        const byId = {};
        for (const e of DesktopEntries.applications.values) byId[e.id] = e;
        return Object.keys(l).filter(k => k.startsWith("app:") && byId[k.slice(4)] && !byId[k.slice(4)].noDisplay)
                     .sort((a, b) => l[b] - l[a]).map(k => byId[k.slice(4)]);
    }
    readonly property int cellW: 76
    readonly property int cellH: 80
    readonly property int cols: Math.max(1, Math.floor((width - 2 * pad + 4) / cellW))
    readonly property int rowsFit: limit <= 0 ? 2 : Math.max(1, Math.floor((room - 26) / cellH))
    readonly property var shown: ranked.slice(0, cols * rowsFit)

    UiTitle { icon: Glass.ic.apps; title: "Apps"; context: "most used" }
    UiNote { visible: c.ranked.length === 0; text: "Apps you start from the launcher show up here." }
    Grid {
        Layout.alignment: Qt.AlignHCenter
        columns: c.cols
        Repeater {
            model: c.shown
            Item {
                id: app
                required property var modelData
                width: c.cellW; height: c.cellH
                Rectangle {
                    anchors.fill: parent; anchors.margins: 2
                    radius: Glass.rControl
                    color: ma.pressed ? Glass.selBg : ma.containsMouse ? Glass.hoverBg : "transparent"
                }
                IconImage {
                    id: ico
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8
                    implicitSize: 40
                    source: c.iconOf(app.modelData.icon)
                }
                GText {
                    anchors.top: ico.bottom; anchors.topMargin: 5
                    anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 4
                    horizontalAlignment: Text.AlignHCenter
                    text: app.modelData.name
                    color: Glass.textBody; font.pixelSize: Glass.fs(10)
                    elide: Text.ElideRight
                }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.modelData.execute() }
            }
        }
    }
    Item { Layout.fillHeight: true }
}
