import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Sound popover (design v2; identity: magenta). Output volume + mute, output devices, the
// microphone, per-app volume. All PipeWire, live. (No level meters: Quickshell 0.3.2's
// PwNodePeakMonitor crashed the shell in its PipeWire callbacks.)
ColumnLayout {
    id: snd

    required property var pop
    readonly property bool active: pop.current === "sound"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool muted: !!(sink && sink.audio && sink.audio.muted)
    readonly property real vol: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool micLive: !!(source && source.audio && !source.audio.muted)
    readonly property real micVol: source && source.audio ? source.audio.volume : 0

    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var apps: nodes.filter(n => n.audio && n.isStream && !n.isSink)

    width: 300
    spacing: 12

    PwObjectTracker { objects: [snd.sink, snd.source].concat(snd.apps).filter(o => o) }

    function nodeName(n) { return n ? (n.description || n.nickname || n.name || "output") : ""; }
    function appName(n) { const p = n.properties || {}; return p["application.name"] || n.description || n.name || "app"; }
    function appTitle(n) { const p = n.properties || {}; return p["media.name"] || ""; }
    function setVol(v) { if (sink && sink.audio) { sink.audio.volume = Math.max(0, Math.min(1.5, v)); if (v > 0) sink.audio.muted = false; } }

    UiTitle {
        icon: Glass.ic.speaker; tint: Pal.sound; title: "Sound"; context: "PipeWire"
        GText { text: (snd.muted ? "muted · " : "") + Math.round(snd.vol * 100) + "%"; color: snd.muted ? Glass.red : Pal.sound; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
    }

    // ── output ─────────────────────────────────────────────
    UiSection { icon: Glass.ic.speaker; tint: Pal.sound; label: "Output" }
    UiSlider {
        value: snd.vol
        fill: snd.muted ? Glass.tick : Pal.tertiary
        icon: snd.muted ? Glass.ic.speakerOff : Glass.ic.speaker
        iconColor: snd.muted ? Glass.red : ink
        iconClickable: true
        onIconClicked: if (snd.sink && snd.sink.audio) snd.sink.audio.muted = !snd.muted
        onMoved: v => snd.setVol(v)
    }

    UiHair {}

    // ── devices ────────────────────────────────────────────
    UiSection { icon: Glass.ic.headphones; tint: Pal.sound; label: "Devices"; note: snd.sinks.length + (snd.sinks.length === 1 ? " sink" : " sinks") }
    GText { font.weight: Font.DemiBold; visible: snd.sinks.length === 0; text: "no outputs"; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
    Repeater {
        model: snd.sinks
        UiRow {
            id: dev
            required property var modelData
            readonly property bool on: snd.sink === modelData
            implicitHeight: 40
            selected: on
            onClicked: Pipewire.preferredDefaultAudioSink = dev.modelData
            Rectangle {
                implicitWidth: 24; implicitHeight: 24; radius: 3
                color: dev.on ? Pal.sound : Glass.rowBg
                Ph { anchors.centerIn: parent; icon: Glass.ic.speaker; weight: dev.on ? "fill" : "regular"; size: 13; color: dev.on ? Pal.primaryInk : Glass.textFaint }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                GText { font.weight: Font.Bold; Layout.fillWidth: true; text: snd.nodeName(dev.modelData); color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight }
                GText { font.weight: Font.DemiBold; Layout.fillWidth: true; text: dev.modelData.name || ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10); elide: Text.ElideMiddle }
            }
            Ph { visible: dev.on; icon: Glass.ic.check; weight: "bold"; size: 14; color: Pal.sound }
        }
    }

    UiHair {}

    // ── microphone ─────────────────────────────────────────
    UiSection {
        icon: Glass.ic.mic; tint: Pal.sound; label: "Microphone"
        UiBadge {
            visible: !!snd.source
            text: snd.micLive ? "live" : "muted"
            tint: snd.micLive ? Glass.green : Glass.red
            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                        onClicked: if (snd.source && snd.source.audio) snd.source.audio.muted = !snd.source.audio.muted }
        }
    }
    GText { Layout.fillWidth: true; text: snd.source ? snd.nodeName(snd.source) : "no input"; color: Glass.textMuted; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
    UiSlider {
        visible: !!snd.source
        value: snd.micVol
        fill: snd.micLive ? Pal.tertiary : Glass.tick
        icon: snd.micLive ? Glass.ic.mic : Glass.ic.micOff
        iconColor: snd.micLive ? ink : Glass.red
        onMoved: v => { if (snd.source && snd.source.audio) snd.source.audio.volume = v; }
    }

    UiHair {}

    // ── apps ───────────────────────────────────────────────
    UiSection { icon: Glass.ic.appWindow; tint: Pal.sound; label: "Apps"; note: snd.apps.length ? String(snd.apps.length) : "" }
    UiEmpty { visible: snd.apps.length === 0; icon: Glass.ic.waveform; text: "nothing playing"; Layout.topMargin: 4; Layout.bottomMargin: 2 }
    Repeater {
        model: snd.apps
        ColumnLayout {
            id: app
            required property var modelData
            readonly property real v: modelData.audio ? modelData.audio.volume : 0
            Layout.fillWidth: true
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                GText { font.weight: Font.Bold; text: snd.appName(app.modelData); color: Glass.textPrimary; font.pixelSize: Glass.fs(12) }
                GText { font.weight: Font.DemiBold; Layout.fillWidth: true; text: snd.appTitle(app.modelData); color: Glass.textFaint; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
            }
            UiSlider { value: app.v; icon: Glass.ic.speaker; onMoved: v => { if (app.modelData.audio) app.modelData.audio.volume = v; } }
        }
    }

    // keys: m mute · ←/→ volume · Enter pavucontrol · Esc closes (PopWindow)
    function key(k) {
        if (k === Qt.Key_M) { if (sink && sink.audio) sink.audio.muted = !muted; return true; }
        if (k === Qt.Key_Left) { setVol(vol - 0.05); return true; }
        if (k === Qt.Key_Right) { setVol(vol + 0.05); return true; }
        if (k === Qt.Key_Return || k === Qt.Key_Enter) { pop.launch(["pavucontrol"]); return true; }
        return false;
    }
}
