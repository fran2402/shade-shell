// Shade — designs J + G merged: full-height drawer with big date, quick settings,
// month calendar, agenda and notifications.
// Run:     qs -c shade
// Toggle:  qs -c shade ipc call shade toggle      (SUPER+A, the bar's clock)
// Also:    ... ipc call shade show | hide | toggleDnd
// Keys:    ←/→ day, ↑/↓ week, PgUp/PgDn month, t today, esc close
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications

ShellRoot {
    id: root

    property bool open: false
    property bool dnd: false
    property int nightTemp: 4000
    // settings from shade-settings: Cfg.qml (~/.config/shade/settings.json, live)
    property var cfgDnd: undefined      // notify.dnd as last read: applied only when the file changes it
    function cfgGet(key, fallback) { return Cfg.get(key, fallback); }
    property var notifyApps: []         // apps that have sent notifications, for shade-settings
    property var targetScreen: null
    property var st: ({ wifi: null, ssid: "", bt: null, btdev: "", night: false,
                        profile: "", bright: -1, up: 0, user: "", host: "" })
    property var arrived: ({})          // notification id -> arrival time (ms)

    readonly property date now: clock.date
    readonly property string dir: Quickshell.shellDir || (Quickshell.env("HOME") + "/.config/quickshell/shade")
    property alias server: server
    readonly property var colorPicker: colorPicker  // sticky notes borrow it for a custom colour
    readonly property var popovers: pops     // Shot.qml suspends the bar popovers while it selects
    readonly property var osk: oskBoard      // the bar's keyboard module toggles it
    readonly property var shotTool: shotUtil // TwoFa.qml borrows its region selection for QR codes

    // ---- calendar state (data from scripts/events.py) ----
    property var cal: ({ days: {}, calendars: [], error: "" })
    property date viewMonth: new Date(now.getFullYear(), now.getMonth(), 1)
    property date sel: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    property var hiddenCals: ({})       // calendar id -> true when switched off
    property bool calPending: false

    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function sameDay(a, b) { return iso(a) === iso(b); }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
    function today() { return new Date(now.getFullYear(), now.getMonth(), now.getDate()); }
    function gridStart(m) {
        const first = new Date(m.getFullYear(), m.getMonth(), 1);
        return addDays(first, -((first.getDay() + 6) % 7));     // weeks start on Monday
    }
    function eventsOn(d) {
        const evs = cal.days ? (cal.days[iso(d)] || []) : [];
        return evs.filter(e => !hiddenCals[e.cal]);
    }
    function loadCal() {
        if (calProc.running) { calPending = true; return; }
        calProc.command = ["python3", dir + "/scripts/events.py", iso(gridStart(viewMonth)), "77"];
        calProc.running = true;
    }
    function select(d) {
        sel = d;
        if (d.getMonth() !== viewMonth.getMonth() || d.getFullYear() !== viewMonth.getFullYear()) {
            viewMonth = new Date(d.getFullYear(), d.getMonth(), 1);
            loadCal();
        }
    }
    function shiftMonth(n) {
        viewMonth = new Date(viewMonth.getFullYear(), viewMonth.getMonth() + n, 1);
        const t = today();
        sel = (viewMonth.getMonth() === t.getMonth() && viewMonth.getFullYear() === t.getFullYear()) ? t : viewMonth;
        loadCal();
    }
    function goToday() { select(today()); }
    function toggleCal(id) {
        const h = Object.assign({}, hiddenCals);
        if (h[id]) delete h[id]; else h[id] = true;
        hiddenCals = h;
    }

    function focusedScreen() {
        const m = Hyprland.focusedMonitor;
        const ss = Quickshell.screens;
        for (let i = 0; i < ss.length; i++)
            if (m && ss[i].name === m.name) return ss[i];
        return ss.length > 0 ? ss[0] : null;
    }
    function setOpen(v) {
        if (v) {
            targetScreen = focusedScreen();
            refresh();
            viewMonth = new Date(now.getFullYear(), now.getMonth(), 1);
            sel = today();
            loadCal();
        }
        open = v;
    }
    // run a command, then re-read the system state
    function run(cmd) {
        Quickshell.execDetached(cmd);
        refreshLater.restart();
    }
    // start an app and get out of its way
    function launch(cmd) {
        Quickshell.execDetached(cmd);
        setOpen(false);
    }
    function refresh() { if (!statusProc.running) statusProc.running = true; }
    function setBright(v) {
        st = Object.assign({}, st, { bright: Math.max(1, Math.round(v * 100)) });
        brightTimer.restart();
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Process {
        id: statusProc
        command: ["python3", root.dir + "/scripts/status.py"]
        stdout: StdioCollector {
            id: statusOut
            onStreamFinished: {
                try { root.st = JSON.parse(statusOut.text); } catch (e) {}
            }
        }
    }
    Process {
        id: calProc
        stdout: StdioCollector {
            id: calOut
            onStreamFinished: {
                try { root.cal = JSON.parse(calOut.text); }
                catch (e) { root.cal = { days: {}, calendars: root.cal.calendars || [], error: "events.py: no output" }; }
            }
        }
        onExited: if (root.calPending) { root.calPending = false; root.loadCal(); }
    }
    Timer { id: refreshLater; interval: 700; onTriggered: root.refresh() }
    // live metrics for the popovers (scripts/sampler.py keeps itself to one copy; if it
    // exits — e.g. an old copy still held the lock during a reload — try again shortly)
    Process {
        id: sampler
        running: true
        command: ["python3", root.dir + "/scripts/sampler.py"]
        onExited: samplerRetry.restart()
    }
    Timer { id: samplerRetry; interval: 10000; onTriggered: sampler.running = true }

    // swipes in from a touchpad's or touchscreen's edges (scripts/gestures.py): spotlight, music, Claude, phone.
    // It exits when it can't read them (scripts/install-gestures.sh not run): try again
    Process {
        id: gestures
        running: true
        command: ["python3", root.dir + "/scripts/gestures.py"]
        onExited: gesturesRetry.restart()
    }
    Timer { id: gesturesRetry; interval: 30000; onTriggered: gestures.running = true }

    // a CPU / RAM / power sample every 5 min for the 24 h graphs (battery popover)
    Timer {
        interval: 5 * 60000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: Quickshell.execDetached(["python3", root.dir + "/scripts/loadlog.py"])
    }
    Timer { interval: 4000; repeat: true; running: root.open; onTriggered: root.refresh() }
    Timer { interval: 60000; repeat: true; running: root.open; onTriggered: root.loadCal() }
    Timer {
        id: brightTimer
        interval: 80
        onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "set", root.st.bright + "%"])
    }
    Component.onCompleted: { refresh(); loadCal(); }

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true                // senders' images (avatars, screenshots) show in the toasts
        persistenceSupported: true
        onNotification: n => {
            root.arrived[n.id] = Date.now();
            const app = n.appName || "";
            if (app.length && root.notifyApps.indexOf(app) < 0) {
                root.notifyApps = root.notifyApps.concat([app]);
                appsFile.setText(JSON.stringify(root.notifyApps));
            }
            n.tracked = true;
            toasts.push(n);
        }
    }

    IpcHandler {
        target: "shade"
        function toggle(): void { root.setOpen(!root.open); }
        function show(): void { root.setOpen(true); }
        function hide(): void { root.setOpen(false); }
        function toggleDnd(): void { root.dnd = !root.dnd; }
        function setDnd(on: bool): void { root.dnd = on; }
        function dndState(): string { return root.dnd ? "true" : "false"; }
    }

    // Settings → Notifications → Schedule ("22:00-07:00"): do not disturb turns itself on when the
    // window starts and off when it ends; switching it by hand in between sticks
    property var dndWindow: undefined     // in the window, as last checked
    function dndTick() {
        const sch = Cfg.get("notify.dndSchedule", "off");
        // "HH:MM-HH:MM" (Settings' clock pickers) or the older "HH-HH"
        const m = /^(\d+)(?::(\d+))?-(\d+)(?::(\d+))?$/.exec(sch);
        if (!m) { root.dndWindow = undefined; return; }
        const from = +m[1] * 60 + +(m[2] || 0), to = +m[3] * 60 + +(m[4] || 0);
        const d = new Date(), h = d.getHours() * 60 + d.getMinutes();
        const inside = from > to ? (h >= from || h < to) : (h >= from && h < to);
        if (inside !== root.dndWindow) {
            if (root.dndWindow !== undefined || inside) root.dnd = inside;
            root.dndWindow = inside;
        }
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.dndTick() }

    Connections {
        target: Cfg
        function onDataChanged() {
            root.dndTick();
            const d = Cfg.data;
            if (d["night.temp"]) root.nightTemp = d["night.temp"];
            if (d["notify.dnd"] !== undefined && d["notify.dnd"] !== root.cfgDnd) {
                root.dnd = !!d["notify.dnd"];
                root.cfgDnd = d["notify.dnd"];
            }
        }
    }
    FileView {
        id: appsFile
        path: Quickshell.env("HOME") + "/.cache/shade/notify-apps.json"
        printErrors: false
        atomicWrites: true
        onLoaded: { try { root.notifyApps = JSON.parse(text()) || []; } catch (e) {} }
    }

    // grows out of the frame's top edge under the clock, down to just above the bottom bar
    EdgePopup {
        id: panel
        open: root.open
        screen: root.targetScreen
        edge: "top"
        along: -1
        bodyLength: 380
        bodyDepth: fb.H - fb.T - fb.B - Glass.s5
        namespace: "shade"
        grabFocus: false                            // its own grab below (hover-opened: no grab)
        onOpened: body.forceActiveFocus()

        Item {
            id: body
            anchors.fill: parent
            focus: true

            // opened from the clock zone: a click inside pins it (the popovers open on click, not hover)
            TapHandler { onPressedChanged: if (pressed && pops.current === "calendar") pops.pin() }

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Escape: root.setOpen(false); break;
                case Qt.Key_Left: root.select(root.addDays(root.sel, -1)); break;
                case Qt.Key_Right: root.select(root.addDays(root.sel, 1)); break;
                case Qt.Key_Up: root.select(root.addDays(root.sel, -7)); break;
                case Qt.Key_Down: root.select(root.addDays(root.sel, 7)); break;
                case Qt.Key_PageUp: root.shiftMonth(-1); break;
                case Qt.Key_PageDown: root.shiftMonth(1); break;
                case Qt.Key_T: root.goToday(); break;
                default: return;
                }
                event.accepted = true;
            }

            ColumnLayout {
                id: col
                anchors.fill: parent
                anchors.leftMargin: Glass.padX
                anchors.rightMargin: Glass.padX
                anchors.topMargin: Glass.padY
                anchors.bottomMargin: Glass.padY
                spacing: 12

                DateHeader { Layout.fillWidth: true; Layout.fillHeight: false; shell: root }
                QuickSettings { Layout.fillWidth: true; Layout.fillHeight: false; shell: root }
                UiHair {}
                CalendarRow { Layout.fillWidth: true; Layout.fillHeight: false; shell: root }
                UiHair {}
                AgendaPane {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 120
                    shell: root
                }
                UiHair {}
                NotificationsPane { Layout.fillWidth: true; Layout.fillHeight: false; shell: root }
                UiHair {}
                Footer { Layout.fillWidth: true; Layout.fillHeight: false; shell: root }
            }
        }
    }

    // click anywhere else closes the shade
    HyprlandFocusGrab {
        // a hover-opened shade doesn't grab focus until you click into it
        active: root.open && (pops.current !== "calendar" || pops.pinned)
        windows: [panel]
        onCleared: root.setOpen(false)
    }

    // "are you sure?" for lock / sleep / log out / restart / shut down
    Confirm {
        id: confirmBox
        shell: root
    }
    function confirmAsk(a) { setOpen(false); confirmBox.ask(a); }

    // volume / brightness pop-up at the bottom middle
    Osd {
        shell: root
    }

    // search (SUPER+Space)
    Search {
        shell: root
    }

    // workspace switcher (hold SUPER, Tab / Shift+Tab, let go)
    WsSwitcher {
        shell: root
    }

    // terminals that grow out of the frame and keep their session when closed (TermPopup):
    // the quake terminal from the top (SUPER+L), Claude Code from the right (SUPER+S)
    TermPopup {
        shell: root
        cls: "shade-quake"
        edge: "top"
        bodyDepth: 520
        prewarm: true
        command: ["kitty", "--class", "shade-quake", "--directory", Quickshell.env("HOME")]
    }
    TermPopup {
        shell: root
        cls: "shade-claude"
        edge: "right"
        bodyDepth: 392            // the phone popover's size (PopPhone: 360 + padding × its height with
        bodyLength: 873           // the screen shown), centred on the right edge
        command: ["kitty", "--class", "shade-claude", "--directory", Quickshell.env("HOME"),
                  Quickshell.env("HOME") + "/.local/bin/claude"]
    }

    // clipboard history with previews (SUPER+V; clipse -listen records it)
    Clipboard {
        shell: root
    }

    // keyboard-first utilities (design briefs): colour picker, accent picker, screenshot,
    // 2FA, emoji & icon picker — built from the shared design system (DESIGN.md)
    ColorPicker {
        id: colorPicker
        shell: root
    }
    Shot {
        id: shotUtil
        shell: root
    }
    TwoFa {
        shell: root
    }
    Picker {
        shell: root
    }
    Accent {
        shell: root
    }
    // live catalogue of the design system (qs -c shade ipc call gallery toggle; see DESIGN.md)
    Gallery {
        shell: root
    }

    Toasts {
        id: toasts
        shell: root
    }

    // desktop widgets on a grid, the widget tray (SUPER+R) and edit mode (see Desk.qml)
    Desk {
        id: desk
        shell: root
    }

    // on-screen keyboard for the touchscreen (SUPER+ALT+K, the bar's keyboard module; see Osk.qml)
    Osk {
        id: oskBoard
        shell: root
    }

    // idle screen: clock, agenda, mail, weather over a blur after 5 min (see Idle.qml)
    Idle {
        id: idleScreen
        shell: root
        desk: desk
        timeout: root.cfgGet("idle.timeout", 600)
    }
    // the lock screen (Lock.qml) and what Settings has the shell do by itself (Automation.qml)
    Lock {
        id: lockScreen
        shell: root
        idle: idleScreen
    }
    Automation {
        shell: root
        desk: desk
        lock: lockScreen
    }

    // popovers out of the bar's modules: battery, Wi-Fi, workspaces, usage … (see Popovers.qml)
    Popovers {
        id: pops
        shell: root
    }

    // the bars: top, side, bottom (Bar.qml; replaced waybar)
    Bar {
        shell: root
    }
}
