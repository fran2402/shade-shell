import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// The lock screen (ext-session-lock): the frosted wallpaper, a clock, at-a-glance weather · next
// event · mail, media controls, notifications, and the password (PAM, /etc/pam.d/hyprlock) or a
// finger (pam_fprintd, when installed). All of it as Settings → Lock & idle has it (Cfg lock.*).
// It locks: `after` seconds into the idle screen (lock.after; -1 never), before a suspend, when the
// lid closes (lock.lid), when the phone leaves (Automation.qml), or on `qs -c shade ipc call lock lock`.
Scope {
    id: lk
    required property var shell
    required property var idle               // Idle.qml: its clock data, and when it shows
    property bool locked: false

    function lock() { locked = true; }
    // locked first (when Settings locks at all), then to sleep
    function suspend() {
        if (Cfg.get("lock.after", 60) !== -1) lock();
        suspendLater.restart();
    }
    Timer { id: suspendLater; interval: 600; onTriggered: Quickshell.execDetached(["systemctl", "suspend"]) }

    // without an idle screen (Settings: idle.show off): lock lock.after seconds past the idle timeout
    IdleMonitor {
        timeout: Math.max(30, Cfg.get("idle.timeout", 600) + Math.max(0, Cfg.get("lock.after", 60)))
        enabled: !Cfg.get("idle.show", true) && Cfg.get("lock.after", 60) >= 0
                 && !(Cfg.get("idle.awakeMedia", true) && Media.playing !== null)
        respectInhibitors: Cfg.get("idle.awakeMedia", true)
        onIsIdleChanged: if (isIdle) lk.lock()
    }

    // the idle screen has been up for lock.after seconds
    Timer {
        id: afterIdle
        interval: Math.max(0, Cfg.get("lock.after", 60)) * 1000 + 1
        onTriggered: if (lk.idle.active) lk.lock()
    }
    Connections {
        target: lk.idle
        function onActiveChanged() {
            if (lk.idle.active && !lk.idle.forced && Cfg.get("lock.after", 60) >= 0) afterIdle.restart();
            else afterIdle.stop();
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { lk.lock(); }
        function lid(): void { if (Cfg.get("lock.lid", true)) lk.lock(); }
        function isLocked(): string { return lk.locked ? "true" : "false"; }
    }

    // ---- authentication
    property string pending: ""
    property string status: ""
    property bool failed: false
    function submit(pw) {
        if (pw.length === 0 || pam.active) return;
        pending = pw;
        status = "checking…";
        failed = false;
        pam.start();
    }
    function unlocked() {
        locked = false;
        status = ""; failed = false; pending = "";
        if (finger.active) finger.abort();
    }
    PamContext {
        id: pam
        config: "hyprlock"
        onResponseRequiredChanged: if (responseRequired) { respond(lk.pending); lk.pending = ""; }
        onCompleted: (result) => {
            if (result === PamResult.Success) lk.unlocked();
            else { lk.status = "that's not it"; lk.failed = true; }
        }
    }
    // fingerprint, side by side with the password: its own PAM stack (pam/fprint) when pam_fprintd is there
    property bool fprint: false
    Process {
        running: true
        command: ["test", "-e", "/usr/lib/security/pam_fprintd.so"]
        onExited: (code) => lk.fprint = code === 0
    }
    PamContext {
        id: finger
        configDirectory: Quickshell.shellDir + "/pam"
        config: "fprint"
        onCompleted: (result) => {
            if (result === PamResult.Success) lk.unlocked();
            else if (lk.locked) fingerRetry.restart();
        }
    }
    Timer { id: fingerRetry; interval: 1500; onTriggered: if (lk.locked && lk.fprint && !finger.active) finger.start() }
    onLockedChanged: if (locked && fprint && Cfg.get("lock.fingerprint", true)) finger.start()

    // ---- what it shows
    readonly property string clockStyle: Cfg.get("lock.clock", "large")      // large · stacked · minimal
    readonly property string notes: Cfg.get("lock.notifications", "count")   // all · count · none
    readonly property var notifs: {
        const all = lk.shell.server ? lk.shell.server.trackedNotifications.values : [];
        // the phone's (KDE Connect) only when Settings → Phone shows them on the lock screen
        return Cfg.get("lock.phoneNotifications", true) ? all
            : all.filter(n => !/kde ?connect/i.test(n.appName || "") && !/kdeconnect/i.test(n.desktopEntry || ""));
    }

    WlSessionLock {
        locked: lk.locked

        WlSessionLockSurface {
            id: surf
            color: Glass.solidBase

            Image {
                anchors.fill: parent
                source: WallFrame.frostUrl || WallFrame.wallUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.25) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
                }
            }

            // ---- clock and the day
            ColumnLayout {
                anchors.left: parent.left
                anchors.leftMargin: Math.round(surf.width * 0.07)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: lk.clockStyle === "minimal" ? -surf.height * 0.25 : -surf.height * 0.08
                spacing: Glass.s3

                GText {
                    text: "LOCKED"
                    color: Pal.primary
                    font.pixelSize: Glass.fsSmall; font.weight: Glass.wHeavy; font.letterSpacing: 2
                }
                // large: HH:mm on one line · stacked: HH over mm, the minutes in the accent · minimal: small
                GText {
                    visible: lk.clockStyle !== "stacked"
                    text: Qt.formatTime(lk.idle.now, "HH:mm")
                    color: Glass.textPrimary
                    font.family: Glass.fontDisplay
                    font.weight: Glass.wHeavy
                    font.pixelSize: lk.clockStyle === "minimal" ? 44 : Math.round(Math.min(surf.width * 0.13, surf.height * 0.24))
                }
                Column {
                    visible: lk.clockStyle === "stacked"
                    spacing: -Math.round(surf.height * 0.05)
                    GText { text: Qt.formatTime(lk.idle.now, "HH"); color: Glass.textPrimary; font.family: Glass.fontDisplay; font.weight: Glass.wHeavy; font.pixelSize: Math.round(surf.height * 0.22) }
                    GText { text: Qt.formatTime(lk.idle.now, "mm"); color: Pal.primary; font.family: Glass.fontDisplay; font.weight: Glass.wHeavy; font.pixelSize: Math.round(surf.height * 0.22) }
                }
                GText {
                    text: Qt.formatDate(lk.idle.now, "dddd, d MMMM")
                    color: Glass.textBody
                    font.pixelSize: Glass.fsTitle + 3; font.weight: Glass.wStrong
                }
                // at a glance: weather · next event · unread mail
                Row {
                    visible: Cfg.get("lock.glance", true)
                    spacing: Glass.s4
                    Row {
                        visible: lk.idle.w.temp !== undefined
                        spacing: 6
                        Ph { anchors.verticalCenter: parent.verticalCenter; icon: lk.idle.wIcon(lk.idle.w.code); size: 15; color: Glass.textBody }
                        GText { text: lk.idle.w.temp + "°  " + (lk.idle.w.word || ""); color: Glass.textPrimary; font.pixelSize: Glass.fs(13) }
                    }
                    Row {
                        visible: !!lk.idle.nextEvent
                        spacing: 6
                        Ph { anchors.verticalCenter: parent.verticalCenter; icon: Glass.ic.calendar; size: 15; color: Glass.textBody }
                        GText { text: lk.idle.nextEvent ? (lk.idle.nextEvent.title || lk.idle.nextEvent.summary || "") : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(13) }
                    }
                    Row {
                        visible: (lk.idle.mail.unread || 0) > 0
                        spacing: 6
                        Ph { anchors.verticalCenter: parent.verticalCenter; icon: Glass.ic.envelope; size: 15; color: Glass.textBody }
                        GText { text: lk.idle.mail.unread + " unread"; color: Glass.textPrimary; font.pixelSize: Glass.fs(13) }
                    }
                }
            }

            // ---- right: media, notifications, the password
            ColumnLayout {
                anchors.right: parent.right
                anchors.rightMargin: Math.round(surf.width * 0.07)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(surf.height * 0.1)
                width: Math.min(380, surf.width * 0.4)
                spacing: Glass.s3

                // media
                UiPanel {
                    visible: Cfg.get("lock.media", true) && Media.player !== null
                    Layout.fillWidth: true
                    implicitHeight: 64
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Glass.s3
                        spacing: Glass.s3
                        Ph { icon: Glass.ic.music; size: 18; color: Pal.primary }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            GText { Layout.fillWidth: true; elide: Text.ElideRight; text: Media.player ? (Media.player.trackTitle || "") : ""; color: Glass.textPrimary; font.weight: Glass.wStrong }
                            GText { Layout.fillWidth: true; elide: Text.ElideRight; text: Media.player ? (Media.player.trackArtist || "") : ""; color: Glass.textMuted; font.pixelSize: Glass.fsSmall }
                        }
                        Repeater {
                            model: [["prev", "prev"], ["toggle", "play"], ["next", "next"]]
                            delegate: UiIconButton {
                                required property var modelData
                                icon: Glass.ic[modelData[0] === "toggle" && Media.player && Media.player.isPlaying ? "pause" : modelData[1]]
                                onClicked: {
                                    const p = Media.player;
                                    if (!p) return;
                                    if (modelData[0] === "prev") p.previous();
                                    else if (modelData[0] === "next") p.next();
                                    else p.togglePlaying();
                                }
                            }
                        }
                    }
                }

                // notifications: all (the latest few) · count · none
                UiPanel {
                    visible: lk.notes !== "none" && lk.notifs.length > 0
                    Layout.fillWidth: true
                    implicitHeight: noteCol.implicitHeight + Glass.s3 * 2
                    ColumnLayout {
                        id: noteCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: Glass.s3
                        spacing: Glass.s2
                        GText {
                            text: lk.notifs.length + (lk.notifs.length === 1 ? " notification" : " notifications")
                            color: Glass.textPrimary; font.weight: Glass.wStrong
                        }
                        Repeater {
                            model: lk.notes === "all" ? lk.notifs.slice(-3).reverse() : []
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 1
                                GText { Layout.fillWidth: true; elide: Text.ElideRight; text: (modelData.appName || "") + " · " + (modelData.summary || ""); color: Glass.textBody; font.pixelSize: Glass.fsSmall; font.weight: Glass.wStrong }
                                GText { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.body || ""; color: Glass.textMuted; font.pixelSize: Glass.fsSmall; visible: text.length > 0 }
                            }
                        }
                    }
                }

                // the password
                UiPanel {
                    Layout.fillWidth: true
                    implicitHeight: 48
                    border.color: lk.failed ? Glass.red : Glass.border
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Glass.s3
                        anchors.rightMargin: Glass.s3
                        spacing: Glass.s2
                        Ph { icon: Glass.ic.lock; size: 16; color: lk.failed ? Glass.red : Pal.primary }
                        TextInput {
                            id: pw
                            Layout.fillWidth: true
                            focus: true
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: Glass.textPrimary
                            font.family: Glass.font; font.styleName: ""; font.weight: Glass.wStrong; font.pixelSize: Glass.fs(15)
                            verticalAlignment: TextInput.AlignVCenter
                            enabled: !pam.active
                            onAccepted: { lk.submit(text); text = ""; }
                            onTextChanged: if (text.length) lk.failed = false
                            Component.onCompleted: forceActiveFocus()
                            GText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pw.text.length === 0
                                text: lk.status.length ? lk.status
                                    : (lk.fprint && Cfg.get("lock.fingerprint", true) ? "password, or touch the sensor" : "password")
                                color: lk.failed ? Glass.red : Glass.textFaint
                            }
                        }
                    }
                }
            }
        }
    }
}
