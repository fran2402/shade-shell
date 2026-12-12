pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the bar's readouts show (Bar.qml), read once for every screen: processor, memory,
// temperature, disk, power draw, pending updates, the tools drawer, and the cava bars while
// music plays. Plain files (/proc, /sys) are read in place; only df, cava and updates.sh run.
Singleton {
    id: bd

    readonly property string home: Quickshell.env("HOME") || ""

    // ---- processor, memory, temperature, power: every 5 s ----
    property int cpu: 0                 // % busy since the last read
    property int mem: 0                 // % in use (MemTotal - MemAvailable)
    property int temp: 0                // °C, the CPU (k10temp)
    readonly property bool hot: temp >= 85
    property real watts: 0
    property bool charging: false
    property bool hasPower: false
    property var lastStat: null

    FileView { id: stat; path: "/proc/stat"; blockLoading: true }
    FileView { id: meminfo; path: "/proc/meminfo"; blockLoading: true }
    FileView { id: power; path: "/sys/class/power_supply/BAT0/power_now"; blockLoading: true; printErrors: false }
    FileView { id: batStatus; path: "/sys/class/power_supply/BAT0/status"; blockLoading: true; printErrors: false }
    FileView { id: tempFile; path: bd.tempPath; blockLoading: true; printErrors: false }
    // the CPU sensor's hwmon number changes between boots: ask the shell for it once
    property string tempPath: ""
    Process {
        running: true
        command: ["sh", "-c", "for f in /sys/devices/pci0000:00/0000:00:18.3/hwmon/hwmon*/temp1_input; do echo \"$f\"; break; done"]
        stdout: StdioCollector { onStreamFinished: bd.tempPath = text.trim() }
    }

    function sample() {
        stat.reload(); meminfo.reload(); power.reload(); batStatus.reload();
        if (tempPath) tempFile.reload();

        const c = (stat.text().split("\n")[0] || "").trim().split(/\s+/).slice(1).map(Number);
        if (c.length >= 4) {
            const idle = c[3] + (c[4] || 0), total = c.reduce((a, b) => a + b, 0);
            if (lastStat) {
                const dt = total - lastStat.total;
                cpu = dt > 0 ? Math.round(100 * (1 - (idle - lastStat.idle) / dt)) : cpu;
            }
            lastStat = { idle: idle, total: total };
        }
        const m = meminfo.text();
        const tot = +((/MemTotal:\s+(\d+)/.exec(m) || [])[1] || 0), av = +((/MemAvailable:\s+(\d+)/.exec(m) || [])[1] || 0);
        if (tot > 0) mem = Math.round(100 * (tot - av) / tot);
        const t = +tempFile.text().trim();
        if (tempPath && t > 0) temp = Math.round(t / 1000);
        const p = power.text().trim();
        hasPower = p.length > 0;
        watts = hasPower ? +p / 1e6 : 0;
        charging = batStatus.text().trim() === "Charging";
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: bd.sample() }

    // ---- disk: / in use, every 30 s ----
    property int disk: 0
    Process {
        id: df
        command: ["df", "--output=pcent", "/"]
        stdout: StdioCollector { onStreamFinished: { const v = parseInt(text.split("\n")[1]); if (!isNaN(v)) bd.disk = v; } }
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!df.running) df.running = true }

    // ---- pending updates (scripts/updates.sh), every Settings → Updates interval (0: at start only) ----
    property int updates: 0
    readonly property int updatesEvery: Cfg.get("updates.every", 3600)
    function checkUpdates() { if (!upd.running) upd.running = true; }
    Process {
        id: upd
        command: [Quickshell.shellDir + "/scripts/updates.sh"]
        stdout: StdioCollector {
            onStreamFinished: { try { bd.updates = parseInt(JSON.parse(text).text) || 0; } catch (e) {} }
        }
    }
    Timer {
        interval: Math.max(60, bd.updatesEvery) * 1000
        running: bd.updatesEvery > 0
        repeat: true
        onTriggered: bd.checkUpdates()
    }
    Timer { running: true; interval: 3000; onTriggered: bd.checkUpdates() }   // once the session has settled
    // run the upgrade in a terminal, then count again
    function upgrade() {
        Quickshell.execDetached(["kitty", "--class", "updates", "-e", "sh", "-c",
            "sudo pacman -Syu; qs -c shade ipc call bar updates; printf '\\nDone. Press Enter.'; read _"]);
    }

    // ---- the tools drawer (clipboard, colour, 2FA, emoji): open or shut, kept across restarts ----
    property bool toolsOpen: true
    FileView {
        id: toolsFile
        path: bd.home + "/.cache/shade/bar-tools"
        printErrors: false
        onLoaded: bd.toolsOpen = text().trim() !== "closed"
    }
    function toggleTools() {
        toolsOpen = !toolsOpen;
        toolsFile.setText(toolsOpen ? "open" : "closed");
    }

    // ---- cava: 18 bars while a player plays, and 15 s after it stops ----
    readonly property bool playing: !!Media.playing
    property bool cavaGrace: false
    onPlayingChanged: { if (!playing) cavaGrace = true; graceTimer.restart(); }
    Timer { id: graceTimer; interval: 15000; onTriggered: bd.cavaGrace = false }
    property string cava: ""
    readonly property string cavaConf: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shade/cava.conf"
    FileView {
        id: cavaConfFile
        path: bd.cavaConf
        printErrors: false
        Component.onCompleted: setText("[general]\nbars = 18\nframerate = 30\n\n[output]\nmethod = raw\nraw_target = /dev/stdout\n"
                                       + "data_format = ascii\nascii_max_range = 7\n")
    }
    Process {
        running: bd.playing || bd.cavaGrace
        command: ["cava", "-p", bd.cavaConf]
        stdout: SplitParser {
            onRead: line => {
                const bars = "▁▂▃▄▅▆▇█";
                bd.cava = line.split(";").filter(s => s.length).map(v => bars[Math.min(7, +v)] || "").join("");
            }
        }
        onRunningChanged: if (!running) bd.cava = ""
    }
}
