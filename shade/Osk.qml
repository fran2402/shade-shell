import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// On-screen keyboard for the touchscreen (SUPER+ALT+K, the bar's keyboard module,
// `qs -c shade ipc call osk toggle`). Floats over every app on the Overlay layer and never takes
// the keyboard focus, so keys land in the window you were typing in. Keys go out through
// scripts/osk.py: a uinput keyboard the compositor treats as real, so Ctrl / Alt / Super
// shortcuts and Hyprland's own binds work.
//   full: one board, moved by its grip, resized from its corner (width and key height)
//   split: two halves in the bottom corners for thumbs (grip moves them up / down, corner resizes)
//   modifiers (Shift, Ctrl, Alt, Super): tap = for the next key, tap twice = locked, again = off
//   hold a key for more: accents, symbols, F-keys on the digits, Home / End / PgUp / PgDn on the arrows
//   Backspace, Delete, Space and the arrows repeat while held
// Size, mode and place are kept in ~/.local/share/shade/osk.json.
Scope {
    id: osk
    required property var shell

    property bool open: false
    property var screen: null

    IpcHandler {
        target: "osk"
        function toggle(): void { osk.setOpen(!osk.open); }
        function open(): void { osk.setOpen(true); }
        function close(): void { osk.setOpen(false); }
    }
    function setOpen(v) {
        if (v) screen = shell.focusedScreen();
        open = v;
    }

    // ---- modifiers: 0 off · 1 for the next key · 2 locked
    property var mods: ({ shift: 0, ctrl: 0, alt: 0, super: 0 })
    property var tapped: ({})               // modifier -> time of its last tap (double tap locks)
    readonly property bool shifted: mods.shift > 0
    function tapMod(m) {
        const now = Date.now(), s = mods[m];
        const next = s === 0 ? 1 : s === 1 ? (now - (tapped[m] || 0) < 400 ? 2 : 0) : 0;
        tapped[m] = now;
        mods = Object.assign({}, mods, { [m]: next });
    }
    function capsLock() { mods = Object.assign({}, mods, { shift: mods.shift === 2 ? 0 : 2 }); }

    // a key's output: characters carry Shift themselves (osk.py adds it for capitals and symbols);
    // named keys (Tab, arrows …) get it as a modifier
    function charOf(k) { return shifted ? (k.s || k.c.toUpperCase()) : k.c; }
    function alts(k) { return (k.alt || []).map(a => a.length === 1 && shifted ? a.toUpperCase() : a); }
    function send(token, named) {
        const m = ["ctrl", "alt", "super"].filter(x => mods[x] > 0);
        if (named && mods.shift > 0) m.push("shift");
        inject.write(JSON.stringify({ key: token, mods: m }) + "\n");
        // one-shot modifiers are used up
        const left = {};
        for (const x in mods) left[x] = mods[x] === 1 ? 0 : mods[x];
        mods = left;
    }
    function press(k) {
        if (k.mod) tapMod(k.mod);
        else if (k.fn === "caps") capsLock();
        else if (k.n) send(k.n, true);
        else send(charOf(k), false);
    }

    Process {
        id: inject
        command: ["python3", osk.shell.dir + "/scripts/osk.py"]
        running: osk.open
        stdinEnabled: true
    }

    // ---- layout: rows of keys, widths in key units (15 per row)
    //   c: character (s: with Shift)   n: named key (osk.py)   mod / fn: modifier, caps lock
    //   l: label · ic: icon · w: width · alt: held-key choices · rep: repeats while held
    function ch(c, s, alt) { return { c: c, s: s || "", alt: alt || [] }; }
    function lt(c, alt) { return { c: c, alt: alt || [] }; }
    readonly property var rows: [
        [{ n: "Esc", l: "esc", alt: ["`", "~"], w: 1 }, ch("1", "!", ["F1", "¡", "¹", "½"]), ch("2", "@", ["F2", "²"]),
         ch("3", "#", ["F3", "³", "£"]), ch("4", "$", ["F4", "€", "¢", "¥"]), ch("5", "%", ["F5", "‰"]),
         ch("6", "^", ["F6"]), ch("7", "&", ["F7"]), ch("8", "*", ["F8", "•", "×"]), ch("9", "(", ["F9"]),
         ch("0", ")", ["F10", "°"]), ch("-", "_", ["F11", "–", "—", "±"]), ch("=", "+", ["F12", "≠", "≈"]),
         { n: "BackSpace", ic: Glass.ic.backspace, w: 2, rep: true }],
        [{ n: "Tab", l: "tab", w: 1.5 }, lt("q"), lt("w"), lt("e", ["é", "è", "ê", "ë", "€"]), lt("r"), lt("t", ["þ"]),
         lt("y", ["ý", "ÿ"]), lt("u", ["ú", "ù", "û", "ü"]), lt("i", ["í", "ì", "î", "ï"]),
         lt("o", ["ó", "ò", "ô", "ö", "õ", "ø", "œ"]), lt("p", ["π", "¶"]), ch("[", "{"), ch("]", "}"),
         { c: "\\", s: "|", w: 1.5 }],
        [{ fn: "caps", ic: Glass.ic.capsLock, w: 1.75 }, lt("a", ["á", "à", "â", "ä", "ã", "å", "æ"]),
         lt("s", ["ß", "š", "§"]), lt("d", ["đ", "ð"]), lt("f"), lt("g"), lt("h"), lt("j"), lt("k"), lt("l", ["ł"]),
         ch(";", ":"), ch("'", "\"", ["‘", "’", "“", "”"]), { n: "Enter", ic: Glass.ic.enter, w: 2.25 }],
        [{ mod: "shift", ic: Glass.ic.shift, w: 2.25 }, lt("z", ["ž"]), lt("x"), lt("c", ["ç", "č", "©"]), lt("v"), lt("b"),
         lt("n", ["ñ"]), lt("m", ["µ"]), ch(",", "<", ["«"]), ch(".", ">", ["…", "»"]), ch("/", "?", ["¿", "÷"]),
         { n: "Up", ic: Glass.ic.up, alt: ["PgUp"], rep: true }, { n: "Delete", l: "del", w: 1.75, rep: true }],
        [{ mod: "ctrl", l: "ctrl", w: 1.25 }, { mod: "super", l: "super", w: 1.25 }, { mod: "alt", l: "alt", w: 1.25 },
         { n: "Space", l: "", w: 7.5, rep: true }, { n: "Left", ic: Glass.ic.left, alt: ["Home"], rep: true },
         { n: "Down", ic: Glass.ic.down, alt: ["PgDn"], rep: true }, { n: "Right", ic: Glass.ic.right, alt: ["End"], w: 1.75, rep: true }]
    ]
    // the split halves: the first 6 keys of each row on the left (Space on both sides)
    readonly property var leftRows: rows.map((r, i) => i < 4 ? r.slice(0, 6)
        : r.slice(0, 3).concat([Object.assign({}, r[3], { w: 3.75 })]))
    readonly property var rightRows: rows.map((r, i) => i < 4 ? r.slice(6)
        : [Object.assign({}, r[3], { w: 3.75 })].concat(r.slice(4)))

    // ---- size and place (screen px), saved on release
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/share/shade/osk.json"
        printErrors: false
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: store
            property string mode: "full"      // full | split
            property real w: 0                // full board width (0 = 60 % of the screen)
            property real keyH: 52            // row pitch
            property real x: -1               // full board left / top (-1 = centred above the bottom bar)
            property real y: -1
            property real halfW: 0            // split half width (0 = 30 % of the screen)
            property real lift: 16            // split halves: gap above the bottom bar
        }
    }
    readonly property alias store: store

    PanelWindow {
        id: win
        screen: osk.screen
        visible: osk.open || fade > 0
        anchors { top: true; left: true; right: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        color: "transparent"
        mask: Region {
            item: osk.open ? main : null
            Region { item: osk.open && win.split ? right : null }
        }
        WlrLayershell.namespace: "shade-osk"        // blurred via hyprland's shade-blur rule
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        property real fade: osk.open ? 1 : 0
        Behavior on fade { NumberAnimation { duration: Glass.reducedMotion ? 1 : Glass.openMs; easing.type: Easing.OutCubic } }

        readonly property var fb: WallFrame.bandsFor(win.screen)
        readonly property bool split: store.mode === "split"
        readonly property real keyH: Math.max(34, Math.min(96, store.keyH))
        readonly property real boardH: 5 * keyH + toolH + 2 * Glass.s2
        readonly property real toolH: Math.round(Math.max(26, keyH * 0.55))
        readonly property real fullW: Math.max(480, Math.min(width - 16, store.w || width * 0.6))
        readonly property real halfW: Math.max(260, Math.min(width / 2 - 24, store.halfW || width * 0.3))
        readonly property real fullX: store.x < 0 ? (width - fullW) / 2 : Math.max(0, Math.min(width - fullW, store.x))
        readonly property real fullY: store.y < 0 ? height - fb.B - boardH - Glass.s3 : Math.max(0, Math.min(height - boardH, store.y))
        readonly property real splitY: Math.max(0, height - fb.B - boardH - store.lift)
        // live geometry while dragging (written back to the store on release)
        property real dragDX: 0
        property real dragDY: 0

        OskBoard {
            id: main
            osk: osk
            rows: win.split ? osk.leftRows : osk.rows
            keyH: win.keyH
            toolH: win.toolH
            tools: win.split ? ["move", "mode"] : ["move", "mode", "resize", "close"]
            x: (win.split ? Math.max(win.fb.L, Glass.s3) : win.fullX) + (win.split ? 0 : win.dragDX)
            y: (win.split ? win.splitY : win.fullY) + win.dragDY + (1 - win.fade) * 40
            width: win.split ? win.halfW : win.fullW
            opacity: win.fade
            onMoveBy: (dx, dy) => { win.dragDX = win.split ? 0 : dx; win.dragDY = dy; }
            onMoveDone: win.commitMove()
            onResizeBy: (dx, dy) => win.resizeBy(dx, dy)
            onResizeDone: win.commitResize()
        }
        OskBoard {
            id: right
            visible: win.split
            osk: osk
            rows: osk.rightRows
            align: "right"
            keyH: win.keyH
            toolH: win.toolH
            tools: ["resize", "close"]
            resizeFromLeft: true
            x: win.width - Math.max(win.fb.R, Glass.s3) - win.halfW
            y: win.splitY + win.dragDY + (1 - win.fade) * 40
            width: win.halfW
            opacity: win.fade
            onResizeBy: (dx, dy) => win.resizeBy(-dx, dy)
            onResizeDone: win.commitResize()
        }

        function commitMove() {
            if (split) store.lift = Math.max(0, store.lift - dragDY);
            else { store.x = Math.round(fullX + dragDX); store.y = Math.round(fullY + dragDY); }
            dragDX = 0; dragDY = 0;
        }
        // drag the corner: sideways = width, up = taller keys (5 rows share the height)
        property real resizeFromW: 0
        property real resizeFromH: 0
        function resizeBy(dx, dy) {
            if (!resizeFromW) { resizeFromW = split ? halfW : fullW; resizeFromH = keyH; if (!split && store.x < 0) store.x = Math.round(fullX); if (!split && store.y < 0) store.y = Math.round(fullY); }
            if (split) store.halfW = resizeFromW + dx; else store.w = resizeFromW + dx;
            const h = Math.max(34, Math.min(96, resizeFromH - dy / 5));
            if (!split) store.y = store.y + (keyH - h) * 5;           // the bottom edge stays put
            store.keyH = h;
        }
        function commitResize() {
            if (split) store.halfW = Math.round(halfW); else store.w = Math.round(fullW);
            store.keyH = Math.round(keyH);
            resizeFromW = 0;
        }
    }
    function toggleMode() { store.mode = store.mode === "split" ? "full" : "split"; }
}
