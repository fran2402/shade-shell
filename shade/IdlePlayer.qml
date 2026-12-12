import QtQuick
import QtQuick.Layouts

// Now playing on the idle screen (Idle.qml), built from the music popover's parts (PopMusic):
// cover, title, artist · album, the seek slider and play / previous / next.
//   player: an MprisPlayer or null
IdleCard {
    id: c
    property var player: null
    pad: Glass.s3

    readonly property real len: player && player.lengthSupported ? player.length : 0
    readonly property real pos: player && player.positionSupported ? player.position : 0

    RowLayout {
        Layout.fillWidth: true
        spacing: Glass.s3

        // cover, or a music glyph on the well
        Rectangle {
            Layout.preferredWidth: 84
            Layout.preferredHeight: 84
            Layout.alignment: Qt.AlignTop
            radius: Glass.rControl
            color: Glass.well
            border.width: 1
            border.color: Glass.ctrl
            clip: true
            Ph { anchors.centerIn: parent; visible: art.status !== Image.Ready; icon: Glass.ic.music; weight: "duotone"; size: 30; color: Pal.primary }
            Image {
                id: art
                anchors.fill: parent
                anchors.margins: 1
                source: c.player ? c.player.trackArtUrl || "" : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Glass.s1
            GText {
                Layout.fillWidth: true
                text: c.player ? c.player.trackTitle || "Unknown track" : ""
                color: Glass.textPrimary
                font.pixelSize: Glass.fsTitle
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            GText {
                Layout.fillWidth: true
                text: c.player ? [c.player.trackArtist, c.player.trackAlbum].filter(x => !!x).join(" · ") : ""
                color: Glass.textMuted
                elide: Text.ElideRight
            }
            UiSlider {
                Layout.fillWidth: true
                Layout.topMargin: Glass.s1
                visible: c.len > 0
                value: c.len > 0 ? c.pos / c.len : 0
                icon: Glass.ic.music
                readout: Media.clock(c.pos) + " / " + Media.clock(c.len)
                step: c.len > 0 ? 5 / c.len : 0.05      // scroll: 5 s
                onMoved: v => { if (c.player && c.player.canSeek) c.player.position = v * c.len; }
            }
            RowLayout {
                spacing: Glass.s2
                UiButton {
                    kind: "primary"; size: 30
                    implicitWidth: 38
                    icon: c.player && c.player.isPlaying ? Glass.ic.pause : Glass.ic.trackPlay
                    enabled: !!c.player && c.player.canTogglePlaying
                    Accessible.name: c.player && c.player.isPlaying ? "Pause" : "Play"
                    onClicked: c.player.togglePlaying()
                }
                UiIconButton {
                    size: 28; icon: Glass.ic.prev; tip: "Previous"
                    enabled: !!c.player && c.player.canGoPrevious
                    opacity: enabled ? 1 : 0.4
                    onClicked: c.player.previous()
                }
                UiIconButton {
                    size: 28; icon: Glass.ic.next; tip: "Next"
                    enabled: !!c.player && c.player.canGoNext
                    opacity: enabled ? 1 : 0.4
                    onClicked: c.player.next()
                }
            }
        }
    }
}
