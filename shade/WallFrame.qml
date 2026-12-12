pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The wallpaper frame drawn by the `wall` config (~/.config/quickshell/wall): blurred,
// dimmed wallpaper around a sharp rounded "window", outlined. Its inner edge on each side is
// the bars' reserved space + gap + adjust. Popups that grow out of the frame (EdgePopup) and
// the bar popovers' click zones read the geometry from here.
Singleton {
    id: wf

    readonly property string home: Quickshell.env("HOME") || ""
    property var mons: []                       // hyprctl monitors -j

    // wall config (same defaults as wall/shell.qml)
    readonly property string image: cfg.image
    readonly property int gap: cfg.gap
    readonly property var adjust: cfg.adjust
    readonly property real blur: cfg.blur
    readonly property int blurMax: 64           // wall/Frame.qml
    readonly property real dim: cfg.dim
    readonly property color outline: cfg.outline
    // Settings → Appearance (glass.border / glass.rounding, = Hyprland's) over the wall's own
    readonly property int outlineWidth: Cfg.get("glass.border", cfg.outlineWidth)
    readonly property int rounding: Cfg.get("glass.rounding", cfg.rounding)
    readonly property string wallUrl: {
        let p = cfg.image || "";
        if (p.startsWith("~")) p = home + p.slice(1);
        return p === "" ? "" : p.startsWith("file:") ? p : "file://" + p;
    }

    // Hyprland's frosted glass of the wallpaper (~/.config/bootsplash/make-bg → frost.py), the
    // same blur kitty gets; wall/Frame.qml draws it in the margin. "" until made for this image.
    property string frostKey: ""                // "v=N WxH size mtime /path/to/image", written last
    property int frostGen: 0
    readonly property var frostParts: frostKey.split(" ")
    readonly property real frostAspect: {
        const m = (frostParts[1] || "").split("x");
        return m.length === 2 && +m[1] > 0 ? m[0] / m[1] : 0;
    }
    readonly property string frostUrl: frostParts.length >= 5
        && "file://" + frostParts.slice(4).join(" ") === wallUrl
        ? "file://" + home + "/.cache/bootsplash/bg.png?" + frostGen : ""
    FileView {
        path: wf.home + "/.cache/bootsplash/key"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { wf.frostKey = text().trim(); wf.frostGen++; }
    }

    function monitor(name) {
        for (const m of mons) if (m.name === name) return m;
        return mons.length ? mons[0] : null;
    }
    // frame geometry of one monitor, in its logical px: size W × H, inner edge per side l/t/r/b
    function bands(m) {
        if (!m) return { W: 1920, H: 1080, L: 0, T: 0, R: 0, B: 0, x: 0, y: 0 };
        const sc = m.scale || 1, r = m.reserved || [0, 0, 0, 0], g = gap, a = adjust || [];
        return { W: m.width / sc, H: m.height / sc, x: m.x, y: m.y,
                 L: Math.max(0, r[0] + g + (a[0] || 0)), T: Math.max(0, r[1] + g + (a[1] || 0)),
                 R: Math.max(0, r[2] + g + (a[2] || 0)), B: Math.max(0, r[3] + g + (a[3] || 0)) };
    }
    function bandsFor(screen) { return bands(monitor(screen ? screen.name : "")); }

    FileView {
        path: wf.home + "/.config/quickshell/wall/config.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        JsonAdapter {
            id: cfg
            property string image: ""
            property int gap: 8
            property var adjust: [0, 0, 0, 0]
            property real blur: 1.0
            property real dim: 0.04
            property string outline: "#aa959ba4"
            property int outlineWidth: 2
            property int rounding: 5
        }
    }

    Process {
        id: monProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            id: monOut
            onStreamFinished: {
                try {
                    const m = JSON.parse(monOut.text);
                    if (JSON.stringify(m.map(x => [x.name, x.reserved, x.width, x.height, x.scale, x.x, x.y]))
                        !== JSON.stringify(wf.mons.map(x => [x.name, x.reserved, x.width, x.height, x.scale, x.x, x.y])))
                        wf.mons = m;
                } catch (e) {}
            }
        }
    }
    function refresh() { if (!monProc.running) monProc.running = true; }
    // bars don't announce when they reserve space: poll, fast at first
    property int ticks: 0
    Timer {
        interval: wf.ticks < 15 ? 2000 : 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { wf.ticks++; wf.refresh(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "configreloaded"].includes(event.name)) {
                wf.ticks = 0;
                wf.refresh();
            }
        }
    }
}
