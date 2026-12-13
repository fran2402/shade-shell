import QtQuick

// One board of the on-screen keyboard (Osk.qml): a strip of tools over rows of keys. Touch
// is handled per finger (MultiPointTouchArea; the mouse counts as one), so rolled
// fast typing with two thumbs keeps every key. Characters go out on release (a held key opens
// its choices first; slide to one and let go), modifiers on touch, repeat keys on touch and
// again while held.
UiPanel {
    id: board
    required property var osk
    property var rows: []
    property string align: "left"           // short rows hug this side (the split's right half: right)
    property real keyH: 52
    property real toolH: 28
    property var tools: []                  // "move", "mode", "resize", "close"
    property bool resizeFromLeft: false     // the resize grip sits at the inner (left) end
    signal moveBy(real dx, real dy)
    signal moveDone()
    signal resizeBy(real dx, real dy)
    signal resizeDone()

    readonly property int gap: Math.max(4, Math.round(keyH * 0.1))
    height: toolH + rows.length * keyH + 2 * Glass.s2

    // ---- geometry: key units → px
    readonly property real maxUnits: Math.max(1, ...rows.map(r => r.reduce((a, k) => a + (k.w || 1), 0)))
    readonly property real u: keys.width / maxUnits
    readonly property var cells: {
        const out = [];
        rows.forEach((r, i) => {
            const units = r.reduce((a, k) => a + (k.w || 1), 0);
            let x = align === "right" ? maxUnits - units : 0;
            for (const k of r) { out.push({ k: k, row: i, x: x, w: k.w || 1 }); x += k.w || 1; }
        });
        return out;
    }
    function cellAt(px, py) {
        const row = Math.floor(py / keyH);
        for (let i = 0; i < cells.length; i++) {
            const c = cells[i];
            if (c.row === row && px >= c.x * u && px < (c.x + c.w) * u) return i;
        }
        return -1;
    }

    // ---- tools
    component Tool: Item {
        id: tool
        property var icon
        property bool on: false
        property int cursor: Qt.PointingHandCursor
        signal tapped()
        signal dragged(real dx, real dy)
        signal released()
        width: board.toolH * 1.4; height: board.toolH
        Rectangle {
            anchors.fill: parent
            radius: Glass.rControl
            color: ta.pressed ? Glass.hoverBg : ta.containsMouse ? Glass.raised : "transparent"
            border.width: tool.on ? Glass.selOutline : 0
            border.color: Pal.primary
            UiReveal {}
        }
        Ph { anchors.centerIn: parent; icon: tool.icon; size: Math.round(board.toolH * 0.55); color: tool.on ? Pal.primary : Glass.textBody }
        MouseArea {
            id: ta
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: tool.cursor
            property point start
            property bool moved: false
            onPressed: m => { start = mapToItem(null, m.x, m.y); moved = false; }
            onPositionChanged: m => {
                if (!pressed) return;
                const p = mapToItem(null, m.x, m.y);
                if (Math.abs(p.x - start.x) + Math.abs(p.y - start.y) > 3) moved = true;
                if (moved) tool.dragged(p.x - start.x, p.y - start.y);
            }
            onReleased: { if (moved) tool.released(); else tool.tapped(); }
        }
    }
    Item {
        id: strip
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Glass.s2 }
        height: board.toolH
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: Glass.s1
            Tool {
                visible: board.tools.indexOf("move") >= 0
                icon: Glass.ic.grip; cursor: Qt.OpenHandCursor
                onDragged: (dx, dy) => board.moveBy(dx, dy)
                onReleased: board.moveDone()
            }
            Tool {
                visible: board.tools.indexOf("mode") >= 0
                icon: Glass.ic.split; on: board.osk.store.mode === "split"
                onTapped: board.osk.toggleMode()
            }
            Tool {
                visible: board.tools.indexOf("resize") >= 0 && board.resizeFromLeft
                icon: Glass.ic.resize; cursor: Qt.SizeBDiagCursor
                onDragged: (dx, dy) => board.resizeBy(dx, dy)
                onReleased: board.resizeDone()
            }
        }
        // the modifiers in force, in words (what the next key will carry)
        GText {
            anchors.centerIn: parent
            text: ["ctrl", "super", "alt", "shift"].filter(m => board.osk.mods[m] > 0)
                      .map(m => board.osk.mods[m] === 2 ? m.toUpperCase() : m).join(" + ")
            color: Pal.primary
            font.pixelSize: Glass.fs(11)
            font.weight: Glass.wStrong
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Glass.s1
            Tool {
                visible: board.tools.indexOf("resize") >= 0 && !board.resizeFromLeft
                icon: Glass.ic.resize; cursor: Qt.SizeBDiagCursor
                onDragged: (dx, dy) => board.resizeBy(dx, dy)
                onReleased: board.resizeDone()
            }
            Tool {
                visible: board.tools.indexOf("close") >= 0
                icon: Glass.ic.close
                onTapped: board.osk.setOpen(false)
            }
        }
    }

    // ---- keys
    Item {
        id: keys
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Glass.s2 }
        height: board.rows.length * board.keyH

        property var down: ({})            // cell index -> true while a finger holds it
        property var fingers: ({})         // pointId -> cell index
        function setDown(i, on) { const d = Object.assign({}, down); if (on) d[i] = true; else delete d[i]; down = d; }

        Repeater {
            model: board.cells
            Rectangle {
                id: cap
                required property var modelData
                required property int index
                readonly property var k: modelData.k
                readonly property int modState: k.mod ? board.osk.mods[k.mod] : k.fn === "caps" ? (board.osk.mods.shift === 2 ? 2 : 0) : 0
                readonly property bool held: !!keys.down[index]
                readonly property bool special: !k.c
                x: modelData.x * board.u + board.gap / 2
                y: modelData.row * board.keyH + board.gap / 2
                width: modelData.w * board.u - board.gap
                height: board.keyH - board.gap
                radius: Glass.rControl
                color: modState === 2 ? Pal.primary : held ? Glass.hoverBg : special ? Glass.inner : Glass.raised
                border.width: modState === 1 ? Glass.selOutline : 1
                border.color: modState === 1 ? Pal.primary : Glass.soft(Glass.textPrimary, held ? 0.3 : 0.1)
                readonly property color ink: modState === 2 ? Pal.primaryInk : modState === 1 ? Pal.primary : special ? Glass.textBody : Glass.textPrimary

                GText {
                    anchors.centerIn: parent
                    visible: !cap.k.ic
                    text: cap.k.c ? board.osk.charOf(cap.k) : cap.k.l || ""
                    color: cap.ink
                    font.pixelSize: Math.round(board.keyH * (cap.special ? 0.28 : 0.38))
                    font.weight: cap.special ? Glass.wStrong : Glass.wBody
                }
                Ph {
                    anchors.centerIn: parent
                    visible: !!cap.k.ic
                    icon: cap.k.ic || null
                    size: Math.round(board.keyH * 0.36)
                    color: cap.ink
                }
                // what Shift gives on digits and symbols; a dot where holding offers more
                GText {
                    anchors { right: parent.right; top: parent.top; rightMargin: 5; topMargin: 2 }
                    visible: !!cap.k.s && !board.osk.shifted
                    text: cap.k.s || ""
                    color: Glass.textFaint
                    font.pixelSize: Math.round(board.keyH * 0.2)
                }
                Rectangle {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                    visible: (cap.k.alt || []).length > 0 && !cap.k.s
                    width: 3; height: 3; radius: 1.5
                    color: Glass.textFaint
                }
            }
        }

        // ---- held-key choices: a strip above the key; the finger's x picks one
        property int choiceFor: -1          // pointId whose key is showing choices
        property var choices: []
        property int choice: 0
        property int choiceCell: -1
        UiPanel {
            id: pop
            visible: keys.choiceFor >= 0
            z: 2
            readonly property var c: keys.choiceCell >= 0 ? board.cells[keys.choiceCell] : null
            readonly property real cellW: Math.max(board.u * 1.1, board.keyH * 0.9)
            width: keys.choices.length * cellW + 2 * Glass.s1
            height: board.keyH
            x: c ? Math.max(-Glass.s2, Math.min((c.x + c.w / 2) * board.u - width / 2, keys.width - width + Glass.s2)) : 0
            y: c ? c.row * board.keyH - height - Glass.s1 : 0
            color: Glass.solidRaised            // opaque: the keys under it must not show through
            Row {
                x: Glass.s1; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: keys.choices
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: pop.cellW; height: board.keyH - 2 * Glass.s1
                        radius: Glass.rControl
                        color: index === keys.choice ? Pal.primary : "transparent"
                        GText {
                            anchors.centerIn: parent
                            text: modelData
                            color: index === keys.choice ? Pal.primaryInk : Glass.textPrimary
                            font.pixelSize: Math.round(board.keyH * (modelData.length > 1 ? 0.26 : 0.38))
                            font.weight: modelData.length > 1 ? Glass.wStrong : Glass.wBody
                        }
                    }
                }
            }
        }
        function pickAt(px) {
            if (choiceFor < 0) return;
            choice = Math.max(0, Math.min(choices.length - 1, Math.floor((px - pop.x - Glass.s1) / pop.cellW)));
        }

        Timer {
            id: hold
            property int pointId: -1
            interval: 380
            onTriggered: {
                const i = keys.fingers[pointId];
                if (i === undefined) return;
                const k = board.cells[i].k;
                if (k.rep) { repeat.cell = i; repeat.start(); return; }
                keys.choices = board.osk.alts(k);
                keys.choice = 0;
                keys.choiceCell = i;
                keys.choiceFor = pointId;
            }
        }
        Timer {
            id: repeat
            property int cell: -1
            interval: 45
            repeat: true
            onTriggered: {
                if (Object.values(keys.fingers).indexOf(cell) < 0) { stop(); return; }
                board.osk.press(board.cells[cell].k);
            }
        }

        MultiPointTouchArea {
            anchors.fill: parent
            mouseEnabled: true
            maximumTouchPoints: 10
            onPressed: pts => {
                for (const p of pts) {
                    const i = board.cellAt(p.x, p.y);
                    if (i < 0) continue;
                    const k = board.cells[i].k;
                    const f = Object.assign({}, keys.fingers); f[p.pointId] = i; keys.fingers = f;
                    keys.setDown(i, true);
                    // modifiers, caps and repeating keys act on touch; the rest on release
                    if (k.mod || k.fn || k.rep) board.osk.press(k);
                    if (k.rep || (k.alt || []).length) { hold.pointId = p.pointId; hold.restart(); }
                }
            }
            onUpdated: pts => { for (const p of pts) if (p.pointId === keys.choiceFor) keys.pickAt(p.x); }
            onReleased: pts => {
                for (const p of pts) {
                    const i = keys.fingers[p.pointId];
                    if (i === undefined) continue;
                    const k = board.cells[i].k;
                    if (p.pointId === keys.choiceFor) {
                        const pick = keys.choices[keys.choice];
                        board.osk.send(pick, pick.length > 1);
                        keys.choiceFor = -1;
                    } else if (!k.mod && !k.fn && !k.rep) board.osk.press(k);
                    board.release(p.pointId, i);
                }
            }
            onCanceled: pts => { for (const p of pts) if (keys.fingers[p.pointId] !== undefined) board.release(p.pointId, keys.fingers[p.pointId]); }
        }
    }
    function release(pointId, i) {
        const f = Object.assign({}, keys.fingers); delete f[pointId]; keys.fingers = f;
        if (Object.values(f).indexOf(i) < 0) keys.setDown(i, false);
        if (hold.pointId === pointId) hold.stop();
        if (keys.choiceFor === pointId) keys.choiceFor = -1;
    }
}
