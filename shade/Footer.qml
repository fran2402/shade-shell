import QtQuick
import QtQuick.Layouts

// user@host · uptime, then lock / settings / power (design v2 icon buttons).
RowLayout {
    id: footer

    required property var shell
    readonly property int up: shell.st.up || 0

    spacing: 6

    function uptime(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return "up " + (d > 0 ? d + "d " : "") + (d > 0 || h > 0 ? h + "h " : "") + m + "m";
    }

    Row {
        GText { font.weight: Font.Bold; text: footer.shell.st.user || "user"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
        GText { text: "@"; color: Pal.primary; font.pixelSize: Glass.fs(11) }
        GText { font.weight: Font.Bold; text: footer.shell.st.host || "localhost"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
    }
    GText { font.weight: Font.DemiBold; text: footer.up > 0 ? footer.uptime(footer.up) : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    Item { Layout.fillWidth: true }
    UiIconButton { size: 28; icon: Glass.ic.lock; tip: "Lock"; onClicked: footer.shell.confirmAsk("lock") }
    UiIconButton { size: 28; icon: Glass.ic.gear; tip: "Settings"; onClicked: footer.shell.launch(["qt6ct"]) }
    UiIconButton { size: 28; icon: Glass.ic.power; tint: Glass.red; tip: "Power menu"; onClicked: footer.shell.confirmAsk("power") }
}
