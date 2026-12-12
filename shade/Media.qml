pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// What's playing, for everything that shows it (idle screen, music popover): the player picked
// in the music popover, else the one that is playing, else the first one MPRIS knows; null when
// there is none. A pick holds until its player goes away or another player starts playing.
Singleton {
    id: media

    readonly property var players: Mpris.players.values
    readonly property var playing: players.find(p => p.isPlaying) || null
    property var picked: null
    readonly property var player: picked && players.includes(picked) ? picked : (playing || players[0] || null)
    readonly property int index: player ? players.indexOf(player) : -1

    onPlayingChanged: if (playing && playing !== picked) picked = null

    // move the pick d players along (wraps)
    function step(d) {
        const n = players.length;
        if (n < 2) return;
        picked = players[((index + d) % n + n) % n];
    }

    // the KDE Connect device a player runs on ("PixelPlayer - Pixel 7" → "Pixel 7"), "" for local ones
    function phoneOf(p) {
        if (!p || (p.dbusName || "").indexOf("org.mpris.MediaPlayer2.kdeconnect") !== 0) return "";
        const parts = (p.identity || "").split(" - ");
        return parts.length > 1 ? parts[parts.length - 1] : "phone";
    }

    // seconds → m:ss
    function clock(sec) {
        const s = Math.max(0, Math.floor(sec));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
}
