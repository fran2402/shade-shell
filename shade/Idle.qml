import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris

// Idle screen: after `timeout` seconds without input (or SUPER+SHIFT+L), every screen shows the
// frosted wallpaper (WallFrame.frostUrl, the same blur as the frame and popups), darkened:
// wi-fi · battery top right (click: the usage panel, PopUsage), the outlined clock sized to the
// screen, the date and a line of weather · next event · unread mail at the bottom left, and on
// the right the desk's WeatherCard, the word of the day (IdleWord; scripts/wotd.py) and what's
// playing (IdlePlayer). Keys wake it; the mouse works the widgets (the cursor hides after 30 s).
// Idle inhibitors (video, `systemd-inhibit`) keep it away.
//   ipc: qs -c shade ipc call idle enter | leave | toggle   (`show` clashes with `qs ipc show`)
Scope {
    id: idle

    required property var shell
    required property var desk
    property int timeout: 600           // seconds

    property bool forced: false         // shown via ipc, not by the idle monitor
    property double shownAt: 0
    readonly property bool active: monitor.isIdle || forced
    onActiveChanged: if (active) { shownAt = Date.now(); shell.refresh(); }    // wi-fi state for the top line

    function wake() {
        if (Date.now() - shownAt > 600) forced = false;   // ignore the events that come with mapping
    }

    IdleMonitor {
        id: monitor
        timeout: idle.timeout
        // Settings → Lock & idle: "dim instead" skips this screen; "stay awake during media" holds it
        // off while something plays (and honours apps' idle inhibitors)
        // Settings → Lock & idle: no idle screen at all (idle.show), or only dimming (idle.dimOnly)
        enabled: Cfg.get("idle.show", true) && !Cfg.get("idle.dimOnly", false) && !(Cfg.get("idle.awakeMedia", true) && Media.playing !== null)
        respectInhibitors: Cfg.get("idle.awakeMedia", true)
    }

    // ---- clock, desk data
    readonly property date now: clock.date
    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: idle.active }

    // input stopped `timeout` s before the screen came up (unless it was forced)
    readonly property date awaySince: new Date(shownAt - (forced ? 0 : timeout * 1000))
    readonly property int idleMin: Math.max(0, Math.floor((now.getTime() - awaySince.getTime()) / 60000))

    readonly property var w: desk.weather || {}
    readonly property var mail: desk.mail || {}
    readonly property string todayIso: Qt.formatDate(now, "yyyy-MM-dd")
    readonly property int nowMin: now.getHours() * 60 + now.getMinutes()

    function wIcon(code) {
        return code ? Glass.ic["w" + code[0].toUpperCase() + code.slice(1)] || Glass.ic.wCloud : Glass.ic.wCloud;
    }
    function span(min) {
        const h = Math.floor(min / 60), m = min % 60;
        return h > 0 ? h + " h " + m + " m" : m + " m";
    }

    // ---- the next 7 days (scripts/events.py), for the next event, loaded while showing
    readonly property date today: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    property var week: ({})
    Process {
        id: weekProc
        command: ["python3", idle.shell.dir + "/scripts/events.py", Qt.formatDate(idle.today, "yyyy-MM-dd"), "7"]
        stdout: StdioCollector { onStreamFinished: { try { idle.week = JSON.parse(text).days || {}; } catch (e) {} } }
    }
    Timer {
        interval: 5 * 60000; repeat: true; running: idle.active; triggeredOnStart: true
        onTriggered: if (!weekProc.running) weekProc.running = true
    }
    // the next timed event from now: { title: "Talk", when: "in 2 h 49 m" | "thursday 16:00" }
    readonly property var nextEvent: {
        for (const d of Object.keys(week).sort()) {
            if (d < todayIso) continue;
            const e = week[d].find(e => !e.allday && (d > todayIso || e.s > nowMin));
            if (!e) continue;
            return { title: e.title.length > 28 ? e.title.slice(0, 27) + "…" : e.title,
                     when: d === todayIso ? "in " + span(e.s - nowMin)
                         : Qt.formatDate(new Date(d + "T00:00:00"), "dddd").toLowerCase() + " " + e.start };
        }
        return null;
    }

    // ---- battery (scripts/idle.py), every 30 s while showing
    property var battery: ({})
    readonly property var batteryIcon: {
        const p = battery.pct ?? 0;
        return battery.status === "Charging" ? Glass.ic.batteryCharging
             : p >= 90 ? Glass.ic.batteryFull : p >= 60 ? Glass.ic.batteryHigh
             : p >= 35 ? Glass.ic.battery : p >= 10 ? Glass.ic.batteryLow : Glass.ic.batteryEmpty;
    }
    Process {
        id: statsProc
        command: ["python3", idle.shell.dir + "/scripts/idle.py"]
        stdout: StdioCollector { onStreamFinished: { try { idle.battery = JSON.parse(text).battery || {}; } catch (e) {} } }
    }
    Timer {
        interval: 30000; repeat: true; running: idle.active; triggeredOnStart: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    // Wiktionary's foreign word of the day (scripts/wotd.py caches it per day)
    property var word: ({})
    Process {
        id: wordProc
        command: ["python3", idle.shell.dir + "/scripts/wotd.py"]
        stdout: StdioCollector { onStreamFinished: { try { idle.word = JSON.parse(text); } catch (e) {} } }
    }
    Timer {
        interval: 60 * 60000; repeat: true; running: idle.active; triggeredOnStart: true
        onTriggered: if (!wordProc.running) wordProc.running = true
    }

    // ---- what's playing (Media.qml)
    readonly property var player: Media.player

    // what Settings → Lock & idle shows here (the same as on the lock screen)
    readonly property string clockStyle: Cfg.get("lock.clock", "large")       // large · stacked · minimal
    readonly property bool glance: Cfg.get("lock.glance", true)
    readonly property bool media: Cfg.get("lock.media", true)
    readonly property string notes: Cfg.get("lock.notifications", "count")    // all · count · none
    readonly property var notifs: {
        const all = shell.server ? shell.server.trackedNotifications.values : [];
        return Cfg.get("lock.phoneNotifications", true) ? all
            : all.filter(n => !/kde ?connect/i.test(n.appName || "") && !/kdeconnect/i.test(n.desktopEntry || ""));
    }
    Timer {
        interval: 1000; repeat: true
        running: idle.active && !!idle.player && idle.player.isPlaying
        onTriggered: idle.player.positionChanged()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: idle.active                // hyprland fades layers in / out
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Pal.solidBase
            WlrLayershell.namespace: "shade-idle"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property bool usageOpen: false
            onVisibleChanged: usageOpen = false

            Item {
                id: bg
                anchors.fill: parent
                focus: true
                // keys wake it; the mouse works the widgets
                Keys.onPressed: event => { idle.wake(); event.accepted = true; }


                // the wallpaper, frosted: Hyprland's blur baked by frost.py when it fits this
                // screen, else blurred here; dimmed, and darker towards the bottom for the clock
                Image {
                    id: wall
                    anchors.fill: parent
                    readonly property bool frosted: WallFrame.frostUrl !== "" && bg.height > 0
                        && Math.abs(WallFrame.frostAspect - bg.width / bg.height) < 0.01
                    source: idle.active ? (frosted ? WallFrame.frostUrl : WallFrame.wallUrl) : ""
                    cache: !frosted
                    sourceSize: Qt.size(bg.width, bg.height)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    autoPaddingEnabled: false
                    blurEnabled: !wall.frosted
                    blur: 1.0
                    blurMax: 64
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.35) }
                        GradientStop { position: 0.6; color: Qt.rgba(0, 0, 0, 0.4) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.6) }
                    }
                }
                // a click on the background closes the usage panel
                MouseArea { anchors.fill: parent; onClicked: win.usageOpen = false }

                Item {
                    anchors.fill: parent
                    anchors.margins: 64
                    anchors.topMargin: 48

                    // ---- top right: wi-fi, battery; a click opens the usage panel under them
                    UiRow {
                        id: status
                        anchors { top: parent.top; right: parent.right }
                        implicitWidth: statusRow.implicitWidth + 2 * pad
                        implicitHeight: 28
                        pad: 10
                        selected: win.usageOpen
                        Accessible.role: Accessible.Button
                        Accessible.name: "Usage"
                        onClicked: win.usageOpen = !win.usageOpen
                        RowLayout {
                            id: statusRow
                            spacing: 6
                            Ph { visible: idle.shell.st.wifi !== null; icon: idle.shell.st.wifi ? Glass.ic.wifi : Glass.ic.wifiOff; size: 13; color: Glass.textBody }
                            GText { visible: idle.shell.st.wifi !== null; text: idle.shell.st.wifi ? (idle.shell.st.ssid || "wi-fi") : "off"; color: Glass.textBody; font.pixelSize: Glass.fs(11) }
                            Item { visible: idle.battery.pct != null; implicitWidth: 10 }
                            Ph { visible: idle.battery.pct != null; icon: idle.batteryIcon; size: 13; color: Glass.textBody }
                            GText { visible: idle.battery.pct != null; text: idle.battery.pct + " %"; color: Glass.textBody; font.pixelSize: Glass.fs(11) }
                        }
                    }
                    Loader {
                        anchors { top: status.bottom; right: parent.right; topMargin: Glass.s2 }
                        active: win.usageOpen
                        z: 1
                        sourceComponent: IdleCard {
                            width: usage.width + 2 * pad
                            // PopUsage expects a popover; this stands in for one
                            PopUsage {
                                id: usage
                                pop: QtObject {
                                    readonly property string current: "usage"
                                    readonly property string dir: idle.shell.dir
                                    function pin() {}
                                    function launch(cmd) { Quickshell.execDetached(cmd); }
                                }
                            }
                        }
                    }

                    // ---- bottom left: clock (outlined, sized to the screen), date, weather · next event · mail
                    ColumnLayout {
                        anchors { left: parent.left; bottom: parent.bottom }
                        spacing: 0
                        // stacked: hours over minutes, the minutes in the accent
                        ColumnLayout {
                            visible: idle.clockStyle === "stacked"
                            spacing: -Math.round(clockShape.px * 0.18)
                            Layout.bottomMargin: Glass.s4
                            GText { text: Qt.formatTime(idle.now, "HH"); font.family: Glass.fontDisplay; font.weight: Glass.wHeavy; font.pixelSize: Math.round(clockShape.px * 0.8); color: Glass.textPrimary }
                            GText { text: Qt.formatTime(idle.now, "mm"); font.family: Glass.fontDisplay; font.weight: Glass.wHeavy; font.pixelSize: Math.round(clockShape.px * 0.8); color: Pal.primary }
                        }
                        // minimal: plain and smaller
                        GText {
                            visible: idle.clockStyle === "minimal"
                            Layout.bottomMargin: Glass.s2
                            text: Qt.formatTime(idle.now, "HH:mm")
                            font.family: Glass.fontDisplay; font.weight: Glass.wHeavy
                            font.pixelSize: Math.round(clockShape.px * 0.42)
                            color: Glass.textPrimary
                        }
                        Shape {
                            id: clockShape
                            visible: idle.clockStyle !== "stacked" && idle.clockStyle !== "minimal"
                            readonly property string text: Qt.formatTime(idle.now, "HH:mm")
                            readonly property int px: Math.round(Math.min(bg.width * 0.15, bg.height * 0.3))
                            TextMetrics { id: tm; font: clockText.font; text: clockShape.text }
                            Text { id: clockText; visible: false; font.family: Glass.fontDisplay; font.styleName: ""; font.weight: Glass.wHeavy; font.pixelSize: clockShape.px }
                            implicitWidth: tm.tightBoundingRect.width + 8
                            implicitHeight: tm.tightBoundingRect.height + 8
                            Layout.bottomMargin: Glass.s4
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: Glass.textPrimary
                                strokeWidth: Math.max(2, clockShape.px / 90)
                                fillColor: "transparent"
                                joinStyle: ShapePath.RoundJoin
                                PathText {
                                    x: 4 - tm.tightBoundingRect.x
                                    y: 4 - tm.tightBoundingRect.y
                                    font: clockText.font
                                    text: clockShape.text
                                }
                            }
                        }
                        GText {
                            text: Qt.formatDate(idle.now, "dddd · d MMMM")
                            color: Glass.textPrimary
                            font.pixelSize: Glass.fs(22)
                            font.letterSpacing: 4
                        }
                        RowLayout {
                            visible: idle.glance
                            Layout.topMargin: 18
                            spacing: 22
                            RowLayout {
                                visible: idle.w.temp !== undefined
                                spacing: 6
                                Ph { icon: idle.wIcon(idle.w.code); size: 13; color: Glass.textBody }
                                GText { text: idle.w.temp + "°"; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
                                GText { text: (idle.w.word || "").toLowerCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold }
                            }
                            RowLayout {
                                visible: !!idle.nextEvent
                                spacing: 6
                                Ph { icon: Glass.ic.calendar; size: 13; color: Glass.textBody }
                                GText { text: idle.nextEvent ? idle.nextEvent.title : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
                                GText { text: idle.nextEvent ? idle.nextEvent.when : ""; color: Glass.textMuted; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold }
                            }
                            RowLayout {
                                visible: idle.mail.unread !== undefined
                                spacing: 6
                                Ph { icon: Glass.ic.envelope; size: 13; color: Glass.textBody }
                                GText { text: String(idle.mail.unread); color: Glass.textPrimary; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
                                GText { text: "unread mail"; color: Glass.textMuted; font.pixelSize: Glass.fs(12); font.weight: Font.DemiBold }
                            }
                        }
                    }

                    // ---- bottom right: weather (the desk's card), word of the day, what's playing
                    ColumnLayout {
                        anchors { right: parent.right; bottom: parent.bottom }
                        width: 372
                        spacing: 12
                        // the usage panel's glass would show these through it
                        opacity: win.usageOpen ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Glass.openMs } }
                        WeatherCard { Layout.fillWidth: true; w: idle.w; rain: idle.desk.rain || {} }
                        IdleWord { Layout.fillWidth: true; w: idle.word }
                        IdlePlayer { Layout.fillWidth: true; visible: idle.media && !!idle.player; player: idle.player }
                        // notifications: how many, or the latest few (Settings → Lock & idle)
                        IdleCard {
                            Layout.fillWidth: true
                            visible: idle.notes !== "none" && idle.notifs.length > 0
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                RowLayout {
                                    spacing: 8
                                    Ph { icon: Glass.ic.bell; size: 13; color: Pal.primary }
                                    GText { text: idle.notifs.length + (idle.notifs.length === 1 ? " notification" : " notifications"); font.weight: Glass.wStrong }
                                }
                                Repeater {
                                    model: idle.notes === "all" ? idle.notifs.slice(-4).reverse() : []
                                    delegate: GText {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: (modelData.appName ? modelData.appName + " · " : "") + (modelData.summary || "")
                                        color: Glass.textBody; font.pixelSize: Glass.fsSmall
                                    }
                                }
                            }
                        }
                        GText {
                            Layout.alignment: Qt.AlignRight
                            Layout.topMargin: 2
                            text: "idle " + idle.idleMin + " min · any key to wake"
                            color: Glass.textFaint; font.pixelSize: Glass.fs(10); font.weight: Font.DemiBold
                        }
                    }
                }

                // the cursor hides after 30 s without moving. On top of everything; the HoverHandler
                // only watches (clicks and hover pass through), and once hidden a button-less
                // MouseArea puts a blank cursor over the widgets' own.
                Item {
                    id: cursorLayer
                    anchors.fill: parent
                    property bool hidden: false
                    Timer { id: cursorTimer; interval: 30000; running: win.visible; onTriggered: cursorLayer.hidden = true }
                    Connections { target: win; function onVisibleChanged() { cursorLayer.hidden = false; } }
                    HoverHandler {
                        // only real movement: changing the cursor makes Qt send a hover event in place
                        property point last: Qt.point(-1, -1)
                        onPointChanged: {
                            const p = point.scenePosition;
                            if (Math.abs(p.x - last.x) < 1 && Math.abs(p.y - last.y) < 1) return;
                            last = p;
                            cursorLayer.hidden = false;
                            cursorTimer.restart();
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        visible: cursorLayer.hidden
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.BlankCursor
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "idle"
        function enter(): void { idle.forced = true; }
        function leave(): void { idle.forced = false; }
        function toggle(): void { idle.forced = !idle.forced; }
    }
}
