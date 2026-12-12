import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "colorlib.js" as C

// Color picker (design brief 1): pick from the screen or by hand, read every format,
// test contrast and color vision, generate palettes from the one color.
//   SUPER+SHIFT+C → `qs -c shade ipc call colorpicker pick`   (hyprpicker first, Esc = manual;
//                   a click copies the picked HEX too)
//   SUPER+ALT+C   → `qs -c shade ipc call colorpicker manual` (last color)
// Keys: Space pick · Ctrl+C copy HEX · 1–5 copy RGB / RGB % / HSV / CMYK / OKLAB · Ctrl+S save ·
//       Ctrl+Z previous · arrows S/V ±1 % (Shift 10 %) · PgUp/PgDn hue · Ctrl+L hex · Ctrl+V paste · Esc
// Saved picks: ~/.local/share/colorpicker/saved.json (also remembers the last color).
// choose(label, start, fn): open it for another widget (a sticky note's custom colour); "use"
// (or Enter) hands fn the HEX and closes; closing otherwise drops the request.
Scope {
    id: cp
    required property var shell
    property bool open: false

    // ---- state ----
    property var col: ({ r: 0x61 / 255, g: 0xaf / 255, b: 0xef / 255, a: 1 })
    property var prev: ({ r: 0xc6 / 255, g: 0x78 / 255, b: 0xdd / 255, a: 1 })
    property real hsvH: 207
    property real hsvS: 0.59
    property real hsvV: 0.94
    property real okL: 0.73
    property real okC: 0.121
    property real okH: 245.3
    property bool clipped: false
    property string status: ""
    property color statusColor: Glass.textFaint
    property int copiedRow: -1
    // the format rows shown (RGB, RGB %, HSV, CMYK, OKLAB); 1–5 copy them
    readonly property var shownFmt: [1, 2, 3, 6, 7]
    property string copiedSeg: ""

    readonly property string dataDir: Quickshell.env("HOME") + "/.local/share/colorpicker"
    readonly property var fmt: C.formats(col)
    readonly property var pal: C.palettes(col)
    readonly property var vision: C.visionRows(col)
    readonly property var names: C.nearestNames(col, 3)
    readonly property var lch: C.oklch(col)
    readonly property real dPrev: C.deltaE(prev, col)

    function q(c) { return Qt.rgba(c.r, c.g, c.b, c.a === undefined ? 1 : c.a); }
    function opaque(c) { return { r: c.r, g: c.g, b: c.b, a: 1 }; }

    function syncHsv(c) {
        const v = C.rgbToHsv(c);
        if (v.s > 0.001 && v.v > 0.001) hsvH = v.h;
        if (v.v > 0.001) hsvS = v.s;
        hsvV = v.v;
    }
    function syncOk(c) {
        const o = C.oklch(c);
        okL = o.L; okC = o.C;
        if (o.C > 0.002) okH = o.h;
    }
    function setRgb(c) {
        col = { r: C.c01(c.r), g: C.c01(c.g), b: C.c01(c.b), a: c.a === undefined ? col.a : C.c01(c.a) };
        clipped = false;
        syncHsv(col); syncOk(col);
        saveLater.restart();
    }
    function setHsv(h, s, v) {
        hsvH = C.mod(h, 360); hsvS = C.c01(s); hsvV = C.c01(v);
        col = C.hsvToRgb(hsvH, hsvS, hsvV, col.a);
        clipped = false;
        syncOk(col);
        saveLater.restart();
    }
    function setOklch(L, Ch, h) {
        okL = C.c01(L); okC = Math.max(0, Math.min(0.37, Ch)); okH = C.mod(h, 360);
        clipped = !C.inGamut(okL, okC, okH);
        col = C.oklchToRgb(okL, okC, okH, col.a);
        syncHsv(col);
        saveLater.restart();
    }
    function setAlpha(a) { col = Object.assign({}, col, { a: C.c01(a) }); saveLater.restart(); }
    // "previous" moves only when a pick or a drag starts
    function begin() { prev = col; }
    function load(c) { if (!c) return; begin(); setRgb(c); }
    function restorePrev() { const p = prev; prev = col; setRgb(p); say("restored previous " + C.hex(p, true)); }

    function say(t, color) { status = t; statusColor = color || Glass.textFaint; statusClear.restart(); }
    function copy(text, row, seg) {
        Quickshell.execDetached(["wl-copy", "--", text]);
        copiedRow = row === undefined ? -1 : row;
        copiedSeg = seg || text;
        copiedClear.restart();
        say("copied " + text, Glass.green);
    }
    function copyRow(i) { if (i >= 0 && i < fmt.length) copy(fmt[i][1][0], i, fmt[i][1][0]); }
    function copyShown(n) { if (n >= 0 && n < shownFmt.length) copyRow(shownFmt[n]); }
    function savePick() {
        const h = C.hex(col, true);
        const list = [h].concat((store.saved || []).filter(x => x !== h)).slice(0, 10);
        store.saved = list;
        say("saved " + h + " · " + list.length + " / 10", Glass.green);
    }
    function pasteText(t) {
        const c = C.parse(t);
        if (c) { load(c); say("pasted " + t.trim()); }
        else say("can't read “" + t.trim().slice(0, 40) + "” as a color", Glass.red);
    }

    // ---- open / close / pick ----
    function show() {
        open = true;
        statusClear.stop();
        if (!status) say(cp.clipped ? "clipped to sRGB" : "");
    }
    function close() { open = false; chooser = null; }

    // ---- choosing for another widget ----
    property var chooser: null                          // { label, fn } while a widget waits for a color
    function choose(label, start, fn) {
        chooser = { label: label, fn: fn };
        const c = start ? C.fromHex(String(start)) : null;
        if (c) load(c);
        say("");
        show();
    }
    function useChosen() {
        if (!chooser) return;
        const fn = chooser.fn, h = C.hex(col);
        close();
        fn(h);
    }
    function pick() {                                   // hide, run hyprpicker, come back
        if (picker.running) return;
        const wasOpen = open;
        open = false;
        // let Hyprland fade the window out first; when launched from a bar click, let that click finish
        pickDelay.interval = wasOpen ? 350 : 250;
        pickDelay.restart();
    }
    Timer { id: pickDelay; onTriggered: picker.running = true }
    Process {
        id: picker
        // no -q: in quiet mode hyprpicker also drops the color it prints
        command: ["hyprpicker", "-f", "hex", "-b", "-r"]
        stdout: StdioCollector {
            id: pickOut
            onStreamFinished: {
                const m = pickOut.text.match(/#[0-9a-fA-F]{6}\b/) || pickOut.text.match(/\b[0-9a-fA-F]{6}\b/);
                if (m) { cp.load(C.fromHex(m[0])); cp.copy(C.hex(cp.col)); cp.say("picked and copied " + C.hex(cp.col), Glass.green); }
                else cp.say("manual picking · Space picks from the screen");
                cp.show();
            }
        }
    }
    Process {
        id: paster
        command: ["wl-paste", "-n", "-t", "text"]
        stdout: StdioCollector { id: pasteOut; onStreamFinished: cp.pasteText(pasteOut.text) }
    }
    Timer { id: statusClear; interval: 4000; onTriggered: cp.status = cp.clipped ? "clipped to sRGB" : "" }
    Timer { id: copiedClear; interval: 1200; onTriggered: { cp.copiedRow = -1; cp.copiedSeg = ""; } }
    Timer { id: saveLater; interval: 600; onTriggered: store.last = C.hex(cp.col, true) }

    FileView {
        id: storeFile
        path: cp.dataDir + "/saved.json"
        printErrors: false
        blockLoading: true
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: store
            property var saved: []
            property string last: "#61AFEF"
        }
    }
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", cp.dataDir]);
        const c = C.fromHex(store.last);
        if (c) { setRgb(c); prev = col; }
    }

    IpcHandler {
        target: "colorpicker"
        function pick(): void { if (cp.open) cp.close(); else cp.pick(); }
        function manual(): void { if (cp.open) cp.close(); else { cp.say(""); cp.show(); } }
        function toggle(): void { if (cp.open) cp.close(); else cp.show(); }
        function hide(): void { cp.close(); }
        function set(color: string): void { cp.pasteText(color); cp.show(); }
    }

    // ---- small building blocks ----
    // horizontal track drawn from a list of colors (the slider's own sweep)
    component Sweep: Canvas {
        property var stops: []
        onStopsChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const g = getContext("2d");
            g.clearRect(0, 0, width, height);
            if (!stops.length) return;
            const gr = g.createLinearGradient(0, 0, width, 0);
            for (let i = 0; i < stops.length; i++) gr.addColorStop(i / (stops.length - 1), stops[i]);
            g.fillStyle = gr;
            g.fillRect(0, 0, width, height);
        }
    }
    component Slider: ColumnLayout {
        id: sl
        property string label: ""
        property string valueText: ""
        property real value: 0               // 0..1
        property var stops: []
        property bool checker: false
        signal moved(real v)
        signal started()
        spacing: 2
        RowLayout {
            Layout.fillWidth: true
            GText { text: sl.label.toUpperCase(); color: Glass.textMuted; font.pixelSize: Glass.fs(10); font.letterSpacing: 1.6 }
            Item { Layout.fillWidth: true }
            GText { font.weight: Font.Bold; text: sl.valueText; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
        }
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 18
            Item {
                id: trackBox
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 10
                UiChecker { anchors.fill: parent; visible: sl.checker; cell: 5 }
                Sweep { anchors.fill: parent; stops: sl.stops }
            }
            Rectangle {
                x: Math.round(sl.value * (parent.width - width))
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16; radius: 8
                color: "transparent"
                border.width: 3
                border.color: "white"
                Rectangle { anchors.fill: parent; anchors.margins: -1; radius: 9; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.35) }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                function at(x) { return C.c01((x - 4) / (width - 8)); }
                onPressed: m => { sl.started(); sl.moved(at(m.x)); }
                onPositionChanged: m => { if (pressed) sl.moved(at(m.x)); }
            }
        }
    }
    // a strip of joined swatches; click loads one
    component Strip: Row {
        id: st
        property var items: []               // [{c, note?}]
        property int h: 28
        property bool gaps: false
        property bool showNotes: false
        spacing: gaps ? 3 : 0
        Repeater {
            model: st.items
            Column {
                id: cell
                required property var modelData
                required property int index
                width: (st.width - st.spacing * (st.items.length - 1)) / st.items.length
                spacing: 3
                Item {
                    width: parent.width
                    height: st.h
                    readonly property bool first: cell.index === 0
                    readonly property bool last: cell.index === st.items.length - 1
                    Rectangle {
                        anchors.fill: parent
                        radius: st.gaps || parent.first || parent.last ? 4 : 0
                        color: cp.q(cell.modelData.c)
                    }
                    Rectangle {
                        visible: !st.gaps && (parent.first || parent.last) && st.items.length > 1
                        x: parent.first ? parent.width / 2 : 0
                        width: parent.width / 2; height: parent.height
                        color: cp.q(cell.modelData.c)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: "transparent"
                        border.width: 1
                        border.color: Glass.textPrimary
                        visible: swArea.containsMouse
                    }
                    MouseArea {
                        id: swArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: cp.say(C.hex(cell.modelData.c) + " · click to load")
                        onClicked: cp.load(cell.modelData.c)
                    }
                }
                GText { font.weight: Font.DemiBold;
                    visible: st.showNotes
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.modelData.note === undefined ? "" : String(cell.modelData.note)
                    color: Glass.textFaint
                    font.pixelSize: Glass.fs(9)
                }
            }
        }
    }
    component SubLabel: RowLayout {
        property string title: ""
        property string note: ""
        spacing: 6
        GText { font.weight: Font.Bold; text: parent.title; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
        GText { font.weight: Font.DemiBold; text: parent.note ? "· " + parent.note : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    }
    component Sep: Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.line }


    // ---- window: OKLCH picker | formats + palettes | contrast + vision (clipboard-sized) ----
    component Stat: RowLayout {
        property string k: ""
        property string v: ""
        Layout.fillWidth: true
        spacing: 6
        GText { text: parent.k; color: Glass.textMuted; font.pixelSize: Glass.fs(10) }
        Item { Layout.fillWidth: true }
        GText { font.weight: Font.Bold; text: parent.v; color: Glass.textPrimary; font.pixelSize: Glass.fs(10); elide: Text.ElideLeft; Layout.maximumWidth: 170 }
    }

    GlassWindow {
        id: gw
        open: cp.open
        namespace: "shade-colorpicker"
        screen: cp.shell.focusedScreen()
        onDismissed: cp.close()
        onOpened: keys.forceActiveFocus()

        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
                const st = shift ? 0.1 : 0.01;
                if (!event.isAutoRepeat && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_PageUp, Qt.Key_PageDown].includes(event.key)) cp.begin();
                switch (event.key) {
                case Qt.Key_Escape: cp.close(); break;
                case Qt.Key_Return: case Qt.Key_Enter: if (!cp.chooser) return; cp.useChosen(); break;
                case Qt.Key_Space: cp.pick(); break;
                // arrows move on the saturation / value square, PgUp/PgDn turn the hue
                case Qt.Key_Left: cp.setHsv(cp.hsvH, cp.hsvS - st, cp.hsvV); break;
                case Qt.Key_Right: cp.setHsv(cp.hsvH, cp.hsvS + st, cp.hsvV); break;
                case Qt.Key_Up: cp.setHsv(cp.hsvH, cp.hsvS, cp.hsvV + st); break;
                case Qt.Key_Down: cp.setHsv(cp.hsvH, cp.hsvS, cp.hsvV - st); break;
                case Qt.Key_PageUp: cp.setHsv(cp.hsvH + (shift ? 10 : 1), cp.hsvS, cp.hsvV); break;
                case Qt.Key_PageDown: cp.setHsv(cp.hsvH - (shift ? 10 : 1), cp.hsvS, cp.hsvV); break;
                case Qt.Key_C: if (!ctrl) return; cp.copyRow(0); break;
                case Qt.Key_S: if (!ctrl) return; cp.savePick(); break;
                case Qt.Key_Z: if (!ctrl) return; cp.restorePrev(); break;
                case Qt.Key_V: if (!ctrl) return; paster.running = true; break;
                case Qt.Key_L: if (!ctrl) return; hexField.forceActiveFocus(); hexField.selectAll(); break;
                default:
                    if (!ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_5) { cp.copyShown(event.key - Qt.Key_1); break; }
                    return;
                }
                event.accepted = true;
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 14

            // ================= LEFT: RGB (HSV) square + hue, hex, statistics =================
            ColumnLayout {
                Layout.preferredWidth: 250
                Layout.maximumWidth: 250
                Layout.fillHeight: true
                spacing: 7

                // saturation / value square
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 180
                    Rectangle {
                        id: sv
                        anchors.fill: parent
                        radius: Glass.rControl
                        color: Qt.hsva(cp.hsvH / 360, 1, 1, 1)
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "white" }
                                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
                                GradientStop { position: 1; color: "black" }
                            }
                        }
                    }
                    Rectangle {
                        x: cp.hsvS * sv.width - 9
                        y: (1 - cp.hsvV) * sv.height - 9
                        width: 18; height: 18; radius: 9
                        color: cp.q(cp.opaque(cp.col))
                        border.width: 3
                        border.color: "white"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.CrossCursor
                        function apply(m) { cp.setHsv(cp.hsvH, C.c01(m.x / width), 1 - C.c01(m.y / height)); }
                        onPressed: m => { cp.begin(); apply(m); }
                        onPositionChanged: m => { if (pressed) apply(m); }
                    }
                }
                Slider {
                    Layout.fillWidth: true
                    label: "Hue"; valueText: Math.round(cp.hsvH) + "°"
                    value: cp.hsvH / 360
                    stops: ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff", "#ff0000"]
                    onStarted: cp.begin()
                    onMoved: v => cp.setHsv(v * 360, cp.hsvS, cp.hsvV)
                }
                Slider {
                    Layout.fillWidth: true
                    label: "Alpha"; valueText: Math.round(cp.col.a * 100) + " %"
                    value: cp.col.a
                    checker: true
                    stops: [Qt.rgba(cp.col.r, cp.col.g, cp.col.b, 0), cp.q(cp.opaque(cp.col))]
                    onStarted: cp.begin()
                    onMoved: v => cp.setAlpha(v)
                }

                // screen pick · hex · previous | current
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                        radius: Glass.rControl
                        color: scrArea.containsMouse ? Qt.lighter(Glass.blue, 1.08) : Glass.blue
                        Ph { anchors.centerIn: parent; icon: Glass.ic.eyedropper; weight: "fill"; size: 15; color: Glass.ink }
                        MouseArea { id: scrArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: cp.say("pick from the screen · space"); onClicked: cp.pick() }
                    }
                    Inner {
                        Layout.preferredWidth: 100; Layout.preferredHeight: 32
                        border.width: hexField.activeFocus ? 1 : 0
                        border.color: Glass.border
                        TextInput {
                            id: hexField
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            verticalAlignment: TextInput.AlignVCenter
                            color: Glass.textPrimary
                            font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                            font.pixelSize: Glass.fs(13)
                            selectionColor: Glass.soft(Glass.blue, 0.4)
                            selectByMouse: true
                            text: C.hex(cp.col, true)
                            onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => C.hex(cp.col, true))
                            function apply() {
                                const c = C.parse(text);
                                if (c) { cp.load(c); keys.forceActiveFocus(); }
                                else cp.say("hex needs 3, 6 or 8 digits", Glass.red);
                            }
                            Keys.onReturnPressed: apply()
                            Keys.onEnterPressed: apply()
                            Keys.onEscapePressed: keys.forceActiveFocus()
                        }
                    }
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        UiChecker { anchors.fill: parent; cell: 6; opacity: 0.6 }
                        Row {
                            anchors.fill: parent
                            Rectangle {
                                width: parent.width / 2; height: parent.height
                                color: cp.q(cp.prev)
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                            onEntered: cp.say("previous " + C.hex(cp.prev, true) + " · click or ctrl z restores")
                                            onClicked: cp.restorePrev() }
                            }
                            Rectangle { width: parent.width / 2; height: parent.height; color: cp.q(cp.col) }
                        }
                    }
                }
                GText {
                    Layout.fillWidth: true
                    text: cp.status || (cp.clipped ? "clipped to sRGB" : " ")
                    color: cp.status ? cp.statusColor : Glass.yellow
                    font.pixelSize: Glass.fs(10)
                    elide: Text.ElideRight
                }
                // statistics
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    readonly property real mc: C.maxChroma(cp.lch.L, cp.lch.h)
                    Stat { k: "name"; v: C.autoName(cp.col) + " · " + C.feel(cp.col) }
                    Stat { k: "nearest"; v: cp.names[0].name + " · ΔE " + C.fx(cp.names[0].d, 3) }
                    Stat { k: "luminance Y"; v: C.fx(C.luminance(cp.col), 4) }
                    Stat { k: "L* (CIELAB)"; v: C.fx(C.xyzToLab(C.rgbToXyz(cp.col)).L, 1) }
                    Stat { k: "sRGB chroma"; v: C.fx(cp.lch.C, 3) + " / " + C.fx(parent.mc, 3) + " (" + Math.round(100 * cp.lch.C / Math.max(parent.mc, 1e-4)) + "%)" }
                    Stat { k: "web-safe"; v: C.webSafe(cp.col) ? "yes" : "no" }
                    Stat { k: "vs previous"; v: "ΔE " + C.fx(cp.dPrev, 3) + " · " + C.deltaWords(cp.dPrev) }
                }
                // saved picks (Ctrl+S): up to 10, click loads, right-click removes
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 4
                    GText { text: "SAVED"; color: Glass.textMuted; font.pixelSize: Glass.fs(9); font.letterSpacing: 1.4 }
                    GText { font.weight: Font.DemiBold; text: (store.saved || []).length + " / 10"; color: Glass.textFaint; font.pixelSize: Glass.fs(9) }
                    Item { Layout.fillWidth: true }
                    Item {
                        implicitWidth: saveRow.implicitWidth; implicitHeight: 16
                        Row {
                            id: saveRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Ph { icon: Glass.ic.plus; size: 11; color: Glass.textMuted; anchors.verticalCenter: parent.verticalCenter }
                            GText { text: "save"; color: Glass.textMuted; font.pixelSize: Glass.fs(10) }
                        }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: cp.savePick() }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: store.saved || []
                        Rectangle {
                            required property var modelData
                            width: 21; height: 21; radius: Glass.rChip
                            color: modelData
                            border.width: savedArea.containsMouse ? 1 : 0
                            border.color: Glass.textPrimary
                            MouseArea { id: savedArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onEntered: cp.say(parent.modelData + " · click loads · right-click removes")
                                        onClicked: m => {
                                            if (m.button === Qt.RightButton) store.saved = store.saved.filter(x => x !== parent.modelData);
                                            else cp.load(C.fromHex(parent.modelData));
                                        } }
                        }
                    }
                    GText { font.weight: Font.DemiBold; visible: !(store.saved || []).length; text: "ctrl s saves the color"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                }
                Item { Layout.fillHeight: true }
                // opened by another widget (choose()): hand it this color
                UiButton {
                    visible: !!cp.chooser
                    Layout.fillWidth: true
                    kind: "primary"
                    icon: Glass.ic.check
                    text: cp.chooser ? cp.chooser.label + "  ⏎" : ""
                    onClicked: cp.useChosen()
                }
            }

            Sep {}

            // ================= MIDDLE: formats, palettes, saved =================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Repeater {
                    model: cp.shownFmt
                    Rectangle {
                        id: frow
                        required property int modelData
                        required property int index
                        readonly property var f: cp.fmt[modelData]
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: Glass.rChip
                        color: rowArea.containsMouse ? Glass.hoverBg : Glass.inner
                        UiReveal {}
                        MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: cp.copyRow(frow.modelData) }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7
                            anchors.rightMargin: 7
                            spacing: 0
                            GText { font.weight: Font.DemiBold; Layout.preferredWidth: 14; text: frow.index + 1; color: Glass.textFaint; font.pixelSize: Glass.fs(9) }
                            GText { Layout.preferredWidth: 50; text: frow.f[0]; color: Glass.textMuted; font.pixelSize: Glass.fs(9); font.letterSpacing: 1 }
                            GText { font.weight: Font.Bold; Layout.fillWidth: true; text: frow.f[1][0]; elide: Text.ElideRight; font.pixelSize: Glass.fs(11)
                                    color: cp.copiedRow === frow.modelData ? Glass.green : Glass.textPrimary }
                            Ph { icon: cp.copiedRow === frow.modelData ? Glass.ic.check : Glass.ic.copy; size: 11
                                 color: cp.copiedRow === frow.modelData ? Glass.green : Glass.textFaint }
                        }
                    }
                }

                Item { Layout.preferredHeight: 2 }
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentHeight: palCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: palCol
                        width: parent.width
                        spacing: 3
                        SubLabel { title: "OKLCH ramp"; note: "contrast vs dark" }
                        Strip { Layout.fillWidth: true; h: 18; gaps: true; showNotes: true; items: cp.pal.oklchRamp }
                        SubLabel { title: "HSL ramp"; note: "uneven" }
                        Strip { Layout.fillWidth: true; h: 14; gaps: true; items: cp.pal.hslRamp }
                        Repeater {
                            model: [["tints", cp.pal.tints], ["tones", cp.pal.tones], ["shades", cp.pal.shades]]
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 6
                                GText { font.weight: Font.DemiBold; Layout.preferredWidth: 34; text: modelData[0]; color: Glass.textFaint; font.pixelSize: Glass.fs(9) }
                                Strip { Layout.fillWidth: true; h: 12; items: modelData[1] }
                            }
                        }
                        SubLabel { title: "Harmonies"; note: "OKLCH" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            Repeater {
                                model: cp.pal.harmonies
                                Column {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    spacing: 1
                                    Strip { width: parent.width; h: 14; items: modelData.cs.map(x => ({ c: x })) }
                                    GText { font.weight: Font.DemiBold; text: modelData.name; color: Glass.textFaint; font.pixelSize: Glass.fs(8) }
                                }
                            }
                        }
                        Repeater {
                            model: [["Monochrome", cp.pal.monochrome], ["UI scale 50 → 900", cp.pal.uiScale], ["Tinted neutrals", cp.pal.neutrals],
                                    ["Sequential", cp.pal.sequential], ["Diverging", cp.pal.diverging], ["Hue family", cp.pal.hueFamily]]
                            ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 2
                                SubLabel { title: modelData[0] }
                                Strip { Layout.fillWidth: true; h: 12; items: modelData[1] }
                            }
                        }
                    }
                }
            }

            Sep {}

            // ================= RIGHT: contrast over color vision =================
            ColumnLayout {
                Layout.preferredWidth: 262
                Layout.maximumWidth: 262
                Layout.fillHeight: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [{ bg: C.BASE, name: "dark" }, { bg: C.WHITEC, name: "white" }]
                        Rectangle {
                            id: tile
                            required property var modelData
                            readonly property real ratio: C.wcag(cp.col, modelData.bg)
                            readonly property string grade: C.wcagGrade(ratio)
                            readonly property bool dark: modelData.name === "dark"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
                            radius: Glass.rControl
                            color: cp.q(modelData.bg)
                            GText { x: 9; anchors.verticalCenter: parent.verticalCenter; text: "Aa"; color: cp.q(cp.col); font.pixelSize: Glass.fs(22); font.weight: Font.ExtraBold }
                            Column {
                                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                GText { font.weight: Font.Bold; anchors.right: parent.right; text: C.fx(tile.ratio, 2) + ":1"; font.pixelSize: Glass.fs(11); color: tile.dark ? Glass.textPrimary : "#1e2127" }
                                Rectangle {
                                    anchors.right: parent.right
                                    width: badge.implicitWidth + 8; height: 14; radius: 3
                                    color: tile.grade === "fail" ? Glass.failBg : Glass.passBg
                                    GText { id: badge; anchors.centerIn: parent; text: tile.grade; font.pixelSize: Glass.fs(8); font.weight: Font.ExtraBold
                                            color: tile.grade === "fail" ? Glass.red : Glass.green }
                                }
                                GText { anchors.right: parent.right; text: "Lc " + Math.round(C.apca(cp.col, tile.modelData.bg)); font.pixelSize: Glass.fs(9)
                                        color: tile.dark ? Glass.textMuted : Glass.divider }
                            }
                        }
                    }
                }
                Rectangle {
                    readonly property var fg: C.labelOn(cp.opaque(cp.col))
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: Glass.rControl
                    color: cp.q(cp.opaque(cp.col))
                    GText { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "Label on color"; color: cp.q(parent.fg); font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
                    GText { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            text: C.fx(C.wcag(cp.opaque(cp.col), parent.fg), 2) + ":1"; color: cp.q(parent.fg); font.pixelSize: Glass.fs(10) }
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 0
                    GText { text: "12 px · the quick brown fox"; color: cp.q(cp.col); font.pixelSize: Glass.fs(12) }
                    GText { text: "16 px · Heading"; color: cp.q(cp.col); font.pixelSize: Glass.fs(16); font.weight: Font.ExtraBold }
                }
                // the color in UI: buttons, badge, link, toggle, progress and a bar chart of its shades
                Item {
                    id: ui
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    implicitHeight: uiRow1.height + 8 + uiRow2.height
                    readonly property color c: cp.q(cp.opaque(cp.col))
                    readonly property color on: cp.q(C.labelOn(cp.opaque(cp.col)))
                    Row {
                        id: uiRow1
                        spacing: 6
                        Rectangle {   // primary
                            width: pTxt.implicitWidth + 20; height: 28; radius: Glass.rControl; color: ui.c
                            GText { id: pTxt; anchors.centerIn: parent; text: "Primary"; color: ui.on; font.pixelSize: Glass.fs(11); font.weight: Font.ExtraBold }
                        }
                        Rectangle {   // outline
                            width: oTxt.implicitWidth + 20; height: 28; radius: Glass.rControl; color: "transparent"
                            border.width: 1.5; border.color: ui.c
                            GText { id: oTxt; anchors.centerIn: parent; text: "Outline"; color: ui.c; font.pixelSize: Glass.fs(11) }
                        }
                        Rectangle {   // badge
                            anchors.verticalCenter: parent.verticalCenter
                            width: bTxt.implicitWidth + 16; height: 22; radius: 11; color: Qt.rgba(ui.c.r, ui.c.g, ui.c.b, 0.22)
                            GText { id: bTxt; anchors.centerIn: parent; text: "badge"; color: ui.c; font.pixelSize: Glass.fs(10) }
                        }
                    }
                    Rectangle {   // toggle, on
                        anchors.right: parent.right; anchors.verticalCenter: uiRow1.verticalCenter
                        width: 36; height: 20; radius: 10; color: ui.c
                        Rectangle { anchors.right: parent.right; anchors.rightMargin: 3; anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14; radius: 7; color: ui.on }
                    }
                    Item {
                        id: uiRow2
                        y: uiRow1.height + 8
                        width: parent.width; height: 26
                        GText { id: link; anchors.verticalCenter: parent.verticalCenter; text: "a link"; color: ui.c; font.pixelSize: Glass.fs(11); font.underline: true }
                        Rectangle {   // progress, 62 %
                            anchors.left: link.right; anchors.leftMargin: 10; anchors.right: bars.left; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            height: 6; radius: 3; color: Qt.rgba(1, 1, 1, 0.08)
                            Rectangle { width: parent.width * 0.62; height: parent.height; radius: 3; color: ui.c }
                        }
                        Row {   // bars: darker → lighter shades at its hue
                            id: bars
                            anchors.right: parent.right; anchors.bottom: parent.bottom
                            spacing: 2
                            Repeater {
                                model: [[0.38, -0.16], [0.6, -0.1], [0.84, -0.04], [0.48, 0.02], [0.72, 0.08], [1, 0.14]]
                                Rectangle {
                                    required property var modelData
                                    anchors.bottom: parent.bottom
                                    width: 6; height: Math.round(26 * modelData[0]); radius: 1
                                    color: cp.q(C.oklchToRgb(cp.okL + modelData[1], cp.okC, cp.okH))
                                }
                            }
                        }
                    }
                }

                Item { Layout.preferredHeight: 6 }
                Repeater {
                    model: cp.vision
                    RowLayout {
                        id: vrow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 5
                        Rectangle { width: 22; height: 22; radius: Glass.rChip; color: cp.q(vrow.modelData.sim) }
                        GText { font.weight: Font.Bold; Layout.preferredWidth: 78; text: vrow.modelData.name.replace(" vision", ""); color: Glass.textPrimary; font.pixelSize: Glass.fs(10); elide: Text.ElideRight }
                        Row {
                            spacing: 1
                            Repeater { model: vrow.modelData.triad
                                       Rectangle { required property var modelData; width: 9; height: 18; radius: 2; color: cp.q(modelData) } }
                        }
                        Row {
                            spacing: 1
                            Repeater { model: vrow.modelData.six
                                       Rectangle { required property var modelData; width: 7; height: 18; radius: 2; color: cp.q(modelData) } }
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            width: vb.implicitWidth + 8; height: 15; radius: 3
                            color: vrow.modelData.merges ? Glass.failBg : Glass.passBg
                            GText { id: vb; anchors.centerIn: parent; font.pixelSize: Glass.fs(8)
                                    text: vrow.modelData.merges ? "merges" : "distinct"
                                    color: vrow.modelData.merges ? Glass.red : Glass.green }
                        }
                    }
                }
                Item { Layout.preferredHeight: 6 }
                Repeater {
                    model: [["sRGB", C.mixSrgb], ["OKLab", C.mixOklab], ["OKLCH", C.mixOklch]]
                    RowLayout {
                        id: grow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        GText { Layout.preferredWidth: 34; text: grow.modelData[0]; color: Glass.textMuted; font.pixelSize: Glass.fs(9) }
                        Sweep {
                            Layout.fillWidth: true; Layout.preferredHeight: 12
                            stops: { const a = [], f = grow.modelData[1], p = cp.opaque(cp.prev), c = cp.opaque(cp.col);
                                     for (let i = 0; i <= 24; i++) a.push(cp.q(f(p, c, i / 24))); return a; }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
