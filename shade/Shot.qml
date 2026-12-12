import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "annot.js" as A

// Screenshot tool (design brief 3): freeze every output with grim, select a region / window /
// screen / freeform area on the frozen frame, and annotate it right there with the tools on the
// left edge (arrow, rectangle, ellipse, highlighter, text, pixelate, numbered steps). Copy / save
// include the annotations. Tool bars are their own layers so they get the shade's glass blur.
//   Print         → `qs -c shade ipc call shot region`
//   Shift+Print   → `... shot window`
//   Ctrl+Print    → `... shot full`      (focused output straight to the clipboard)
//   Super+Alt+R   → `... shot record`    (overlay with recording armed; again = stop)
// Keys (no hint strip; same keys as before): drag select · Space (hold) move · Shift square · arrows / Shift+arrows nudge the
//       right/bottom edge 1 / 10 px (Ctrl moves the whole selection) · Tab snap to the next
//       window under the pointer · Enter copy · Ctrl+S save · E annotate · T OCR · R record ·
//       C cursor on/off · E draw ⇄ select · Ctrl+Z / Ctrl+Shift+Z undo / redo ·
//       Esc back to select, then cancel
// Files: shot_YYYY-MM-DD_HH-MM-SS.png in ~/Pictures/Screenshots (saveDir below);
//        frozen frames and the last capture in ~/.cache/shot.
Scope {
    id: shot
    required property var shell

    readonly property string saveDir: Quickshell.env("HOME") + "/Pictures/Screenshots"
    readonly property string videoDir: Quickshell.env("HOME") + "/Videos"
    readonly property string cache: Quickshell.env("HOME") + "/.cache/shot"
    readonly property string script: shot.shell.dir + "/scripts/shot.py"

    property bool active: false          // overlay wanted
    property bool ready: false           // frames grabbed, overlay drawn
    property string mode: "region"       // region | window | screen | free
    property bool recordArmed: false
    property bool delay: false           // 3 s timer
    property bool withCursor: false
    property string gen: ""
    property var frames: []              // [{name, x, y, w, h}]
    property var clients: []             // visible windows, topmost first: {x, y, w, h, cls, title}
    property var sel: null               // {x, y, w, h} global logical px
    property var poly: []                // freeform points (global)
    property string snapNote: ""
    property int tabIndex: -1
    property point cursor: Qt.point(0, 0)
    property string focusName: ""
    property bool spaceHeld: false
    property string busy: ""             // what's running after the overlay closed

    // ---- annotations (drawn on the frozen frame) ----
    property string tool: "select"       // select | arrow | rect | ellipse | hl | text | blur | step
    // annotation inks: the wallpaper's three accents, then red for attention, white, dark
    readonly property var inks: [String(Pal.primary), String(Pal.tertiary), String(Pal.secondary), String(Glass.red), "#ffffff", String(Glass.solidRaised)]
    property string ink: inks[0]
    readonly property var strokes: [2, 4, 7]
    property int strokeIx: 1
    property var anns: []
    property var draft: null
    property var undoStack: []
    property var redoStack: []
    property var textAt: null            // global point while typing a label
    property bool barsUp: false          // tool bars map just after the overlay, so they stack above it
    readonly property var homeScreen: { const ss = Quickshell.screens; for (let i = 0; i < ss.length; i++) if (ss[i].name === focusName) return ss[i]; return null; }
    signal exportRequested(string what, var s)
    function commitAnns(list) { undoStack = undoStack.concat([anns]); redoStack = []; anns = list; }
    function undo() { if (!undoStack.length) return; redoStack = redoStack.concat([anns]); anns = undoStack[undoStack.length - 1]; undoStack = undoStack.slice(0, -1); }
    function redo() { if (!redoStack.length) return; undoStack = undoStack.concat([anns]); anns = redoStack[redoStack.length - 1]; redoStack = redoStack.slice(0, -1); }
    function exported(what, file) { cancel(); finish(what, file); }
    Timer { id: barsTimer; interval: 40; onTriggered: shot.barsUp = true }

    // recording
    property bool recording: !!recorder.running
    property real recStart: 0
    property string recFile: ""

    function stamp() { return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss"); }
    function framesFor(cursorOn) {
        return frames.map(f => ({ file: shot.cache + "/" + (cursorOn ? "c-" : "f-") + shot.gen + "-" + f.name + ".ppm",
                                  x: f.x, y: f.y, w: f.w, h: f.h }));
    }
    function screenAt(x, y) {
        for (const f of frames) if (x >= f.x && x < f.x + f.w && y >= f.y && y < f.y + f.h) return f;
        return frames[0] || null;
    }
    function windowsAt(x, y) { return clients.filter(c => x >= c.x && x < c.x + c.w && y >= c.y && y < c.y + c.h); }
    function norm(r) {
        return { x: Math.round(Math.min(r.x, r.x + r.w)), y: Math.round(Math.min(r.y, r.y + r.h)),
                 w: Math.round(Math.abs(r.w)), h: Math.round(Math.abs(r.h)) };
    }

    // ---- start ----
    function start(m) {
        if (active || freezer.running) { cancel(); return; }
        mode = m; recordArmed = false; delay = false; sel = null; poly = []; snapNote = ""; tabIndex = -1;
        tool = "select"; anns = []; draft = null; undoStack = []; redoStack = []; textAt = null;
        active = true; ready = false;
        shot.shell.popovers.suspended = true;
        freeze();
    }
    function freeze() {
        gen = String(Date.now());
        const names = Quickshell.screens.map(s => s.name);
        freezer.command = ["sh", "-c",
            'set -e; mkdir -p "$1"; cd "$1"; g=$2; shift 2; rm -f f-*.ppm c-*.ppm;' +
            ' for o in "$@"; do grim -t ppm -o "$o" "f-$g-$o.ppm" & grim -c -t ppm -o "$o" "c-$g-$o.ppm" & done;' +
            ' hyprctl -j clients > clients.json & hyprctl -j monitors > monitors.json & wait;' +
            ' printf \'{"clients":\'; cat clients.json; printf \',"monitors":\'; cat monitors.json;' +
            ' printf \',"cursor":"%s"}\' "$(hyprctl cursorpos)"',
            "sh", cache, gen].concat(names);
        freezer.running = true;
    }
    Process {
        id: freezer
        stdout: StdioCollector {
            id: freezeOut
            onStreamFinished: shot.frozen(freezeOut.text)
        }
        onExited: code => { if (code !== 0) { shot.toast("Screenshot failed", "grim could not capture the screen"); shot.cancel(); } }
    }
    function frozen(text) {
        let d;
        try { d = JSON.parse(text); } catch (e) { return; }
        const mons = d.monitors || [];
        frames = Quickshell.screens.map(s => ({ name: s.name, x: s.x, y: s.y, w: s.width, h: s.height }));
        const active_ = mons.map(m => m.activeWorkspace ? m.activeWorkspace.id : -1)
                            .concat(mons.map(m => m.specialWorkspace ? m.specialWorkspace.id : 0).filter(i => i));
        clients = (d.clients || [])
            .filter(c => c.mapped && !c.hidden && active_.includes(c.workspace.id))
            .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
            .map(c => ({ x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1], cls: c.class || "window", title: c.title }));
        const cp = String(d.cursor || "0, 0").split(",").map(Number);
        cursor = Qt.point(cp[0] || 0, cp[1] || 0);
        const f = screenAt(cursor.x, cursor.y);
        focusName = f ? f.name : "";
        if (mode === "screen" && f) sel = { x: f.x, y: f.y, w: f.w, h: f.h };
        if (mode === "window") hoverWindow(cursor.x, cursor.y);
        if (shot.pendingAction) { const a = shot.pendingAction; shot.pendingAction = ""; act(a); return; }
        ready = true;
        barsTimer.restart();
    }
    property string pendingAction: ""
    // other tools borrow the region selection (2FA "scan QR on screen"): cb(file) gets the crop
    property var pickCb: null
    function pickRegion(cb) { pickCb = cb; start("region"); }

    function cancel() {
        if (pickCb && !busy) { const cb = pickCb; pickCb = null; cb(""); }
        active = false; ready = false; spaceHeld = false; barsUp = false; textAt = null; draft = null;
        shot.shell.popovers.suspended = false;
    }
    function setMode(m) {
        mode = m; poly = []; snapNote = ""; tabIndex = -1;
        if (m === "screen") { const f = screenAt(cursor.x, cursor.y); if (f) sel = { x: f.x, y: f.y, w: f.w, h: f.h }; }
        else if (m === "window") hoverWindow(cursor.x, cursor.y);
        else if (m === "free") sel = null;
    }
    function hoverWindow(x, y) {
        const w = windowsAt(x, y)[0];
        if (w) { sel = { x: w.x, y: w.y, w: w.w, h: w.h }; snapNote = "snapped to " + w.cls; }
    }
    function tabSnap() {
        let list = windowsAt(cursor.x, cursor.y);
        if (!list.length) list = clients;
        if (!list.length) return;
        tabIndex = (tabIndex + 1) % list.length;
        const w = list[tabIndex];
        sel = { x: w.x, y: w.y, w: w.w, h: w.h };
        snapNote = "snapped to " + w.cls;
        if (mode === "free") { mode = "region"; poly = []; }
    }
    // pull a value onto the nearest window / screen edge within 8 px
    function snap(v, horizontal) {
        let best = v, bd = 8.01, note = "";
        const edges = [];
        for (const c of clients) edges.push(horizontal ? [c.x, c.cls] : [c.y, c.cls], horizontal ? [c.x + c.w, c.cls] : [c.y + c.h, c.cls]);
        for (const f of frames) edges.push(horizontal ? [f.x, "screen"] : [f.y, "screen"], horizontal ? [f.x + f.w, "screen"] : [f.y + f.h, "screen"]);
        for (const e of edges) { const d = Math.abs(e[0] - v); if (d < bd) { bd = d; best = e[0]; note = e[1]; } }
        return [best, note];
    }
    function nudge(dx, dy, move) {
        if (!sel) return;
        const s = Object.assign({}, sel);
        if (move) { s.x += dx; s.y += dy; } else { s.w = Math.max(1, s.w + dx); s.h = Math.max(1, s.h + dy); }
        sel = s; snapNote = ""; mode = mode === "free" ? "region" : mode;
    }

    // ---- actions: copy | save | edit | ocr | record ----
    function selection() {
        if (sel && sel.w >= 2 && sel.h >= 2) return sel;
        const f = screenAt(cursor.x, cursor.y);
        return f ? { x: f.x, y: f.y, w: f.w, h: f.h } : null;
    }
    function act(what) {
        const s = selection();
        if (!s) return;
        if (pickCb) what = "pick";
        if (what === "record") { startRecording(s); cancel(); return; }
        if (anns.length && (what === "copy" || what === "save")) {
            // with annotations: render the frozen frame + drawings on the output they were made on
            const f = frames.find(x => x.name === focusName) || frames[0];
            const x0 = Math.max(s.x, f.x), y0 = Math.max(s.y, f.y);
            const x1 = Math.min(s.x + s.w, f.x + f.w), y1 = Math.min(s.y + s.h, f.y + f.h);
            if (x1 - x0 >= 2 && y1 - y0 >= 2) { busy = what; exportRequested(what, { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }); return; }
        }
        if (delay && !shot.delayed) {            // 3 s timer: hide, wait, grab a fresh frame
            shot.delayed = true;
            ready = false;
            shot.delayAction = what;
            delayTimer.restart();
            return;
        }
        shot.delayed = false;
        const out = cache + "/" + (what === "save" ? "save" : "last") + "-" + stamp() + ".png";
        const args = ["/usr/bin/python3", script, "crop", JSON.stringify(framesFor(withCursor)), [s.x, s.y, s.w, s.h].join(","), out];
        if (mode === "free" && poly.length > 2) args.push("--poly", poly.map(p => p.x + "," + p.y).join(";"));
        worker.what = what; worker.file = out;
        worker.command = args;
        busy = what;
        cancel();
        worker.running = true;
    }
    property bool delayed: false
    property string delayAction: ""
    Timer {
        id: delayTimer
        interval: 3000
        onTriggered: { shot.pendingAction = shot.delayAction; shot.freeze(); }
    }
    Process {
        id: worker
        property string what: ""
        property string file: ""
        stdout: StdioCollector {
            id: workOut
            onStreamFinished: {
                let r = {};
                try { r = JSON.parse(workOut.text.trim().split("\n").pop()); } catch (e) { r = { ok: false, error: workOut.text }; }
                if (!r.ok) { shot.toast("Screenshot failed", r.error || ""); shot.busy = "";
                             if (shot.pickCb) { const cb = shot.pickCb; shot.pickCb = null; cb(""); } return; }
                shot.finish(worker.what, worker.file);
            }
        }
    }
    function finish(what, file) {
        busy = "";
        if (what === "pick") {
            const cb = pickCb; pickCb = null;
            if (cb) cb(file);
        } else if (what === "copy") {
            Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", file]);
            Quickshell.execDetached(["/usr/bin/python3", script, "notify", file, "Screenshot copied"]);
        } else if (what === "save") {
            const dest = saveDir + "/shot_" + stamp() + ".png";
            Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && mv "$1" "$2" && wl-copy --type image/png < "$2" && /usr/bin/python3 "$3" notify "$2" "Screenshot saved"',
                                     "sh", file, dest, script]);
        } else if (what === "ocr") {
            ocrProc.command = ["/usr/bin/python3", script, "ocr", file];
            ocrProc.running = true;
        }
    }
    Process {
        id: ocrProc
        stdout: StdioCollector {
            id: ocrOut
            onStreamFinished: {
                let r = {};
                try { r = JSON.parse(ocrOut.text); } catch (e) { r = { ok: false, error: "tesseract gave no output" }; }
                if (!r.ok) { shot.toast("Text recognition failed", r.error); return; }
                const text = r.lines.join("\n");
                if (!text) { shot.toast("No text found", "nothing readable in the selection"); return; }
                Quickshell.execDetached(["wl-copy", "--", text]);
                shot.toast("Text copied", r.lines.length + " line" + (r.lines.length === 1 ? "" : "s") + " · " + r.lines[0].slice(0, 60));
            }
        }
    }
    function toast(title, body) { Quickshell.execDetached(["notify-send", "-a", "Screenshot", title, body]); }

    // full screen of the focused output straight to the clipboard
    function full() {
        const out = cache + "/last-" + stamp() + ".png";
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$(dirname "$1")"; o=$(hyprctl -j monitors | /usr/bin/python3 -c "import json,sys; print(next(m[\'name\'] for m in json.load(sys.stdin) if m[\'focused\']))");' +
            ' grim -o "$o" "$1" && wl-copy --type image/png < "$1" && /usr/bin/python3 "$2" notify "$1" "Screenshot copied"', "sh", out, script]);
    }

    // ---- recording (wf-recorder) ----
    function startRecording(s) {
        recFile = videoDir + "/rec_" + stamp() + ".mp4";
        recorder.command = ["sh", "-c", 'command -v wf-recorder >/dev/null || { echo "wf-recorder is not installed" >&2; exit 127; };' +
                            ' mkdir -p "$(dirname "$2")"; exec wf-recorder -g "$1" -f "$2"',
                            "sh", s.x + "," + s.y + " " + s.w + "x" + s.h, recFile];
        recStart = Date.now();
        recorder.running = true;
    }
    function stopRecording() { if (recorder.running) recorder.signal(2); }
    Process {
        id: recorder
        stderr: StdioCollector { id: recErr }
        onExited: code => {
            if (code === 127) shot.toast("Recording unavailable", "install wf-recorder");
            else Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-A", "open=open", "Recording saved", shot.recFile]);
        }
    }

    IpcHandler {
        target: "shot"
        function region(): void { shot.start("region"); }
        function window(): void { shot.start("window"); }
        function screen(): void { shot.start("screen"); }
        function free(): void { shot.start("free"); }
        function full(): void { shot.full(); }
        function record(): void {
            if (shot.recording) { shot.stopRecording(); return; }
            shot.start("region"); shot.recordArmed = true;
        }
        function cancel(): void { shot.cancel(); }
    }

    // ---- recording indicator (top centre of the output being recorded) ----
    PanelWindow {
        visible: shot.recording
        screen: shot.shell.focusedScreen()
        anchors.top: true
        margins.top: 10
        implicitWidth: recPill.width + 8
        implicitHeight: 40
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.namespace: "hypr-shot"
        WlrLayershell.layer: WlrLayer.Overlay
        UiPanel {
            id: recPill
            anchors.centerIn: parent
            width: recRow.implicitWidth + 24; height: 32;            solid: true
            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: 10
                Rectangle { width: 10; height: 10; radius: 5; color: Glass.red; anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity { loops: Animation.Infinite; running: shot.recording
                                NumberAnimation { to: 0.3; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
                GText { id: recClock; text: "REC 00:00"; color: Glass.textPrimary; font.pixelSize: Glass.fs(12)
                        Timer { interval: 500; repeat: true; running: shot.recording
                                onTriggered: { const s = Math.floor((Date.now() - shot.recStart) / 1000);
                                               recClock.text = "REC " + String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0"); } } }
                GText { text: "click or super alt r to stop"; color: Glass.textFaint; font.pixelSize: Glass.fs(11) }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shot.stopRecording() }
        }
    }

    // ---- one overlay per output ----
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: ov
            required property var modelData
            readonly property bool home: modelData.name === shot.focusName
            readonly property var lsel: shot.sel ? { x: shot.sel.x - modelData.x, y: shot.sel.y - modelData.y, w: shot.sel.w, h: shot.sel.h } : null
            screen: modelData
            visible: shot.active && shot.ready
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.namespace: "hypr-shot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: shot.active && ov.home ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            onVisibleChanged: if (visible && home) keys.forceActiveFocus()

            Image {
                id: frozenImg
                anchors.fill: parent
                source: shot.gen && shot.ready ? "file://" + shot.cache + "/" + (shot.withCursor ? "c-" : "f-") + shot.gen + "-" + ov.modelData.name + ".ppm" : ""
                cache: false
                smooth: false
                fillMode: Image.Stretch
            }

            // dim outside the selection (62 % black)
            Item {
                anchors.fill: parent
                readonly property var r: ov.lsel
                Rectangle { color: Qt.rgba(0, 0, 0, 0.62); x: 0; y: 0; width: parent.width; height: parent.r ? Math.max(0, parent.r.y) : parent.height }
                Rectangle { visible: !!parent.r; color: Qt.rgba(0, 0, 0, 0.62); x: 0; y: parent.r ? Math.max(0, parent.r.y + parent.r.h) : 0
                            width: parent.width; height: parent.r ? Math.max(0, parent.height - parent.r.y - parent.r.h) : 0 }
                Rectangle { visible: !!parent.r; color: Qt.rgba(0, 0, 0, 0.62); x: 0; y: parent.r ? Math.max(0, parent.r.y) : 0
                            width: parent.r ? Math.max(0, parent.r.x) : 0; height: parent.r ? Math.max(0, Math.min(parent.r.h, parent.height - parent.r.y)) : 0 }
                Rectangle { visible: !!parent.r; color: Qt.rgba(0, 0, 0, 0.62); x: parent.r ? Math.max(0, parent.r.x + parent.r.w) : 0; y: parent.r ? Math.max(0, parent.r.y) : 0
                            width: parent.r ? Math.max(0, parent.width - parent.r.x - parent.r.w) : 0; height: parent.r ? Math.max(0, Math.min(parent.r.h, parent.height - parent.r.y)) : 0 }
            }

            // annotations, drawn over the frozen frame (and the dimming)
            Canvas {
                id: annCanvas
                anchors.fill: parent
                readonly property string url: frozenImg.source.toString()
                readonly property var key: [shot.anns, shot.draft]
                onKeyChanged: requestPaint()
                onUrlChanged: if (url) loadImage(url)
                onImageLoaded: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const list = shot.draft ? shot.anns.concat([shot.draft]) : shot.anns;
                    if (!list.length) return;
                    g.translate(-ov.modelData.x, -ov.modelData.y);
                    const src = url && isImageLoaded(url) ? { url: url, x: ov.modelData.x, y: ov.modelData.y, k: frozenImg.implicitWidth / Math.max(1, ov.width) } : null;
                    A.draw(g, list, src);
                }
            }
            // copy / save with annotations: the selection rendered at full resolution, then saved
            Canvas {
                id: exporter
                z: -1                              // under the frozen frame; a canvas only paints while visible
                property var s: null
                property string what: ""
                property bool pending: false
                readonly property real k: frozenImg.implicitWidth / Math.max(1, ov.width)
                width: s ? Math.max(1, Math.round(s.w * k)) : 1
                height: s ? Math.max(1, Math.round(s.h * k)) : 1
                renderStrategy: Canvas.Immediate
                Connections {
                    target: shot
                    function onExportRequested(what, s) {
                        if (!ov.home) return;
                        exporter.what = what; exporter.s = s; exporter.pending = true;
                        const u = frozenImg.source.toString();
                        if (exporter.isImageLoaded(u)) exporter.requestPaint(); else exporter.loadImage(u);
                    }
                }
                onImageLoaded: if (pending) requestPaint()
                onPaint: {
                    if (!pending || !s) return;
                    pending = false;
                    const g = getContext("2d"), u = frozenImg.source.toString(), ox = ov.modelData.x, oy = ov.modelData.y;
                    g.reset();
                    if (shot.mode === "free" && shot.poly.length > 2) {
                        g.beginPath();
                        shot.poly.forEach((p, i) => { const X = (p.x - s.x) * k, Y = (p.y - s.y) * k; if (i) g.lineTo(X, Y); else g.moveTo(X, Y); });
                        g.closePath(); g.clip();
                    }
                    g.drawImage(u, (s.x - ox) * k, (s.y - oy) * k, s.w * k, s.h * k, 0, 0, width, height);
                    g.save(); g.scale(k, k); g.translate(-s.x, -s.y);
                    A.draw(g, shot.anns, { url: u, x: ox, y: oy, k: k });
                    g.restore();
                    const file = shot.cache + "/" + (what === "save" ? "save" : "last") + "-" + shot.stamp() + ".png";
                    if (save(file)) shot.exported(what, file);
                    else { shot.busy = ""; shot.toast("Screenshot failed", "could not write " + file); shot.cancel(); }
                }
            }
            // typing a text label
            TextInput {
                id: labelInput
                readonly property bool here: !!shot.textAt && shot.textAt.x >= ov.modelData.x && shot.textAt.x < ov.modelData.x + ov.width
                visible: here
                x: shot.textAt ? shot.textAt.x - ov.modelData.x : 0
                y: shot.textAt ? shot.textAt.y - ov.modelData.y : 0
                z: 5
                width: Math.max(160, contentWidth + 20)
                color: A.onInk(shot.ink)
                font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                font.pixelSize: A.textFont({ w: shot.strokes[shot.strokeIx] })
                Rectangle { anchors.fill: parent; anchors.margins: -6; z: -1; radius: 5; color: shot.ink; opacity: 0.9 }
                onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                function done() {
                    if (text.trim() && shot.textAt)
                        shot.commitAnns(shot.anns.concat([{ t: "text", x: shot.textAt.x, y: shot.textAt.y, s: text.trim(), c: shot.ink, w: shot.strokes[shot.strokeIx] }]));
                    shot.textAt = null;
                    keys.forceActiveFocus();
                }
                Keys.onReturnPressed: done()
                Keys.onEnterPressed: done()
                Keys.onEscapePressed: { shot.textAt = null; keys.forceActiveFocus(); }
            }

            // freeform lasso
            Shape {
                anchors.fill: parent
                visible: shot.mode === "free" && shot.poly.length > 1
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Pal.primary
                    strokeWidth: 2
                    fillColor: Qt.rgba(Pal.primary.r, Pal.primary.g, Pal.primary.b, 0.08)
                    PathPolyline { path: shot.poly.map(p => Qt.point(p.x - ov.modelData.x, p.y - ov.modelData.y)) }
                }
            }

            // marching ants + handles + size label
            Item {
                visible: !!ov.lsel && shot.mode !== "free"
                x: ov.lsel ? ov.lsel.x : 0
                y: ov.lsel ? ov.lsel.y : 0
                width: ov.lsel ? ov.lsel.w : 0
                height: ov.lsel ? ov.lsel.h : 0
                Shape {
                    anchors.fill: parent
                    ShapePath {
                        id: ants
                        strokeColor: Pal.primary
                        strokeWidth: 2
                        fillColor: "transparent"
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [3, 2]
                        NumberAnimation on dashOffset { from: 0; to: 10; duration: 600; loops: Animation.Infinite; running: shot.active }
                        startX: 0; startY: 0
                        PathLine { x: ov.lsel ? ov.lsel.w : 0; y: 0 }
                        PathLine { x: ov.lsel ? ov.lsel.w : 0; y: ov.lsel ? ov.lsel.h : 0 }
                        PathLine { x: 0; y: ov.lsel ? ov.lsel.h : 0 }
                        PathLine { x: 0; y: 0 }
                    }
                }
                Repeater {
                    model: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
                    Rectangle {
                        required property var modelData
                        x: modelData[0] * parent.width - 6
                        y: modelData[1] * parent.height - 6
                        width: 12; height: 12; radius: 2
                        color: "white"
                        border.width: 1.5; border.color: Pal.primary
                    }
                }
                Row {
                    y: parent.y > 40 ? -34 : 8
                    x: 0
                    spacing: 6
                    Rectangle {
                        width: szText.implicitWidth + 16; height: 24; radius: Glass.rChip; color: Pal.primary
                        GText { id: szText; anchors.centerIn: parent; text: shot.sel ? shot.sel.w + " × " + shot.sel.h : ""; color: Pal.primaryInk; font.pixelSize: Glass.fs(12); font.weight: Font.ExtraBold }
                    }
                    UiPanel {
                        width: posText.implicitWidth + 16; height: 24; solid: true; border.width: 1;                        GText { id: posText; anchors.centerIn: parent; text: shot.sel ? "x " + shot.sel.x + " · y " + shot.sel.y : ""; color: Glass.textBody; font.pixelSize: Glass.fs(11) }
                    }
                    UiPanel {
                        visible: !!shot.snapNote
                        width: snText.implicitWidth + 16; height: 24; solid: true; border.width: 1;                        GText { id: snText; anchors.centerIn: parent; text: shot.snapNote; color: Glass.textBody; font.pixelSize: Glass.fs(11) }
                    }
                }
            }

            // ---- pointer ----
            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: shot.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                property string drag: ""          // new | move | handle-<ix><iy> | draw
                property point anchorPt
                property var startSel: null
                function g(m) { return Qt.point(Math.round(m.x + ov.modelData.x), Math.round(m.y + ov.modelData.y)); }
                function handleAt(p) {
                    const s = shot.sel;
                    if (!s) return "";
                    const xs = [s.x, s.x + s.w / 2, s.x + s.w], ys = [s.y, s.y + s.h / 2, s.y + s.h];
                    for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++)
                        if ((i !== 1 || j !== 1) && Math.abs(p.x - xs[i]) <= 8 && Math.abs(p.y - ys[j]) <= 8) return "handle-" + i + j;
                    return "";
                }
                onPressed: m => {
                    const p = g(m);
                    shot.cursor = p;
                    if (shot.textAt) labelInput.done();
                    if (shot.tool !== "select") {
                        const w = shot.strokes[shot.strokeIx], c = shot.ink;
                        anchorPt = p;
                        drag = "draw";
                        if (shot.tool === "step") { shot.commitAnns(shot.anns.concat([{ t: "step", x: p.x, y: p.y, n: A.nextStep(shot.anns), c: c, w: w }])); drag = ""; }
                        else if (shot.tool === "text") { shot.textAt = p; drag = ""; }
                        else if (shot.tool === "arrow") shot.draft = { t: "arrow", x1: p.x, y1: p.y, x2: p.x, y2: p.y, c: c, w: w };
                        else if (shot.tool === "hl") shot.draft = { t: "hl", p: [[p.x, p.y]], c: c, w: w };
                        else shot.draft = { t: shot.tool, x: p.x, y: p.y, wd: 0, ht: 0, c: c, w: w };
                        return;
                    }
                    startSel = shot.sel ? Object.assign({}, shot.sel) : null;
                    anchorPt = p;
                    shot.lastPt = p;
                    if (shot.mode === "free") { shot.poly = [p]; shot.sel = null; drag = "free"; return; }
                    const h = handleAt(p);
                    if (h) { drag = h; return; }
                    const s = shot.sel;
                    if (s && p.x >= s.x && p.x <= s.x + s.w && p.y >= s.y && p.y <= s.y + s.h && shot.mode === "region") { drag = "move"; return; }
                    drag = "new";
                }
                onPositionChanged: m => {
                    const p = g(m);
                    shot.cursor = p;
                    if (!pressed) { if (shot.mode === "window" && shot.tool === "select") shot.hoverWindow(p.x, p.y); return; }
                    if (drag === "draw") {
                        const d = Object.assign({}, shot.draft);
                        if (!shot.draft) return;
                        if (d.t === "arrow") { d.x2 = p.x; d.y2 = p.y; }
                        else if (d.t === "hl") d.p = d.p.concat([[p.x, (m.modifiers & Qt.ShiftModifier) ? d.p[0][1] : p.y]]);
                        else {
                            let w = p.x - anchorPt.x, h = p.y - anchorPt.y;
                            if (m.modifiers & Qt.ShiftModifier) { const k = Math.max(Math.abs(w), Math.abs(h)); w = Math.sign(w || 1) * k; h = Math.sign(h || 1) * k; }
                            d.x = Math.min(anchorPt.x, anchorPt.x + w); d.y = Math.min(anchorPt.y, anchorPt.y + h); d.wd = Math.abs(w); d.ht = Math.abs(h);
                        }
                        shot.draft = d;
                        return;
                    }
                    if (drag === "free") { shot.poly = shot.poly.concat([p]); return; }
                    const dx = p.x - anchorPt.x, dy = p.y - anchorPt.y;
                    if (drag === "new" && Math.abs(dx) + Math.abs(dy) < 3) return;
                    if (shot.mode !== "region") shot.mode = "region";
                    shot.tabIndex = -1;
                    if (drag === "move" || (drag === "new" && shot.spaceHeld && shot.sel)) {
                        const b = drag === "move" ? startSel : shot.sel;
                        shot.sel = { x: b.x + (drag === "move" ? dx : p.x - shot.lastPt.x), y: b.y + (drag === "move" ? dy : p.y - shot.lastPt.y), w: b.w, h: b.h };
                        if (drag === "new") anchorPt = Qt.point(anchorPt.x + p.x - shot.lastPt.x, anchorPt.y + p.y - shot.lastPt.y);
                        shot.snapNote = "";
                    } else if (drag === "new") {
                        let x1 = p.x, y1 = p.y, notes = [];
                        const sx = shot.snap(x1, true), sy = shot.snap(y1, false);
                        x1 = sx[0]; y1 = sy[0];
                        if (sx[1]) notes.push(sx[1]); if (sy[1]) notes.push(sy[1]);
                        let w = x1 - anchorPt.x, h = y1 - anchorPt.y;
                        if (m.modifiers & Qt.ShiftModifier) { const d = Math.max(Math.abs(w), Math.abs(h)); w = Math.sign(w || 1) * d; h = Math.sign(h || 1) * d; }
                        shot.sel = shot.norm({ x: anchorPt.x, y: anchorPt.y, w: w, h: h });
                        shot.snapNote = notes.length ? "snapped to " + (notes[0] === "screen" ? "screen edge" : "window") : "";
                    } else if (drag.startsWith("handle-")) {
                        const i = +drag[7], j = +drag[8], b = startSel;
                        let x0 = b.x, y0 = b.y, x1 = b.x + b.w, y1 = b.y + b.h;
                        if (i === 0) x0 = shot.snap(p.x, true)[0]; if (i === 2) x1 = shot.snap(p.x, true)[0];
                        if (j === 0) y0 = shot.snap(p.y, false)[0]; if (j === 2) y1 = shot.snap(p.y, false)[0];
                        if (m.modifiers & Qt.ShiftModifier) { const d = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)); if (i === 2 || i === 1) x1 = x0 + d; else x0 = x1 - d; if (j === 2 || j === 1) y1 = y0 + d; else y0 = y1 - d; }
                        shot.sel = shot.norm({ x: x0, y: y0, w: x1 - x0, h: y1 - y0 });
                    }
                    shot.lastPt = p;
                }
                onReleased: m => {
                    const p = g(m);
                    if (drag === "draw") {
                        const d = shot.draft;
                        shot.draft = null;
                        if (d && !A.tiny(d)) shot.commitAnns(shot.anns.concat([d]));
                        drag = "";
                        return;
                    }
                    if (drag === "free") {
                        const xs = shot.poly.map(q => q.x), ys = shot.poly.map(q => q.y);
                        if (shot.poly.length > 2)
                            shot.sel = { x: Math.min.apply(null, xs), y: Math.min.apply(null, ys),
                                         w: Math.max.apply(null, xs) - Math.min.apply(null, xs), h: Math.max.apply(null, ys) - Math.min.apply(null, ys) };
                    } else if (drag === "new" && Math.abs(p.x - anchorPt.x) + Math.abs(p.y - anchorPt.y) < 3) {
                        // a click: pick the window (or screen) under the pointer
                        if (shot.mode === "screen") { const f = shot.screenAt(p.x, p.y); shot.sel = { x: f.x, y: f.y, w: f.w, h: f.h }; }
                        else shot.hoverWindow(p.x, p.y);
                    }
                    drag = "";
                }
            }

            // ---- magnifier: 8× loupe at the pointer (no colour values) ----
            Item {
                id: loupe
                readonly property real lx: shot.cursor.x - ov.modelData.x
                readonly property real ly: shot.cursor.y - ov.modelData.y
                readonly property int px: 19                       // pixels across (150 / 8)
                visible: (pointer.containsMouse || pointer.pressed) && shot.tool === "select"
                width: 150; height: 150
                x: lx + 28 + width > ov.width ? lx - 28 - width : lx + 28
                y: ly + 28 + height + 30 > ov.height ? ly - 28 - height - 30 : ly + 28
                Item {
                    id: loupeContent
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    ShaderEffectSource {
                        anchors.fill: parent
                        sourceItem: frozenImg
                        sourceRect: Qt.rect(Math.floor(loupe.lx) - Math.floor(loupe.px / 2), Math.floor(loupe.ly) - Math.floor(loupe.px / 2), loupe.px, loupe.px)
                        smooth: false
                        live: true
                    }
                }
                Rectangle { id: loupeMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
                MultiEffect {
                    anchors.fill: parent
                    source: loupeContent
                    maskEnabled: true
                    maskSource: loupeMask
                }
                Rectangle {                                       // centre pixel
                    width: parent.width / loupe.px; height: width
                    anchors.centerIn: parent
                    color: "transparent"; border.width: 1.5; border.color: Pal.primary
                }
                Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 3; border.color: "white" }
                UiPanel {
                    anchors.top: parent.bottom; anchors.topMargin: 8; anchors.horizontalCenter: parent.horizontalCenter
                    width: coordText.implicitWidth + 16; height: 24; radius: 6
                    solid: true; border.width: 1;                    GText { id: coordText; anchors.centerIn: parent; font.pixelSize: Glass.fs(11); color: Glass.textBody
                            text: Math.round(shot.cursor.x) + ", " + Math.round(shot.cursor.y) + "  ×8 zoom" }
                }
            }

            // ---- keys ----
            Item {
                id: keys
                focus: true
                Keys.onPressed: event => {
                    const shift = event.modifiers & Qt.ShiftModifier, ctrl = event.modifiers & Qt.ControlModifier;
                    const st = shift ? 10 : 1;
                    if (ctrl && event.key === Qt.Key_Z) { if (shift) shot.redo(); else shot.undo(); event.accepted = true; return; }
                    switch (event.key) {
                    case Qt.Key_Escape: if (shot.tool !== "select") shot.tool = "select"; else shot.cancel(); break;
                    case Qt.Key_Backspace: shot.undo(); break;
                    case Qt.Key_Space: shot.spaceHeld = true; break;
                    case Qt.Key_Tab: shot.tabSnap(); break;
                    case Qt.Key_Left: shot.nudge(-st, 0, ctrl); break;
                    case Qt.Key_Right: shot.nudge(st, 0, ctrl); break;
                    case Qt.Key_Up: shot.nudge(0, -st, ctrl); break;
                    case Qt.Key_Down: shot.nudge(0, st, ctrl); break;
                    case Qt.Key_Return: case Qt.Key_Enter: shot.act(shot.recordArmed ? "record" : "copy"); break;
                    case Qt.Key_S: if (ctrl) shot.act("save"); else return; break;
                    case Qt.Key_E: shot.tool = shot.tool === "select" ? "arrow" : "select"; break;
                    case Qt.Key_T: shot.act("ocr"); break;
                    case Qt.Key_R: shot.act("record"); break;
                    case Qt.Key_C: shot.withCursor = !shot.withCursor; break;
                    case Qt.Key_1: shot.setMode("region"); break;
                    case Qt.Key_2: shot.setMode("window"); break;
                    case Qt.Key_3: shot.setMode("screen"); break;
                    case Qt.Key_4: shot.setMode("free"); break;
                    default: return;
                    }
                    event.accepted = true;
                }
                Keys.onReleased: event => { if (event.key === Qt.Key_Space && !event.isAutoRepeat) shot.spaceHeld = false; }
            }

        }
    }

    // ---- tool bars: separate layers on the home output so they get the shade's glass blur ----

    // bottom: capture actions
    PanelWindow {
        visible: shot.active && shot.ready && shot.barsUp
        screen: shot.homeScreen
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None      // keys stay with the overlay
        anchors.bottom: true
        margins.bottom: 48
        implicitWidth: actions.implicitWidth + 16
        implicitHeight: 64
        WlrLayershell.namespace: "shade-shotbar"
        UiPanel {
            anchors.fill: parent
            Row {
                id: actions
                anchors.centerIn: parent
                spacing: 4
                ShotButton { icon: Glass.ic.selection; label: "region"; on: shot.mode === "region" && shot.tool === "select"; onClicked: { shot.tool = "select"; shot.setMode("region"); } }
                ShotButton { icon: Glass.ic.window; label: "window"; on: shot.mode === "window" && shot.tool === "select"; onClicked: { shot.tool = "select"; shot.setMode("window"); } }
                ShotButton { icon: Glass.ic.monitor; label: "screen"; on: shot.mode === "screen" && shot.tool === "select"; onClicked: { shot.tool = "select"; shot.setMode("screen"); } }
                ShotButton { icon: Glass.ic.lasso; label: "free"; on: shot.mode === "free" && shot.tool === "select"; onClicked: { shot.tool = "select"; shot.setMode("free"); } }
                Rectangle { width: 1; height: 28; color: Glass.divider; anchors.verticalCenter: parent.verticalCenter }
                ShotButton { icon: Glass.ic.record; label: shot.recording ? "stop" : "record"; tint: Glass.red; on: shot.recordArmed
                            onClicked: { if (shot.recording) shot.stopRecording(); else if (shot.sel) shot.act("record"); else shot.recordArmed = !shot.recordArmed; } }
                ShotButton { icon: Glass.ic.timer; label: "3 s"; on: shot.delay; onClicked: shot.delay = !shot.delay }
                ShotButton { icon: Glass.ic.cursorClick; label: "cursor"; on: shot.withCursor; onClicked: shot.withCursor = !shot.withCursor }
                Rectangle { width: 1; height: 28; color: Glass.divider; anchors.verticalCenter: parent.verticalCenter }
                ShotButton { icon: Glass.ic.scan; label: "text"; onClicked: shot.act("ocr") }
                ShotButton { icon: Glass.ic.save; label: "save"; onClicked: shot.act("save") }
                ShotButton { icon: Glass.ic.copy; label: "copy"; primary: true; onClicked: shot.act("copy") }
                Rectangle { width: 1; height: 28; color: Glass.divider; anchors.verticalCenter: parent.verticalCenter }
                ShotButton { icon: Glass.ic.x; label: "esc"; onClicked: shot.cancel() }
            }
        }
    }

    // left edge, centred: drawing tools for the selection
    PanelWindow {
        visible: shot.active && shot.ready && shot.barsUp
        screen: shot.homeScreen
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None      // keys stay with the overlay
        anchors.left: true
        margins.left: 16
        implicitWidth: 56
        implicitHeight: drawCol.implicitHeight + 16
        WlrLayershell.namespace: "shade-shottools"
        UiPanel {
            anchors.fill: parent
            Column {
                id: drawCol
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: [["select", Glass.ic.cursor], ["arrow", Glass.ic.arrow], ["rect", Glass.ic.rect], ["ellipse", Glass.ic.circle],
                            ["hl", Glass.ic.highlighter], ["text", Glass.ic.textT], ["blur", Glass.ic.blur], ["step", Glass.ic.step]]
                    ShotButton {
                        required property var modelData
                        size: 40
                        icon: modelData[1]
                        on: shot.tool === modelData[0]
                        onClicked: { shot.tool = modelData[0]; if (shot.textAt) shot.textAt = null; }
                    }
                }
                Rectangle { width: 28; height: 1; color: Glass.divider; anchors.horizontalCenter: parent.horizontalCenter }
                Repeater {
                    model: shot.inks
                    Item {
                        required property string modelData
                        required property int index
                        width: 40; height: 26
                        Rectangle {
                            anchors.centerIn: parent
                            width: 22; height: 22; radius: 11; color: "transparent"
                            border.width: shot.ink === parent.modelData ? 2 : 0; border.color: Glass.textPrimary
                            Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: parent.parent.modelData
                                        border.width: parent.parent.index === 5 ? 1 : 0; border.color: Glass.textFaint }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shot.ink = parent.modelData }
                    }
                }
                Rectangle { width: 28; height: 1; color: Glass.divider; anchors.horizontalCenter: parent.horizontalCenter }
                Repeater {
                    model: [0, 1, 2]
                    Rectangle {
                        required property int modelData
                        width: 40; height: 26; radius: Glass.rChip
                        color: shot.strokeIx === modelData ? Glass.selBg : "transparent"
                        Rectangle { anchors.centerIn: parent; width: 18; height: shot.strokes[parent.modelData]; radius: height / 2; color: Glass.textPrimary }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shot.strokeIx = parent.modelData }
                    }
                }
                Rectangle { width: 28; height: 1; color: Glass.divider; anchors.horizontalCenter: parent.horizontalCenter }
                ShotButton { size: 40; icon: Glass.ic.undo; opacity: shot.undoStack.length ? 1 : 0.4; onClicked: shot.undo() }
                ShotButton { size: 40; icon: Glass.ic.redo; opacity: shot.redoStack.length ? 1 : 0.4; onClicked: shot.redo() }
            }
        }
    }
    property point lastPt: Qt.point(0, 0)
}
