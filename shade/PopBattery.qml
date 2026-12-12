import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Battery popover (design v2; identity: yellow). Hero: charge and time left; power over 24 h
// (APU / rest of the laptop / charging), power profile, conservation, health.
ColumnLayout {
    id: bat

    required property var pop          // Popovers: active(name), dir, run(cmd)
    readonly property bool active: pop.current === "battery"
    property var d: ({ present: false, history: [] })
    property string busy: ""

    readonly property int cap: d.capacity || 0
    readonly property bool charging: !!d.charging
    readonly property bool low: cap < 20 && !charging
    readonly property color level: charging ? Glass.green : low ? Glass.red : Glass.green
    readonly property var cons: d.conservation || ({ available: false, on: false })

    width: 310
    spacing: 12

    function refresh() { if (!proc.running) proc.running = true; }
    function fmtEta(m) {
        if (m === null || m === undefined) return "";
        const h = Math.floor(m / 60), mm = m % 60;
        return (h > 0 ? h + "h " : "") + String(mm).padStart(h > 0 ? 2 : 1, "0") + "m";
    }
    // the clock time `m` minutes from now
    function at(m) { return Qt.formatTime(new Date(Date.now() + m * 60000), "hh:mm"); }
    function setProfile(p) {
        pop.run(["powerprofilesctl", "set", p]);
        d = Object.assign({}, d, { profile: p });
        later.restart();
    }
    function toggleCons() {
        if (!cons.available) return;
        const v = cons.kind === "ideapad" ? (cons.on ? "0" : "1") : (cons.on ? "100" : String(cons.cap));
        busy = "asking for permission…";
        writer.command = ["pkexec", "sh", "-c", "printf %s " + v + " > '" + cons.path + "'"];
        writer.running = true;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/share/shade/load.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        JsonAdapter { id: powerLog; property var samples: [] }
    }

    Process {
        id: proc
        command: ["python3", bat.pop.dir + "/scripts/battery.py"]
        stdout: StdioCollector {
            id: out
            onStreamFinished: { try { bat.d = JSON.parse(out.text); } catch (e) {} }
        }
    }
    Process {
        id: writer
        onExited: (code) => { bat.busy = code === 0 ? "" : "not changed"; bat.refresh(); }
    }
    Timer { id: later; interval: 800; onTriggered: bat.refresh() }
    Timer { interval: 10000; repeat: true; running: bat.active; onTriggered: bat.refresh() }
    onActiveChanged: if (active) refresh()

    UiTitle {
        icon: Glass.ic.battery; tint: Pal.battery; title: "Battery"
        context: !bat.d.present ? "" : bat.charging ? "charging" : bat.d.status === "Full" ? "full"
                 : bat.d.status === "Not charging" ? "not charging" : "on battery"
        GText {
            text: bat.d.eta_min === null || bat.d.eta_min === undefined ? "" : bat.fmtEta(bat.d.eta_min) + (bat.charging ? " to full" : " left")
            color: Glass.textMuted; font.pixelSize: Glass.fs(12)
        }
    }
    GText { font.weight: Font.DemiBold;
        visible: !bat.d.present
        Layout.fillWidth: true
        text: bat.d.error ? "battery.py: " + bat.d.error : "no battery found"
        color: Glass.textFaint; font.pixelSize: Glass.fs(11)
    }

    // ── hero: charge ───────────────────────────────────────
    UiWell {
        visible: bat.d.present
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            ColumnLayout {
                spacing: 0
                Row {
                    GText { text: bat.cap; color: bat.low ? Glass.red : Glass.textPrimary; font.pixelSize: Glass.fs(34); font.weight: Font.ExtraBold }
                    GText { text: "%"; color: Glass.textMuted; font.pixelSize: Glass.fs(14); anchors.baseline: parent.children[0].baseline }
                }
                GText { font.weight: Font.DemiBold;
                    text: bat.d.eta_min === null || bat.d.eta_min === undefined ? (bat.d.ac ? "on AC" : " ")
                          : (bat.charging ? "full at " : "empty at ") + bat.at(bat.d.eta_min)
                    color: Glass.textFaint; font.pixelSize: Glass.fs(10)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5
                UiSeg {
                    count: 20; h: 16; gap: 2
                    value: bat.cap / 100
                    colorAt: (i, n) => bat.charging ? Glass.green : bat.low ? Glass.red : i < n * 0.2 ? Glass.yellow : Glass.green
                }
                Item {   // 0 · cap · 100
                    Layout.fillWidth: true
                    implicitHeight: 11
                    GText { font.weight: Font.DemiBold; text: "0"; color: Glass.tick; font.pixelSize: Glass.fs(9) }
                    GText { font.weight: Font.DemiBold;
                        visible: bat.cons.available && bat.cons.on
                        x: parent.width * (bat.cons.cap || 80) / 100 - width / 2
                        text: (bat.cons.cap || 80) + " cap"; color: Glass.tick; font.pixelSize: Glass.fs(9)
                    }
                    GText { font.weight: Font.DemiBold; anchors.right: parent.right; text: "100"; color: Glass.tick; font.pixelSize: Glass.fs(9) }
                }
            }
        }
    }

    // ── power, last 24 h (scripts/loadlog.py every 5 min) ───
    UiSection {
        icon: Glass.ic.bolt; tint: Pal.battery; label: "Power · 24 h"
        note: bat.d.watts !== null && bat.d.watts !== undefined ? "now " + bat.d.watts + " W" : ""
    }
    UiWell {
        pad: 8
        PowerGraph { Layout.fillWidth: true; Layout.preferredHeight: implicitHeight; samples: powerLog.samples }
    }
    Row {
        spacing: 14
        UiLegend { swatch: Pal.primary; text: "APU" }
        UiLegend { swatch: Pal.tertiary; text: "rest of laptop" }
        UiLegend { swatch: Pal.secondary; text: "charging" }
    }

    UiHair {}

    // ── power profile + conservation ───────────────────────
    UiSection { icon: Glass.ic.gauge; tint: Pal.battery; label: "Power profile" }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [["power-saver", "saver", "quiet, cool", Glass.ic.leaf, Glass.green],
                    ["balanced", "balanced", "default", Glass.ic.scales, Pal.primary],
                    ["performance", "performance", "fans up", Glass.ic.flame, Glass.red]]
            UiTile {
                required property var modelData
                centered: true
                icon: modelData[3]; tint: modelData[4]; iconColor: modelData[4]
                label: modelData[1]; sub: modelData[2]
                on: bat.d.profile === modelData[0]
                available: !!bat.d.profile
                onClicked: bat.setProfile(modelData[0])
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            GText { font.weight: Font.Bold; text: "Conservation mode"; color: Glass.textPrimary; font.pixelSize: Glass.fs(12) }
            GText { font.weight: Font.DemiBold;
                Layout.fillWidth: true
                text: bat.busy !== "" ? bat.busy
                      : bat.cons.available ? "stop charging at " + bat.cons.cap + "% to spare the cells"
                      : "not supported on this machine"
                color: Glass.textFaint; font.pixelSize: Glass.fs(10); elide: Text.ElideRight
            }
        }
        UiToggle { on: bat.cons.on; enabled: bat.cons.available; onToggled: bat.toggleCons() }
    }

    UiHair { visible: bat.d.present }

    // ── health ─────────────────────────────────────────────
    UiSection {
        visible: bat.d.present
        icon: Glass.ic.heartbeat; tint: Pal.battery; label: "Health"
        note: bat.d.design_wh ? Math.round(bat.d.design_wh) + " Wh design" : ""
    }
    RowLayout {
        visible: bat.d.present
        Layout.fillWidth: true
        spacing: 12
        Canvas {   // capacity left, as a ring open at the bottom
            id: ring
            readonly property real f: Math.max(0, Math.min(1, (bat.d.health || 0) / 100))
            readonly property color c: f >= 0.8 ? Glass.green : f >= 0.6 ? Glass.yellow : Glass.red
            implicitWidth: 84; implicitHeight: 84
            onFChanged: requestPaint()
            onPaint: {
                const g = getContext("2d");
                g.reset();
                const cx = width / 2, cy = height / 2 + 4, r = 34, a0 = 0.75 * Math.PI, sweep = 1.5 * Math.PI;
                g.lineWidth = 6; g.lineCap = "round";
                g.strokeStyle = Glass.ctrl;
                g.beginPath(); g.arc(cx, cy, r, a0, a0 + sweep); g.stroke();
                if (f > 0) { g.strokeStyle = c; g.beginPath(); g.arc(cx, cy, r, a0, a0 + sweep * f); g.stroke(); }
            }
            GText { font.weight: Font.Bold; anchors.centerIn: parent; anchors.verticalCenterOffset: 4; text: bat.d.health ? bat.d.health + "%" : "—"; color: Glass.textPrimary; font.pixelSize: Glass.fs(14) }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            UiKv { key: "cycles"; value: bat.d.cycles !== null && bat.d.cycles !== undefined ? String(bat.d.cycles) : "—" }
            UiKv { key: "full"; value: bat.d.full_wh ? bat.d.full_wh.toFixed(1) + " / " + (bat.d.design_wh || 0).toFixed(1) + " Wh" : "—" }
            UiKv {
                key: bat.charging ? "charge" : "draw"
                value: bat.d.watts !== null && bat.d.watts !== undefined ? (bat.charging ? "+" : "−") + bat.d.watts + " W" : "—"
                valueColor: bat.charging ? Glass.green : Glass.red
            }
        }
    }

    // keys: p cycles the profile · c conservation · Esc closes (PopWindow)
    function key(k) {
        if (k === Qt.Key_P) {
            const order = ["power-saver", "balanced", "performance"];
            setProfile(order[(order.indexOf(d.profile) + 1) % 3]);
            return true;
        }
        if (k === Qt.Key_C) { toggleCons(); return true; }
        return false;
    }
}
