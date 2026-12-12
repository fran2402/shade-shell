import QtQuick
import QtQuick.Layouts

// Cores / system on the idle screen (Idle.qml), under the cpu card, beside the rain radar
// (disks are in IdleStats). The core bars take the height the rain radar sets.
//   st: scripts/idle.py output; updates: pending package updates (-1 = unknown)
IdleCard {
    id: c
    property var st: ({})
    property int updates: -1

    readonly property var cpu: st.cpu || {}
    function loadTint(p) { return p < 25 ? Pal.primary : p < 50 ? Glass.yellow : p < 75 ? Glass.orange : Glass.red; }   // calm in the accent, then warn → alert
    function uptime(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return d > 0 ? d + " d " + h + " h" : h > 0 ? h + " h " + m + " m" : m + " m";
    }

    component Sep: Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Glass.divider; opacity: 0.6 }
    component Stat: RowLayout {
        property string k
        property string v
        property color tint: Glass.textBody
        Layout.fillWidth: true
        GText { text: parent.k; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
        Item { Layout.fillWidth: true }
        GText { text: parent.v; color: parent.tint; font.pixelSize: Glass.fs(11) }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 20

        // ---- cores: one bar per thread
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8
            IdleHead { title: "cores"; dot: Glass.orange; note: "load " + (c.st.loadavg || []).join(" · ") }
            Row {
                id: cores
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 62
                readonly property var t: c.cpu.threads || []
                spacing: 3
                Repeater {
                    model: cores.t
                    Item {
                        required property var modelData
                        width: (cores.width - (cores.t.length - 1) * cores.spacing) / Math.max(1, cores.t.length)
                        height: cores.height
                        Rectangle { anchors.fill: parent; radius: 2; color: Glass.rowBg }          // the track, as in the usage popup
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, parent.height * modelData / 100)
                            radius: 2
                            color: c.loadTint(modelData)
                        }
                    }
                }
            }
        }
        Sep {}

        // ---- system
        ColumnLayout {
            Layout.preferredWidth: 170
            Layout.alignment: Qt.AlignTop
            spacing: 6
            IdleHead { title: "system"; dot: Glass.cyan }
            Stat { k: "uptime"; v: c.st.uptime ? c.uptime(c.st.uptime) : "–" }
            Stat { k: "procs"; v: c.st.nprocs || "–" }
            Stat {
                k: "power"
                v: c.st.battery ? c.st.battery.watts + " W" + (c.st.battery.status === "Charging" ? " ↑" : "") : "–"
            }
            Stat { k: "updates"; v: c.updates < 0 ? "–" : c.updates; tint: c.updates > 0 ? Glass.yellow : Glass.textBody }
        }
    }
}
