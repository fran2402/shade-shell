pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Accent roles taken from the wallpaper, Material You style (scripts/wallcolors.py), for the
// bar popups: titles, section icons, sliders, toggles, selection and button outlines. Every
// save of ~/.config/quickshell/wall/config.json runs the extraction again. Until it answers
// (or if it fails) the roles are One Dark's. The status colours below are harmonized with the
// source (turned ≤ 15° towards it). Glass's text, line, surface and status tokens bind to
// these, so every shade widget follows the wallpaper.
Singleton {
    id: pal

    property color source: "#61afef"
    property color primary: "#61afef"
    property color primaryInk: "#1e2127"
    property color secondary: "#56b6c2"
    property color secondaryInk: "#1e2127"
    property color tertiary: "#c678dd"
    property color tertiaryInk: "#1e2127"
    // the three a tone deeper
    property color primaryDim: "#4d8fc4"
    property color secondaryDim: "#4a9aa4"
    property color tertiaryDim: "#a35fb8"
    property color red: "#e06c75"
    property color orange: "#d19a66"
    property color yellow: "#e5c07b"
    property color green: "#98c379"
    property color cyan: "#56b6c2"
    property color blue: "#61afef"
    property color magenta: "#c678dd"
    // neutrals, tinted with the wallpaper (Glass's text, lines and opaque surfaces read these)
    property color textPrimary: "#d7dae0"
    property color textBody: "#abb2bf"
    property color textMuted: "#9da5b4"
    property color textFaint: "#7f848e"
    property color tick: "#5c6370"
    property color divider: "#4b5263"
    property color line: "#3e4451"
    property color base: "#1e2127"
    property color solidBase: "#1b1e24"
    property color solidRaised: "#21252b"
    property color passBg: "#2d3b26"
    property color failBg: "#4a2328"

    // every popup wears the same accent (titles, section icons, sliders, fills), so they read as
    // one set; secondary and tertiary only tell chart series apart
    readonly property color today: primary
    readonly property color battery: primary
    readonly property color wifi: primary
    readonly property color usage: primary
    readonly property color sound: primary
    readonly property color workspaces: primary

    // for telling many things apart (apps, mail senders, treemap boxes): the three accents, then
    // the same a tone deeper; all Material, so they follow the wallpaper with everything else
    readonly property var accents: [primary, tertiary, secondary, primaryDim, tertiaryDim, secondaryDim]

    readonly property string home: Quickshell.env("HOME") || ""

    function extract() {
        let p = wall.image || "";
        if (p === "") return;
        if (p.startsWith("~")) p = home + p.slice(1);
        if (p.startsWith("file://")) p = p.slice(7);
        proc.command = ["/usr/bin/python3", Quickshell.shellDir + "/scripts/wallcolors.py", p];
        proc.running = false;
        proc.running = true;
        // the same scheme for kitty, neovim and rofi (and through kitty's palette, zsh/bat/btop)
        apps.command = ["/usr/bin/python3", Quickshell.shellDir + "/scripts/apptheme.py", p];
        apps.running = false;
        apps.running = true;
    }

    FileView {
        path: pal.home + "/.config/quickshell/wall/config.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: Qt.callLater(pal.extract)          // every save, even with the same picture
        JsonAdapter { id: wall; property string image: "" }
    }
    Process { id: apps }
    // Settings → Appearance → colours (settings.json colors.*): extract again when they change
    readonly property string choice: Cfg.get("colors.source", "wallpaper") + " " + Cfg.get("colors.style", "tonal")
    onChoiceChanged: if (Cfg.loaded) Qt.callLater(pal.extract)
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                if (!d || d.error) return;
                pal.source = d.source; pal.primary = d.primary; pal.primaryInk = d.onPrimary;
                pal.secondary = d.secondary; pal.secondaryInk = d.onSecondary;
                pal.tertiary = d.tertiary; pal.tertiaryInk = d.onTertiary;
                if (d.primaryDim) { pal.primaryDim = d.primaryDim; pal.secondaryDim = d.secondaryDim; pal.tertiaryDim = d.tertiaryDim; }
                if (d.red) { pal.red = d.red; pal.orange = d.orange; pal.yellow = d.yellow; pal.green = d.green; pal.cyan = d.cyan; }
                if (d.blue) { pal.blue = d.blue; pal.magenta = d.magenta; }
                if (d.textPrimary) {
                    pal.textPrimary = d.textPrimary; pal.textBody = d.textBody; pal.textMuted = d.textMuted;
                    pal.textFaint = d.textFaint; pal.tick = d.tick; pal.divider = d.divider; pal.line = d.line;
                    pal.base = d.base; pal.solidBase = d.solidBase; pal.solidRaised = d.solidRaised;
                    pal.passBg = d.passBg; pal.failBg = d.failBg;
                }
            }
        }
    }
}
