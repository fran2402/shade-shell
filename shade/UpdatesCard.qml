import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Updates (desk widget): how many packages wait (BarData's count, Settings → Updates) and which,
// as many as fit; Upgrade runs pacman in a terminal, ↻ checks again.
UiCard {
    id: c
    Layout.preferredWidth: 300
    spacing: 8

    property var list: []
    Process {
        id: fetch
        command: ["sh", "-c", "checkupdates 2>/dev/null; h=$(command -v paru || command -v yay) && \"$h\" -Qua 2>/dev/null | sed 's/$/ aur/'"]
        stdout: StdioCollector {
            onStreamFinished: c.list = text.split("\n").filter(l => l.trim()).map(l => {
                const p = l.trim().split(/\s+/);
                return { name: p[0], from: p[1] || "", to: p[3] || "", aur: p[4] === "aur" };
            })
        }
    }
    function check() { BarData.checkUpdates(); if (!fetch.running) fetch.running = true; }
    readonly property int count: Math.max(BarData.updates, list.length)
    onCountChanged: if (!fetch.running) fetch.running = true
    Component.onCompleted: fetch.running = true
    readonly property int rows: limit <= 0 ? 6 : Math.max(0, Math.floor((room - 24 - 34 - 2 * spacing) / 22))

    UiTitle {
        icon: Glass.ic.package; title: "Updates"
        context: fetch.running ? "checking…" : c.count ? c.count + " waiting" : "up to date"
        DeskIcon { icon: Glass.ic.refresh; tip: "Check again"; onClicked: c.check() }
    }
    Repeater {
        model: c.list.slice(0, c.rows)
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            GText { Layout.fillWidth: true; text: modelData.name; color: Glass.textBody; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold; elide: Text.ElideRight }
            GText { visible: modelData.aur; text: "aur"; color: Glass.orange; font.pixelSize: Glass.fs(10); font.weight: Font.Bold }
            GText { text: modelData.to; color: Glass.textFaint; font.pixelSize: Glass.fs(10); elide: Text.ElideLeft; Layout.maximumWidth: c.width * 0.35 }
        }
    }
    GText {
        visible: c.list.length > c.rows && c.rows > 0
        text: "+ " + (c.list.length - c.rows) + " more"
        color: Glass.textFaint; font.pixelSize: Glass.fs(11)
    }
    UiEmpty { visible: c.count === 0 && !fetch.running && (c.limit <= 0 || c.room > 110); Layout.fillWidth: true; icon: Glass.ic.checkCircle; text: "All up to date" }
    Item { Layout.fillHeight: true }
    UiButton {
        visible: c.count > 0
        Layout.fillWidth: true
        text: "Upgrade " + c.count + (c.count === 1 ? " package" : " packages")
        kind: "primary"; icon: Glass.ic.download
        onClicked: BarData.upgrade()
    }
}
