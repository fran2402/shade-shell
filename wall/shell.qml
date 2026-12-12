// Framed wallpaper, drawn live instead of baked into an image (replaces hyprpaper).
//
// Run:      qs -c wall
// Change:   qs -c wall ipc call wall set ~/Pictures/whatever.jpg
//           (or edit config.json — it is watched and applied immediately)
// Query:    qs -c wall ipc call wall get
//
// Each monitor gets the image cover-scaled to its resolution, blurred, with a sharp
// rounded window inset by what the waybars reserve + `gap`. Bars move or resize,
// monitors come and go: the frame follows (re-reads `hyprctl monitors -j`).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root

    property var reserved: ({})        // monitor name -> [left, top, right, bottom]
    readonly property string home: Quickshell.env("HOME") || ""

    function fileUrl(p) {
        if (!p) return "";
        if (p.startsWith("~")) p = home + p.slice(1);
        return p.startsWith("file:") ? p : "file://" + p;
    }

    FileView {
        id: cfgFile
        path: (Quickshell.shellDir || (root.home + "/.config/quickshell/wall")) + "/config.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: cfg
            property string image: "~/.config/hypr/hans-kuPm6_LNRC0-unsplash.jpg"
            property int gap: 8
            property var adjust: [0, 0, 0, 0]    // per side [left, top, right, bottom]
            property real blur: 1.0
            property real dim: 0.04
            property string outline: "#aa959ba4"
            property int outlineWidth: 2
            property int rounding: 5
        }
    }

    // Hyprland's frosted glass of the wallpaper, baked by ~/.config/bootsplash/make-bg (frost.py:
    // decoration.blur's exact pipeline and values) whenever config.json's image changes. The
    // margin draws it so it matches kitty's blur; until it is made for this image, MultiEffect.
    property string frostKey: ""       // "v=N WxH size mtime /path/to/image", written last
    property int frostGen: 0
    readonly property var frostParts: frostKey.split(" ")
    readonly property bool frostCurrent: frostParts.length >= 5
        && frostParts.slice(4).join(" ") === fileUrl(cfg.image).replace(/^file:\/\//, "")
    readonly property real frostAspect: {
        const m = (frostParts[1] || "").split("x");
        return m.length === 2 && +m[1] > 0 ? m[0] / m[1] : 0;
    }
    readonly property string frostUrl: frostCurrent
        ? "file://" + home + "/.cache/bootsplash/bg.png?" + frostGen : ""
    FileView {
        path: root.home + "/.cache/bootsplash/key"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.frostKey = text().trim(); root.frostGen++; }
    }

    // Settings → Appearance → Rotate wallpaper (~/.config/shade/settings.json "wallpaper.rotate"):
    // "30m" or "daily" picks another picture from the current one's folder; off by default
    property string rotate: "off"
    // Settings → Appearance → glass (settings.json glass.*): corners and outline follow Hyprland's;
    // blur and brightness re-bake the frosted band (make-bg, as the user; not the boot-splash service)
    property var glass: ({})
    readonly property int rounding: glass["glass.rounding"] !== undefined ? glass["glass.rounding"] : cfg.rounding
    readonly property int outlineWidth: glass["glass.border"] !== undefined ? glass["glass.border"] : cfg.outlineWidth
    // the outline's colour (glass.borderColor): the wall config's grey, "#rrggbb", or a palette role,
    // asked of wallcolors.py (as the shell's Pal does) for the current picture
    readonly property string borderChoice: glass["glass.borderColor"] || "default"
    property var roles: ({})
    readonly property string outlineColor: /^#[0-9a-fA-F]{6}$/.test(borderChoice) ? "#dd" + borderChoice.slice(1)
        : roles[borderChoice] ? "#dd" + String(roles[borderChoice]).slice(1) : cfg.outline
    readonly property string rolesFor: ["primary", "secondary", "tertiary"].indexOf(borderChoice) >= 0 ? root.fileUrl(cfg.image).replace(/^file:\/\//, "") : ""
    // wallcolors.py reads colors.source / colors.style itself: a change of those asks again
    property string colorChoice: ""
    readonly property string rolesKey: rolesFor.length ? rolesFor + " " + colorChoice : ""
    onRolesKeyChanged: if (rolesFor.length) { rolesProc.running = false; rolesProc.running = true; }
    Process {
        id: rolesProc
        command: ["python3", root.home + "/.config/quickshell/shade/scripts/wallcolors.py", root.rolesFor]
        stdout: StdioCollector {
            onStreamFinished: { try { const d = JSON.parse(text.trim().split("\n").pop()); root.roles = { primary: d.primary, secondary: d.secondary, tertiary: d.tertiary }; } catch (e) {} }
        }
    }
    readonly property string frostWant: "s" + (glass["glass.blur"] !== undefined ? glass["glass.blur"] : 2)
                                       + ",b" + (glass["glass.brightness"] !== undefined ? glass["glass.brightness"] : 0.72)
    function checkFrost() {
        // the key's first field is "v=5,s<size>,b<brightness>": made with other values → again
        if (frostKey.length && frostParts[0].split(",").slice(1).join(",") !== frostWant && !bake.running) bake.running = true;
    }
    onFrostWantChanged: Qt.callLater(checkFrost)
    onFrostKeyChanged: Qt.callLater(checkFrost)
    Process { id: bake; command: [root.home + "/.config/bootsplash/make-bg"] }
    property double rotatedAt: 0       // ms; kept in ~/.cache/shade/wall-rotated across restarts
    FileView {
        path: root.home + "/.config/shade/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let r = "off", d = {};
            try { d = JSON.parse(text()) || {}; r = d["wallpaper.rotate"] || "off"; } catch (e) {}
            const g = {};
            for (const k of ["glass.rounding", "glass.border", "glass.blur", "glass.brightness", "glass.borderColor"]) if (d[k] !== undefined) g[k] = d[k];
            if (JSON.stringify(g) !== JSON.stringify(root.glass)) root.glass = g;
            root.colorChoice = (d["colors.source"] || "wallpaper") + " " + (d["colors.style"] || "tonal");
            if (r !== root.rotate && r !== "off") root.markRotated();   // the first change is a full period away
            root.rotate = r;
        }
    }
    FileView {
        id: rotatedFile
        path: root.home + "/.cache/shade/wall-rotated"
        printErrors: false
        onLoaded: root.rotatedAt = +text().trim() || 0
    }
    function markRotated() {
        root.rotatedAt = Date.now();
        rotatedFile.setText(String(root.rotatedAt));
    }
    Timer {
        interval: 60000; repeat: true; running: root.rotate !== "off"
        onTriggered: {
            const now = new Date(), last = new Date(root.rotatedAt);
            const due = root.rotate === "30m" ? now - last >= 30 * 60000 : now.toDateString() !== last.toDateString();
            if (due && !pick.running) pick.running = true;
        }
    }
    Process {
        id: pick
        readonly property string current: root.fileUrl(cfg.image).replace(/^file:\/\//, "")
        command: ["find", current.slice(0, current.lastIndexOf("/")), "-maxdepth", "1", "-type", "f",
                  "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp", ")"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pics = text.split("\n").filter(p => p.length && p !== pick.current);
                root.markRotated();
                if (pics.length) cfg.image = pics[Math.floor(Math.random() * pics.length)].replace(root.home, "~");
            }
        }
    }

    // the pictures shown, newest first (~/.cache/shade/wall-history.json: Settings offers them again)
    FileView {
        id: historyFile
        path: root.home + "/.cache/shade/wall-history.json"
        printErrors: false
        onLoaded: { root.histReady = true; root.noteImage(); }
        onLoadFailed: { root.histReady = true; root.noteImage(); }
    }
    property bool histReady: false
    Connections { target: cfg; function onImageChanged() { root.noteImage(); } }
    // the adapter fills in after `loaded`: the first look waits a moment
    Timer { running: true; interval: 1500; onTriggered: { root.histStarted = true; root.noteImage(); } }
    property bool histStarted: false
    function noteImage() {
        // not before the config is read: until then cfg.image is the built-in default
        if (!cfg.image || !root.histStarted || !root.histReady) return;
        let h = [];
        try { h = JSON.parse(historyFile.text()) || []; } catch (e) {}
        if (h[0] === cfg.image) return;
        h = [cfg.image].concat(h.filter(x => x !== cfg.image)).slice(0, 12);
        historyFile.setText(JSON.stringify(h, null, 1));
    }

    // reserved areas (the bars' exclusive zones) per monitor
    Process {
        id: mons
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            id: monsOut
            onStreamFinished: {
                try {
                    const out = {};
                    for (const m of JSON.parse(monsOut.text)) out[m.name] = m.reserved;
                    if (JSON.stringify(out) !== JSON.stringify(root.reserved)) root.reserved = out;
                } catch (e) {}
            }
        }
    }
    function refresh() { if (!mons.running) mons.running = true; }

    // bars start after us and don't emit events when they reserve space, so poll:
    // quickly for the first half minute, then slowly
    property int ticks: 0
    Timer {
        interval: root.ticks < 15 ? 2000 : 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { root.ticks++; root.refresh(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "configreloaded"].includes(event.name)) {
                root.ticks = 0;     // back to fast polling while bars re-settle
                root.refresh();
            }
        }
    }

    IpcHandler {
        target: "wall"
        function set(path: string): void { cfg.image = path; }
        function get(): string { return cfg.image; }
        function refresh(): void { root.refresh(); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "wall"

            Frame {
                anchors.fill: parent
                source: root.fileUrl(cfg.image)
                reserved: root.reserved[win.modelData.name] || [0, 0, 0, 0]
                gap: cfg.gap
                adjust: cfg.adjust
                blur: cfg.blur
                frost: root.frostUrl
                frostAspect: root.frostAspect
                dim: cfg.dim
                outline: root.outlineColor
                outlineWidth: root.outlineWidth
                rounding: root.rounding
            }
        }
    }
}
