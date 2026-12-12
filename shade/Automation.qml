import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower

// What Settings asks the shell to do by itself (Cfg keys in brackets):
//   dim the screen when idle (idle.dim) and suspend on battery (idle.suspend), neither while media
//   plays if asked (idle.awakeMedia); low-battery sound (sound.lowBattery) and power saver below
//   20 % (power.autoSaver); night light on a schedule (night.schedule, night.temp); lock when the
//   lid closes (lock.lid, hyprland.lua's switch bind calls `lock lid`) or the phone leaves
//   (lock.phone, phone.device). Each acts on changes only, so switching things by hand sticks.
Scope {
    id: auto
    required property var shell
    required property var desk
    required property var lock               // Lock.qml

    // ---- idle
    readonly property bool mediaAwake: Cfg.get("idle.awakeMedia", true) && Media.playing !== null
    readonly property bool onBattery: UPower.onBattery

    IdleMonitor {
        id: dimmer
        timeout: Math.max(30, Cfg.get("idle.dim", 120))
        enabled: !auto.mediaAwake
        respectInhibitors: Cfg.get("idle.awakeMedia", true)
        onIsIdleChanged: Quickshell.execDetached(isIdle ? ["brightnessctl", "-q", "-s", "set", "30%"]
                                                        : ["brightnessctl", "-q", "-r"])
    }
    IdleMonitor {
        timeout: Math.max(60, Cfg.get("idle.suspend", 1800))
        enabled: Cfg.get("idle.suspend", 1800) > 0 && auto.onBattery && !auto.mediaAwake
        respectInhibitors: Cfg.get("idle.awakeMedia", true)
        onIsIdleChanged: if (isIdle) auto.lock.suspend()
    }

    // ---- battery
    readonly property var bat: UPower.displayDevice
    readonly property real pct: bat && bat.ready ? (bat.percentage > 1 ? bat.percentage / 100 : bat.percentage) : 1
    readonly property bool low: onBattery && pct < 0.15
    readonly property bool saverWanted: onBattery && pct < 0.20 && Cfg.get("power.autoSaver", true)
    property var savedProfile: undefined     // what it was before the auto saver
    onLowChanged: if (low && Cfg.get("sound.lowBattery", true))
        Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/dialog-warning.oga"])
    onSaverWantedChanged: {
        if (saverWanted && PowerProfiles.profile !== PowerProfile.PowerSaver) {
            savedProfile = PowerProfiles.profile;
            PowerProfiles.profile = PowerProfile.PowerSaver;
        } else if (!saverWanted && savedProfile !== undefined) {
            PowerProfiles.profile = savedProfile;
            savedProfile = undefined;
        }
    }

    // ---- night light: "manual" (Display's switch), "sunset" (weather's sunset → sunrise), "20:00-07:00"
    property var nightWindow: undefined
    function minutes(hhmm) { const m = /^(\d+):(\d+)/.exec(hhmm || ""); return m ? +m[1] * 60 + +m[2] : -1; }
    function nightTick() {
        const sch = Cfg.get("night.schedule", "manual");
        let from = -1, to = -1;
        const m = /^(\d+)(?::(\d+))?-(\d+)(?::(\d+))?$/.exec(sch);     // "21:30-07:00" (or "20-07")
        if (m) { from = +m[1] * 60 + +(m[2] || 0); to = +m[3] * 60 + +(m[4] || 0); }
        else if (sch === "sunset") { from = minutes((auto.desk.weather || {}).sunset); to = minutes((auto.desk.weather || {}).sunrise); }
        if (from < 0 || to < 0) { nightWindow = undefined; return; }
        const d = new Date(), now = d.getHours() * 60 + d.getMinutes();
        const inside = from > to ? (now >= from || now < to) : (now >= from && now < to);
        if (inside === nightWindow) return;
        if (nightWindow !== undefined || inside) {
            Quickshell.execDetached(["pkill", "-x", "hyprsunset"]);
            if (inside) Quickshell.execDetached(["sh", "-c", "sleep 0.3; exec hyprsunset -t " + Math.round(Cfg.get("night.temp", 4000))]);
        }
        nightWindow = inside;
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: auto.nightTick() }
    Connections { target: Cfg; function onDataChanged() { auto.nightTick(); } }

    // ---- the window border's colour = the shell's outline (Settings → Appearance → Outline color)
    function hex2(v) { const h = Math.round(v * 255).toString(16); return h.length < 2 ? "0" + h : h; }
    readonly property string borderRgba: "rgba(" + hex2(Glass.border.r) + hex2(Glass.border.g) + hex2(Glass.border.b) + hex2(Glass.border.a) + ")"
    property string borderSent: ""
    function sendBorder() {
        // "default" is hyprland.lua's own; only a change of choice puts it back
        if (Glass.borderChoice === "default" && borderSent === "") return;
        if (borderRgba === borderSent) return;
        borderSent = borderRgba;
        Quickshell.execDetached(["hyprctl", "eval", 'hl.config({ ["general.col.active_border"] = "' + borderRgba + '" })']);
    }
    onBorderRgbaChanged: Qt.callLater(sendBorder)
    Component.onCompleted: Qt.callLater(sendBorder)

    // ---- lock when the phone leaves (KDE Connect stops reaching it)
    property var phoneHere: undefined
    Process {
        id: phoneCheck
        command: ["kdeconnect-cli", "-a", "--id-only"]
        stdout: StdioCollector {
            onStreamFinished: {
                const dev = Cfg.get("phone.device", "");
                const ids = text.split("\n").map(s => s.trim()).filter(s => s.length);
                const here = dev.length ? ids.includes(dev) : ids.length > 0;
                if (auto.phoneHere === true && !here && Cfg.get("lock.phone", false)) auto.lock.lock();
                auto.phoneHere = here;
            }
        }
    }
    Timer {
        interval: 20000; repeat: true; triggeredOnStart: true
        running: Cfg.get("lock.phone", false)
        onRunningChanged: if (!running) auto.phoneHere = undefined
        onTriggered: if (!phoneCheck.running) phoneCheck.running = true
    }
}
