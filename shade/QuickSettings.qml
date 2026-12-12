import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Quick settings (design v2): six tiles (left click toggles, right click opens the full
// settings), then volume and brightness.
ColumnLayout {
    id: qs

    required property var shell          // shell.qml root: st, dnd, run(), launch(), setBright()
    readonly property var st: shell.st

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool sinkMuted: !!(sink && sink.audio && sink.audio.muted)
    readonly property bool micLive: !!(source && source.audio && !source.audio.muted)
    readonly property real vol: sink && sink.audio ? sink.audio.volume : 0

    spacing: 10

    PwObjectTracker { objects: [qs.sink, qs.source].filter(o => o) }

    UiSection { icon: Glass.ic.sliders2; tint: Pal.today; label: "Quick settings" }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 6
        rowSpacing: 6
        uniformCellWidths: true

        UiTile {
            icon: qs.st.wifi ? Glass.ic.wifi : Glass.ic.wifiOff
            label: "Wi-Fi"
            available: qs.st.wifi !== null
            on: qs.st.wifi === true
            sub: !available ? "unavailable" : on ? (qs.st.ssid || "not connected") : "off"
            onClicked: qs.shell.run(["nmcli", "radio", "wifi", on ? "off" : "on"])
            onRightClicked: qs.shell.launch(["kitty", "--class", "nmtui", "-e", "nmtui"])
        }
        UiTile {
            icon: Glass.ic.bluetooth
            label: "Bluetooth"
            available: qs.st.bt !== null
            on: qs.st.bt === true
            sub: !available ? "unavailable" : on ? (qs.st.btdev || "on") : "off"
            onClicked: qs.shell.run(["bluetoothctl", "power", on ? "off" : "on"])
            onRightClicked: qs.shell.launch(["blueman-manager"])
        }
        UiTile {
            icon: Glass.ic.bellOff
            label: "Silent"               // do-not-disturb
            on: qs.shell.dnd
            sub: on ? "on" : "off"
            onClicked: qs.shell.dnd = !qs.shell.dnd
        }
        UiTile {
            icon: Glass.ic.moon
            label: "Night light"
            on: qs.st.night === true
            sub: on ? qs.shell.nightTemp + " K" : "off"
            onClicked: on ? qs.shell.run(["pkill", "-x", "hyprsunset"])
                          : qs.shell.run(["hyprsunset", "-t", String(qs.shell.nightTemp)])
        }
        UiTile {
            icon: on ? Glass.ic.mic : Glass.ic.micOff
            label: "Microphone"
            available: !!qs.source
            on: qs.micLive
            sub: !available ? "no input" : on ? "live" : "muted"
            onClicked: if (qs.source && qs.source.audio) qs.source.audio.muted = !qs.source.audio.muted
            onRightClicked: qs.shell.launch(["pavucontrol", "--tab=4"])
        }
        UiTile {
            icon: Glass.ic.gauge
            label: "Power mode"
            available: qs.st.profile !== ""
            on: available && qs.st.profile !== "balanced"
            sub: available ? qs.st.profile.replace("power-", "") : "unavailable"
            // balanced → performance → power-saver → balanced
            onClicked: {
                const next = { "balanced": "performance", "performance": "power-saver", "power-saver": "balanced" };
                qs.shell.run(["powerprofilesctl", "set", next[qs.st.profile] || "balanced"]);
            }
        }
    }

    UiSlider {
        visible: !!qs.sink
        value: qs.vol
        fill: qs.sinkMuted ? Glass.tick : Pal.tertiary
        icon: qs.sinkMuted ? Glass.ic.speakerOff : Glass.ic.speaker
        iconColor: qs.sinkMuted ? Glass.red : ink
        iconClickable: true
        onIconClicked: if (qs.sink && qs.sink.audio) qs.sink.audio.muted = !qs.sink.audio.muted
        onMoved: v => { if (qs.sink && qs.sink.audio) qs.sink.audio.volume = v; }
    }
    UiSlider {
        visible: qs.st.bright >= 0
        value: Math.max(0, qs.st.bright) / 100
        readout: Math.max(0, qs.st.bright) + "%"
        icon: Glass.ic.sun
        onMoved: v => qs.shell.setBright(v)          // coalesced in shell.qml
    }
}
