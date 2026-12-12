import QtQuick
import QtQuick.Layouts

// CPU, memory over network, and disks on the idle screen (Idle.qml): three cards in a row,
// stretched to the weather card's height beside them (the graphs take the extra height).
//   st: scripts/idle.py output; cpuHist: CPU % over time; down / up: Mb/s now and over time
RowLayout {
    id: c
    property var st: ({})
    property var cpuHist: []
    property real down: 0
    property real up: 0
    property var downHist: []
    property var upHist: []

    Layout.preferredWidth: 660
    spacing: 16
    readonly property var cpu: st.cpu || {}
    readonly property var mem: st.mem || {}
    readonly property real gb: 1024 * 1024 * 1024
    readonly property color memTint: Pal.primary
    function rate(v) { return v >= 100 ? Math.round(v) : v >= 10 ? v.toFixed(0) : v.toFixed(1); }
    function io(v) { return v >= 1e9 ? (v / 1e9).toFixed(1) + " GB/s" : v >= 1e6 ? (v / 1e6).toFixed(1) + " MB/s" : Math.round(v / 1e3) + " kB/s"; }
    function size(b) { return b >= 1e12 ? (b / 1e12).toFixed(1) + " TB" : Math.round(b / 1e9) + " GB"; }
    // the disks (scripts/idle.py), then swap: innermost ring first
    readonly property var disks: (st.disks || []).concat(st.swap && st.swap.total ? [{ label: "swap", pct: Math.round(100 * st.swap.used / st.swap.total) }] : [])
    readonly property var diskTints: [Pal.primary, Pal.secondary, Pal.tertiary, Glass.textMuted]

    // ---- cpu
    IdleCard {
        Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
        spacing: 6
        IdleHead { title: "cpu"; dot: Glass.orange }
        RowLayout {
            spacing: 8
            GText { font.weight: Font.Bold; text: (c.cpu.total ?? "–") + "%"; color: Glass.textPrimary; font.pixelSize: Glass.fs(22) }
            GText { visible: !!c.cpu.ghz; text: (c.cpu.ghz || 0).toFixed(1) + " GHz"; color: Glass.textMuted; font.pixelSize: Glass.fs(11); Layout.alignment: Qt.AlignBaseline }
        }
        IdleLine { Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 34; Layout.topMargin: 6; values: c.cpuHist; tint: Pal.primary; floor: 0 }
    }

    // ---- memory, network under it
    IdleCard {
        Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
        spacing: 6
        IdleHead { title: "memory"; dot: c.memTint }
        RowLayout {
            spacing: 8
            GText { font.weight: Font.Bold; text: c.mem.total ? (c.mem.used / c.gb).toFixed(1) : "–"; color: Glass.textPrimary; font.pixelSize: Glass.fs(22) }
            GText { text: "/ " + (c.mem.total ? (c.mem.total / c.gb).toFixed(1) : "–") + " GB"; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
        }
        // segments
        Row {
            id: segs
            Layout.fillWidth: true
            Layout.topMargin: 8
            readonly property int n: 16
            spacing: 3
            Repeater {
                model: segs.n
                Rectangle {
                    required property int index
                    width: (segs.width - (segs.n - 1) * segs.spacing) / segs.n
                    height: 14
                    radius: 2
                    color: c.mem.total && index < Math.round(c.mem.used / c.mem.total * segs.n) ? c.memTint : Glass.rowBg
                }
            }
        }
        IdleHead { title: "network"; dot: Glass.cyan; Layout.topMargin: 14 }
        RowLayout {
            spacing: 10
            GText { text: "↓ " + c.rate(c.down) + " Mb/s"; color: c.memTint; font.pixelSize: Glass.fs(13) }
            GText { text: "↑ " + c.rate(c.up); color: Pal.tertiary; font.pixelSize: Glass.fs(13) }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 34
            implicitHeight: 34
            readonly property real peak: Math.max(1, ...c.downHist, ...c.upHist)
            IdleLine { anchors.fill: parent; values: c.downHist; tint: c.memTint; dashed: true; floor: 0; ceil: parent.peak }
            IdleLine { anchors.fill: parent; values: c.upHist; tint: Pal.tertiary; floor: 0; ceil: parent.peak }
        }
    }

    // ---- disks: one ring each, nested, the legend under them; disk i/o and free space at the foot
    IdleCard {
        Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
        spacing: 10
        IdleHead { title: "disks"; dot: Glass.green }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12
            Canvas {
                id: rings
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                implicitWidth: 104
                implicitHeight: 104
                readonly property var d: c.disks
                onDChanged: requestPaint()
                    readonly property color accent: Pal.primary
                    onAccentChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const t = 7, gap = 4, n = d.length, cx = width / 2, cy = height / 2;
                    ctx.lineWidth = t;
                    ctx.lineCap = "round";
                    for (let i = 0; i < n; i++) {          // index 0 innermost, last on the outside
                        const r = width / 2 - t / 2 - (n - 1 - i) * (t + gap);
                        if (r <= t) continue;
                        ctx.strokeStyle = Glass.rowBg;          // the track, as in the usage popup
                        ctx.beginPath(); ctx.arc(cx, cy, r, 0, 2 * Math.PI); ctx.stroke();
                        const f = Math.max(0, Math.min(1, d[i].pct / 100));
                        if (f <= 0) continue;
                        ctx.strokeStyle = c.diskTints[i % c.diskTints.length];
                        ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + f * 2 * Math.PI); ctx.stroke();
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: c.disks
                    RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 4; color: c.diskTints[index % c.diskTints.length] }
                        GText { Layout.fillWidth: true; text: modelData.label; color: Glass.textBody; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
                        GText { text: modelData.pct + "%"; color: modelData.pct >= 90 ? Glass.red : Glass.textBody; font.pixelSize: Glass.fs(11) }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            GText { visible: !!c.st.io; text: "r " + (c.st.io ? c.io(c.st.io[0]) : ""); color: c.memTint; font.pixelSize: Glass.fs(11) }
            GText { visible: !!c.st.io; text: "w " + (c.st.io ? c.io(c.st.io[1]) : ""); color: Pal.tertiary; font.pixelSize: Glass.fs(11) }
            Item { Layout.fillWidth: true }
            GText {
                readonly property var root: (c.st.disks || []).find(d => d.label === "/")
                visible: !!root && root.free !== undefined
                text: root ? c.size(root.free) + " free" : ""
                color: Pal.primary
                font.pixelSize: Glass.fs(11)
            }
        }
    }
}
