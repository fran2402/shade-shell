import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Emoji & Phosphor icon picker (design brief 5). One window, two tabs, shared search.
//   SUPER+;        → `qs -c shade ipc call picker emoji`
//   SUPER+SHIFT+;  → `qs -c shade ipc call picker icons`
// (SUPER+. is taken by the column layout binds in hyprland.lua; ; is Windows' emoji key too)
// Keys:  type search · arrows move · Tab switch tab · Esc clear search, then close
//   Emoji:    Enter copy it and type it into the focused app (wtype) · Shift+Enter copy only · Ctrl+1–6 skin tone
//   Phosphor: Enter copy SVG · Shift+Enter copy name · Ctrl+1–6 weight
// Data: ~/.local/share/picker/{emoji,icons}.json from scripts/picker_data.py (emojibase-data,
//       @phosphor-icons/core 2.1 — MIT licence); history with counts in ~/.local/share/picker/history.json
Scope {
    id: pk
    required property var shell
    property bool open: false
    property string tab: "emoji"           // emoji | icons
    property string query: ""
    property var emoji: []
    property var icons: []
    property string iconCat: "all"
    property string weight: "regular"
    property int iconSize: 64
    property color iconColor: Glass.textPrimary
    property int selRow: 0
    property int selCol: 0
    property string status: ""
    property color statusColor: Glass.textFaint
    property bool hasWtype: false
    readonly property string emojiFontPath: Quickshell.env("HOME") + "/.local/share/shade/fonts/Noto3DEmoji.ttf"
    FontLoader { id: emojiFont; source: "file://" + pk.emojiFontPath }

    readonly property string dataDir: Quickshell.env("HOME") + "/.local/share/picker"
    readonly property int cols: tab === "emoji" ? 13 : 7
    readonly property var weights: ["thin", "light", "regular", "bold", "fill", "duotone"]
    readonly property var swatches: [Glass.textPrimary, Glass.blue, Glass.green, Glass.red, Glass.yellow, Glass.magenta, Glass.cyan, Glass.orange]
    readonly property var emojiGroups: [
        ["recent", Glass.ic.recent, "Recent"], ["smileys", Glass.ic.smiley, "Smileys & emotion"],
        ["people", Glass.ic.hand, "People & body"], ["nature", Glass.ic.dog, "Animals & nature"],
        ["food", Glass.ic.food, "Food & drink"], ["travel", Glass.ic.plane, "Travel & places"],
        ["activities", Glass.ic.ball, "Activities"], ["objects", Glass.ic.bulb, "Objects"],
        ["symbols", Glass.ic.hash, "Symbols"], ["flags", Glass.ic.flag, "Flags"]]
    readonly property var iconGroups: [
        ["all", Glass.ic.squares, "All icons"], ["system", Glass.ic.gear, "System"], ["development", Glass.ic.code, "Development"],
        ["editor", Glass.ic.pen, "Editor"], ["design", Glass.ic.brush, "Design"], ["media", Glass.ic.play, "Media"],
        ["communication", Glass.ic.chat, "Communication"], ["office", Glass.ic.briefcase, "Office"],
        ["nature", Glass.ic.leaf, "Nature & weather"], ["maps", Glass.ic.mapPin, "Maps & travel"], ["objects", Glass.ic.cube, "Objects"]]

    // ---- history (recency + frequency) and remembered skin tones ----
    FileView {
        id: histFile
        path: pk.dataDir + "/history.json"
        printErrors: false
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: hist
            property var counts: ({})      // "e:😀" / "i:planet" → uses
            property var recent: []        // newest first, max 14
            property var tones: ({})       // emoji hexcode → 0..5
        }
    }
    function use(key) {
        const c = Object.assign({}, hist.counts); c[key] = (c[key] || 0) + 1; hist.counts = c;
        hist.recent = [key].concat((hist.recent || []).filter(k => k !== key)).slice(0, 14);
    }
    function tone(e) { return (hist.tones || {})[e.h] || 0; }
    function setTone(e, t) { const x = Object.assign({}, hist.tones); x[e.h] = t; hist.tones = x; }
    function glyphOf(e) { const t = tone(e); return t && e.k ? e.k[t - 1][0] : e.e; }
    function hexOf(e) { const t = tone(e); return t && e.k ? e.k[t - 1][1] : e.h; }

    // ---- data ----
    FileView {
        id: emojiFile
        path: pk.dataDir + "/emoji.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { pk.emoji = JSON.parse(text()); } catch (e) { pk.emoji = []; } }
    }
    FileView {
        id: iconFile
        path: pk.dataDir + "/icons.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { pk.icons = JSON.parse(text()); } catch (e) { pk.icons = []; } }
    }
    // rebuild when the emoji font changes (e.g. after installing noto-fonts-emoji)
    Process { id: prep; command: ["/usr/bin/python3", pk.shell.dir + "/scripts/picker_data.py", "--if-stale", "--font", pk.emojiFontPath] }
    Process {
        id: whichWtype
        command: ["sh", "-c", "command -v wtype"]
        onExited: code => pk.hasWtype = code === 0
    }
    Component.onCompleted: { prep.running = true; whichWtype.running = true; }

    // ---- search: word prefix, then substring, then tags; ties by use count ----
    function score(q, name, words, tags, codes) {
        if (!q) return 0;
        if (name === q || codes.includes(q)) return 0;
        if (name.startsWith(q)) return 1;
        if (words.some(w => w.startsWith(q))) return 2;
        if (codes.some(c => c.startsWith(q))) return 3;
        if (name.includes(q)) return 4;
        if (tags.some(t => t.startsWith(q))) return 5;
        if (codes.some(c => c.includes(q)) || tags.some(t => t.includes(q))) return 6;
        return -1;
    }
    // within a tier: used more, emoji-style before text-style, fewer words, shorter name, list order
    function tieBreak(a, b, counts, keyOf) {
        return (counts[keyOf(b)] || 0) - (counts[keyOf(a)] || 0) || (a.v.x || 0) - (b.v.x || 0)
            || a.w - b.w || a.v.n.length - b.v.n.length || a.i - b.i;
    }
    readonly property var results: {
        const q = query.trim().toLowerCase().replace(/^:|:$/g, "");
        const counts = hist.counts || {};
        let src, keyOf;
        if (tab === "emoji") {
            src = emoji.map((e, i) => { const w = e.n.split(/[\s:,-]+/); return { v: e, i: i, w: w.length, s: q ? score(q, e.n, w, e.t, e.s) : 0 }; });
            keyOf = x => "e:" + x.v.e;
        } else {
            const pool = iconCat === "all" || q ? icons : icons.filter(x => x.c.includes(iconCat));
            src = pool.map((x, i) => { const w = x.n.split("-"); return { v: x, i: i, w: w.length, s: q ? score(q, x.n.replace(/-/g, " "), w, x.t, [x.n]) : 0 }; });
            keyOf = x => "i:" + x.v.n;
        }
        if (!q) return src.map(x => x.v);
        return src.filter(x => x.s >= 0)
                  .sort((a, b) => a.s - b.s || tieBreak(a, b, counts, keyOf))
                  .map(x => x.v);
    }
    // rows for the grid: headers + chunks of `cols`
    readonly property var rows: {
        const out = [], n = cols, r = results;
        const chunk = (list, startIdx) => { for (let i = 0; i < list.length; i += n) out.push({ items: list.slice(i, i + n), start: startIdx + i }); };
        if (tab === "emoji" && !query.trim()) {
            let i = 0;
            for (const g of emojiGroups.slice(1)) {
                const list = [];
                while (i < r.length && r[i].g === g[0]) list.push(r[i++]);
                if (!list.length) continue;
                out.push({ header: g[2], group: g[0] });
                chunk(list, i - list.length);
            }
        } else chunk(r, 0);
        return out;
    }
    function rowIsItems(i) { return i >= 0 && i < rows.length && !rows[i].header; }
    readonly property var current: rowIsItems(selRow) ? rows[selRow].items[Math.min(selCol, rows[selRow].items.length - 1)] : null
    // typed views of `current`: null unless the item really is an emoji / an icon, so bindings
    // never read icon fields off an emoji (or the reverse) while a tab switch swaps the model
    readonly property var curEmoji: current && current.e !== undefined ? current : null
    readonly property var curIcon: current && current.cp !== undefined ? current : null
    function firstItemRow(from, dir) { let i = from; while (i >= 0 && i < rows.length && !rows[i].items) i += dir; return rowIsItems(i) ? i : -1; }
    function resetSel() { selRow = Math.max(0, firstItemRow(0, 1)); selCol = 0; }
    function move(dx, dy) {
        if (!rows.length) return;
        if (dx) {
            let c = selCol + dx, r = selRow;
            if (c < 0) { const p = firstItemRow(r - 1, -1); if (p < 0) return; r = p; c = rows[r].items.length - 1; }
            else if (c >= rows[r].items.length) { const nx = firstItemRow(r + 1, 1); if (nx < 0) return; r = nx; c = 0; }
            selRow = r; selCol = c;
        } else {
            const nx = firstItemRow(selRow + dy, dy);
            if (nx >= 0) { selRow = nx; selCol = Math.min(selCol, rows[nx].items.length - 1); }
        }
    }
    function jumpTo(group) {
        if (tab === "icons") { iconCat = group; query = ""; resetSel(); grid.positionViewAtBeginning(); return; }
        if (group === "recent") { grid.positionViewAtBeginning(); return; }
        query = "";
        for (let i = 0; i < rows.length; i++) if (rows[i].group === group) {
            grid.positionViewAtIndex(i, ListView.Beginning);
            selRow = firstItemRow(i, 1); selCol = 0; return;
        }
    }
    readonly property string activeGroup: tab === "icons" ? iconCat : (current ? current.g : "smileys")

    // ---- actions ----
    function say(t, c) { status = t; statusColor = c || Glass.green; statusTimer.restart(); }
    Timer { id: statusTimer; interval: 4000; onTriggered: pk.status = "" }
    function copyText(t, label) { Quickshell.execDetached(["wl-copy", "--", t]); say("copied " + (label || t)); }
    function codepoints(hex) { return hex.split("-").map(h => "U+" + h).join(" "); }
    function html(hex) { return hex.split("-").map(h => "&#x" + h + ";").join(""); }
    function cpHex(cp) { return cp.toString(16).toUpperCase(); }
    // [regular, duotone back, duotone front] for Ph; safe while a tab switch swaps the model
    function glyphs(ic) {
        if (!ic || ic.cp === undefined) return Glass.ic.x;
        return [String.fromCodePoint(ic.cp), String.fromCodePoint(ic.d[0]), String.fromCodePoint(ic.d[1])];
    }
    function weightClass(w) { return w === "regular" ? "ph" : "ph-" + w; }
    function svgPath(ic, w) { return dataDir + "/phosphor/" + w + "/" + ic.n + (w === "regular" ? "" : "-" + w) + ".svg"; }
    function react(ic) {
        const col = Qt.colorEqual(iconColor, Glass.textPrimary) ? "" : ' color="' + iconColor.toString() + '"';
        return "<" + ic.p + " size={" + iconSize + "}" + (weight === "regular" ? "" : ' weight="' + weight + '"') + col + " />";
    }
    function typeEmoji(e) {
        const g = glyphOf(e);
        use("e:" + e.e);
        // always on the clipboard too: typing doesn't reach every app
        if (!hasWtype) { copyText(g, g + " · wtype isn't installed, so it's on the clipboard"); return; }
        Quickshell.execDetached(["wl-copy", "--", g]);
        close();
        typer.command = ["sh", "-c", 'sleep 0.15; wtype -- "$1"', "sh", g];
        typer.running = true;
    }
    Process { id: typer }
    function copySvg(ic, andClose) {
        use("i:" + ic.n);
        svgReader.andClose = andClose;
        svgReader.command = ["cat", svgPath(ic, weight)];
        svgReader.running = true;
    }
    Process {
        id: svgReader
        property bool andClose: false
        stdout: StdioCollector {
            id: svgOut
            onStreamFinished: {
                const svg = svgOut.text.trim().replace('fill="currentColor"', 'width="' + pk.iconSize + '" height="' + pk.iconSize + '" fill="' + pk.iconColor.toString() + '"');
                if (!svg.startsWith("<svg")) { pk.say("SVG not found — run scripts/picker_data.py", Glass.red); return; }
                Quickshell.execDetached(["wl-copy", "--", svg]);     // as text: pastes into editors, Inkscape and Figma alike
                pk.say("copied SVG · " + pk.weight + " · " + pk.iconSize + " px");
                if (svgReader.andClose) pk.close();
            }
        }
    }
    function enter(shift) {
        const c = current;
        if (!c) return;
        if (curEmoji) { if (shift) { use("e:" + c.e); copyText(glyphOf(c)); } else typeEmoji(c); }
        else if (curIcon) { if (shift) { use("i:" + c.n); copyText(c.n); } else copySvg(c, true); }
    }
    function pickRecent(key) {
        if (key.startsWith("e:")) { const e = emoji.find(x => x.e === key.slice(2)); if (e) typeEmoji(e); }
        else { const ic = icons.find(x => x.n === key.slice(2)); if (ic) copySvg(ic, false); }
    }

    function show(t) { tab = t; query = ""; iconCat = "all"; resetSel(); open = true; if (!prep.running) prep.running = true; }
    function close() { open = false; }
    onTabChanged: resetSel()
    onQueryChanged: resetSel()

    IpcHandler {
        target: "picker"
        function emoji(): void { if (pk.open) pk.close(); else pk.show("emoji"); }
        function icons(): void { if (pk.open) pk.close(); else pk.show("icons"); }
        function hide(): void { pk.close(); }
    }

    component CopyRow: Inner {
        id: crow
        property string label: ""
        property string value: ""
        property string copyAs: value
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        radius: Glass.rChip
        color: crArea.containsMouse ? Glass.hoverBg : Glass.rowBg
        UiReveal {}
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
            spacing: 6
            GText { Layout.preferredWidth: 58; text: crow.label; color: Glass.textMuted; font.pixelSize: Glass.fs(9); font.letterSpacing: 1.2 }
            GText { font.weight: Font.Bold; Layout.fillWidth: true; text: crow.value; color: Glass.textPrimary; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
            Ph { icon: Glass.ic.copy; size: 12; color: Glass.textFaint }
        }
        MouseArea { id: crArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: pk.copyText(crow.copyAs, crow.label.toLowerCase()) }
    }

    GlassWindow {
        id: gw
        open: pk.open
        namespace: "shade-picker"
        screen: pk.shell.focusedScreen()
        onDismissed: pk.close()
        onOpened: search.forceActiveFocus()

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ---- header: tabs + search ----
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                Layout.leftMargin: 10
                Layout.rightMargin: 12
                spacing: 6
                Repeater {
                    model: [["emoji", "Emoji", Glass.ic.smiley, Pal.primary], ["icons", "Phosphor", Glass.ic.shapes, Pal.primary]]
                    Rectangle {
                        required property var modelData
                        readonly property bool on: pk.tab === modelData[0]
                        width: tabRow.implicitWidth + 20; height: 32; radius: 3
                        color: on ? Glass.selBg : "transparent"
                        border.width: 0
                        Row {
                            id: tabRow
                            anchors.centerIn: parent
                            spacing: 8
                            Ph { icon: parent.parent.modelData[2]; weight: "duotone"; size: 16; color: parent.parent.modelData[3]; anchors.verticalCenter: parent.verticalCenter }
                            GText { font.weight: Font.Bold; text: parent.parent.modelData[1]; color: parent.parent.on ? Glass.textPrimary : Glass.textMuted; font.pixelSize: Glass.fs(12) }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { pk.tab = parent.modelData[0]; search.forceActiveFocus(); } }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    Layout.leftMargin: 4
                    radius: 4
                    color: Glass.well
                    border.width: 1
                    border.color: Glass.ctrl
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                        spacing: 10
                        Ph { icon: Glass.ic.search; size: 16; color: Glass.textMuted }
                        TextInput {
                            id: search
                            Layout.fillWidth: true
                            color: Glass.textPrimary; font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody; font.pixelSize: Glass.fs(13)
                            text: pk.query
                            onTextChanged: pk.query = text
                            GText { font.weight: Font.DemiBold; visible: !search.text; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: Glass.fs(13); color: Glass.textFaint
                                    text: pk.tab === "emoji" ? "search emoji · :sparkles:" : "search icons" }
                            Keys.onTabPressed: pk.tab = pk.tab === "emoji" ? "icons" : "emoji"
                            Keys.onBacktabPressed: pk.tab = pk.tab === "emoji" ? "icons" : "emoji"
                            Keys.onPressed: event => {
                                const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
                                if (event.key === Qt.Key_Escape) { if (search.text) search.text = ""; else pk.close(); }
                                else if (event.key === Qt.Key_Left) pk.move(-1, 0);
                                else if (event.key === Qt.Key_Right) pk.move(1, 0);
                                else if (event.key === Qt.Key_Up) pk.move(0, -1);
                                else if (event.key === Qt.Key_Down) pk.move(0, 1);
                                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) pk.enter(shift);
                                else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
                                    const n = event.key - Qt.Key_1;
                                    if (pk.tab === "icons") pk.weight = pk.weights[n];
                                    else if (pk.curEmoji && pk.curEmoji.k) pk.setTone(pk.curEmoji, n);
                                }
                                else return;
                                event.accepted = true;
                            }
                        }
                        GText { font.weight: Font.DemiBold; Layout.maximumWidth: 300; elide: Text.ElideRight; font.pixelSize: Glass.fs(11)
                                text: pk.status || pk.results.length + " of " + (pk.tab === "emoji" ? pk.emoji.length : pk.icons.length)
                                color: pk.status ? pk.statusColor : Glass.textFaint }
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // ---- rail ----
                Column {
                    Layout.preferredWidth: 44
                    Layout.fillHeight: true
                    topPadding: 6
                    spacing: 2
                    Repeater {
                        model: pk.tab === "emoji" ? pk.emojiGroups : pk.iconGroups
                        Rectangle {
                            required property var modelData
                            readonly property bool on: pk.activeGroup === modelData[0]
                            x: 6; width: 32; height: 32; radius: Glass.rControl
                            color: on ? Glass.selBg : railArea.containsMouse ? Glass.hoverBg : "transparent"
                            UiReveal {}
                            Ph { anchors.centerIn: parent; icon: parent.modelData[1]; weight: "duotone"; size: 16
                                 color: parent.on ? Pal.primary : Glass.textMuted }
                            MouseArea { id: railArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { pk.jumpTo(parent.modelData[0]); search.forceActiveFocus(); }
                                        onEntered: pk.say(parent.modelData[2], Glass.textFaint) }
                        }
                    }
                }
                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

                // ---- grid ----
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 6
                    Layout.topMargin: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        GText { text: "RECENT"; color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.6; Layout.rightMargin: 8 }
                        Repeater {
                            model: hist.recent || []
                            Rectangle {
                                required property string modelData
                                readonly property var ic: modelData.startsWith("i:") ? pk.icons.find(x => x.n === modelData.slice(2)) : null
                                width: 24; height: 24; radius: Glass.rChip
                                color: recArea.containsMouse ? Glass.hoverBg : Glass.rowBg
                                UiReveal {}
                                GText { visible: !parent.ic; anchors.centerIn: parent; text: parent.modelData.slice(2); font.family: emojiFont.name; font.pixelSize: Glass.fs(15) }
                                Ph { visible: !!parent.ic; anchors.centerIn: parent; size: 15; color: Glass.textPrimary; weight: "duotone"
                                     icon: parent.ic ? pk.glyphs(parent.ic) : Glass.ic.x }
                                MouseArea { id: recArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pk.pickRecent(parent.modelData) }
                            }
                        }
                        GText { font.weight: Font.DemiBold; visible: !(hist.recent || []).length; text: "nothing yet"; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
                        Item { Layout.fillWidth: true }
                    }

                    ListView {
                        id: grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: pk.rows
                        cacheBuffer: 400
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: true
                        readonly property real cell: width / pk.cols
                        currentIndex: pk.selRow
                        highlightMoveDuration: 0
                        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                        delegate: Item {
                            id: rowItem
                            required property var modelData
                            required property int index
                            width: grid.width
                            height: modelData.header ? 26 : (pk.tab === "emoji" ? 42 : 74)
                            GText {
                                visible: !!rowItem.modelData.header
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                                text: rowItem.modelData.header ? rowItem.modelData.header.toUpperCase() : ""
                                color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.6
                            }
                            Row {
                                visible: !rowItem.modelData.header
                                Repeater {
                                    model: rowItem.modelData.items || []
                                    Item {
                                        id: cellItem
                                        required property var modelData
                                        required property int index
                                        readonly property bool on: rowItem.index === pk.selRow && index === pk.selCol
                                        width: grid.cell
                                        height: rowItem.height
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: pk.tab === "emoji" ? 38 : grid.cell - 4
                                            height: pk.tab === "emoji" ? 38 : 70
                                            radius: Glass.rControl
                                            color: cellItem.on ? Glass.selBg : cellArea.containsMouse ? Glass.hoverBg : "transparent"
                                            border.width: cellItem.on ? 1 : 0
                                            border.color: "transparent"
                                            UiReveal { area: cellItem }
                                        }
                                        GText {
                                            visible: pk.tab === "emoji"
                                            anchors.centerIn: parent
                                            text: pk.tab === "emoji" ? pk.glyphOf(cellItem.modelData) : ""
                                            font.family: emojiFont.name
                                            font.pixelSize: Glass.fs(22)
                                            renderType: Text.QtRendering
                                        }
                                        Column {
                                            visible: pk.tab === "icons"
                                            anchors.centerIn: parent
                                            spacing: 5
                                            Ph {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                size: 24
                                                weight: pk.weight; exact: true
                                                color: cellItem.on ? Glass.textPrimary : Glass.textBody
                                                icon: pk.tab === "icons" ? pk.glyphs(cellItem.modelData) : Glass.ic.x
                                            }
                                            GText { font.weight: Font.DemiBold;
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: grid.cell - 10
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                                text: pk.tab === "icons" ? cellItem.modelData.n : ""
                                                color: Glass.textFaint
                                                font.pixelSize: Glass.fs(9)
                                            }
                                        }
                                        MouseArea {
                                            id: cellArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { pk.selRow = rowItem.index; pk.selCol = cellItem.index; search.forceActiveFocus(); }
                                            onDoubleClicked: pk.enter(false)
                                        }
                                    }
                                }
                            }
                        }
                        GText { font.weight: Font.DemiBold; anchors.centerIn: parent; visible: !pk.results.length; color: Glass.textFaint
                                text: (pk.tab === "emoji" ? pk.emoji : pk.icons).length ? "nothing matches “" + pk.query + "”" : "building the dataset… (scripts/picker_data.py)" }
                    }
                }
                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

                // ---- detail ----
                ColumnLayout {
                    Layout.preferredWidth: 232
                    Layout.maximumWidth: 232
                    Layout.fillHeight: true
                    Layout.margins: 12
                    spacing: 6
                    readonly property var c: pk.current

                    // emoji
                    Inner {
                        visible: !!pk.curEmoji
                        Layout.fillWidth: true; Layout.preferredHeight: 92
                        // centred on the glyph's drawn bounds: the bitmaps are taller than the font's ascent,
                        // so centring the text box would draw them high
                        FontMetrics { id: bigEmoji; font.family: emojiFont.name; font.pixelSize: Glass.fs(60) }
                        GText {
                            id: bigGlyph
                            readonly property rect ink: bigEmoji.tightBoundingRect(text)
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: width / 2 - (ink.x + ink.width / 2)
                            anchors.verticalCenterOffset: height / 2 - (bigEmoji.ascent + ink.y + ink.height / 2)
                            text: pk.curEmoji ? pk.glyphOf(pk.curEmoji) : ""
                            font.family: emojiFont.name; font.pixelSize: Glass.fs(60); renderType: Text.QtRendering
                        }
                    }
                    // icon preview on a checkerboard at the chosen size and colour
                    Item {
                        visible: !!pk.curIcon
                        Layout.fillWidth: true; Layout.preferredHeight: 92
                        clip: true
                        UiChecker { anchors.fill: parent; cell: 10; dark: Glass.base; light: Glass.inner; layer.enabled: true; opacity: 0.6 }
                        Ph { anchors.centerIn: parent; size: Math.min(pk.iconSize, 84); weight: pk.weight; exact: true; color: pk.iconColor
                             icon: pk.glyphs(pk.curIcon) }
                    }
                    GText { font.weight: Font.Bold; visible: !!parent.c; text: parent.c ? parent.c.n : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(13); Layout.fillWidth: true; elide: Text.ElideRight }
                    GText { font.weight: Font.DemiBold;
                        visible: !!parent.c
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: Glass.textFaint; font.pixelSize: Glass.fs(11)
                        text: pk.curEmoji ? (pk.emojiGroups.find(g => g[0] === pk.curEmoji.g) || ["", "", ""])[2].toLowerCase()
                                            + (pk.curEmoji.s.length ? " · :" + pk.curEmoji.s[0] + ":" : "")
                            : pk.curIcon ? (pk.curIcon.c.join(" · ") || "uncategorised") + " · weight " + pk.weight : ""
                    }
                    // skin tones (default + 5), remembered per emoji
                    Row {
                        visible: !!pk.curEmoji && !!pk.curEmoji.k
                        spacing: 2
                        Repeater {
                            model: 6
                            Rectangle {
                                required property int index
                                readonly property var e: pk.curEmoji
                                width: 34; height: 30; radius: Glass.rChip
                                color: e && pk.tone(e) === index ? Glass.selBg : "transparent"
                                border.width: 0
                                GText { anchors.centerIn: parent; font.family: emojiFont.name; font.pixelSize: Glass.fs(17); renderType: Text.QtRendering
                                        text: parent.e && parent.e.k ? (parent.index ? parent.e.k[parent.index - 1][0] : parent.e.e) : "" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pk.setTone(parent.e, parent.index) }
                            }
                        }
                    }
                    Flow {
                        visible: !!parent.c
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: parent.parent.c && parent.parent.c.t ? parent.parent.c.t.slice(0, 5) : []
                            Rectangle {
                                required property string modelData
                                width: chip.implicitWidth + 12; height: 20; radius: Glass.rChip
                                color: Glass.inner
                                GText { id: chip; anchors.centerIn: parent; text: parent.modelData; color: Glass.textBody; font.pixelSize: Glass.fs(10) }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: search.text = parent.modelData }
                            }
                        }
                    }

                    // icon controls: weight, size, colour
                    RowLayout {
                        visible: !!pk.curIcon
                        Layout.fillWidth: true
                        spacing: 2
                        Repeater {
                            model: pk.weights
                            Rectangle {
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true; Layout.preferredHeight: 40; radius: Glass.rChip
                                color: pk.weight === modelData ? Glass.selBg : wtArea.containsMouse ? Glass.hoverBg : "transparent"
                                border.width: 0
                                UiReveal {}
                                Column {
                                    anchors.centerIn: parent; spacing: 2
                                    Ph { anchors.horizontalCenter: parent.horizontalCenter; size: 17; weight: parent.parent.modelData; exact: true; color: Glass.textPrimary
                                         icon: pk.glyphs(pk.curIcon) }
                                    GText { font.weight: Font.DemiBold; anchors.horizontalCenter: parent.horizontalCenter; text: parent.parent.modelData; font.pixelSize: Glass.fs(8); color: Glass.textFaint }
                                }
                                MouseArea { id: wtArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pk.weight = parent.modelData }
                            }
                        }
                    }
                    RowLayout {
                        visible: !!pk.curIcon
                        Layout.fillWidth: true
                        spacing: 8
                        GText { text: "SIZE"; color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.6 }
                        Item {
                            Layout.fillWidth: true; Layout.preferredHeight: 20
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Glass.ctrl
                                        Rectangle { width: Math.max(6, (parent.width - 16) * (pk.iconSize - 12) / 116 + 8); height: 6; radius: 3; color: Pal.primary } }
                            Rectangle { x: (parent.width - width) * (pk.iconSize - 12) / 116; anchors.verticalCenter: parent.verticalCenter
                                        width: 16; height: 16; radius: 8; color: Glass.textPrimary }
                            MouseArea {
                                anchors.fill: parent
                                function set(x) { pk.iconSize = 12 + Math.round(Math.max(0, Math.min(1, x / width)) * 116 / 4) * 4; }
                                onPressed: m => set(m.x)
                                onPositionChanged: m => { if (pressed) set(m.x); }
                            }
                        }
                        GText { font.weight: Font.Bold; Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight; text: pk.iconSize + " px"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
                    }
                    Row {
                        visible: !!pk.curIcon
                        spacing: 6
                        Repeater {
                            model: pk.swatches
                            Rectangle {
                                required property color modelData
                                width: 22; height: 22; radius: 11; color: "transparent"
                                border.width: Qt.colorEqual(pk.iconColor, modelData) ? 2 : 0; border.color: Glass.textPrimary
                                Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: parent.modelData }
                                MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: pk.iconColor = parent.modelData }
                            }
                        }
                    }

                    GLabel { visible: !!parent.c; Layout.fillWidth: true; Layout.topMargin: 2; icon: Glass.ic.copy; tint: Pal.primary; text: "Copy" }
                    ColumnLayout {
                        visible: !!pk.curEmoji
                        Layout.fillWidth: true
                        spacing: 3
                        readonly property var e: pk.curEmoji
                        CopyRow { label: "EMOJI"; value: parent.e ? pk.glyphOf(parent.e) : "" }
                        CopyRow { label: "SHORTCODE"; value: parent.e && parent.e.s.length ? ":" + parent.e.s[0] + ":" : "—" }
                        CopyRow { label: "UNICODE"; value: parent.e ? pk.codepoints(pk.hexOf(parent.e)) : "" }
                        CopyRow { label: "HTML"; value: parent.e ? pk.html(pk.hexOf(parent.e)) : "" }
                    }
                    ColumnLayout {
                        visible: !!pk.curIcon
                        Layout.fillWidth: true
                        spacing: 3
                        readonly property var ic: pk.curIcon
                        CopyRow { label: "NAME"; value: parent.ic ? parent.ic.n : "" }
                        Inner {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: Glass.rChip
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 6
                                GText { Layout.preferredWidth: 58; text: "SVG"; color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.4 }
                                GText { font.weight: Font.Bold; Layout.fillWidth: true; text: "<svg " + pk.weight + " " + pk.iconSize + "px>"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
                                Ph { icon: Glass.ic.copy; size: 12; color: Glass.textFaint }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (pk.curIcon) pk.copySvg(pk.curIcon, false) }
                        }
                        CopyRow { label: "REACT"; value: parent.ic ? pk.react(parent.ic) : "" }
                        CopyRow { label: "WEB"; value: parent.ic ? '<i class="' + pk.weightClass(pk.weight) + " ph-" + parent.ic.n + '"></i>' : "" }
                        CopyRow {
                            label: "GLYPH"
                            readonly property int cp: parent.ic ? (pk.weight === "duotone" ? parent.ic.d[1] : parent.ic.cp) : 0
                            value: parent.ic ? "U+" + pk.cpHex(cp) + " · \\u{" + cp.toString(16) + "}" : ""
                            copyAs: parent.ic ? "\\u{" + cp.toString(16) + "}" : ""
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

        }
    }
}
