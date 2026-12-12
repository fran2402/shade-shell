import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Phone popover (right frame edge, SUPER+W): KDE Connect for the phone's status and actions,
// adb + scrcpy for its screen. Status from scripts/phone.py, polled every 5 s while open.
//   battery ring · cellular / Wi-Fi / temperature · storage / RAM meters
//   the phone's screen: the real scrcpy window, placed behind a see-through, click-through hole in
//   the popover (Wayland can't nest windows), so touch and typing go straight to scrcpy;
//   back / home / recents under it
//   actions: lock / unlock · browse files · send clipboard · screenshot · record · ring
//   (unlock: Enter, the PIN from ~/.local/share/shade/phone-pin (0600), Enter; lock: the sleep key)
// KDE Connect gives the status while the phone is reachable; the screen, Wi-Fi, storage, RAM,
// temperature and latency need adb (USB, or wireless debugging + `adb connect`).
ColumnLayout {
    id: ph

    required property var pop
    readonly property bool active: pop.current === "phone"
    property var d: ({ kdc: null, adb: null, ping: null })

    readonly property var kdc: d.kdc
    readonly property var adb: d.adb
    readonly property bool reachable: !!kdc && kdc.reachable
    readonly property bool hasAdb: !!adb
    readonly property string devId: kdc ? kdc.id : ""
    readonly property string name: (adb && adb.model) || (kdc && kdc.name) || "Phone"
    readonly property string home: Quickshell.env("HOME") || ""

    width: 360
    spacing: Glass.s3

    function gb(bytes) { return bytes >= 1e9 ? (bytes / 1e9).toFixed(bytes >= 1e11 ? 0 : 1) + "G" : Math.round(bytes / 1e6) + "M"; }
    function cellIcon() {
        if (!kdc || !kdc.net) return Glass.ic.cellOff;
        return [Glass.ic.cellNone, Glass.ic.cellLow, Glass.ic.cellMedium, Glass.ic.cellHigh, Glass.ic.cellFull][Math.max(0, Math.min(4, kdc.netStrength || 0))];
    }
    function kdeconnect(args) {
        if (!devId) return;
        Quickshell.execDetached(["kdeconnect-cli", "-d", devId].concat(args));
    }
    function stamp() { return new Date().toISOString().slice(0, 19).replace(/[:T]/g, "-"); }

    // ---- data ----
    Process {
        id: proc
        command: ["python3", Quickshell.shellDir + "/scripts/phone.py"]
        stdout: StdioCollector {
            onStreamFinished: { try { ph.d = JSON.parse(text); } catch (e) {} }
        }
    }
    Timer {
        interval: 5000; repeat: true; triggeredOnStart: true
        running: ph.active
        onTriggered: if (!proc.running) proc.running = true
    }

    // ---- the screen: the real scrcpy window behind the popover's cutout (EdgePopup) ----
    property var host: null                          // the PopWindow, set by it
    readonly property Item cutout: hasAdb ? hole : null
    readonly property real cutoutRadius: frame.screenR
    readonly property bool cutoutOpen: mir.running && placed !== ""    // see-through once scrcpy sits there
    readonly property bool holdsFocus: mir.running                     // clicks into scrcpy keep the popover open
    readonly property bool wantMirror: active && hasAdb && !!host && host.reveal >= 1
    onWantMirrorChanged: wantMirror ? startMirror() : stopMirror()
    property string placed: ""                       // the screen rectangle scrcpy was last put on
    Process { id: mir; onExited: ph.placed = "" }
    function startMirror() {
        if (mir.running) return;
        placed = "";
        const r = host.cutoutScreen;
        mir.command = ["scrcpy", "-s", adb.serial, "--no-audio", "--window-title=shade-phone", "--window-borderless",
                       "--window-width=" + Math.max(100, r.width || 268), "--window-height=" + Math.max(100, r.height || 595)];
        mir.running = true;
    }
    function stopMirror() { if (mir.running) mir.signal(15); }
    // put the window on the hole once it exists, and again whenever the hole moves
    Process {
        id: placer
        property string want: ""
        onExited: code => { if (code === 0) ph.placed = placer.want; }
    }
    Timer { interval: 250; repeat: true; running: mir.running; onTriggered: ph.place() }
    function place() {
        const r = host ? host.cutoutScreen : null;
        if (!r || r.width <= 0 || placer.running) return;
        const key = [r.x, r.y, r.width, r.height].join(",");
        if (key === placed) return;
        placer.want = key;
        placer.command = ["sh", "-c",
            'hyprctl clients -j | grep -q \'"title": "shade-phone"\' || exit 1; '
            + 'w="title:^shade-phone$"; '
            + 'hyprctl dispatch "hl.dsp.window.resize({ x = $3, y = $4, window = \\"$w\\" })" >/dev/null && '
            + 'hyprctl dispatch "hl.dsp.window.move({ x = $1, y = $2, window = \\"$w\\" })" >/dev/null',
            "_", String(r.x), String(r.y), String(r.width), String(r.height)];
        placer.running = true;
    }
    // ---- lock / unlock (adb) ----
    readonly property bool locked: !adb || adb.locked !== false
    function toggleLock() {
        if (!hasAdb) return;
        if (locked)
            Quickshell.execDetached(["sh", "-c",
                'pin=$(cat "$2" 2>/dev/null) && [ -n "$pin" ] || exit 1; '
                + 'adb -s "$1" shell input keyevent 66 && adb -s "$1" shell input text "$pin" && adb -s "$1" shell input keyevent 66',
                "_", adb.serial, home + "/.local/share/shade/phone-pin"]);
        else
            keyevent(223);                                   // KEYCODE_SLEEP: screen off, locked
        relock.restart();
    }
    Timer { id: relock; interval: 1500; onTriggered: if (!proc.running) proc.running = true }   // read the new state
    function keyevent(code) { if (hasAdb) Quickshell.execDetached(["adb", "-s", adb.serial, "shell", "input", "keyevent", String(code)]); }

    // recording: scrcpy without a window, stopped with SIGINT so the file is finalised
    Process {
        id: rec
        property string file: ""
    }
    function toggleRecord() {
        if (rec.running) { rec.signal(2); return; }
        if (!hasAdb) return;
        rec.file = home + "/Videos/phone-" + stamp() + ".mp4";
        rec.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && exec scrcpy -s "$1" --no-window --record="$2"', "_", adb.serial, rec.file];
        rec.running = true;
    }
    function screenshot() {
        if (!hasAdb) return;
        const f = home + "/Pictures/Screenshots/phone-" + stamp() + ".png";
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && adb -s "$1" exec-out screencap -p > "$2" && wl-copy < "$2"',
                                 "_", adb.serial, f]);
    }
    function browse() {
        if (!reachable) return;
        pop.launch([Quickshell.shellDir + "/scripts/phone_files.sh", devId]);    // remounts a stale mount
    }

    // ---- title ----
    UiTitle {
        icon: Glass.ic.phone; title: "Phone"
        context: ph.name + " · " + (!ph.reachable && !ph.hasAdb ? "offline" : ph.hasAdb ? (ph.adb.wireless ? "wireless" : "usb") : "kde connect")
        Rectangle { width: 7; height: 7; radius: 4; color: ph.reachable || ph.hasAdb ? Glass.green : Glass.tick }
        GText { text: ph.d.ping !== null && ph.d.ping !== undefined ? ph.d.ping + " ms" : ph.reachable ? "online" : "offline"
                color: Glass.textMuted; font.pixelSize: Glass.fsSmall }
    }

    // ---- status ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Glass.s4
        IdleRing {
            implicitWidth: 88; implicitHeight: 88
            thickness: 7
            frac: ph.kdc && ph.kdc.battery !== undefined ? ph.kdc.battery / 100 : 0
            label: ph.kdc && ph.kdc.battery !== undefined ? String(ph.kdc.battery) : "–"
            labelSize: 30
            labelWeight: Font.ExtraBold
            unit: ph.kdc && ph.kdc.battery !== undefined ? "%" : ""
            tint: ph.kdc && ph.kdc.battery !== undefined && ph.kdc.battery <= 20 && !ph.kdc.charging ? Glass.red : Pal.primary
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Glass.s2
            RowLayout {
                spacing: Glass.s2
                Ph { icon: ph.cellIcon(); size: 15; color: Pal.primary }
                GText { text: ph.kdc && ph.kdc.net ? ph.kdc.net : "no cellular info"; color: ph.kdc && ph.kdc.net ? Glass.textPrimary : Glass.textFaint }
            }
            RowLayout {
                spacing: Glass.s2
                Ph { icon: Glass.ic.wifi; size: 15; color: Pal.secondary }
                GText { Layout.maximumWidth: 150; elide: Text.ElideRight
                        text: ph.adb && ph.adb.ssid ? ph.adb.ssid : "–"; color: ph.adb && ph.adb.ssid ? Glass.textPrimary : Glass.textFaint }
                GText { visible: !!ph.adb && ph.adb.rssi !== undefined; text: ph.adb ? ph.adb.rssi + " dBm" : ""; color: Glass.textFaint; font.pixelSize: Glass.fsSmall }
            }
            RowLayout {
                spacing: Glass.s2
                Ph { icon: Glass.ic.thermometer; size: 15; color: Pal.tertiary }
                GText { text: ph.adb && ph.adb.temp !== undefined ? ph.adb.temp.toFixed(1) + " °C" : "–"
                        color: ph.adb && ph.adb.temp !== undefined ? Glass.textPrimary : Glass.textFaint }
            }
        }
    }
    Repeater {
        model: [["storage", Glass.ic.drives, ph.adb ? ph.adb.storageUsed : 0, ph.adb ? ph.adb.storageTotal : 0, Pal.secondary],
                ["RAM", Glass.ic.memory, ph.adb ? ph.adb.ramUsed : 0, ph.adb ? ph.adb.ramTotal : 0, Pal.tertiary]]
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: Glass.s2
            Ph { icon: modelData[1]; size: 14; color: modelData[4] }
            GText { Layout.preferredWidth: 56; text: modelData[0]; color: Glass.textMuted; font.pixelSize: Glass.fsSmall }
            UiSeg { Layout.fillWidth: true; count: 20; h: 6; fill: modelData[4]; value: modelData[3] > 0 ? modelData[2] / modelData[3] : 0 }
            GText { Layout.preferredWidth: 64; horizontalAlignment: Text.AlignRight
                    text: modelData[3] > 0 ? ph.gb(modelData[2]) + "/" + ph.gb(modelData[3]) : "–"
                    color: Glass.textPrimary; font.pixelSize: Glass.fsSmall; font.weight: Font.Bold }
        }
    }

    UiHair {}

    // ---- screen + actions ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Glass.s3

        ColumnLayout {
            spacing: Glass.s2
            Item {
                id: frame
                // the phone's own proportions; a bezel around the screen
                readonly property real devW: (ph.adb && ph.adb.screenW) || 1080
                readonly property real devH: (ph.adb && ph.adb.screenH) || 2400
                readonly property int bezel: 6
                readonly property real screenR: Math.round((width - 2 * bezel) * 0.045)    // = the window rule's rounding
                Layout.preferredWidth: 280
                Layout.preferredHeight: (280 - 2 * bezel) * devH / devW + 2 * bezel

                // the bezel only: inside it is the hole scrcpy shows through
                Rectangle {
                    anchors.fill: parent
                    radius: frame.screenR + frame.bezel
                    color: "transparent"
                    border.width: frame.bezel
                    border.color: Glass.well
                }
                Rectangle {
                    anchors.fill: parent
                    radius: frame.screenR + frame.bezel
                    color: "transparent"
                    border.width: 1
                    border.color: Glass.ctrl
                }
                Item {
                    id: hole
                    anchors.fill: parent
                    anchors.margins: frame.bezel
                }
                // until scrcpy sits in the hole (or without adb): the well and a note
                Rectangle {
                    anchors.fill: hole
                    visible: !ph.cutoutOpen
                    radius: frame.screenR
                    color: Glass.well
                    UiEmpty {
                        anchors.centerIn: parent
                        width: parent.width - 40
                        icon: Glass.ic.screencast
                        text: ph.hasAdb ? "starting scrcpy…" : "no screen"
                        sub: ph.hasAdb ? "" : "needs adb: USB, or wireless debugging"
                    }
                }
            }
            // Android navigation
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Glass.s4
                UiIconButton { size: 30; icon: Glass.ic.caretLeft; tip: "Back"; enabled: ph.hasAdb; opacity: enabled ? 1 : 0.4; onClicked: ph.keyevent(4) }
                UiIconButton { size: 30; icon: Glass.ic.circle; tip: "Home"; enabled: ph.hasAdb; opacity: enabled ? 1 : 0.4; onClicked: ph.keyevent(3) }
                UiIconButton { size: 30; icon: Glass.ic.rect; tip: "Recent apps"; enabled: ph.hasAdb; opacity: enabled ? 1 : 0.4; onClicked: ph.keyevent(187) }
            }
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignBottom
            spacing: Glass.s2
            UiIconButton { size: 40; icon: ph.locked ? Glass.ic.lock : Glass.ic.lockOpen; on: !ph.locked
                           tip: ph.locked ? "Unlock" : "Lock"; enabled: ph.hasAdb; opacity: enabled ? 1 : 0.4; onClicked: ph.toggleLock() }
            UiIconButton { size: 40; icon: Glass.ic.folderOpen; tip: "Browse files"; enabled: ph.reachable; opacity: enabled ? 1 : 0.4; onClicked: ph.browse() }
            UiIconButton { size: 40; icon: Glass.ic.clipboard; tip: "Send clipboard"; enabled: ph.reachable; opacity: enabled ? 1 : 0.4
                           onClicked: ph.kdeconnect(["--send-clipboard"]) }
            UiIconButton { size: 40; icon: Glass.ic.camera; tip: "Screenshot"; enabled: ph.hasAdb; opacity: enabled ? 1 : 0.4; onClicked: ph.screenshot() }
            UiIconButton { size: 40; icon: rec.running ? Glass.ic.stop : Glass.ic.record; tint: Glass.red; on: rec.running
                           tip: rec.running ? "Stop recording" : "Record the screen"; enabled: ph.hasAdb || rec.running; opacity: enabled ? 1 : 0.4
                           onClicked: ph.toggleRecord() }
            Item { Layout.preferredHeight: Glass.s2 }
            UiIconButton { size: 40; icon: Glass.ic.bellRinging; tip: "Ring the phone"; enabled: ph.reachable; opacity: enabled ? 1 : 0.4
                           onClicked: ph.kdeconnect(["--ring"]) }
        }
    }
}
