import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

// Authenticator (design brief 4): live TOTP codes, Enter copies. SUPER+SHIFT+A →
// `qs -c shade ipc call twofa toggle`. "Super+Shift+A, g, Enter" copies the GitHub code.
// Secrets never enter QML: scripts/otp.py holds the vault and sends codes only.
// Keys: type filter · ↑↓ select · Enter copy + close · Shift+Enter copy next · Ctrl+P pin ·
//       Ctrl+N add · Esc clear search, then close
// No password: the vault is encrypted at rest with a key file and opens by itself.
Scope {
    id: tf
    required property var shell
    property bool open: false

    property string state: "starting"   // starting | unlocked | error
    property var accounts: []
    property int idleLeft: 0
    property string query: ""
    property int sel: 0
    property string status: ""
    property color statusColor: Glass.textFaint
    property string error: ""
    property real drift: 0
    property string addMode: ""         // "" | menu | link | manual | confirm | edit
    property string editId: ""          // account open in the edit form
    property string followId: ""        // keep this account selected after an edit re-sorts the list
    property var pending: []
    property string revealId: ""
    property string revealed: ""
    property string copiedId: ""

    readonly property var shown: {
        const q = query.trim().toLowerCase();
        if (!q) return accounts;
        const hit = accounts.filter(a => (a.issuer + " " + a.label).toLowerCase().includes(q));
        // names that start with the query first
        return hit.filter(a => a.issuer.toLowerCase().startsWith(q)).concat(hit.filter(a => !a.issuer.toLowerCase().startsWith(q)));
    }
    readonly property var current: shown.length ? shown[Math.min(sel, shown.length - 1)] : null

    function phase(rem) { return rem > 10 ? Pal.green : rem > 5 ? Pal.yellow : Pal.red; }
    function spaced(code) { return code.length === 6 ? code.slice(0, 3) + " " + code.slice(3) : code.slice(0, 4) + " " + code.slice(4); }
    function initials(name) {
        const w = name.trim().split(/\s+/);
        if (w.length > 1) return (w[0][0] + w[1][0]).toUpperCase();
        const caps = name.slice(1).match(/[A-Z]/);
        return caps ? name[0].toUpperCase() + caps[0] : name.slice(0, 1).toUpperCase();
    }
    readonly property var tiles: [Glass.textBody, Pal.primary, Pal.red, Pal.cyan, Pal.tertiary, Pal.yellow, Pal.green, Pal.orange]
    function tile(name) {
        let h = 0;
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.toLowerCase().charCodeAt(i)) >>> 0;
        return tiles[h % tiles.length];
    }
    // ---- Phosphor icons for the tiles (the picker's data: ~/.local/share/picker/icons.json) ----
    property var iconByName: ({})
    FileView {
        id: iconFile
        path: Quickshell.env("HOME") + "/.local/share/picker/icons.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const m = {};
            try { for (const ic of JSON.parse(text())) m[ic.n] = ic; } catch (e) {}
            tf.iconByName = m;
        }
    }
    Process { id: iconPrep; command: ["/usr/bin/python3", tf.shell.dir + "/scripts/picker_data.py", "--if-stale"] }
    // names whose Phosphor icon isn't simply "<name>-logo"
    readonly property var iconAlias: ({ microsoft: "windows-logo", outlook: "microsoft-outlook-logo", teams: "microsoft-teams-logo",
                                        openai: "open-ai-logo", chatgpt: "open-ai-logo", aws: "amazon-logo", gmail: "google-logo",
                                        stackoverflow: "stack-overflow-logo", stackexchange: "stack-overflow-logo",
                                        npm: "package", pypi: "package", bitwarden: "shield-check", protonmail: "envelope",
                                        proton: "envelope", mail: "envelope", email: "envelope", vpn: "globe", ssh: "terminal" })
    // the icon matched from an account name: GitHub → github-logo, "Bank of X" → bank, else key
    function autoIcon(name) {
        const s = (name || "").toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
        if (!s) return "key";
        const first = s.split("-")[0], flat = s.replace(/-/g, "");
        for (const n of [iconAlias[s], iconAlias[flat], iconAlias[first], s + "-logo", flat + "-logo", first + "-logo", s, first])
            if (n && iconByName[n]) return n;
        return "key";
    }
    function iconName(name, icon) { return icon && iconByName[icon] ? icon : autoIcon(name); }
    // [regular / fill, duotone back, duotone front] for Ph; null until the icon list has loaded
    function glyph(n) {
        const ic = iconByName[n];
        return ic ? [String.fromCodePoint(ic.cp), String.fromCodePoint(ic.d[0]), String.fromCodePoint(ic.d[1])] : null;
    }
    // icon names for the edit form: prefix matches first, then names / tags containing the query
    function iconMatches(q, max) {
        q = (q || "").toLowerCase().trim().replace(/\s+/g, "-");
        if (!q) return [];
        const pre = [], mid = [];
        for (const n in iconByName) {
            if (n.startsWith(q)) pre.push(n);
            else if (n.includes(q) || iconByName[n].t.some(t => t.startsWith(q))) mid.push(n);
        }
        pre.sort((a, b) => a.length - b.length || a.localeCompare(b));
        return pre.concat(mid.sort()).slice(0, max);
    }

    function startEdit() {
        const a = current;
        if (!a) return;
        editId = a.id; error = "";
        editIssuer.text = a.issuer; editLabel.text = a.label; editIcon.text = a.icon || "";
        addMode = "edit";
        editIssuer.input.forceActiveFocus(); editIssuer.input.selectAll();
    }
    function saveEdit() {
        const icon = editIcon.text.trim().toLowerCase();
        if (!editIssuer.text.trim()) { error = "the name can't be empty"; return; }
        if (icon && Object.keys(iconByName).length && !iconByName[icon]) { error = "no Phosphor icon named “" + icon + "”"; return; }
        send({ cmd: "edit", id: editId, issuer: editIssuer.text, label: editLabel.text, icon: icon });
    }
    function endEdit() { addMode = ""; error = ""; keyCatcher.forceActiveFocus(); }

    function say(t, c) { status = t; statusColor = c || Glass.textFaint; statusTimer.restart(); }
    Timer { id: statusTimer; interval: 5000; onTriggered: tf.status = "" }

    function send(o) { if (daemon.running) daemon.write(JSON.stringify(o) + "\n"); }
    function show() {
        if (!daemon.running) daemon.running = true;
        if (!Object.keys(iconByName).length) iconPrep.running = true;    // first run: build the icon list
        query = ""; sel = 0; error = ""; addMode = ""; revealId = ""; revealed = "";
        open = true;
        send({ cmd: "status" });
    }
    function close() { open = false; addMode = ""; revealed = ""; revealId = ""; }
    // red phase: the code is about to expire, so hand out the next one instead
    function copy(a, next) {
        if (!a) return;
        const useNext = next || a.remaining <= 5;
        send({ cmd: "copy", id: a.id, next: useNext });
        copiedId = a.id;
        return useNext;
    }
    function copyAndClose(a, next) {
        if (!a) return;
        copy(a, next);
        closeSoon.restart();
    }
    Timer { id: closeSoon; interval: 120; onTriggered: tf.close() }

    Process {
        id: daemon
        command: ["/usr/bin/python3", tf.shell.dir + "/scripts/otp.py", "serve"]   // system python: has python-cryptography
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let m;
                try { m = JSON.parse(line); } catch (e) { return; }
                switch (m.ev) {
                case "status":
                    tf.state = m.state; tf.idleLeft = m.idle_left;
                    if (m.state === "unlocked" && tf.open && !tf.addMode) keyCatcher.forceActiveFocus();
                    break;
                case "codes":
                    tf.accounts = m.accounts; tf.idleLeft = m.idle_left;
                    if (tf.followId) {
                        const i = tf.shown.findIndex(x => x.id === tf.followId);
                        if (i >= 0) tf.sel = i;
                        tf.followId = "";
                    }
                    break;
                case "edited": tf.followId = m.id; tf.endEdit(); tf.say("saved", Pal.green); break;
                case "copied": {
                    const a = tf.accounts.find(x => x.id === m.id);
                    tf.say((m.which === "next" ? "copied next code" : "copied code") + (a ? " for " + a.issuer : "") + " · clipboard clears in 30 s", Pal.green);
                    break;
                }
                case "pending": tf.pending = m.items; tf.addMode = "confirm"; tf.error = ""; break;
                case "added": tf.addMode = ""; tf.pending = []; tf.say("added " + m.count + " account" + (m.count === 1 ? "" : "s"), Pal.green); break;
                case "reveal": tf.revealId = m.id; tf.revealed = m.secret; revealHide.restart(); break;
                case "drift": tf.drift = m.seconds; break;
                case "error": tf.error = m.message; tf.say(m.message, Pal.red); break;
                }
            }
        }
        onExited: { tf.state = "starting"; tf.accounts = []; }
    }
    Timer { id: revealHide; interval: 20000; onTriggered: { tf.revealed = ""; tf.revealId = ""; } }
    Component.onCompleted: daemon.running = true

    // QR on screen: borrow the screenshot tool's region selection, decode with zbarimg
    function scanQr() {
        close();
        tf.shell.shotTool.pickRegion(file => {
            if (!file) { show(); addMode = "menu"; return; }
            qrProc.command = ["sh", "-c", 'command -v zbarimg >/dev/null || { echo "!zbarimg is not installed (pacman -S zbar)"; exit 0; }; zbarimg -q --raw "$1"', "sh", file];
            qrProc.running = true;
        });
    }
    Process {
        id: qrProc
        stdout: StdioCollector {
            id: qrOut
            onStreamFinished: {
                const t = qrOut.text.trim();
                tf.show();
                tf.addMode = "menu";
                if (t.startsWith("!")) { tf.error = t.slice(1); return; }
                const uri = t.split("\n").find(l => l.startsWith("otpauth"));
                if (!uri) { tf.error = t ? "that QR code isn't an otpauth:// link" : "no QR code found in the selection"; return; }
                tf.send({ cmd: "add", uri: uri });
            }
        }
    }

    IpcHandler {
        target: "twofa"
        function toggle(): void { if (tf.open) tf.close(); else tf.show(); }
        function hide(): void { tf.close(); }
    }

    // ---- countdown ring ----
    component Ring: Item {
        id: ring
        property real remaining: 30
        property real period: 30
        property int size: 40
        width: size; height: size
        readonly property color c: tf.phase(remaining)
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Glass.ctrl; strokeWidth: 3; fillColor: "transparent"
                PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 3; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: ring.c; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 3; radiusY: radiusX
                               startAngle: -90; sweepAngle: 360 * ring.remaining / ring.period }
            }
        }
        GText { anchors.centerIn: parent; text: Math.round(ring.remaining); color: ring.c; font.pixelSize: Glass.fs(11) }
    }
    component Tile: Rectangle {
        property string name: ""
        property string icon: ""        // chosen Phosphor icon; "" = matched from the name
        property int size: 40
        readonly property var glyph: tf.glyph(tf.iconName(name, icon))
        width: size; height: size; radius: size / 4
        color: tf.tile(name)
        Ph { anchors.centerIn: parent; visible: !!parent.glyph; icon: parent.glyph; weight: "fill"; size: Math.round(parent.size * 0.58); color: Glass.ink }
        // initials only until the icon list has loaded
        GText { anchors.centerIn: parent; visible: !parent.glyph; text: tf.initials(parent.name); color: Glass.ink; font.pixelSize: parent.size * 0.36; font.weight: Font.ExtraBold }
    }

    GlassWindow {
        id: gw
        open: tf.open
        namespace: "shade-2fa"
        screen: tf.shell.focusedScreen()
        onDismissed: tf.close()
        onOpened: keyCatcher.forceActiveFocus()

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // no header (design v2): the keys live on an invisible focus item
            Item {
                id: keyCatcher
                focus: true
                Keys.onPressed: event => {
                    tf.send({ cmd: "touch" });
                    const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
                    const n = tf.shown.length;
                    if (event.key === Qt.Key_Escape) { if (tf.addMode) tf.addMode = ""; else tf.close(); }
                    else if (event.key === Qt.Key_Down) tf.sel = Math.min(n - 1, tf.sel + 1);
                    else if (event.key === Qt.Key_Up) tf.sel = Math.max(0, tf.sel - 1);
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (shift) tf.copy(tf.current, true); else tf.copyAndClose(tf.current, false); }
                    else if (ctrl && event.key === Qt.Key_P && tf.current) tf.send({ cmd: "pin", id: tf.current.id });
                    else if (ctrl && event.key === Qt.Key_N) tf.addMode = "menu";
                    else if (ctrl && event.key === Qt.Key_E) tf.startEdit();
                    else return;
                    event.accepted = true;
                }
            }
            Rectangle {
                visible: Math.abs(tf.drift) > 5
                Layout.fillWidth: true; Layout.preferredHeight: 30
                color: Glass.soft(Pal.yellow, 0.14)
                GText { anchors.centerIn: parent; color: Pal.yellow; font.pixelSize: Glass.fs(11)
                        text: "system clock is off by " + tf.drift.toFixed(1) + " s (NTP) · codes may be rejected" }
            }
            // ---- accounts + detail ----
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 8
                    clip: true
                    spacing: 2
                    model: tf.shown
                    currentIndex: tf.sel
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool on: index === tf.sel
                        width: list.width
                        height: 50
                        radius: 4
                        color: on ? Glass.selBg : rowArea.containsMouse ? Glass.hoverBg : "transparent"
                        border.width: 0
                        UiReveal {}
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 10
                            Tile { name: row.modelData.issuer; icon: row.modelData.icon; size: 32 }
                            Column {
                                Layout.fillWidth: true
                                spacing: 3
                                Row {
                                    spacing: 6
                                    GText { font.weight: Font.Bold; text: row.modelData.issuer; color: Glass.textPrimary; font.pixelSize: Glass.fs(13) }
                                    Ph { visible: row.modelData.pinned; icon: Glass.ic.pin; weight: "fill"; size: 11; color: Pal.primary; anchors.verticalCenter: parent.verticalCenter }
                                }
                                GText { text: row.modelData.label; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
                            }
                            Column {
                                spacing: 2
                                GText { font.weight: Font.Bold; anchors.right: parent.right; text: tf.spaced(row.modelData.code); font.pixelSize: Glass.fs(18); font.letterSpacing: 1
                                        color: row.modelData.remaining <= 5 ? Pal.red : Glass.textPrimary }
                                GText { font.weight: Font.DemiBold; anchors.right: parent.right; text: "next " + tf.spaced(row.modelData.next); color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                            }
                            Ring { remaining: row.modelData.remaining; period: row.modelData.period; size: 32 }
                        }
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { tf.sel = row.index; keyCatcher.forceActiveFocus(); tf.send({ cmd: "touch" }); }
                            onDoubleClicked: tf.copyAndClose(row.modelData, false)
                        }
                    }
                    GText { font.weight: Font.DemiBold; anchors.centerIn: parent; visible: !tf.shown.length; color: Glass.textFaint
                            text: tf.state === "starting" ? "opening the vault…" : "no accounts yet · ctrl n adds one" }
                }
                // what just happened (copied, saved, errors); quiet otherwise
                GText {
                    visible: text !== ""
                    Layout.fillWidth: true
                    Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 10
                    elide: Text.ElideRight
                    font.pixelSize: Glass.fs(11)
                    color: tf.status ? tf.statusColor : Pal.red
                    text: tf.status ? tf.status : tf.state === "error" ? (tf.error || "vault error") : ""
                }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

                // detail
                Flickable {
                    Layout.preferredWidth: 340
                    Layout.fillHeight: true
                    contentHeight: detail.implicitHeight + 32
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: detail
                        x: 16; y: 14
                        width: 340 - 32
                        spacing: 10
                        readonly property var a: tf.current

                        RowLayout {
                            visible: !!detail.a && !tf.addMode
                            Layout.fillWidth: true
                            spacing: 14
                            Tile { name: detail.a ? detail.a.issuer : ""; icon: detail.a ? detail.a.icon : ""; size: 36 }
                            Column {
                                Layout.fillWidth: true
                                spacing: 3
                                GText { font.weight: Font.Bold; text: detail.a ? detail.a.issuer : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(13) }
                                GText { text: detail.a ? detail.a.label : ""; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
                            }
                            Rectangle {
                                width: 30; height: 30; radius: 4
                                color: Glass.rowBg
                                border.width: 0
                                Ph { anchors.centerIn: parent; icon: Glass.ic.pin; weight: detail.a && detail.a.pinned ? "fill" : "regular"; size: 16
                                     color: detail.a && detail.a.pinned ? Pal.primary : Glass.textBody }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (detail.a) tf.send({ cmd: "pin", id: detail.a.id }) }
                            }
                            Rectangle {   // edit name / username / icon (ctrl e)
                                width: 30; height: 30; radius: 4
                                color: editBtn.containsMouse ? Glass.hoverBg : Glass.rowBg
                                border.width: 0
                                UiReveal {}
                                Ph { anchors.centerIn: parent; icon: Glass.ic.pencil; size: 16; color: Glass.textBody }
                                MouseArea { id: editBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tf.startEdit() }
                            }
                        }
                        // code card
                        Inner {
                            visible: !!detail.a && !tf.addMode
                            Layout.fillWidth: true
                            Layout.preferredHeight: 104
                            readonly property color c: detail.a ? tf.phase(detail.a.remaining) : Pal.green
                            GText { anchors.horizontalCenter: parent.horizontalCenter; y: 12
                                    text: detail.a ? tf.spaced(detail.a.code) : ""; font.pixelSize: Glass.fs(34); font.weight: Font.DemiBold; font.letterSpacing: 4
                                    color: detail.a && detail.a.remaining <= 5 ? Pal.red : Glass.textPrimary }
                            Rectangle {
                                x: 14; y: 64; width: parent.width - 28; height: 6; radius: 3; color: Glass.ctrl
                                Rectangle { width: detail.a ? parent.width * detail.a.remaining / detail.a.period : 0; height: 5; radius: 3; color: parent.parent.c
                                            Behavior on width { NumberAnimation { duration: 950 } } }
                            }
                            GText { x: 14; y: 80; text: detail.a ? detail.a.remaining + " s left" : ""; color: parent.c; font.pixelSize: Glass.fs(11) }
                            GText { anchors.right: parent.right; anchors.rightMargin: 14; y: 80; font.pixelSize: Glass.fs(11); color: Glass.textMuted
                                    text: detail.a ? "next " + tf.spaced(detail.a.next) : "" }
                        }
                        RowLayout {
                            visible: !!detail.a && !tf.addMode
                            Layout.fillWidth: true
                            spacing: Glass.s2
                            UiButton {
                                Layout.fillWidth: true; size: 34
                                kind: detail.a && detail.a.remaining <= 5 ? "danger" : "primary"
                                icon: Glass.ic.copy
                                text: detail.a && detail.a.remaining <= 5 ? "copy next code" : "copy code"
                                onClicked: tf.copy(detail.a, false)
                            }
                            UiButton { Layout.fillWidth: true; size: 34; icon: Glass.ic.refresh; text: "copy next"; onClicked: tf.copy(detail.a, true) }
                        }

                        GLabel { visible: !!detail.a && !tf.addMode; Layout.fillWidth: true; Layout.topMargin: 2; icon: Glass.ic.key; tint: Pal.primary; text: "Details" }
                        GridLayout {
                            visible: !!detail.a && !tf.addMode
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: 5
                            Repeater {
                                model: detail.a ? [["type", "TOTP · RFC 6238"], ["algorithm", "HMAC-" + detail.a.algorithm],
                                                   ["digits · period", detail.a.digits + " · " + detail.a.period + " s"],
                                                   ["secret", tf.revealId === detail.a.id && tf.revealed ? tf.revealed : detail.a.masked],
                                                   ["added", detail.a.added || "—"]].reduce((x, r) => x.concat(r), []) : []
                                GText { font.weight: Font.Bold;
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: index % 2 === 1
                                    horizontalAlignment: index % 2 ? Text.AlignRight : Text.AlignLeft
                                    text: modelData
                                    color: index % 2 ? Glass.textPrimary : Glass.textMuted
                                    font.pixelSize: Glass.fs(11)
                                    elide: Text.ElideMiddle
                                }
                            }
                        }
                        // reveal the full secret for 20 s
                        GText {
                            visible: !!detail.a && !tf.addMode
                            Layout.alignment: Qt.AlignRight
                            text: tf.revealId === (detail.a ? detail.a.id : "") && tf.revealed ? "hide secret" : "reveal secret"
                            color: Pal.primary; font.pixelSize: Glass.fs(11)
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { if (tf.revealed && tf.revealId === detail.a.id) { tf.revealed = ""; tf.revealId = ""; }
                                                     else tf.send({ cmd: "reveal", id: detail.a.id }); } }
                        }

                        // ---- edit: name, username, icon ----
                        ColumnLayout {
                            visible: tf.addMode === "edit"
                            Layout.fillWidth: true
                            spacing: Glass.s2
                            GLabel { Layout.fillWidth: true; icon: Glass.ic.pencil; tint: Pal.primary; text: "Edit account"; note: "enter saves · esc cancels" }
                            RowLayout {   // live preview
                                Layout.fillWidth: true
                                Layout.bottomMargin: 4
                                spacing: 14
                                Tile { name: editIssuer.text; icon: editIcon.text.trim().toLowerCase(); size: 36 }
                                Column {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    GText { font.weight: Font.Bold; width: parent.width; elide: Text.ElideRight; text: editIssuer.text || "name"; color: editIssuer.text ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(13) }
                                    GText { width: parent.width; elide: Text.ElideRight; text: editLabel.text; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
                                }
                            }
                            GText { font.weight: Font.DemiBold; text: "name"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                            UiField { id: editIssuer; placeholder: "GitHub"
                                    input.onAccepted: tf.saveEdit(); input.Keys.onEscapePressed: tf.endEdit() }
                            GText { font.weight: Font.DemiBold; text: "username"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                            UiField { id: editLabel; placeholder: "optional"
                                    input.onAccepted: tf.saveEdit(); input.Keys.onEscapePressed: tf.endEdit() }
                            RowLayout {
                                Layout.fillWidth: true
                                GText { font.weight: Font.DemiBold; text: "icon"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                                Item { Layout.fillWidth: true }
                                GText { font.weight: Font.DemiBold;
                                    readonly property string q: editIcon.text.trim().toLowerCase()
                                    text: !q ? "auto · " + tf.autoIcon(editIssuer.text) : tf.iconByName[q] ? q : "no icon named “" + q + "”"
                                    color: q && !tf.iconByName[q] ? Pal.red : Glass.textFaint; font.pixelSize: Glass.fs(10)
                                }
                            }
                            UiField { id: editIcon; placeholder: "Phosphor icon name, e.g. github-logo · empty = auto"
                                    input.onAccepted: tf.saveEdit(); input.Keys.onEscapePressed: tf.endEdit() }
                            Flow {   // matches for what's typed (or for the name); click one to use it
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: tf.addMode === "edit" ? tf.iconMatches(editIcon.text || editIssuer.text, 12) : []
                                    Rectangle {
                                        id: chip
                                        required property var modelData
                                        readonly property bool on: editIcon.text.trim().toLowerCase() === modelData
                                        width: chipRow.implicitWidth + 14; height: 26; radius: Glass.rChip
                                        color: on ? Glass.selBg : chipArea.containsMouse ? Glass.hoverBg : Glass.rowBg
                                        border.width: 0
                                        UiReveal {}
                                        Row {
                                            id: chipRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Ph { icon: tf.glyph(chip.modelData); size: 14; color: Glass.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                                            GText { text: chip.modelData; color: Glass.textBody; font.pixelSize: Glass.fs(10); anchors.verticalCenter: parent.verticalCenter }
                                        }
                                        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: { editIcon.text = chip.modelData; editIcon.input.forceActiveFocus(); } }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: Glass.s2
                                UiButton { Layout.fillWidth: true; size: 34; kind: "primary"; icon: Glass.ic.check; text: "save"; onClicked: tf.saveEdit() }
                                UiButton { Layout.fillWidth: true; size: 34; icon: Glass.ic.x; text: "cancel"; onClicked: tf.endEdit() }
                            }
                        }

                        GLabel { visible: tf.addMode !== "edit"; Layout.fillWidth: true; Layout.topMargin: 2; icon: Glass.ic.plus; tint: Pal.primary; text: "Add account"
                                 note: tf.addMode ? "esc to go back" : "ctrl n" }
                        // menu (always shown when not in a sub-mode)
                        Repeater {
                            model: tf.addMode === "" || tf.addMode === "menu"
                                   ? [["qr", Glass.ic.qr, Pal.primary, "scan QR code on screen", "select the code with a region drag"],
                                      ["link", Glass.ic.clipboard, Pal.primary, "paste otpauth:// link", "or type the secret key by hand"]] : []
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 44
                                radius: Glass.rControl
                                color: addArea.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent"
                                Canvas {   // dashed outline
                                    anchors.fill: parent
                                    onPaint: { const g = getContext("2d"); g.reset(); g.setLineDash([4, 3]); g.strokeStyle = String(Glass.divider); g.lineWidth = 1;
                                               g.beginPath(); g.roundedRect(0.5, 0.5, width - 1, height - 1, 5, 5); g.stroke(); }
                                }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    spacing: 10
                                    Ph { icon: parent.parent.modelData[1]; weight: "duotone"; size: 17; color: parent.parent.modelData[2] }
                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        GText { font.weight: Font.Bold; text: parent.parent.parent.modelData[3]; color: Glass.textPrimary; font.pixelSize: Glass.fs(12) }
                                        GText { font.weight: Font.DemiBold; text: parent.parent.parent.modelData[4]; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                                    }
                                }
                                MouseArea { id: addArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { tf.error = ""; if (parent.modelData[0] === "qr") tf.scanQr(); else { const f = linkField; tf.addMode = "link"; f.input.forceActiveFocus(); } } }   // resolve first: the switch destroys this delegate
                            }
                        }
                        // paste link / manual
                        ColumnLayout {
                            visible: tf.addMode === "link" || tf.addMode === "manual"
                            Layout.fillWidth: true
                            spacing: Glass.s2
                            UiField { id: linkField; visible: tf.addMode === "link"; placeholder: "otpauth://totp/… or otpauth-migration://…"
                                    input.onAccepted: tf.send({ cmd: "add", uri: linkField.text })
                                    input.Keys.onEscapePressed: { tf.addMode = ""; keyCatcher.forceActiveFocus(); } }
                            GText { visible: tf.addMode === "link"; text: "no link? enter it by hand ›"; color: Pal.primary; font.pixelSize: Glass.fs(11)
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { tf.addMode = "manual"; issuerField.input.forceActiveFocus(); } } }
                            UiField { id: issuerField; visible: tf.addMode === "manual"; placeholder: "issuer (GitHub)" }
                            UiField { id: labelField; visible: tf.addMode === "manual"; placeholder: "label (personal)" }
                            UiField { id: secretField; visible: tf.addMode === "manual"; placeholder: "base32 secret (spaces ignored)"; secret: true }
                            RowLayout {
                                visible: tf.addMode === "manual"
                                Layout.fillWidth: true
                                spacing: 6
                                property string algo: "SHA1"
                                property int digits: 6
                                property int period: 30
                                id: opts
                                Repeater {
                                    model: [["SHA1", "algo"], ["SHA256", "algo"], ["SHA512", "algo"], [6, "digits"], [8, "digits"], [30, "period"], [60, "period"]]
                                    Rectangle {
                                        required property var modelData
                                        readonly property bool on: opts[modelData[1]] === modelData[0]
                                        Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 3
                                        color: on ? Glass.selBg : Glass.rowBg
                                        border.width: 0
                                        GText { font.weight: Font.Bold; anchors.centerIn: parent; text: String(parent.modelData[0]) + (parent.modelData[1] === "period" ? "s" : ""); font.pixelSize: Glass.fs(10)
                                                color: parent.on ? Glass.textPrimary : Glass.textMuted }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: opts[parent.modelData[1]] = parent.modelData[0] }
                                    }
                                }
                            }
                            UiButton {
                                Layout.fillWidth: true; size: 34; kind: "primary"
                                visible: tf.addMode === "manual"
                                icon: Glass.ic.plus; text: "check first code"
                                onClicked: tf.send({ cmd: "add", manual: { issuer: issuerField.text, label: labelField.text, secret: secretField.text,
                                                                           algorithm: opts.algo, digits: opts.digits, period: opts.period } })
                            }
                        }
                        // confirm the first code before saving
                        ColumnLayout {
                            visible: tf.addMode === "confirm"
                            Layout.fillWidth: true
                            spacing: Glass.s2
                            GText { Layout.fillWidth: true; wrapMode: Text.Wrap; color: Glass.textBody; font.pixelSize: Glass.fs(12)
                                    text: "Check that the site accepts " + (tf.pending.length === 1 ? "this code" : "these codes") + " before saving:" }
                            Repeater {
                                model: tf.pending
                                Inner {
                                    required property var modelData
                                    Layout.fillWidth: true; Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 14; spacing: 12
                                        Tile { name: parent.parent.modelData.issuer; size: 30 }
                                        GText { font.weight: Font.Bold; Layout.fillWidth: true; text: parent.parent.modelData.issuer + "  " + parent.parent.modelData.label; color: Glass.textPrimary; elide: Text.ElideRight }
                                        GText { font.weight: Font.Bold; text: tf.spaced(parent.parent.modelData.code); color: Glass.textPrimary; font.pixelSize: Glass.fs(20) }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Glass.s2
                                UiButton { Layout.fillWidth: true; size: 34; kind: "primary"; icon: Glass.ic.check; text: "it matches · save"; onClicked: tf.send({ cmd: "confirm" }) }
                                UiButton { Layout.fillWidth: true; size: 34; icon: Glass.ic.x; text: "discard"; onClicked: { tf.send({ cmd: "discard" }); tf.addMode = ""; } }
                            }
                        }
                        GText { visible: !!tf.error; Layout.fillWidth: true; wrapMode: Text.Wrap; text: tf.error; color: Pal.red; font.pixelSize: Glass.fs(11) }
                    }
                }
            }

        }
    }
}
