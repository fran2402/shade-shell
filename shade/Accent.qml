import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Accent picker popup (design brief 2). Hyprland detects the held letter (hypr/accent.lua),
// stops the app's auto-repeat, enters the "accent" submap and calls
//   qs -c shade ipc call accent open <letter> <upper|lower> <x> <y>
// The app keeps keyboard focus the whole time; the choice is typed with wtype (BackSpace +
// character), and the letter in the text already shows the selected variant while the popup
// is open (live preview; Esc puts the base letter back).
// Keys (submap): ← → Tab move · 1–9 insert · Enter/Space insert selected · Esc keep base ·
//                Backspace delete the letter · any other letter keeps base and types it.
// Sets: defaults below, overridden per letter by ~/.config/accent/sets.toml, e.g.
//   s = ["s", "š", "ß"]          (lowercase; uppercase is derived, ß → ẞ)
// Popup sits above the letter just typed (below it near the top of the screen): scripts/caret.py
// asks the focused app where its caret is (kitty remote control, else AT-SPI); apps that can't
// tell get the popup at the pointer.
// Material You colours from the wallpaper (Pal): the selected key filled in primary, the others
// on a tonal primary container, like the OSD and the popups' sliders.
Scope {
    id: ac
    required property var shell

    property bool open: false
    property string base: ""
    property bool upper: false
    property var variants: []
    property int sel: 0
    property string shownChar: ""         // what the app currently has where the letter was
    property var box: ({ x: 0, y: 0, w: 0, h: 0 })   // the letter's cell, global logical px
    property bool placed: false                        // shown once the caret (or the fallback) is known
    property point pointer: Qt.point(0, 0)
    property var screen: null
    property bool hasWtype: false
    property bool warned: false

    readonly property var defaults: ({
        s: ["s", "š", "ß"], c: ["c", "č", "ć", "ç"], z: ["z", "ž", "ź", "ż"], d: ["d", "đ", "ď"],
        e: ["e", "é", "è", "ê", "ë", "ě", "ę"], a: ["a", "á", "à", "â", "ä", "å", "ą"],
        o: ["o", "ó", "ò", "ô", "ö", "ø"], u: ["u", "ú", "ù", "û", "ü", "ů"], i: ["i", "í", "ì", "î", "ï"],
        n: ["n", "ñ", "ń", "ň"], r: ["r", "ř", "ŕ"], l: ["l", "ł", "ľ", "ĺ"], y: ["y", "ý", "ÿ"],
        t: ["t", "ť"], g: ["g", "ğ"]
    })
    property var userSets: ({})
    readonly property var langs: ({
        "š": "hr cs sk sl lt lv", "ß": "de", "č": "hr cs sk sl lt", "ć": "hr pl bs sr", "ç": "fr pt tr ca",
        "ž": "hr cs sk sl lt lv", "ź": "pl", "ż": "pl mt", "đ": "hr bs sr vi", "ď": "cs sk",
        "é": "fr es pt it cs hu", "è": "fr it ca", "ê": "fr pt vi", "ë": "fr nl sq", "ě": "cs", "ę": "pl lt",
        "á": "es pt cs sk hu", "à": "fr it pt ca", "â": "fr pt ro tr", "ä": "de fi sv sk et", "å": "sv no da fi", "ą": "pl lt",
        "ó": "es pt pl hu cs", "ò": "it ca", "ô": "fr pt sk vi", "ö": "de fi sv hu tr et", "ø": "no da fo",
        "ú": "es pt cs hu", "ù": "fr it", "û": "fr", "ü": "de tr hu es et", "ů": "cs",
        "í": "es pt cs sk hu", "ì": "it", "î": "fr ro it", "ï": "fr nl ca", "ñ": "es", "ń": "pl", "ň": "cs sk",
        "ř": "cs", "ŕ": "sk", "ł": "pl", "ľ": "sk", "ĺ": "sk", "ý": "cs sk is", "ÿ": "fr nl", "ť": "cs sk", "ğ": "tr az"
    })
    readonly property var marks: ({ "́": "acute", "̀": "grave", "̂": "circumflex", "̈": "diaeresis",
                                    "̌": "caron", "̧": "cedilla", "̨": "ogonek", "̊": "ring above",
                                    "̇": "dot above", "̃": "tilde", "̆": "breve" })
    readonly property var special: ({ "ß": "small sharp s", "ẞ": "capital sharp s", "đ": "small d with stroke", "Đ": "capital d with stroke",
                                      "ł": "small l with stroke", "Ł": "capital l with stroke", "ø": "small o with stroke", "Ø": "capital o with stroke" })

    function up(ch) { return ch === "ß" ? "ẞ" : ch.toUpperCase(); }
    function charName(ch) {
        if (special[ch]) return special[ch];
        const d = ch.normalize("NFD"), b = d[0];
        const cap = b !== b.toLowerCase() ? "capital " : "small ";
        const m = d.slice(1).split("").map(x => marks[x] || "mark").join(" and ");
        return cap + b.toLowerCase() + (m ? " with " + m : "");
    }
    function cp(ch) { return "U+" + ch.codePointAt(0).toString(16).toUpperCase().padStart(4, "0"); }
    function langsOf(ch) { return langs[ch.toLowerCase()] || (ch === "ẞ" ? "de" : ""); }

    // ~/.config/accent/sets.toml: `x = ["x", "ẋ"]` or `x = "x ẋ"`
    FileView {
        path: Quickshell.env("HOME") + "/.config/accent/sets.toml"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const out = {};
            for (const line of text().split("\n")) {
                const m = line.match(/^\s*([a-z])\s*=\s*(.+?)\s*$/);
                if (!m) continue;
                const list = m[2].startsWith("[") ? (m[2].match(/"([^"]*)"/g) || []).map(x => x.slice(1, -1)) : m[2].replace(/"/g, "").split(/\s+/);
                out[m[1]] = list.filter(x => x);
            }
            ac.userSets = out;
        }
    }
    Process { id: checkWtype; command: ["sh", "-c", "command -v wtype"]; onExited: code => ac.hasWtype = code === 0 }
    Component.onCompleted: { checkWtype.running = true; caret.running = true; }

    // wtype runs one at a time so BackSpace + character pairs never interleave
    property var queue: []
    function type(args) { queue = queue.concat([args]); pump(); }
    function pump() {
        if (typer.running || !queue.length) return;
        typer.command = ["wtype"].concat(queue[0]);
        queue = queue.slice(1);
        typer.running = true;
    }
    Process { id: typer; onExited: ac.pump() }
    function replaceWith(ch) {
        if (ch === shownChar) return;
        type(["-k", "BackSpace", "--", ch]);
        shownChar = ch;
    }
    function resetSubmap() { Quickshell.execDetached(["hyprctl", "eval", "AccentReset()"]); }

    function openFor(letter, isUpper, x, y) {
        checkWtype.running = true;
        const set = userSets[letter] || defaults[letter];
        if (!set || set.length < 2) { resetSubmap(); return; }
        if (!hasWtype) {
            resetSubmap();
            if (!warned) { warned = true; Quickshell.execDetached(["notify-send", "-a", "Accent picker", "Accent picker needs wtype", "Install it: sudo pacman -S wtype"]); }
            return;
        }
        base = isUpper ? up(set[0]) : set[0];
        upper = isUpper;
        variants = set.map(ch => isUpper ? up(ch) : ch);
        sel = 0;
        shownChar = base;
        pointer = Qt.point(x, y);
        placed = false;
        open = true;
        idle.restart();
        if (caret.running) { caret.write("?\n"); caretWait.restart(); }
        else { caret.running = true; place(null); }
    }
    // r: the caret helper's answer ({x, y, w, h}) or null → at the pointer
    function place(r) {
        caretWait.stop();
        if (!open || placed) return;
        box = r && r.h > 0 ? r : { x: pointer.x, y: pointer.y - 10, w: 0, h: 20 };
        const cx = box.x + box.w / 2, cy = box.y + box.h / 2, ss = Quickshell.screens;
        screen = ss.find(s => cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height) || ss[0];
        placed = true;
        pop.restart();
    }
    Process {
        id: caret
        command: ["/usr/bin/python3", ac.shell.dir + "/scripts/caret.py", "serve"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => { let r = null; try { r = JSON.parse(line); } catch (e) {} ac.place(r); }
        }
    }
    Timer { id: caretWait; interval: 250; onTriggered: ac.place(null) }      // a slow app: don't keep the letter waiting
    function close() { open = false; placed = false; idle.stop(); }
    function move(d) { if (!open) return; sel = (sel + d + variants.length) % variants.length; replaceWith(variants[sel]); idle.restart(); }
    function pick(n) { if (!open) return; if (n >= 1 && n <= variants.length) replaceWith(variants[n - 1]); close(); }
    function commit() { close(); }
    function cancel() { if (!open) return; replaceWith(base); close(); }
    function erase() { if (!open) return; type(["-k", "BackSpace"]); close(); }
    function other(ch) {
        if (!open) return;
        if (shownChar !== base) { type(["-k", "BackSpace", "--", base + ch]); shownChar = base; }
        else type(["--", ch]);
        close();
    }
    // a mouse pick, a window change or 30 s idle also leave the submap
    function closeAndReset(fn) { fn(); resetSubmap(); }
    Timer { id: idle; interval: 29000; onTriggered: ac.closeAndReset(ac.cancel) }
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { if (ac.open) ac.closeAndReset(ac.cancel); }
    }

    IpcHandler {
        target: "accent"
        function open(letter: string, kase: string, x: int, y: int): void { ac.openFor(letter, kase === "upper", x, y); }
        function move(d: int): void { ac.move(d); }
        function prev(): void { ac.move(-1); }
        function next(): void { ac.move(1); }
        function pick(n: int): void { ac.pick(n); }
        function commit(): void { ac.commit(); }
        function cancel(): void { ac.cancel(); }
        function erase(): void { ac.erase(); }
        function other(ch: string): void { ac.other(ch); }
    }

    PanelWindow {
        id: win
        visible: ac.open && ac.placed
        screen: ac.screen
        anchors { top: true; left: true }
        // the card (12 px inside the window) ends 6 px above the letter; below it when there's no room
        readonly property real gap: 6
        readonly property bool below: ac.screen ? (ac.box.y - ac.screen.y) < implicitHeight - 12 + gap + 4 : false
        margins {
            // the first key (the base letter) centred over the letter
            left: ac.screen ? Math.max(4, Math.min(ac.screen.width - implicitWidth - 4, ac.box.x + ac.box.w / 2 - ac.screen.x - 12 - 10 - 27)) : 0
            top: ac.screen ? (win.below ? ac.box.y + ac.box.h - ac.screen.y + win.gap - 12
                                        : ac.box.y - ac.screen.y - (implicitHeight - 12) - win.gap) : 0
        }
        implicitWidth: Math.max(keyRow.implicitWidth, info.implicitWidth) + 2 * 10 + 24
        implicitHeight: 64 + 10 + 30 + 10 + 24
        exclusionMode: ExclusionMode.Ignore      // margins from the screen edge, not from the bars
        color: "transparent"
        WlrLayershell.namespace: "shade-accent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None       // never steal focus from the app
        mask: Region { item: card }

        Item {
            id: frame
            anchors.fill: parent
            anchors.margins: 12
            transformOrigin: win.below ? Item.Top : Item.Bottom
            transform: Translate { id: rise }
            UiPanel {
                id: card
                anchors.fill: parent
                Column {
                    x: 10; y: 10
                    spacing: 10
                    Row {
                        id: keyRow
                        spacing: 6
                        Repeater {
                            model: ac.variants
                            Rectangle {
                                required property string modelData
                                required property int index
                                readonly property bool on: index === ac.sel
                                width: 54; height: 64; radius: Glass.rControl
                                color: on ? Pal.primary
                                          : Qt.rgba(Pal.primary.r, Pal.primary.g, Pal.primary.b, keyArea.containsMouse ? 0.22 : 0.10)
                                Behavior on color { ColorAnimation { duration: 90 * Glass.motionScale } }
                                GText { anchors.horizontalCenter: parent.horizontalCenter; y: 8; text: parent.modelData; font.pixelSize: Glass.fs(28)
                                        color: parent.on ? Pal.primaryInk : parent.index === 0 ? Glass.textMuted : Glass.textPrimary }
                                GText { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                                        text: parent.index + 1; font.pixelSize: Glass.fs(10); color: parent.on ? Pal.primaryInk : Glass.textFaint }
                                MouseArea { id: keyArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: ac.closeAndReset(() => ac.pick(parent.index + 1)) }
                            }
                        }
                    }
                    Row {
                        id: info
                        spacing: 8
                        readonly property string ch: ac.variants[ac.sel] || ""
                        GText { text: info.ch + "  " + (info.ch ? ac.charName(info.ch) : ""); color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
                        GText { text: info.ch ? ac.langsOf(info.ch) : ""; color: Pal.primary; font.pixelSize: Glass.fs(11) }
                        GText { text: info.ch ? ac.cp(info.ch) : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
                    }
                }
            }
        }
        ParallelAnimation {
            id: pop
            NumberAnimation { target: frame; property: "opacity"; from: 0; to: 1; duration: Glass.openMs; easing.type: Easing.OutCubic }
            NumberAnimation { target: frame; property: "scale"; from: Glass.reducedMotion ? 1 : 0.96; to: 1; duration: Glass.openMs; easing.type: Easing.OutCubic }
            NumberAnimation { target: rise; property: "y"; from: Glass.reducedMotion ? 0 : (win.below ? -6 : 6); to: 0; duration: Glass.openMs; easing.type: Easing.OutCubic }
        }
    }
}
