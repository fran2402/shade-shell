import QtQuick
import QtQuick.Layouts
import Quickshell

// Now playing (desk widget): what Media picks (the playing MPRIS player, or the one chosen in the
// music popover). Cover, title, artist, the controls and the position. Short: one row with small
// controls; tall and narrow: the cover on top, as big as fits; wide: the cover beside the text.
UiCard {
    id: c
    Layout.preferredWidth: 340
    spacing: 10

    readonly property var player: Media.player
    readonly property real len: player && player.lengthSupported ? player.length : 0
    property real pos: player && player.positionSupported ? player.position : 0
    // MPRIS doesn't push the position: ask while playing
    Timer {
        interval: 1000; repeat: true
        running: !!c.player && c.player.isPlaying && c.visible
        onTriggered: { c.player.positionChanged(); c.pos = c.player.position; }
    }

    readonly property bool compact: limit > 0 && room < 112
    readonly property real coverTop: limit > 0 && !compact ? Math.min(width - 2 * pad, room - 140) : 0
    readonly property bool coverAbove: coverTop >= 120
    readonly property real coverSide: compact ? 40 : coverAbove ? coverTop : Math.max(56, Math.min(120, (limit > 0 ? room - 44 : 96)))

    component Cover: Rectangle {
        radius: Glass.rControl
        color: Glass.rowBg
        clip: true
        Ph { anchors.centerIn: parent; visible: art.status !== Image.Ready; icon: Glass.ic.music; size: parent.width / 3; color: Glass.textFaint }
        Image {
            id: art
            anchors.fill: parent
            source: c.player ? c.player.trackArtUrl || "" : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 512; sourceSize.height: 512
        }
    }
    component Btn: Item {
        id: b
        property var icon
        property bool main: false
        property bool can: true
        signal hit()
        implicitWidth: main ? 36 : 26; implicitHeight: implicitWidth
        opacity: can ? 1 : 0.35
        Rectangle { anchors.fill: parent; radius: width / 2; color: b.main ? Pal.primary : ma.containsMouse ? Glass.hoverBg : "transparent" }
        Ph { anchors.centerIn: parent; icon: b.icon; weight: "fill"; size: b.main ? 16 : 14; color: b.main ? Pal.primaryInk : Glass.textPrimary }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.can; cursorShape: Qt.PointingHandCursor; onClicked: b.hit() }
    }
    component Controls: RowLayout {
        spacing: 6
        Btn { icon: Glass.ic.prev; can: !!c.player && c.player.canGoPrevious; onHit: c.player.previous() }
        Btn { main: true; icon: c.player && c.player.isPlaying ? Glass.ic.pause : Glass.ic.play; can: !!c.player && c.player.canTogglePlaying; onHit: c.player.togglePlaying() }
        Btn { icon: Glass.ic.next; can: !!c.player && c.player.canGoNext; onHit: c.player.next() }
    }

    UiEmpty { visible: !c.player; Layout.fillWidth: true; icon: Glass.ic.music; text: "Nothing playing" }

    Cover {
        visible: !!c.player && c.coverAbove
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: c.coverSide; Layout.preferredHeight: c.coverSide
    }
    RowLayout {
        visible: !!c.player
        Layout.fillWidth: true
        spacing: 12
        Cover { visible: !c.coverAbove; Layout.preferredWidth: c.coverSide; Layout.preferredHeight: c.coverSide }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            GText { Layout.fillWidth: true; text: c.player ? c.player.trackTitle || "Unknown track" : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(c.compact ? 12 : 14); font.weight: Font.Bold; elide: Text.ElideRight }
            GText { Layout.fillWidth: true; text: c.player ? [c.player.trackArtist, c.player.trackAlbum].filter(x => !!x).join(" · ") : ""; color: Glass.textMuted; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
            GText {
                Layout.fillWidth: true
                visible: !c.compact
                text: c.player ? (Media.phoneOf(c.player) || c.player.identity || "") : ""
                color: Glass.textFaint; font.pixelSize: Glass.fs(10); elide: Text.ElideRight
            }
            Controls { visible: !c.compact && !c.coverAbove; Layout.topMargin: 4 }
        }
        Controls { visible: c.compact }
    }
    Controls { visible: !!c.player && c.coverAbove; Layout.alignment: Qt.AlignHCenter }
    // position
    ColumnLayout {
        visible: !!c.player && !c.compact && c.len > 0
        Layout.fillWidth: true
        spacing: 2
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 4; radius: 2; color: Glass.ctrl
            Rectangle { width: parent.width * Math.min(1, c.pos / Math.max(1, c.len)); height: parent.height; radius: 2; color: Pal.primary }
            MouseArea {
                anchors.fill: parent; anchors.margins: -6
                enabled: !!c.player && c.player.canSeek
                cursorShape: Qt.PointingHandCursor
                onClicked: m => { c.player.position = Math.max(0, Math.min(1, m.x / width)) * c.len; c.pos = c.player.position; }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            GText { text: Media.clock(c.pos); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
            Item { Layout.fillWidth: true }
            GText { text: Media.clock(c.len); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        }
    }
    Item { Layout.fillHeight: true }
}
