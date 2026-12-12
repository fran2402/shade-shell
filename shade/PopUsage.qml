import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Usage popover (design v2; identity: green). Hero: cpu · ram · temp · disk and RAM + CPU over
// the last 5 min. Left: per-thread CPU, core clocks over 10 min, top processes (sort by cpu or
// mem; click one, then "End" sends SIGTERM). Right: memory breakdown and biggest holders, disk
// I/O and temperatures over the last hour, a treemap of what fills ~ (orange: untouched for
// 30 days). Live data: scripts/sampler.py; treemap: scripts/treemap.py.
ColumnLayout {
    id: us

    required property var pop
    readonly property bool active: pop.current === "usage"
    property var d: ({ cpu: { threads: [] }, mem: {}, swap: {}, disk: {}, procs: [] })
    property string sort: "cpu"
    property string picked: ""        // process name selected for kill
    property string status: ""

    readonly property var procs: (d.procs || []).slice().sort((a, b) => b[sort] - a[sort]).slice(0, 7)

    width: 744
    spacing: 12

    function refresh() { if (!proc.running) proc.running = true; }
    function gb(b) { return b === undefined || b === null ? "—" : (b / 1e9).toFixed(2); }
    function size(b) { return b >= 1e9 ? (b / 1e9).toFixed(2) + " GB" : Math.round(b / 1048576) + " MB"; }
    function pct(a, b) { return b ? a / b : 0; }
    function killPicked() {
        const p = (d.procs || []).find(x => x.name === picked);
        if (!p) return;
        killer.command = ["kill"].concat(p.pids.map(String));
        killer.running = true;
        status = "sent SIGTERM to " + p.name;
        picked = "";
    }

    Process {
        id: proc
        command: ["python3", us.pop.dir + "/scripts/usage.py"]
        stdout: StdioCollector {
            id: out
            onStreamFinished: { try { us.d = JSON.parse(out.text); } catch (e) {} }
        }
    }
    Process { id: killer; onExited: us.refresh() }
    property var tree: ({ items: [] })
    readonly property real peak5: Math.max(0, ...(m.load || []).map(x => x[2]))
    readonly property var memParts: [["apps", d.mem.apps, Pal.primary], ["cache", d.mem.cache, Pal.secondary],
                                     ["buffers", d.mem.buffers, Pal.tertiary], ["free", d.mem.free, Glass.ctrl]]
    readonly property var tempNow: m.temps.length ? m.temps[m.temps.length - 1] : []
    function rate(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB/s" : b >= 1e6 ? (b / 1e6).toFixed(1) + " MB/s" : Math.round(b / 1e3) + " kB/s"; }
    Process {
        id: treeProc
        command: ["python3", us.pop.dir + "/scripts/treemap.py"]
        stdout: StdioCollector { onStreamFinished: { try { us.tree = JSON.parse(text); } catch (e) {} } }
    }
    // live metrics from scripts/sampler.py (started by shell.qml), read while the panel is open
    FileView {
        path: us.active ? Quickshell.env("XDG_RUNTIME_DIR") + "/shade/metrics.json" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        JsonAdapter {
            id: m
            property var load: []
            property var cores: []
            property real coreMin: 400
            property real coreMax: 5000
            property var disk: []
            property string ioTop: ""
            property var temps: []
            property real ramTotal: 0
        }
    }
    Timer { interval: 2000; repeat: true; running: us.active; onTriggered: us.refresh() }
    onActiveChanged: if (active) { status = ""; picked = ""; refresh(); if (!treeProc.running) treeProc.running = true; }

    readonly property real tempCpu: us.d.cpu.temp !== null && us.d.cpu.temp !== undefined ? us.d.cpu.temp : NaN

    UiTitle {
        icon: Glass.ic.pulse; tint: Pal.usage; title: "Usage"
        context: [us.d.host, us.d.distro].filter(x => x).join(" · ")
        GText { text: us.d.cpu.load ? "load " + us.d.cpu.load : ""; color: Glass.textMuted; font.pixelSize: Glass.fs(12) }
    }

    // ── hero: the four numbers, and RAM + CPU over 5 min ───
    UiWell {
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: [["cpu", us.d.cpu.total !== undefined ? us.d.cpu.total + "%" : "–", (us.d.cpu.total || 0) > 85 ? Glass.red : Glass.textPrimary],
                        ["ram", us.d.mem.total ? (us.d.mem.used / 1073741824).toFixed(1) + " G" : "–", Glass.textPrimary],
                        ["temp", isNaN(us.tempCpu) ? "–" : Math.round(us.tempCpu) + "°", us.tempCpu >= 85 ? Glass.red : us.tempCpu >= 70 ? Glass.yellow : Glass.textPrimary],
                        ["disk", us.d.disk.total ? Math.round(100 * us.d.disk.used / us.d.disk.total) + "%" : "–", Glass.textPrimary]]
                Row {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    GText { anchors.baseline: v.baseline; text: modelData[0].toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1 }
                    GText { id: v; text: modelData[1]; color: modelData[2]; font.pixelSize: Glass.fs(22); font.weight: modelData[0] === "cpu" ? Font.ExtraBold : Font.DemiBold }
                }
            }
        }
        LoadGraph { Layout.fillWidth: true; Layout.preferredHeight: 96; samples: m.load; total: m.ramTotal || 1 }
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            UiLegend { swatch: Pal.primary; text: "ram" }
            UiLegend { swatch: Pal.tertiary; text: "cpu %" }
            Item { Layout.fillWidth: true }
            GText { font.weight: Font.DemiBold; text: us.peak5 ? "peak " + (us.peak5 / 1073741824).toFixed(1) + " GB" : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        // ================= left: cpu, clocks, processes =================
        ColumnLayout {
            Layout.preferredWidth: 356
            Layout.alignment: Qt.AlignTop
            spacing: 10

            UiSection {
                icon: Glass.ic.cpu; tint: Pal.usage; label: "CPU"
                note: [us.d.cpu.model, us.d.cpu.count ? us.d.cpu.count + " threads" : ""].filter(x => x).join(" · ")
            }
            Row {
                id: threads
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                spacing: 2
                Repeater {
                    model: us.d.cpu.threads || []
                    Rectangle {
                        required property var modelData
                        readonly property int n: Math.max(1, (us.d.cpu.threads || []).length)
                        width: (threads.width - 2 * (n - 1)) / n
                        height: threads.height
                        radius: 2
                        color: Glass.rowBg
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, parent.height * modelData / 100)
                            radius: 2
                            color: modelData > 85 ? Glass.red : modelData > 50 ? Glass.yellow : Glass.green
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                UiKv { key: "clock"; value: us.d.cpu.ghz !== null && us.d.cpu.ghz !== undefined ? us.d.cpu.ghz + " GHz" : "—" }
                UiKv { key: "temp"; value: isNaN(us.tempCpu) ? "—" : Math.round(us.tempCpu) + " °C"; valueColor: us.tempCpu >= 85 ? Glass.red : Glass.textPrimary }
            }

            UiHair {}

            UiSection { icon: Glass.ic.cpu; tint: Pal.usage; label: "Core clocks"; note: ((m.cores[0] || []).length || 16) + " × 10 min" }
            UiWell {
                pad: 8
                CoreHeat {
                    id: coreHeat
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    cols: m.cores
                    lo: m.coreMin || 400
                    hi: m.coreMax || 5000
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    GText { font.weight: Font.DemiBold; text: ((m.coreMin || 400) / 1000).toFixed(1); color: Glass.tick; font.pixelSize: Glass.fs(9) }
                    Row {
                        spacing: 1
                        Repeater {
                            model: 12
                            Rectangle { required property int index; width: 8; height: 6; radius: 1; color: coreHeat.shade(index / 11) }
                        }
                    }
                    GText { font.weight: Font.DemiBold; text: ((m.coreMax || 5000) / 1000).toFixed(1) + " GHz"; color: Glass.tick; font.pixelSize: Glass.fs(9) }
                    Item { Layout.fillWidth: true }
                    GText { font.weight: Font.DemiBold; text: "-10 m"; color: Glass.tick; font.pixelSize: Glass.fs(9) }
                    GText { font.weight: Font.DemiBold; text: "now"; color: Glass.tick; font.pixelSize: Glass.fs(9) }
                }
            }

            UiHair {}

            UiSection {
                icon: Glass.ic.list; tint: Pal.usage; label: "Top processes"
                Row {   // sort: a segmented pair
                    spacing: 0
                    Repeater {
                        model: ["cpu", "mem"]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: us.sort === modelData
                            implicitWidth: sTxt.implicitWidth + 14; implicitHeight: 20; radius: 3
                            color: on ? Glass.selBg : sm.containsMouse ? Glass.hoverBg : "transparent"
                            border.width: on ? 1 : 0; border.color: Glass.ctrl
                            UiReveal {}
                            GText { font.weight: Font.Bold; id: sTxt; anchors.centerIn: parent; text: parent.modelData; color: parent.on ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(10) }
                            MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: us.sort = parent.modelData }
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: us.procs
                    UiRow {
                        id: pr
                        required property var modelData
                        required property int index
                        readonly property bool on: us.picked === modelData.name
                        implicitHeight: 28
                        selected: on
                        onClicked: { us.picked = pr.on ? "" : pr.modelData.name; us.pop.pin(); }
                        Rectangle { implicitWidth: 7; implicitHeight: 7; radius: 1; color: Glass.appColor(pr.modelData.name) }
                        GText { font.weight: Font.Bold; Layout.fillWidth: true; text: pr.modelData.name; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                        GText { font.weight: Font.Bold;
                            Layout.preferredWidth: 52; horizontalAlignment: Text.AlignRight
                            text: pr.modelData.cpu.toFixed(1) + "%"; color: us.sort === "cpu" ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(12)
                        }
                        GText { font.weight: Font.Bold;
                            Layout.preferredWidth: 68; horizontalAlignment: Text.AlignRight
                            text: us.size(pr.modelData.mem); color: us.sort === "mem" ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(12)
                        }
                    }
                }
            }
            RowLayout {
                visible: us.picked !== "" || us.status !== ""
                Layout.fillWidth: true
                spacing: 6
                GText { font.weight: Font.Bold;
                    Layout.fillWidth: true
                    text: us.picked !== "" ? "end " + us.picked + "?" : us.status
                    color: us.picked !== "" ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(11); elide: Text.ElideRight
                }
                UiButton { visible: us.picked !== ""; kind: "ghost"; text: "Cancel"; onClicked: us.picked = "" }
                UiButton { visible: us.picked !== ""; kind: "danger"; icon: Glass.ic.x; text: "End"; onClicked: us.killPicked() }
            }
        }

        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Glass.divider }

        // ================= right: memory, disk, temperatures, ~ =================
        ColumnLayout {
            Layout.preferredWidth: 356
            Layout.alignment: Qt.AlignTop
            spacing: 10

            UiSection {
                icon: Glass.ic.memory; tint: Pal.usage; label: "Memory"
                note: us.d.mem.total ? (us.d.mem.total / 1073741824).toFixed(1) + " GB" : ""
            }
            Item {   // where it goes: apps · cache · buffers · free
                id: memBar
                Layout.fillWidth: true
                implicitHeight: 10
                Row {
                    anchors.fill: parent
                    spacing: 2
                    Repeater {
                        model: us.memParts
                        Rectangle {
                            required property var modelData
                            width: Math.max(0, (memBar.width - 6) * (us.d.mem.total ? (modelData[1] || 0) / us.d.mem.total : 0))
                            height: memBar.height
                            radius: 2
                            color: modelData[2]
                        }
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 14
                Repeater {
                    model: us.memParts
                    UiLegend { required property var modelData; swatch: modelData[2]; text: modelData[0] + " " + ((modelData[1] || 0) / 1073741824).toFixed(1) }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: (us.d.procs || []).slice().sort((a, b) => b.mem - a.mem).slice(0, 4)
                    UiRow {
                        id: memRow
                        required property var modelData
                        readonly property real most: Math.max(1, ...(us.d.procs || []).map(p => p.mem))
                        interactive: false
                        implicitHeight: 26
                        GText { font.weight: Font.Bold; Layout.preferredWidth: 120; text: memRow.modelData.name; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 6
                            Rectangle { anchors.fill: parent; radius: 3; color: Glass.ctrl }
                            Rectangle { width: parent.width * memRow.modelData.mem / memRow.most; height: parent.height; radius: 3; color: Pal.primary }
                        }
                        GText { font.weight: Font.Bold; Layout.preferredWidth: 60; horizontalAlignment: Text.AlignRight; text: us.size(memRow.modelData.mem); color: Glass.textPrimary; font.pixelSize: Glass.fs(12) }
                    }
                }
            }

            UiHair {}

            UiSection { icon: Glass.ic.drives; tint: Pal.usage; label: "Disk I/O · nvme0"; note: m.ioTop || "60 min" }
            UiWell {
                pad: 8
                DiskIOGraph { Layout.fillWidth: true; Layout.preferredHeight: 84; samples: m.disk }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                UiLegend { swatch: Pal.primary; text: "read · peak " + us.rate(Math.max(0, ...m.disk.map(x => x[1]))) }
                UiLegend { swatch: Pal.tertiary; text: "write · " + us.rate(Math.max(0, ...m.disk.map(x => x[2]))) }
            }

            UiHair {}

            UiSection { icon: Glass.ic.thermometer; tint: Pal.usage; label: "Temperatures"; note: "60 min" }
            UiWell {
                pad: 8
                LinesGraph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 84
                    samples: m.temps
                    colors: [Pal.primary, Pal.tertiary, Pal.secondary]
                    lo: 25; hi: 95
                    limit: 85; limitLabel: "85°"
                }
            }
            Row {
                spacing: 14
                Repeater {
                    model: [["cpu", 1, Pal.primary], ["gpu", 2, Pal.tertiary], ["ssd", 3, Pal.secondary]]
                    UiLegend {
                        required property var modelData
                        readonly property var v: us.tempNow[modelData[1]]
                        swatch: modelData[2]
                        text: modelData[0] + (v !== undefined && v !== null ? " " + Math.round(v) + "°" : "")
                    }
                }
            }

            UiHair {}

            UiSection {
                icon: Glass.ic.treemap; tint: Pal.usage; label: "~ treemap"
                note: us.d.disk.total ? us.gb(us.d.disk.used).replace(/\.\d+$/, "") + " / " + Math.round(us.d.disk.total / 1e9) + " GB" : ""
            }
            GText { font.weight: Font.DemiBold; visible: !(us.tree.items || []).length; Layout.fillWidth: true; text: us.tree.error || "measuring ~ …"; color: Glass.textFaint; font.pixelSize: Glass.fs(11); wrapMode: Text.Wrap }
            Treemap {
                id: treemap
                visible: (us.tree.items || []).length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 120
                items: us.tree.items || []
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                UiLegend { swatch: Glass.orange; text: "untouched > 30 d" }
                Item { Layout.fillWidth: true }
                GText { font.weight: Font.Bold;
                    text: treemap.hovered ? treemap.hovered.name + " " + treemap.human(treemap.hovered.size)
                                          : (us.tree.total ? "~ " + treemap.human(us.tree.total) : "")
                    color: treemap.hovered ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(10)
                }
            }
        }
    }

    // keys: s sort · k pick / end the top process · Enter btop · Esc closes (PopWindow)
    function key(k) {
        if (k === Qt.Key_S) { sort = sort === "cpu" ? "mem" : "cpu"; return true; }
        if (k === Qt.Key_K) {
            if (picked !== "") killPicked();
            else if (procs.length) picked = procs[0].name;
            return true;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            pop.launch(["kitty", "--class", "btopfloat", "-e", "btop"]);
            return true;
        }
        return false;
    }
}
