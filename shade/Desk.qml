import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Desktop widgets, macOS style: weather (WeatherCard), calendar (CalendarCard), mail (MailCard),
// tasks (TasksCard), folders (Folder), sticky notes (NoteCard), and in the tray until you drag them
// out: clock, system, battery, now playing, timer, GitHub, word of the day, clipboard, apps,
// updates, network, sun & moon, countdowns and photo frames (their *Card.qml; `kinds` below). Each is a DeskItem placed on a
// grid of the screen, its step the space between windows (DeskSurface: one full-screen window per screen, input only where
// the widgets are). They sit on the wallpaper (Bottom layer, under windows), frosted like the
// shade; the blur itself comes from hyprland's "shade-blur" layer rule (namespace shade-desk).
// SUPER+R opens the widget tray (DeskTray, out of the bottom frame edge) and with it edit mode:
// the desk rises over the windows on a dimmed, gridded backdrop; drag a widget to move it (it
// snaps to the grid), onto the tray (or its − badge) to take it off the desk, and from the
// tray back out. Most widgets exist once; folders, notes, countdowns and photo frames come out of
// the tray as often as you like (a new folder asks which one in shade-files).
// Layout: ~/.local/share/shade/desk.json {items: [{id, kind, on, screen, x, y, …kind fields}]},
// on = on the desk (false = parked in the tray); x < 0 = not placed yet (first free grid spot).
//   data: scripts/weather.py (15 min), scripts/rain.py (5 min, the idle screen's rain radar too),
//   scripts/events.py (5 min), scripts/mail.py (3 min, Herald's accounts)
Scope {
    id: desk

    required property var shell
    property var weather: ({})
    property var events: ({ days: {} })
    property var mail: ({})
    property var rain: ({})

    readonly property date now: shell.now

    // ---- mail: which account's tab is open, and the actions (scripts/mail.py seen / flag);
    // the change shows at once, then the next check confirms it
    property string mailFilter: ""
    readonly property var mailItems: (mail.recent || []).filter(it => !mailFilter || it.acct === mailFilter)   // MailCard shows what fits
    function mailAct(args) { Quickshell.execDetached(["python3", shell.dir + "/scripts/mail.py"].concat(args)); mailRecheck.restart(); }
    function mailSeen(it) {
        mailAct(["seen", it.acct, it.uid]);
        const accts = (mail.accounts || []).map(a => a.id === it.acct ? Object.assign({}, a, { unread: Math.max(0, a.unread - 1) }) : a);
        mail = Object.assign({}, mail, { recent: mail.recent.map(x => x === it ? Object.assign({}, x, { seen: true }) : x), unread: Math.max(0, mail.unread - 1), accounts: accts });
    }
    function mailFlag(it) {
        mailAct(["flag", it.acct, it.uid, it.flagged ? "off" : "on"]);
        mail = Object.assign({}, mail, { recent: mail.recent.map(x => x === it ? Object.assign({}, x, { flagged: !x.flagged }) : x) });
    }
    // that message in shade organizer (one window: a running one just shows it)
    function mailOpen(it) {
        if (it.acct && it.uid) Quickshell.execDetached(["shade-organizer", "--message", it.acct + ":" + it.uid]);
        else openMail();
    }
    function mailCheck() { mailProc.load(); }
    function openMail() { Quickshell.execDetached(["shade-organizer", "--mail"]); }
    function openCalendar() { Quickshell.execDetached(["shade-organizer", "--calendar"]); }
    function openWeather() { Quickshell.execDetached(["shade-weather"]); }
    readonly property string home: Quickshell.env("HOME")
    readonly property string todayIso: Qt.formatDate(now, "yyyy-MM-dd")

    // next events from now: today's that haven't ended, then the coming days (the list scrolls)
    readonly property var upNext: {
        const out = [];
        const nowMin = now.getHours() * 60 + now.getMinutes();
        const days = Object.keys(events.days || {}).sort();
        for (const d of days)
            for (const e of events.days[d])
                if (d > todayIso || e.allday || e.e > nowMin) out.push(Object.assign({ day: d }, e));
        return out;
    }
    readonly property int todayCount: ((events.days || {})[todayIso] || []).length

    function dayLabel(iso) {
        if (iso === todayIso) return "Today";
        const d = new Date(iso + "T00:00:00");
        if (shell.sameDay(d, shell.addDays(shell.today(), 1))) return "Tomorrow";
        return Qt.formatDate(d, "dddd d MMM");
    }

    component Json: Process {
        id: p
        property string script
        property var args: []
        signal loaded(var data)
        command: ["python3", desk.shell.dir + "/scripts/" + script].concat(args)
        stdout: StdioCollector {
            onStreamFinished: { try { p.loaded(JSON.parse(text)); } catch (e) {} }
        }
        function load() { if (!running) running = true; }
    }
    // ---- internet: the top-left widgets (weather, calendar, mail) exist only
    // while NetworkManager reports full connectivity. `nmcli monitor` prints a line on every
    // network change; each one triggers a fresh `nmcli networking connectivity` check.
    property bool online: false
    Process {
        id: connCheck
        command: ["nmcli", "networking", "connectivity"]
        running: true
        stdout: StdioCollector { onStreamFinished: desk.online = text.trim() === "full" }
    }
    Process {
        id: netMonitor
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser { onRead: connCheck.running = true }
        onExited: monitorRestart.start()     // NetworkManager restarted: watch again
    }
    Timer { id: monitorRestart; interval: 5000; onTriggered: { netMonitor.running = true; connCheck.running = true; } }

    // a failed refresh (e.g. open-meteo answering 503) keeps the last forecast and retries in 2 min
    Json {
        id: weatherProc; script: "weather.py"
        // no answer at all (a crash): don't stay "locating…"
        onExited: if (desk.relocating) relocateGiveUp.restart()
        onLoaded: d => {
            if (args.length) { args = []; desk.relocating = false; rainProc.load(); }
            if (d.error && desk.weather.temp !== undefined) { weatherRetry.restart(); return; }
            desk.weather = d;
            if (d.error) weatherRetry.restart();
        }
    }
    // the weather widget's locate button: look the place up again (weather.py --relocate), then the rain
    property bool relocating: false
    function relocateWeather() {
        if (relocating) return;
        relocating = true;
        weatherProc.running = false;
        weatherProc.args = ["--relocate"];
        weatherProc.load();
    }
    Timer { id: relocateGiveUp; interval: 1500; onTriggered: { weatherProc.args = []; desk.relocating = false; } }
    Timer { id: weatherRetry; interval: 2 * 60000; onTriggered: if (desk.online) weatherProc.load() }
    Json { id: mailProc; script: "mail.py"; onLoaded: d => desk.mail = d }
    Json {
        id: eventsProc
        script: "events.py"
        command: ["python3", desk.shell.dir + "/scripts/events.py", desk.todayIso, "8"]
        onLoaded: d => desk.events = d
    }
    // fetches run only while online; going back online starts them, and so refreshes at once
    Timer { interval: 15 * 60000; repeat: true; running: desk.online; triggeredOnStart: true; onTriggered: weatherProc.load() }
    Timer { interval: 3 * 60000; repeat: true; running: desk.online; triggeredOnStart: true; onTriggered: mailProc.load() }
    Timer { id: mailRecheck; interval: 4000; onTriggered: mailProc.load() }
    Timer { interval: 5 * 60000; repeat: true; running: desk.online; triggeredOnStart: true; onTriggered: eventsProc.load() }
    Json { id: rainProc; script: "rain.py"; onLoaded: d => desk.rain = d }
    Timer { interval: 5 * 60000; repeat: true; running: desk.online; triggeredOnStart: true; onTriggered: rainProc.load() }
    onTodayIsoChanged: if (online) eventsProc.load()     // new day: new "today"
    // chroncal wrote (an event added, a calendar recoloured by apptheme.py): reload within a
    // second instead of at the next 5-min tick. Watch only, never read: the db is megabytes.
    // Both files, since SQLite deletes the -wal when chroncal closes (the watch survives that).
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/chroncal/chroncal.db"
        preload: false; watchChanges: true; printErrors: false
        onFileChanged: eventsSoon.restart()
    }
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/chroncal/chroncal.db-wal"
        preload: false; watchChanges: true; printErrors: false
        onFileChanged: eventsSoon.restart()
    }
    Timer { id: eventsSoon; interval: 800; onTriggered: eventsProc.load() }

    // ================= layout
    // the grid step = the space between two tiled windows (2 × Hyprland's gaps_in), read live; it is also
    // the least room left between widgets, and between them and the frame
    property int cell: 8
    Process {
        id: gapsProc
        running: true
        command: ["hyprctl", "getoption", "general:gaps_in", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text), n = parseInt(o.css !== undefined ? o.css : o.int);
                    if (n >= 0) desk.cell = Math.max(2, 2 * n);
                } catch (e) {}
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded") gapsProc.running = true; }
    }
    function snap(v) { return Math.round(v / cell) * cell; }
    readonly property var items: store.items || []
    readonly property var kinds: ({
        weather: { name: "Weather", about: "now, days, hours, rain", icon: "wPartly", once: true, online: true, size: [372, 480], min: [264, 96], place: "tl" },
        calendar: { name: "Calendar", about: "month and up next", icon: "calendar", once: true, online: true, size: [372, 220], min: [192, 96], place: "tl" },
        mail: { name: "Mail", about: "recent messages", icon: "envelope", once: true, online: true, size: [372, 400], min: [264, 96], place: "tl" },
        tasks: { name: "Tasks", about: "a to-do list", icon: "listChecks", once: true, size: [320, 200], min: [216, 96], place: "br" },
        clock: { name: "Clock", about: "time, date, face, progress", icon: "clock", once: true, size: [264, 112], min: [192, 112], place: "tr" },
        system: { name: "System", about: "processor, memory, heat, disk", icon: "gauge", once: true, size: [300, 160], min: [216, 144], place: "tr" },
        battery: { name: "Battery", about: "charge, time left, devices", icon: "batteryHigh", once: true, size: [264, 120], min: [216, 96], place: "tr" },
        media: { name: "Now playing", about: "cover, track, controls", icon: "music", once: true, size: [340, 156], min: [216, 72], place: "bl" },
        timer: { name: "Timer", about: "countdown ring with a chime", icon: "hourglass", once: true, size: [200, 200], min: [152, 152], place: "br" },
        github: { name: "GitHub", about: "repos and contributions", icon: "branch", once: true, online: true, size: [372, 300], min: [240, 104], place: "tr" },
        word: { name: "Word of the day", about: "from Wiktionary", icon: "quotes", once: true, online: true, size: [340, 200], min: [216, 128], place: "tl" },
        clip: { name: "Clipboard", about: "recent copies, tap to copy", icon: "clipboard", once: true, size: [320, 236], min: [216, 72], place: "bl" },
        apps: { name: "Apps", about: "your most used, tap to start", icon: "apps", once: true, size: [336, 206], min: [104, 120], place: "bl" },
        updates: { name: "Updates", about: "pending packages, upgrade", icon: "package", once: true, size: [300, 220], min: [216, 80], place: "br" },
        net: { name: "Network", about: "connection and speed", icon: "network", once: true, size: [300, 104], min: [216, 88], place: "tr" },
        sky: { name: "Sun & moon", about: "daylight, moon phase", icon: "moon", once: true, online: true, size: [340, 170], min: [216, 168], place: "tr" },
        countdown: { name: "Countdown", about: "days until a date", icon: "flag", size: [240, 148], min: [168, 120], place: "tl" },
        photo: { name: "Photo frame", about: "pictures from a folder", icon: "image", size: [320, 240], min: [120, 96], place: "tl" },
        folder: { name: "Folder", icon: "folderPlus", size: [76, 72], min: [48, 45], max: [192, 182], place: "tr" },
        note: { name: "Sticky note", icon: "noteBlank", size: [264, 216], min: [192, 120], place: "tl" }
    })
    // note tints for the frosted glass: saturated, so a thin layer of them still reads as the colour
    readonly property var noteColors: ({
        yellow: "#ffd23f", orange: "#ff8c42", green: "#5ee07a", blue: "#3d9bff", pink: "#ff5fa8"
    })
    function tintOf(c) { return noteColors[c] || (/^#[0-9a-fA-F]{6}$/.test(c || "") ? c : noteColors.yellow); }

    function find(id) { return items.find(n => n.id === id) || null; }
    function update(id, patch) { store.items = items.map(n => n.id === id ? Object.assign({}, n, patch) : n); }
    function add(it) { store.items = items.concat([Object.assign({ id: Date.now().toString(36) + Math.floor(Math.random() * 1e4), on: true }, it)]); }
    function remove(id) { store.items = items.filter(n => n.id !== id); }
    function primaryScreen() { return Quickshell.screens.length ? Quickshell.screens[0].name : ""; }
    function onScreen(it, name) { return it.on && (it.screen || primaryScreen()) === name; }
    // off the desk into the tray; an empty note has nothing worth keeping
    function park(id) {
        const it = find(id);
        if (!it) return;
        if (it.kind === "note" && !(it.text || "").trim()) remove(id);
        else update(id, { on: false });
    }
    function addNote(near) {
        add({ kind: "note", screen: near.screen, x: near.x + 48, y: near.y + 48, w: 264, h: 216, color: near.color || "yellow", text: "" });
    }

    // widget sizes as drawn (not saved): free-spot search and the tray's drag ghost
    property var sizes: ({})
    function sizeOf(it) { return sizes[it.id] || { w: kinds[it.kind].size[0], h: kinds[it.kind].size[1] }; }
    // the first free grid spot (a cell clear of the others) from the item's corner of the frame (tl / tr / br); heights are at
    // least the kind's usual one, so a card still loading doesn't get a neighbour too close
    function boxOf(o) {
        const z = sizeOf(o);
        return { w: z.w, h: Math.max(z.h, kinds[o.kind].size[1]) };
    }
    function freeSpot(screenName, area, w, h, place, except) {
        const busy = items.filter(o => o.id !== except && onScreen(o, screenName) && o.x >= 0 && kinds[o.kind]
                                       && (!kinds[o.kind].online || online))
                          .map(o => Object.assign({ x: o.x, y: o.y }, boxOf(o)));
        const fromRight = place === "tr" || place === "br", fromBottom = place === "br";
        const x0 = snap(area.x + cell), y0 = snap(area.y + cell);
        const x1 = area.x + area.width - cell - w, y1 = area.y + area.height - cell - h;
        const cols = Math.max(1, Math.floor((x1 - x0) / cell) + 1), rows = Math.max(1, Math.floor((y1 - y0) / cell) + 1);
        // column-major: fill a column top to bottom, then move one column over
        for (let c = 0; c < cols; c++) {
            const x = fromRight ? snap(x0 + (cols - 1 - c) * cell) : x0 + c * cell;
            for (let r = 0; r < rows; r++) {
                const y = fromBottom ? snap(y0 + (rows - 1 - r) * cell) : y0 + r * cell;
                if (!busy.some(b => x < b.x + b.w + cell && b.x < x + w + cell && y < b.y + b.h + cell && b.y < y + h + cell))
                    return { x: x, y: y };
            }
        }
        return { x: x0, y: y0 };
    }
    // widgets not placed yet (x < 0) take their spot in layout order, once drawn (DeskItem asks)
    function wantPlace() { placer.restart(); }
    Timer {
        id: placer
        interval: 300
        property int waits: 0
        onTriggered: {
            // in layout order: wait (a little) until every waiting widget has been drawn once
            const waiting = desk.items.filter(it => it.on && it.x < 0 && (!desk.kinds[it.kind].online || desk.online));
            if (waiting.some(it => !desk.sizes[it.id]) && waits++ < 10) { restart(); return; }
            waits = 0;
            for (const it of waiting) {
                if (!desk.sizes[it.id]) continue;
                const scr = it.screen || desk.primaryScreen();
                const surf = desk.surfaces.find(s => s.screenName === scr);
                if (!surf) continue;
                const b = desk.boxOf(it);
                const p = desk.freeSpot(scr, surf.area, b.w, b.h, desk.kinds[it.kind].place, it.id);
                desk.update(it.id, { x: p.x, y: p.y, screen: scr });
            }
        }
    }

    // ---- edit mode = the tray is open (SUPER+R)
    property bool editing: false
    property var trayScreen: null
    property rect trayRect: Qt.rect(0, 0, 0, 0)     // the tray's body on its screen
    property var surfaces: []                        // DeskSurface windows (the tray's focus grab spans them)
    // a widget being dragged out of the tray: {entry, x, y} (pointer, tray screen coordinates)
    property var drag: null
    property bool parkHover: false                   // a desk widget held over the tray
    function setEditing(v) {
        if (v) trayScreen = shell.focusedScreen();
        editing = v;
        if (!v) drag = null;
    }
    IpcHandler {
        target: "widgets"
        function toggle(): void { desk.setEditing(!desk.editing); }
        function open(): void { desk.setEditing(true); }
        function close(): void { desk.setEditing(false); }
    }
    function overTray(screenName, p) {
        return editing && trayScreen && trayScreen.name === screenName
            && p.x >= trayRect.x && p.x < trayRect.x + trayRect.width && p.y >= trayRect.y && p.y < trayRect.y + trayRect.height;
    }
    // a tray entry let go at (x, y) of the tray's screen: entry = {id} (a parked widget) or {kind} (a new one)
    function dropEntry(entry, x, y) {
        const scr = trayScreen ? trayScreen.name : primaryScreen();
        const k = kinds[entry.kind];
        const sz = entry.id ? sizeOf(find(entry.id)) : { w: k.size[0], h: k.size[1] };
        const at = { screen: scr, x: Math.max(0, snap(x - sz.w / 2)), y: Math.max(0, snap(y - Math.min(sz.h / 2, cell))) };
        if (entry.id) update(entry.id, Object.assign({ on: true }, at));
        else if (entry.kind === "note") add(Object.assign({ kind: "note", w: 264, h: 216, color: "yellow", text: "" }, at));
        else if (entry.kind === "countdown") {
            const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 30);
            add(Object.assign({ kind: "countdown", label: "Countdown", date: Qt.formatDate(d, "yyyy-MM-dd"), from: todayIso }, at));
        }
        else if (entry.kind === "photo") add(Object.assign({ kind: "photo" }, at));
        // the chooser is a normal window: edit mode ends so the desk drops back under the windows
        else if (entry.kind === "folder") { chooser.at = at; chooser.running = true; setEditing(false); }
    }
    // a tray entry tapped: onto the desk at the first free spot
    function placeEntry(entry, area) {
        const k = kinds[entry.kind];
        const sz = entry.id ? sizeOf(find(entry.id)) : { w: k.size[0], h: k.size[1] };
        const scr = trayScreen ? trayScreen.name : primaryScreen();
        const p = freeSpot(scr, area, sz.w, sz.h, k.place, entry.id);
        dropEntry(entry, p.x + sz.w / 2, p.y + Math.min(sz.h / 2, cell));
    }
    // a new folder: which one, asked in shade-files
    readonly property var folderIcons: ({ Downloads: "download", Documents: "fileText", Nextcloud: "cloudPlain", Projects: "code", Pictures: "image", Music: "music", Videos: "monitorPlay", Desktop: "monitor" })
    Process {
        id: chooser
        property var at
        command: ["shade-files", "--choose", "folder", "--title", "Folder for the desktop", "--accept", "Add"]
        stdout: StdioCollector {
            onStreamFinished: {
                let paths = [];
                try { paths = JSON.parse(text).paths || []; } catch (e) {}
                for (const p of paths) {
                    const name = p.replace(/\/+$/, "").split("/").pop() || p;
                    desk.add(Object.assign({ kind: "folder", name: name, path: p, icon: desk.folderIcons[name] || "folder" }, chooser.at));
                    chooser.at = Object.assign({}, chooser.at, { x: chooser.at.x + 96 });
                }
            }
        }
    }

    // ---- the store; its first version is the old fixed layout plus the old sticky notes
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/share/shade/desk.json"
        printErrors: false
        atomicWrites: true
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) desk.migrate(); }
        onLoaded: desk.offerKinds()
        JsonAdapter {
            id: store
            property var items: []
        }
    }
    function migrate() {
        const out = [
            { id: "weather", kind: "weather", on: true, x: -1, y: -1 },
            { id: "calendar", kind: "calendar", on: true, x: -1, y: -1 },
            { id: "mail", kind: "mail", on: true, x: -1, y: -1 },
            { id: "tasks", kind: "tasks", on: true, x: -1, y: -1 }
        ];
        const home = Quickshell.env("HOME");
        for (const f of [["Downloads", "/Downloads", "download"], ["Documents", "/Documents", "fileText"],
                         ["Nextcloud", "/Nextcloud", "cloudPlain"], ["Projects", "/Projects", "code"],
                         ["thesis", "/Documents/thesis", "gradCap"]])
            out.push({ id: "folder-" + f[0], kind: "folder", on: true, x: -1, y: -1, name: f[0], path: home + f[1], icon: f[2] });
        try {
            for (const n of JSON.parse(oldNotes.text()).notes || [])
                if ((n.text || "").trim())
                    out.push({ id: "note-" + n.id, kind: "note", on: true, screen: primaryScreen(), x: snap(n.x), y: snap(n.y),
                               w: snap(n.w), h: snap(n.h), color: n.color, text: n.text });
        } catch (e) {}
        Quickshell.execDetached(["mkdir", "-p", home + "/.local/share/shade"]);
        store.items = out;
        offerKinds();
    }
    // a one-of widget the layout doesn't have yet (a new kind) waits in the tray, off the desk
    function offerKinds() {
        const missing = Object.keys(kinds).filter(k => kinds[k].once && !items.some(it => it.kind === k));
        if (missing.length)
            store.items = items.concat(missing.map(k => ({ id: k, kind: k, on: false, x: -1, y: -1 })));
    }
    FileView {
        id: oldNotes
        path: Quickshell.env("HOME") + "/.local/share/shade/stickies.json"
        blockLoading: true
        printErrors: false
    }

    // the tray (SUPER+R) and the desk on every screen
    readonly property var self: desk      // `desk: desk` inside them would bind their own property to itself
    DeskTray { desk: self }
    Variants {
        model: Quickshell.screens
        DeskSurface { desk: self }
    }
}
