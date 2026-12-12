import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

// Music popover (bottom-left corner, over the bar's player): the cover on the left; beside it
// title, artist · album, the player, the seek bar and the transport with the output it plays
// on. All MPRIS, live. Opened by clicking the track title on the bar
// (`qs -c shade ipc call pop toggle music`).
// Several players: scroll over the cover / title, or the ‹ › beside the player badge, picks one
// (Media.picked). The output chip opens "Play on": the PipeWire sinks; for a KDE Connect player
// (a phone) also the phone itself, and the sinks mean "stream the phone to this PC" — the PC is
// an A2DP sink, so that connects the phone's Bluetooth (paired once, in blueman).
// keys: space play / pause · ← → previous / next · ↑ ↓ player · o outputs · Esc closes (PopWindow)
ColumnLayout {
    id: mu

    required property var pop
    readonly property bool active: pop.current === "music"
    readonly property var player: Media.player
    readonly property real len: player && player.lengthSupported ? player.length : 0
    readonly property real pos: player && player.positionSupported ? player.position : 0
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)

    // where it plays: a phone player is heard on the phone, or on this PC while the phone's
    // Bluetooth is connected to it
    readonly property string phone: Media.phoneOf(player)
    readonly property var btPhone: phone ? Bluetooth.devices.values.find(d => d.name === phone || d.deviceName === phone) || null : null
    readonly property bool btBusy: !!btPhone && (btPhone.state === BluetoothDeviceState.Connecting || btPhone.state === BluetoothDeviceState.Disconnecting)
    readonly property bool onPc: !phone || (!!btPhone && btPhone.connected)
    property bool outputsOpen: false
    property var connectWhenOn: null      // a phone to connect once the adapter has powered on
    function nodeName(n) { return n ? (n.description || n.nickname || n.name || "output") : ""; }
    // sinkNode null = on the phone itself
    function playOn(sinkNode) {
        if (sinkNode) Pipewire.preferredDefaultAudioSink = sinkNode;
        if (!phone) return;
        if (!sinkNode) { if (btPhone && btPhone.connected) btPhone.disconnect(); return; }
        if (!btPhone || !btPhone.paired) { pop.launch(["blueman-manager"]); return; }
        if (btPhone.connected) return;
        const a = btPhone.adapter;
        if (a && !a.enabled) { connectWhenOn = btPhone; a.enabled = true; return; }
        btPhone.connect();
    }
    Connections {
        target: mu.connectWhenOn ? mu.connectWhenOn.adapter : null
        function onEnabledChanged() {
            if (mu.connectWhenOn && mu.connectWhenOn.adapter.enabled) { mu.connectWhenOn.connect(); mu.connectWhenOn = null; }
        }
    }

    // scroll (wheel or touchpad) steps through the players, one per notch
    property real wheelAcc: 0
    function wheel(ev) {
        wheelAcc += (ev.angleDelta.y || ev.angleDelta.x);
        while (Math.abs(wheelAcc) >= 120) {
            const d = wheelAcc > 0 ? -1 : 1;
            wheelAcc -= -d * 120;
            Media.step(d);
        }
    }

    // Some players (Firefox) report no length and position 0 for a while after a seek: keep the
    // track's last known length, and show the seek target until the player reports near it.
    property real knownLen: 0
    property real seekTo: -1
    readonly property string trackKey: player ? (player.trackTitle || "") + "\u0001" + (player.trackArtist || "") : ""
    onTrackKeyChanged: { knownLen = len; seekTo = -1; }
    onLenChanged: if (len > 0) knownLen = len
    onPosChanged: if (seekTo >= 0 && Math.abs(pos - seekTo) < 3) seekTo = -1
    readonly property real shownLen: len > 0 ? len : knownLen
    readonly property real shownPos: Math.max(0, Math.min(seekTo >= 0 ? seekTo : pos, shownLen > 0 ? shownLen : Infinity))
    // the bar follows the drag at once; the player gets one seek when the drag settles
    function seek(v) {
        if (!player || !player.canSeek || shownLen <= 0) return;
        seekTo = v * shownLen;
        seekSend.restart();
    }
    Timer { id: seekSend; interval: 150; onTriggered: if (mu.player && mu.seekTo >= 0) mu.player.position = mu.seekTo }

    width: 560
    spacing: Glass.s3

    // MPRIS doesn't push the position: ask for it every second while it is shown and playing
    Timer {
        interval: 1000; repeat: true
        running: mu.active && !!mu.player && mu.player.isPlaying
        onTriggered: mu.player.positionChanged()
    }
    PwObjectTracker { objects: [mu.sink].filter(o => o) }

    function key(k) {
        if (!player) return false;
        if (k === Qt.Key_Space && player.canTogglePlaying) { player.togglePlaying(); return true; }
        if (k === Qt.Key_Left && player.canGoPrevious) { player.previous(); return true; }
        if (k === Qt.Key_Right && player.canGoNext) { player.next(); return true; }
        if (k === Qt.Key_Up || k === Qt.Key_Down) { Media.step(k === Qt.Key_Down ? 1 : -1); return Media.players.length > 1; }
        if (k === Qt.Key_O) { outputsOpen = !outputsOpen; return true; }
        return false;
    }
    function cycleLoop() {
        if (!player || !player.loopSupported) return;
        player.loopState = player.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                         : player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
    }

    UiEmpty {
        visible: !mu.player
        icon: Glass.ic.music
        text: "nothing playing"
        Layout.topMargin: Glass.s2
        Layout.bottomMargin: Glass.s2
    }

    RowLayout {
        visible: !!mu.player
        Layout.fillWidth: true
        spacing: Glass.s4

        // cover, or a music glyph on the well
        Rectangle {
            Layout.preferredWidth: 140
            Layout.preferredHeight: 140
            Layout.alignment: Qt.AlignTop
            radius: Glass.rControl
            color: Glass.well
            border.width: 1
            border.color: Glass.ctrl
            clip: true
            WheelHandler { onWheel: ev => mu.wheel(ev) }
            Ph {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                icon: Glass.ic.music
                weight: "duotone"
                size: 44
                color: Pal.primary
            }
            Image {
                id: art
                anchors.fill: parent
                anchors.margins: 1
                source: mu.player ? mu.player.trackArtUrl || "" : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Glass.s1

            RowLayout {
                Layout.fillWidth: true
                spacing: Glass.s2
                WheelHandler { onWheel: ev => mu.wheel(ev) }
                GText {
                    Layout.fillWidth: true
                    text: mu.player ? mu.player.trackTitle || "Unknown track" : ""
                    color: Glass.textPrimary
                    font.pixelSize: Glass.fsTitle + 3
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }
                UiIconButton {
                    visible: Media.players.length > 1
                    size: 24; icon: Glass.ic.caretLeft; tip: "Previous player"
                    onClicked: Media.step(-1)
                }
                UiBadge {
                    text: (mu.player ? mu.player.identity || "player" : "")
                        + (Media.players.length > 1 ? "  " + (Media.index + 1) + "/" + Media.players.length : "")
                    tint: Pal.primary
                }
                UiIconButton {
                    visible: Media.players.length > 1
                    size: 24; icon: Glass.ic.caretRight; tip: "Next player"
                    onClicked: Media.step(1)
                }
            }
            GText {
                Layout.fillWidth: true
                text: mu.player ? [mu.player.trackArtist, mu.player.trackAlbum].filter(x => !!x).join(" · ") : ""
                color: Glass.textMuted
                elide: Text.ElideRight
            }

            UiSlider {
                Layout.topMargin: Glass.s2
                visible: mu.shownLen > 0
                value: mu.shownLen > 0 ? mu.shownPos / mu.shownLen : 0
                icon: Glass.ic.music
                readout: Media.clock(mu.shownPos) + " / " + Media.clock(mu.shownLen)
                step: mu.shownLen > 0 ? 5 / mu.shownLen : 0.05      // scroll: 5 s
                onMoved: v => mu.seek(v)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Glass.s1
                spacing: Glass.s2
                UiButton {
                    kind: "primary"; size: 36
                    implicitWidth: 44
                    icon: mu.player && mu.player.isPlaying ? Glass.ic.pause : Glass.ic.trackPlay
                    enabled: !!mu.player && mu.player.canTogglePlaying
                    Accessible.name: mu.player && mu.player.isPlaying ? "Pause" : "Play"
                    onClicked: mu.player.togglePlaying()
                }
                UiIconButton {
                    icon: Glass.ic.prev; tip: "Previous"
                    enabled: !!mu.player && mu.player.canGoPrevious
                    opacity: enabled ? 1 : 0.4
                    onClicked: mu.player.previous()
                }
                UiIconButton {
                    icon: Glass.ic.next; tip: "Next"
                    enabled: !!mu.player && mu.player.canGoNext
                    opacity: enabled ? 1 : 0.4
                    onClicked: mu.player.next()
                }
                UiIconButton {
                    icon: Glass.ic.shuffle; tip: "Shuffle"
                    enabled: !!mu.player && mu.player.shuffleSupported
                    opacity: enabled ? 1 : 0.4
                    on: !!mu.player && mu.player.shuffleSupported && mu.player.shuffle
                    onClicked: mu.player.shuffle = !mu.player.shuffle
                }
                UiIconButton {
                    icon: mu.player && mu.player.loopState === MprisLoopState.Track ? Glass.ic.repeatOnce : Glass.ic.repeat
                    tip: "Repeat"
                    enabled: !!mu.player && mu.player.loopSupported
                    opacity: enabled ? 1 : 0.4
                    on: !!mu.player && mu.player.loopSupported && mu.player.loopState !== MprisLoopState.None
                    onClicked: mu.cycleLoop()
                }
                Item { Layout.fillWidth: true }
                // where it plays; opens "Play on"
                UiRow {
                    Layout.fillWidth: false
                    Layout.maximumWidth: 190
                    implicitWidth: outRow.implicitWidth + 2 * pad
                    implicitHeight: 28
                    pad: 8
                    spacing: 6
                    selected: mu.outputsOpen
                    Accessible.role: Accessible.Button
                    Accessible.name: "Output: " + outLabel.text
                    onClicked: mu.outputsOpen = !mu.outputsOpen
                    RowLayout {
                        id: outRow
                        spacing: 6
                        Ph { icon: mu.onPc ? Glass.ic.headphones : Glass.ic.phone; size: 13; color: Pal.secondary }
                        GText {
                            id: outLabel
                            Layout.maximumWidth: 140
                            text: mu.btBusy ? (mu.btPhone.connected ? "disconnecting…" : "connecting…")
                                : mu.onPc ? mu.nodeName(mu.sink) : mu.phone
                            color: Glass.textFaint
                            font.pixelSize: Glass.fsCaption
                            elide: Text.ElideRight
                        }
                        Ph { icon: Glass.ic.caretDown; size: 11; color: Glass.textFaint }
                    }
                }
            }
        }
    }

    // ── play on ────────────────────────────────────────────
    ColumnLayout {
        visible: !!mu.player && mu.outputsOpen
        Layout.fillWidth: true
        spacing: 2
        UiHair {}
        UiSection {
            Layout.topMargin: Glass.s2
            icon: Glass.ic.speaker; tint: Pal.secondary; label: "Play on"
            note: mu.phone ? "PC outputs via Bluetooth" : ""
        }
        GText {
            visible: !!mu.phone && (!mu.btPhone || !mu.btPhone.paired)
            Layout.fillWidth: true
            text: "To hear " + mu.phone + " on this PC, pair it over Bluetooth once (pick an output below to open Bluetooth settings)."
            color: Glass.textFaint
            font.pixelSize: Glass.fsCaption
            wrapMode: Text.Wrap
        }
        Repeater {
            model: (mu.phone ? [null] : []).concat(mu.sinks)
            UiRow {
                id: out
                required property var modelData
                readonly property bool isPhone: modelData === null
                readonly property bool on: isPhone ? !mu.onPc : mu.onPc && mu.sink === modelData
                implicitHeight: 34
                selected: on
                onClicked: mu.playOn(out.modelData)
                Ph { icon: out.isPhone ? Glass.ic.phone : Glass.ic.speaker; weight: out.on ? "fill" : "regular"; size: 14; color: out.on ? Pal.secondary : Glass.textFaint }
                GText {
                    Layout.fillWidth: true
                    text: out.isPhone ? mu.phone : mu.nodeName(out.modelData)
                    color: Glass.textPrimary
                    font.pixelSize: Glass.fs(12)
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }
                GText {
                    visible: !!mu.phone && !out.isPhone
                    text: "this PC"
                    color: Glass.textFaint
                    font.pixelSize: Glass.fsCaption
                }
                Ph { visible: out.on; icon: Glass.ic.check; weight: "bold"; size: 14; color: Pal.secondary }
            }
        }
    }
}
