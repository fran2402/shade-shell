import QtQuick
import QtQuick.Layouts
import Quickshell

// Timer square (Desk.qml). Click the time to type one (25 = 25 min, 4:30, 1:15:00; Enter),
// or scroll on the ring (±1 min); click the ring to start / pause, ↺ to reset. When it
// ends: a notification and a chime.
UiCard {
    id: tm
    Layout.preferredWidth: 170
    Layout.preferredHeight: 170
    spacing: 6

    property int total: 5 * 60          // seconds
    property real remaining: total      // seconds remaining
    property bool running: false
    property real endAt: 0              // ms

    function setSecs(sec) { running = false; total = Math.max(1, Math.min(24 * 3600, Math.round(sec))); remaining = total; }
    function set(min) { setSecs(Math.max(1, min) * 60); }
    // "25" → 25 min, "4:30" → 4 min 30 s, "1:15:00" → 1 h 15 min; anything else is ignored
    function parse(str) {
        const p = str.trim().split(":").map(Number);
        if (!p.length || p.some(n => isNaN(n) || n < 0)) return -1;
        if (p.length === 1) return p[0] * 60;
        if (p.length === 2) return p[0] * 60 + p[1];
        if (p.length === 3) return p[0] * 3600 + p[1] * 60 + p[2];
        return -1;
    }
    function toggle() {
        if (running) { running = false; remaining = Math.max(0, (endAt - Date.now()) / 1000); return; }
        if (remaining <= 0) remaining = total;
        endAt = Date.now() + remaining * 1000;
        running = true;
    }
    function reset() { running = false; remaining = total; }
    function fmt(sec) {
        const s = Math.ceil(sec), h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), ss = s % 60;
        const two = n => (n < 10 ? "0" : "") + n;
        return (h ? h + ":" + two(m) : m) + ":" + two(ss);
    }

    Timer {
        interval: 200; repeat: true; running: tm.running
        onTriggered: {
            tm.remaining = Math.max(0, (tm.endAt - Date.now()) / 1000);
            if (tm.remaining > 0) return;
            tm.running = false;
            Quickshell.execDetached(["notify-send", "-a", "Timer", "Timer", Math.round(tm.total / 60) + " min are up"]);
            Quickshell.execDetached(["paplay", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]);
        }
    }

    UiTitle {
        icon: Glass.ic.hourglass; title: "Timer"
        Ph {
            weight: "bold"
            icon: Glass.ic.reset
            color: resetArea.containsMouse ? Pal.primary : Glass.textFaint
            size: 13
            MouseArea { id: resetArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tm.reset() }
        }
    }

    // ring: time remaining; click to start / pause, scroll to change the length
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Canvas {
            id: ring
            readonly property real frac: tm.total ? tm.remaining / tm.total : 0
            readonly property color accent: Pal.primary
            onFracChanged: requestPaint()
            onAccentChanged: requestPaint()
            width: Math.min(parent.width, parent.height)
            height: width
            anchors.centerIn: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const c = width / 2, r = c - 5;
                ctx.lineWidth = 6;
                ctx.lineCap = "round";
                ctx.strokeStyle = Glass.ctrl;
                ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                ctx.strokeStyle = Pal.primary;
                ctx.beginPath(); ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac); ctx.stroke();
            }
        }
        // above the ring's click area, so a click on the time edits it instead of starting
        Column {
            z: 1
            anchors.centerIn: ring
            // the time left; click it (when stopped) to type a new one
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(shown.implicitWidth, 72)
                height: shown.implicitHeight
                z: 1
                GText {
                    id: shown
                    anchors.centerIn: parent
                    visible: !edit.visible
                    text: tm.fmt(tm.remaining)
                    color: Glass.textPrimary
                    font.pixelSize: Glass.fs(22)
                    font.weight: Font.ExtraBold
                }
                Ph { weight: "bold";                               // "you can edit this" while hovering
                    anchors.left: shown.right
                    anchors.leftMargin: 3
                    anchors.verticalCenter: shown.verticalCenter
                    visible: timeArea.containsMouse && !tm.running && !edit.visible
                    icon: Glass.ic.pencil
                    color: Glass.textMuted
                    size: 11
                }
                MouseArea {
                    id: timeArea
                    anchors.fill: parent
                    enabled: !tm.running
                    hoverEnabled: true
                    cursorShape: Qt.IBeamCursor
                    onClicked: { edit.text = tm.fmt(tm.remaining); edit.visible = true; edit.forceActiveFocus(); edit.selectAll(); }
                }
                TextInput {
                    id: edit
                    anchors.fill: parent
                    visible: false
                    color: Pal.primary
                    selectionColor: Glass.selBg
                    font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                    font.pixelSize: Glass.fs(22)
                    horizontalAlignment: TextInput.AlignHCenter
                    function commit() {
                        const sec = tm.parse(text);
                        if (sec > 0) tm.setSecs(sec);
                        visible = false;
                    }
                    Keys.onReturnPressed: commit()
                    Keys.onEnterPressed: commit()
                    Keys.onEscapePressed: visible = false
                    onActiveFocusChanged: if (!activeFocus) visible = false
                }
            }
            Ph {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: tm.running ? Glass.ic.pause : Glass.ic.play
                weight: "fill"
                color: Pal.primary
                size: 14
            }
        }
        MouseArea {
            anchors.fill: ring
            cursorShape: Qt.PointingHandCursor
            onClicked: tm.toggle()
            onWheel: wheel => { if (!tm.running) tm.set(Math.round(tm.total / 60) + (wheel.angleDelta.y > 0 ? 1 : -1)); }
        }
    }
}
