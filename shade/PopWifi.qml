import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Wi-Fi popover (design v2; identity: cyan). Radio switch, the current network (hero),
// latency to the places you work, nearby networks with connect / password / forget,
// ethernet · VPN · airplane tiles.
ColumnLayout {
    id: wf

    required property var pop
    readonly property bool active: pop.current === "wifi"
    property var d: ({ available: true, radio: true, networks: [], vpn: [], loading: true })   // until wifi.py answers
    property string openSsid: ""
    property string status: ""
    property bool scanning: false
    property bool typing: false       // a password field has focus (keys go there)

    width: 300
    spacing: 12

    function refresh(rescan) {
        if (proc.running) return;
        proc.command = ["python3", pop.dir + "/scripts/wifi.py"].concat(rescan ? ["--rescan"] : []);
        scanning = !!rescan;
        proc.running = true;
    }
    function nmcli(args, msg) {
        if (act.running) return;
        status = msg;
        act.command = ["nmcli"].concat(args);
        act.running = true;
    }
    // hosts the sampler times (label, colour); loss = failed tries over the 30 min, all hosts
    readonly property var hosts: [["habrok", Pal.primary], ["virgo", Pal.tertiary], ["nextcloud", Pal.secondary]]
    readonly property var lossPct: {
        const all = [].concat(...Object.values(lat.lat || {}));
        return all.length ? 100 * all.filter(p => p[1] === null).length / all.length : null;
    }
    FileView {
        path: wf.active ? Quickshell.env("XDG_RUNTIME_DIR") + "/shade/metrics.json" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        JsonAdapter { id: lat; property var lat: ({}) }
    }

    function rate(bps) {
        if (bps === null || bps === undefined) return "—";
        const b = bps * 8;
        return b >= 1e6 ? (b / 1e6).toFixed(1) + " Mb/s" : b >= 1e3 ? Math.round(b / 1e3) + " kb/s" : Math.round(b) + " b/s";
    }
    function band(b) { return String(b || "").replace(" GHz", "G").replace(/\.0G$/, "G"); }
    function connect(n, pw) {
        if (n.saved) nmcli(["connection", "up", "id", n.ssid], "connecting to " + n.ssid + "…");
        else if (n.secure) nmcli(["device", "wifi", "connect", n.ssid, "password", pw], "connecting to " + n.ssid + "…");
        else nmcli(["device", "wifi", "connect", n.ssid], "connecting to " + n.ssid + "…");
    }

    Process {
        id: proc
        stdout: StdioCollector {
            id: out
            onStreamFinished: { try { wf.d = JSON.parse(out.text); } catch (e) {} wf.scanning = false; }
        }
    }
    Process {
        id: act
        stderr: StdioCollector { id: actErr }
        onExited: (code) => {
            wf.status = code === 0 ? "" : (actErr.text.trim().split("\n").pop() || "failed").replace(/^Error: /, "");
            if (code === 0) wf.openSsid = "";
            wf.refresh(false);
        }
    }
    Timer { interval: 5000; repeat: true; running: wf.active; onTriggered: wf.refresh(false) }
    onActiveChanged: if (active) { status = ""; refresh(false); }

    UiTitle {
        icon: Glass.ic.wifi; tint: Pal.wifi; title: "Wi-Fi"; context: wf.d.iface || ""
        UiButton {
            visible: wf.d.radio
            icon: Glass.ic.refresh; text: wf.scanning ? "scanning…" : "rescan"; size: 24
            onClicked: wf.refresh(true)
        }
        UiToggle {
            on: wf.d.radio
            enabled: wf.d.available
            onToggled: wf.nmcli(["radio", "wifi", wf.d.radio ? "off" : "on"], wf.d.radio ? "turning Wi-Fi off…" : "turning Wi-Fi on…")
        }
    }
    GText {
        visible: wf.status !== "" || !!wf.d.error
        Layout.fillWidth: true
        text: wf.status !== "" ? wf.status : (wf.d.error || "")
        color: wf.status.endsWith("…") ? Glass.textMuted : Glass.red
        font.pixelSize: Glass.fs(11); wrapMode: Text.Wrap
    }

    // ── hero: the current network ──────────────────────────
    UiWell {
        visible: wf.d.radio && !!wf.d.current
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                implicitWidth: 32; implicitHeight: 32; radius: 4
                color: Pal.wifi
                Ph { anchors.centerIn: parent; icon: Glass.ic.wifi; weight: "fill"; size: 17; color: Pal.primaryInk }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                GText { font.weight: Font.Bold; Layout.fillWidth: true; text: wf.d.current ? wf.d.current.ssid : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(14); elide: Text.ElideRight }
                GText { font.weight: Font.DemiBold;
                    text: wf.d.current ? [wf.d.current.band, wf.d.current.security].filter(x => x).join(" · ") : ""
                    color: Glass.textFaint; font.pixelSize: Glass.fs(10)
                }
            }
            Row {
                spacing: 5
                readonly property bool on: !!(wf.d.current && wf.d.current.online)
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: parent.on ? Glass.green : Glass.yellow }
                GText { text: parent.on ? "online" : "no internet"; color: parent.on ? Glass.green : Glass.yellow; font.pixelSize: Glass.fs(10) }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: [["ip", wf.d.current ? wf.d.current.ip || "—" : "", Glass.textPrimary],
                        ["↓ down", wf.d.current ? wf.rate(wf.d.current.down_bps) : "", Pal.primary],
                        ["↑ up", wf.d.current ? wf.rate(wf.d.current.up_bps) : "", Pal.tertiary]]
                Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: index === 0 ? 3 : 2
                    implicitHeight: 40; radius: 4
                    color: Glass.rowBg
                    Column {
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        GText { text: modelData[0].toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(9); font.letterSpacing: 0.9 }
                        GText { text: modelData[1]; color: modelData[2]; font.pixelSize: Glass.fs(12) }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            UiButton { kind: "ghost"; size: 24; text: "disconnect"; onClicked: wf.nmcli(["device", "disconnect", wf.d.iface], "disconnecting…") }
        }
    }

    // ── latency to the places you work, last 30 min (scripts/sampler.py: TCP connect every 30 s) ──
    UiSection {
        icon: Glass.ic.chartLine; tint: Pal.wifi; label: "Latency · 30 min"
        note: wf.lossPct === null ? "" : "loss " + wf.lossPct.toFixed(1) + "%"
        noteColor: wf.lossPct > 0 ? Glass.yellow : Glass.green
    }
    UiWell {
        pad: 8
        LatencyDots {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            series: wf.hosts.map(h => ({ color: h[1], points: (lat.lat || {})[h[0]] || [] }))
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 14
        Repeater {
            model: wf.hosts
            UiLegend {
                required property var modelData
                readonly property var pts: (lat.lat || {})[modelData[0]] || []
                readonly property var last: pts.length ? pts[pts.length - 1][1] : undefined
                swatch: modelData[1]
                text: modelData[0] + (last === undefined ? "" : last === null ? " down" : " " + Math.round(last) + " ms")
                textColor: last === null ? Glass.red : Glass.textFaint
            }
        }
    }

    UiHair { visible: wf.d.radio }

    // ── nearby ─────────────────────────────────────────────
    UiSection {
        visible: wf.d.radio
        icon: Glass.ic.broadcast; tint: Pal.wifi; label: "Nearby"
        note: wf.d.loading ? "" : (wf.d.networks || []).length + " networks"
    }
    GText { font.weight: Font.DemiBold;
        visible: wf.d.radio && (wf.d.networks || []).length === 0
        text: wf.scanning || wf.d.loading ? "scanning…" : "no other networks"
        color: Glass.textFaint; font.pixelSize: Glass.fs(11)
    }
    ColumnLayout {
        visible: wf.d.radio
        Layout.fillWidth: true
        spacing: 2
        Repeater {
            model: wf.d.networks || []
            ColumnLayout {
                id: net
                required property var modelData
                readonly property bool open: wf.openSsid === modelData.ssid
                Layout.fillWidth: true
                spacing: 4
                UiRow {
                    selected: net.open
                    onClicked: wf.openSsid = net.open ? "" : net.modelData.ssid
                    SigBars { signal: net.modelData.signal; lit: Pal.wifi; barWidth: 3; h: 12 }
                    GText { font.weight: Font.Bold; Layout.fillWidth: true; text: net.modelData.ssid; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                    GText { font.weight: Font.DemiBold; text: net.modelData.saved ? "saved" : net.modelData.secure ? "" : "open"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                    GText { font.weight: Font.DemiBold; text: wf.band(net.modelData.band); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                    Ph { icon: Glass.ic.lockSimple; weight: "regular"; size: 12; color: net.modelData.secure ? Glass.textFaint : "transparent" }
                }
                RowLayout {
                    visible: net.open
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.bottomMargin: 6
                    spacing: 6
                    Rectangle {
                        visible: net.modelData.secure && !net.modelData.saved
                        Layout.fillWidth: true
                        implicitHeight: 28; radius: 4
                        color: Glass.well
                        border.width: 1
                        border.color: pw.activeFocus ? Pal.primary : Glass.ctrl
                        TextInput {
                            id: pw
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: Glass.textPrimary; font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody; font.pixelSize: Glass.fs(12)
                            clip: true
                            Accessible.name: "Password for " + net.modelData.ssid
                            onActiveFocusChanged: { wf.typing = activeFocus; if (activeFocus) wf.pop.pin(); }
                            onAccepted: wf.connect(net.modelData, text)
                            GText { font.weight: Font.DemiBold; visible: !pw.text && !pw.activeFocus; anchors.verticalCenter: parent.verticalCenter; text: "password"; color: Glass.tick; font.pixelSize: Glass.fs(12) }
                        }
                    }
                    Item { visible: !net.modelData.secure || net.modelData.saved; Layout.fillWidth: true }
                    UiButton {
                        visible: net.modelData.saved
                        kind: "forget"; text: "Forget"
                        onClicked: wf.nmcli(["connection", "delete", "id", net.modelData.ssid], "forgetting " + net.modelData.ssid + "…")
                    }
                    UiButton { kind: "primary"; text: "Connect"; onClicked: wf.connect(net.modelData, pw.text) }
                }
            }
        }
    }
    UiEmpty { visible: !wf.d.radio && wf.d.available; icon: Glass.ic.wifiOff; text: "Wi-Fi is off"; Layout.topMargin: 6; Layout.bottomMargin: 6 }

    // ── other links ────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 6
        Repeater {
            model: [
                ["Ethernet", wf.d.loading ? "…" : wf.d.ethernet || "unavailable", wf.d.ethernet === "connected", "", Glass.ic.plug],
                ["VPN", wf.d.loading ? "…" : (wf.d.vpn || []).length ? wf.d.vpn.join(", ") : "off", (wf.d.vpn || []).length > 0, "", Glass.ic.shield],
                ["Airplane", wf.d.loading ? "…" : !wf.d.radio && wf.d.bt !== true ? "on" : "off", !wf.d.loading && !wf.d.radio && wf.d.bt !== true, "airplane", Glass.ic.plane]
            ]
            UiTile {
                required property var modelData
                icon: null
                label: modelData[0]; sub: modelData[1]
                on: modelData[2]; tint: Pal.wifi
                Ph { x: parent.width - 24; y: 8; icon: parent.modelData[4]; weight: "duotone"; size: 14; color: parent.on ? Pal.wifi : Glass.textFaint }
                onClicked: {
                    if (modelData[3] !== "airplane") return;
                    const on = modelData[2];
                    wf.nmcli(["radio", "all", on ? "on" : "off"], on ? "leaving airplane mode…" : "airplane mode…");
                    wf.pop.run(["bluetoothctl", "power", on ? "on" : "off"]);
                }
            }
        }
    }

    // keys: r rescan · Enter connect (in the password field) · Esc closes (PopWindow)
    function key(k) {
        if (typing) return false;
        if (k === Qt.Key_R) { refresh(true); return true; }
        return false;
    }
}
