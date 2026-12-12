import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// Volume / brightness pop-up at the bottom middle (like Windows'), whatever changed them:
// keys, the shade's sliders, pavucontrol, another app. Volume comes from PipeWire's default
// output; the backlight has no change events, so it is read 4× a second (one tiny sysfs file).
// Hides 1.5 s after the last change; never takes clicks or the keyboard. Material You colours
// from the wallpaper (Pal), the same roles as the sound / brightness sliders in the popups.
Scope {
    id: osd
    required property var shell
    property string kind: ""            // "volume" | "brightness"
    property real value: 0              // 0..1 (volume may go past 1)
    property bool muted: false
    property bool ready: false          // ignore what's there at startup
    property bool shown: false

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: osd.sink ? [osd.sink] : [] }

    function show(k, v, m) {
        if (!ready) return;
        kind = k; value = v; muted = !!m;
        hideLater.restart();
        shown = true;
    }
    Timer { id: hideLater; interval: 800; onTriggered: osd.shown = false }
    Timer { interval: 1500; running: true; onTriggered: osd.ready = true }

    // volume
    Connections {
        target: osd.sink && osd.sink.audio ? osd.sink.audio : null
        function onVolumeChanged() { osd.show("volume", osd.sink.audio.volume, osd.sink.audio.muted); }
        function onMutedChanged() { osd.show("volume", osd.sink.audio.volume, osd.sink.audio.muted); }
    }

    // brightness
    property string backlight: ""
    property int maxBright: 1
    property int lastBright: -1
    Process {
        running: true
        command: ["sh", "-c", "d=$(ls -d /sys/class/backlight/* 2>/dev/null | head -1); [ -n \"$d\" ] && echo \"$d $(cat $d/max_brightness)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(" ");
                if (p.length === 2) { osd.maxBright = Math.max(1, +p[1]); osd.backlight = p[0] + "/brightness"; }
            }
        }
    }
    FileView {
        id: bright
        path: osd.backlight
        printErrors: false
        onLoaded: {
            const v = parseInt(text());
            if (isNaN(v)) return;
            if (osd.lastBright >= 0 && v !== osd.lastBright) osd.show("brightness", v / osd.maxBright, false);
            osd.lastBright = v;
        }
    }
    Timer { interval: 250; repeat: true; running: osd.backlight !== ""; onTriggered: bright.reload() }

    PanelWindow {
        id: win
        visible: osd.shown                      // Hyprland fades the whole window (blur too) on close
        screen: osd.shell.focusedScreen()
        anchors.bottom: true
        margins.bottom: 70
        exclusiveZone: 0
        implicitWidth: 300
        implicitHeight: 56
        color: "transparent"
        mask: Region {}                                 // click-through
        WlrLayershell.namespace: "shade-osd"            // blurred by the ^shade layer rule
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        UiPanel {
            id: pill
            anchors.fill: parent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 14
                Ph {
                    weight: "bold"
                    Layout.preferredWidth: 22
                    icon: osd.kind === "brightness" ? (osd.value < 0.4 ? Glass.ic.sunDim : Glass.ic.sun)
                        : osd.muted || osd.value <= 0 ? Glass.ic.volOff
                        : osd.value < 0.34 ? Glass.ic.volNone : osd.value < 0.67 ? Glass.ic.volLow : Glass.ic.vol
                    color: osd.muted ? Glass.red : Pal.primary
                    size: 20
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    // Material You, like the popups' sliders: the fill in primary on a tonal track
                    Rectangle { anchors.fill: parent; radius: 3; color: Qt.rgba(Pal.primary.r, Pal.primary.g, Pal.primary.b, 0.22) }
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, osd.value))
                        height: parent.height
                        radius: 3
                        color: osd.muted ? Glass.tick : Pal.primary
                        Behavior on color { ColorAnimation { duration: 90 * Glass.motionScale } }
                        Behavior on width { NumberAnimation { duration: 90 * Glass.motionScale } }
                    }
                }
                GText {
                    Layout.preferredWidth: 40
                    horizontalAlignment: Text.AlignRight
                    text: osd.muted ? "mute" : Math.round(osd.value * 100)
                    color: osd.muted ? Glass.red : Pal.primary
                    font.weight: Font.ExtraBold
                    font.pixelSize: Glass.fs(14)
                }
            }
        }
    }
}
