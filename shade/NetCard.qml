import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Network (desk widget): the connection the default route uses (Wi-Fi name and signal, or the
// interface), its address, and the download / upload speed now (every 2 s). Given the height,
// the last 2 minutes of both as lines.
UiCard {
    id: c
    Layout.preferredWidth: 300
    spacing: 8

    FileView { id: route; path: "/proc/net/route"; blockLoading: true }
    FileView { id: dev; path: "/proc/net/dev"; blockLoading: true }
    property string iface: ""
    property real down: 0       // bytes/s
    property real up: 0
    property var last: null
    property var samples: []
    property string ssid: ""
    property int signal: -1
    property string addr: ""

    function sample() {
        route.reload(); dev.reload();
        const r = route.text().split("\n").slice(1).map(l => l.trim().split(/\s+/)).find(f => f[1] === "00000000");
        const nif = r ? r[0] : "";
        if (nif !== iface) { iface = nif; last = null; info.running = true; }
        const line = dev.text().split("\n").find(l => l.trim().startsWith(iface + ":"));
        if (!iface || !line) { down = up = 0; return; }
        const f = line.split(":")[1].trim().split(/\s+/).map(Number);
        const t = Date.now() / 1000;
        if (last) {
            const dt = Math.max(0.5, t - last.t);
            down = Math.max(0, (f[0] - last.rx) / dt);
            up = Math.max(0, (f[8] - last.tx) / dt);
            samples = samples.filter(s => s[0] > t - 120).concat([[t, down / 1024, up / 1024]]);
        }
        last = { t: t, rx: f[0], tx: f[8] };
    }
    Timer { interval: 2000; repeat: true; running: true; triggeredOnStart: true; onTriggered: c.sample() }
    // Wi-Fi name / signal and the address: every 30 s and when the interface changes
    Process {
        id: info
        command: ["sh", "-c", "nmcli -t -f ACTIVE,SSID,SIGNAL dev wifi 2>/dev/null | grep '^yes:' | head -1; echo; ip -4 -o addr show dev \"$1\" 2>/dev/null | awk '{print $4}' | head -1", "sh", c.iface]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\n");
                const w = (parts[0] || "").split(":");
                c.ssid = w.length >= 3 ? w.slice(1, w.length - 1).join(":") : "";
                c.signal = w.length >= 3 ? parseInt(w[w.length - 1]) : -1;
                c.addr = (parts.find((l, i) => i > 0 && l.trim()) || "").trim();
            }
        }
    }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: if (!info.running) info.running = true }

    function rate(b) {
        const k = b / 1024;
        return k >= 1024 ? (k / 1024).toFixed(k >= 10240 ? 0 : 1) + " MB/s" : k >= 10 ? Math.round(k) + " KB/s" : k.toFixed(1) + " KB/s";
    }
    readonly property real peak: Math.max(16, ...samples.map(s => Math.max(s[1], s[2]))) * 1.15
    readonly property real graphH: Math.min(150, room - 24 - speeds.implicitHeight - 2 * spacing - 18)
    readonly property bool showGraph: limit > 0 && graphH >= 50
    readonly property var wifiIcon: signal < 0 ? Glass.ic.network : signal > 66 ? Glass.ic.wifi : signal > 33 ? Glass.ic.wifiMedium : Glass.ic.wifiLow

    UiTitle {
        icon: c.wifiIcon; title: "Network"
        context: !c.iface ? "offline" : c.ssid ? c.ssid + (c.signal >= 0 ? " · " + c.signal + "%" : "") : c.iface
    }
    RowLayout {
        id: speeds
        Layout.fillWidth: true
        spacing: 16
        Repeater {
            model: [[Glass.ic.arrowDown, "down", c.down, Pal.primary], [Glass.ic.arrowUp, "up", c.up, Glass.cyan]]
            RowLayout {
                required property var modelData
                spacing: 6
                Ph { icon: modelData[0]; size: 14; color: modelData[3]; weight: "bold" }
                ColumnLayout {
                    spacing: 0
                    GText { text: c.rate(modelData[2]); color: Glass.textPrimary; font.pixelSize: Glass.fs(14); font.weight: Font.Bold }
                    GText { text: modelData[1]; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                }
            }
        }
        Item { Layout.fillWidth: true }
        GText { visible: !!c.addr && c.width >= 280; text: c.addr; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    }
    LinesGraph {
        visible: c.showGraph
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(40, c.graphH)
        samples: c.samples
        colors: [Pal.primary, Glass.cyan]
        window: 120; lo: 0; hi: c.peak
        waitText: "measuring…"
    }
    Item { Layout.fillHeight: true }
}
