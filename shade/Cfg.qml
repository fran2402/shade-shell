pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The user's settings, as shade-settings writes them, live: ~/.config/shade/settings.json (flat keys:
// "idle.timeout", "bar.seconds", …) and the font from ~/.config/shade/shade-apps.conf (shared with
// the shade apps). Bindings that call get() follow every change of the file.
Singleton {
    id: cfg
    readonly property string dir: Quickshell.env("HOME") + "/.config/shade"
    property var data: ({})
    property bool loaded: false
    function get(key, fallback) {
        const v = data[key];
        return v === undefined || v === null ? fallback : v;
    }

    // the interface font of the shade apps (Settings → Appearance → Font); Maple Mono unless changed
    property string font: "Maple Mono"
    // the default text size in px (Settings → Appearance → Default font size)
    property int fontSize: 12

    FileView {
        path: cfg.dir + "/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { cfg.data = JSON.parse(text()) || {}; } catch (e) { return; }
            cfg.loaded = true;
        }
        onLoadFailed: cfg.loaded = true      // no file yet: the defaults
    }
    FileView {
        path: cfg.dir + "/shade-apps.conf"   // QSettings ini: [General] font=…
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().match(/^font=(.*)$/m);
            let f = m ? m[1].trim() : "";
            if (f.startsWith("\"") && f.endsWith("\"")) f = f.slice(1, -1);
            cfg.font = f.length ? f : "Maple Mono";
            const z = text().match(/^fontSize=(\d+)/m);
            cfg.fontSize = z && +z[1] >= 8 && +z[1] <= 24 ? +z[1] : 12;
        }
    }
}
