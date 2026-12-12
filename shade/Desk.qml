import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Desktop widgets, macOS style. Top left: weather (WeatherCard), then calendar (date, month,
// up next) and mail (the 5 newest, read or not) under it. Top right: folders (Folder). Bottom
// right: tasks (TasksCard). They sit on the wallpaper (Bottom layer, under windows),
// frosted like the shade: same glass, outline and rounding; the blur itself comes from
// hyprland's "shade-blur" layer rule (namespace shade-desk).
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
    readonly property var mailItems: (mail.recent || []).filter(it => !mailFilter || it.acct === mailFilter).slice(0, 5)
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
    function openMail() { Quickshell.execDetached(["shade-organizer", "--mail"]); }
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
        signal loaded(var data)
        command: ["python3", desk.shell.dir + "/scripts/" + script]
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
        onLoaded: d => {
            if (d.error && desk.weather.temp !== undefined) { weatherRetry.restart(); return; }
            desk.weather = d;
            if (d.error) weatherRetry.restart();
        }
    }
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

    // sticky notes: anywhere on the first screen, dragged / resized / recoloured on the note
    Stickies { shell: desk.shell }

    Variants {
        model: Quickshell.screens

        Scope {
            id: scr
            required property var modelData

            // ================= top left: weather; calendar, mail below
            // (only while online: offline the window is destroyed, not just hidden)
            LazyLoader {
                active: desk.online
                DeskWindow {
                    screen: scr.modelData
                    anchors { top: true; left: true }
                    margins { top: 28; left: 24 }       // inside the wall frame

                    WeatherCard { w: desk.weather; rain: desk.rain }

                    // ---------------- calendar: date and month on the left, up next (scrolls) on the right
                    UiCard {
                        clickable: true
                        onClicked: desk.shell.setOpen(true)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 16
                            ColumnLayout {
                                id: calLeft
                                Layout.alignment: Qt.AlignTop
                                Layout.preferredWidth: 150
                                Layout.fillWidth: false     // layouts fill by default; leave the rest to up next
                                spacing: 0
                                GText { text: Qt.formatDate(desk.now, "dddd").toUpperCase(); color: Pal.primary; font.pixelSize: Glass.fs(11); font.letterSpacing: 11 * 0.16 }
                                RowLayout {
                                    spacing: 8
                                    GText { text: desk.now.getDate(); color: Glass.textPrimary; font.pixelSize: Glass.fs(34); font.weight: Font.ExtraBold }
                                    GText {
                                        Layout.fillWidth: true
                                        text: desk.todayCount === 0 ? "No events today" : desk.todayCount + (desk.todayCount === 1 ? " event today" : " events today")
                                        color: Glass.textMuted
                                        font.pixelSize: Glass.fs(11)
                                        wrapMode: Text.Wrap
                                    }
                                }
                                MonthGrid { Layout.fillWidth: true; Layout.topMargin: 6; shell: desk.shell }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 6
                                UiNote { visible: !!desk.events.error; text: desk.events.error || ""; color: Glass.red }
                                UiNote { visible: !desk.events.error && desk.upNext.length === 0; text: "Nothing in the next week" }
                                ListView {
                                    id: upNextList
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    spacing: 6
                                    boundsBehavior: Flickable.StopAtBounds
                                    model: desk.upNext
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        width: upNextList.width
                                        spacing: 2
                                        GText {
                                            visible: index === 0 || desk.upNext[index - 1].day !== modelData.day
                                            text: desk.dayLabel(modelData.day).toUpperCase()
                                            color: Glass.textMuted
                                            font.pixelSize: Glass.fs(10)
                                            font.letterSpacing: 1
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            Rectangle { Layout.preferredWidth: 2; Layout.fillHeight: true; radius: 1; color: modelData.color }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                GText { font.weight: Font.Bold; Layout.fillWidth: true; text: modelData.title; color: Glass.textPrimary; elide: Text.ElideRight; font.pixelSize: Glass.fs(12) }
                                                GText { font.weight: Font.DemiBold;
                                                    text: modelData.allday ? "all day" : modelData.start + " – " + modelData.end
                                                    color: Glass.textFaint
                                                    font.pixelSize: Glass.fs(10)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------------- mail: account tabs, the 5 newest (read or not; unread in bold),
                    // hover a row for mark read / star / open
                    UiCard {
                        UiTitle {
                            icon: Glass.ic.envelope; title: "Mail"
                            context: desk.mail.unread === undefined ? "" : desk.mail.unread === 0 ? "no unread" : desk.mail.unread + " unread"
                            GText { font.weight: Font.DemiBold; text: desk.mail.checked ? "checked " + desk.mail.checked : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                            DeskIcon { icon: Glass.ic.refresh; tip: "Check now"; onClicked: mailProc.load() }
                            DeskIcon { icon: Glass.ic.openOut; tip: "Open mail"; onClicked: desk.openMail() }
                        }
                        UiNote { visible: desk.mail.configured === false; text: "No IMAP accounts in Herald (~/.herald/conf.yaml)." }
                        // account tabs: All, then each account with its unread count
                        Flow {
                            visible: (desk.mail.accounts || []).length > 1
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [{ id: "", name: "All", unread: desk.mail.unread, error: "" }].concat(desk.mail.accounts || [])
                                Rectangle {
                                    id: tab
                                    required property var modelData
                                    readonly property bool on: desk.mailFilter === modelData.id
                                    implicitWidth: tabTxt.implicitWidth + 16
                                    implicitHeight: tabTxt.implicitHeight + 6
                                    radius: 3
                                    color: on ? Glass.selBg : (tabArea.containsMouse ? Glass.hoverBg : "transparent")
                                    border.width: 1
                                    border.color: on ? Pal.primary : Glass.ctrl
                                    UiReveal {}
                                    GText { font.weight: Font.Bold;
                                        id: tabTxt
                                        anchors.centerIn: parent
                                        text: tab.modelData.name.replace(/\s*\(.*\)$/, "") + " " + (tab.modelData.error ? "offline" : tab.modelData.unread)
                                        color: tab.modelData.error ? Glass.red : tab.on ? Glass.textPrimary : Glass.textFaint
                                        font.pixelSize: Glass.fs(11)
                                    }
                                    MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: desk.mailFilter = tab.modelData.id }
                                }
                            }
                        }
                        UiNote { visible: !!desk.mail.error; text: desk.mail.error || ""; color: Glass.red }
                        UiNote { visible: desk.mailItems.length === 0 && desk.mail.unread !== undefined && !desk.mail.error; text: "No mail." }
                        ListView {
                            id: mailList
                            readonly property int rowH: 36
                            visible: count > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: count * rowH + (count - 1) * spacing
                            clip: true
                            spacing: 6
                            boundsBehavior: Flickable.StopAtBounds
                            model: desk.mailItems
                            delegate: Item {
                                id: row
                                required property var modelData
                                width: mailList.width
                                height: mailList.rowH
                                HoverHandler { id: rowHover }
                                Rectangle { anchors.fill: parent; anchors.leftMargin: -6; anchors.rightMargin: -6; radius: 4; color: rowHover.hovered ? Glass.hoverBg : "transparent"; UiReveal { area: row } }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 10
                                    // sender initials
                                    Rectangle {
                                        Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 3
                                        color: Glass.appColor(row.modelData.from)
                                        GText {
                                            anchors.centerIn: parent
                                            text: row.modelData.from.split(/[\s@.]+/).filter(w => w).slice(0, 2).map(w => w[0].toUpperCase()).join("")
                                            color: Glass.ink
                                            font.pixelSize: Glass.fs(11)
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            GText { font.weight: row.modelData.seen ? Font.DemiBold : Font.ExtraBold; Layout.fillWidth: true; text: row.modelData.from; color: row.modelData.seen ? Glass.textBody : Glass.textPrimary; elide: Text.ElideRight; font.pixelSize: Glass.fs(12) }
                                            Ph { weight: "bold"; visible: row.modelData.attach; icon: Glass.ic.clip; color: Glass.textMuted; size: 11}
                                            Ph { visible: row.modelData.flagged; icon: Glass.ic.star; weight: "fill"; color: Pal.primary; size: 11}
                                            GText { font.weight: Font.DemiBold; visible: !rowHover.hovered; text: row.modelData.time; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            GText { Layout.fillWidth: true; text: row.modelData.subject; color: row.modelData.seen ? Glass.textFaint : Glass.textMuted; elide: Text.ElideRight; font.pixelSize: Glass.fs(11) }
                                            GText { font.weight: Font.DemiBold; visible: desk.mailFilter === "" && (desk.mail.accounts || []).length > 1; text: row.modelData.account.replace(/\s*\(.*\)$/, ""); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                                        }
                                    }
                                    // actions on hover
                                    Row {
                                        visible: rowHover.hovered
                                        spacing: 10
                                        DeskIcon { visible: !row.modelData.seen; icon: Glass.ic.check; tip: "Mark read"; onClicked: desk.mailSeen(row.modelData) }
                                        DeskIcon { icon: Glass.ic.star; filledIcon: row.modelData.flagged; tip: row.modelData.flagged ? "Unstar" : "Star"; onClicked: desk.mailFlag(row.modelData) }
                                        DeskIcon { icon: Glass.ic.openOut; tip: "Open"; onClicked: desk.mailOpen(row.modelData) }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ================= top right: folders
            DeskWindow {
                screen: scr.modelData
                anchors { top: true; right: true }
                margins { top: 28; right: 24 }
                Folder { name: "Downloads"; path: desk.home + "/Downloads"; icon: Glass.ic.download; tint: Pal.accents[0] }
                Folder { name: "Documents"; path: desk.home + "/Documents"; icon: Glass.ic.fileText; tint: Pal.accents[1] }
                Folder { name: "Nextcloud"; path: desk.home + "/Nextcloud"; icon: Glass.ic.cloudPlain; tint: Pal.accents[2] }
                Folder { name: "Projects"; path: desk.home + "/Projects"; icon: Glass.ic.code; tint: Pal.accents[3] }
                Folder { name: "thesis"; path: desk.home + "/Documents/thesis"; icon: Glass.ic.gradCap; tint: Pal.accents[4] }
            }

            // ================= bottom right: tasks (takes the keyboard on click)
            DeskWindow {
                screen: scr.modelData
                anchors { bottom: true; right: true }
                margins { bottom: 28; right: 24 }
                typing: true
                TasksCard {}
            }
        }
    }
}
