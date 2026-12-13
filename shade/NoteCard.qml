import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// A sticky note on the desk (Desk.qml): dragged by its top strip (snapping to the desk grid,
// like every widget), resized from the bottom-right corner (snaps too), recoloured and typed into.
// Frosted glass tinted in the note's colour (blurred by the shade-blur layer rule, darkened like
// the other widgets). Hover the strip for colours, a custom one (opens the colour picker),
// + (new note) and × (click twice to delete). The strip lies over the text, which starts at the top.
// Out of editing the note shows rendered: Markdown with LaTeX maths ($…$, $$…$$, \(…\), \[…\]),
// by pandoc + scripts/notemath.lua (equations typeset by latex + dvipng, cached in
// ~/.cache/shade/math). Click it to edit the source again; Esc or clicking away renders it.
// Stored in the desk layout (desk.json) as {kind: "note", x, y, w, h, color, text}.
Rectangle {
    id: note
    required property var desk
    required property string itemId
    required property var host                // the DeskItem around it: moves it

    readonly property var it: desk.find(itemId) || ({})
    readonly property color tint: desk.tintOf(it.color)
    readonly property bool customColor: !!it.color && !desk.noteColors[it.color]

    // live size while resizing; saved (snapped) on release
    property real pw: it.w || 264
    property real ph: it.h || 216
    // a size from elsewhere (the desk's edit-mode corner) replaces the local one
    onItChanged: { pw = it.w || 264; ph = it.h || 216; }
    implicitWidth: Math.round(pw)
    implicitHeight: Math.round(ph)
    function saveSize() {
        pw = Math.max(desk.kinds.note.min[0], desk.snap(pw));
        ph = Math.max(desk.kinds.note.min[1], desk.snap(ph));
        desk.update(itemId, { w: pw, h: ph });
    }

    // ---- rendered view (Markdown + maths), refreshed whenever editing ends
    property string html: ""
    property string htmlFor: ""               // the text `html` was rendered from
    readonly property string fg: String(Glass.textPrimary)
    onFgChanged: renderNote(true)
    function renderNote(force) {
        const t = edit.text;
        if (!t.trim()) { html = ""; htmlFor = t; return; }
        if (!force && t === htmlFor) return;
        if (t !== htmlFor) html = "";         // the source shows until the new render lands
        md.running = false;
        md.command = ["sh", "-c",
            "printf '%s' \"$1\" | pandoc -f markdown+hard_line_breaks+tex_math_single_backslash -t html --lua-filter \"$2\"",
            "sh", t, Quickshell.shellDir + "/scripts/notemath.lua"];
        md.running = true;
    }
    Process {
        id: md
        environment: ({ NOTE_FG: note.fg, NOTE_PX: String(Glass.fsLarge + 1) })
        stdout: StdioCollector {
            id: mdOut
            onStreamFinished: {
                const t = md.command[4];
                // no top margins: the first line sits where the editor's does
                if (t === edit.text && mdOut.text.trim()) { note.html = "<style>p, ul, ol, pre, blockquote, h1, h2, h3 { margin-top: 0 }</style>" + mdOut.text; note.htmlFor = t; }
            }
        }
    }

    radius: Glass.rControl
    // dark tint: the colour over the blurred, darkened wallpaper, never a solid paper
    // one colour, ribbon included: a thin layer of a saturated tint, so the frosted blur
    // shows through; the colour reads from the tint and the coloured edge
    color: Qt.rgba(note.tint.r, note.tint.g, note.tint.b, 0.26)
    border.width: Glass.borderWidth
    border.color: Qt.rgba(note.tint.r, note.tint.g, note.tint.b, 0.85)
    HoverHandler { id: hover }

    // ---- top strip: drag handle + tools
    Rectangle {
        id: strip
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Glass.borderWidth }
        height: 26
        radius: Glass.rControl
        // over the text, which starts at the top: a dark band of the tint while the tools show
        color: hover.hovered ? Qt.rgba(note.tint.r * 0.22, note.tint.g * 0.22, note.tint.b * 0.22, 0.94) : "transparent"
        z: 1

        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point start; property point from
            property bool moved: false
            onPressed: mouse => { start = mapToItem(null, mouse.x, mouse.y); moved = false; }
            onPositionChanged: mouse => {
                const p = mapToItem(null, mouse.x, mouse.y);
                if (Math.abs(p.x - start.x) + Math.abs(p.y - start.y) > 3) moved = true;
                if (moved) note.host.dragTo(p.x - start.x, p.y - start.y, p);
            }
            // a click that didn't drag edits, as it would on the text under the strip
            onReleased: mouse => { if (moved) note.host.dragEnd(mapToItem(null, mouse.x, mouse.y)); else if (!edit.activeFocus) { edit.forceActiveFocus(); edit.cursorPosition = edit.length; } }
        }
        Ph { weight: "bold"; x: 8; anchors.verticalCenter: parent.verticalCenter; visible: hover.hovered; icon: Glass.ic.grip; color: note.tint; size: 14}

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            visible: hover.hovered
            Repeater {
                model: Object.keys(note.desk.noteColors)
                Rectangle {
                    required property string modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12; height: 12; radius: 6
                    color: note.desk.noteColors[modelData]
                    border.width: note.it.color === modelData ? 2 : 0
                    border.color: Glass.textPrimary
                    MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: note.desk.update(note.itemId, { color: parent.modelData }) }
                }
            }
            // custom colour: the colour picker, opened for this note
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16; radius: 8
                color: note.customColor ? note.tint : "transparent"
                border.width: note.customColor ? 2 : 0
                border.color: Glass.textPrimary
                Ph {
                    anchors.centerIn: parent
                    visible: !note.customColor
                    icon: Glass.ic.palette; weight: "bold"; size: 13
                    color: customArea.containsMouse ? Glass.textPrimary : Glass.textBody
                }
                MouseArea {
                    id: customArea
                    anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: note.desk.shell.colorPicker.choose("Use for note", String(note.tint),
                                   hex => note.desk.update(note.itemId, { color: hex }))
                }
            }
            Item { width: 4; height: 1 }
            Ph {
                weight: "bold"
                icon: Glass.ic.plus; color: addArea.containsMouse ? Glass.textPrimary : Glass.textBody; size: 13
                MouseArea { id: addArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: note.desk.addNote(note.it) }
            }
            Ph {
                weight: "bold"
                id: del
                property bool armed: false
                icon: Glass.ic.close; color: armed ? Glass.red : (delArea.containsMouse ? Glass.textPrimary : Glass.textBody); size: 13
                Timer { id: disarm; interval: 2000; onTriggered: del.armed = false }
                MouseArea {
                    id: delArea
                    anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (del.armed || !edit.text) note.desk.remove(note.itemId);
                        else { del.armed = true; disarm.restart(); }
                    }
                }
            }
        }
    }

    // ---- the note
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 10 }
        contentHeight: view.visible ? view.implicitHeight : edit.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        TextEdit {
            id: edit
            width: flick.width
            opacity: view.visible ? 0 : 1      // hidden, not invisible: it must still take focus
            wrapMode: TextEdit.Wrap
            color: Glass.textPrimary
            selectionColor: Qt.rgba(note.tint.r, note.tint.g, note.tint.b, 0.45)
            font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
            font.pixelSize: Glass.fsLarge + 1
            Component.onCompleted: { text = note.it.text || ""; note.renderNote(); }
            onActiveFocusChanged: if (!activeFocus) note.renderNote()
            onTextChanged: if (activeFocus) saveText.restart()
            onCursorRectangleChanged: flick.contentY = Math.max(0, Math.min(cursorRectangle.y, contentHeight - flick.height))
            Keys.onEscapePressed: focus = false
            GText { visible: !edit.text && !edit.activeFocus; text: "Write something…"; color: Glass.textFaint; font.pixelSize: Glass.fsLarge + 1 }
        }
        Text {
            id: view
            width: flick.width
            visible: !edit.activeFocus && note.html !== "" && note.htmlFor === edit.text
            textFormat: Text.RichText
            text: note.html
            wrapMode: Text.Wrap
            color: Glass.textPrimary
            linkColor: note.tint
            font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
            font.pixelSize: Glass.fsLarge + 1
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
        MouseArea {
            anchors.fill: parent
            visible: !edit.activeFocus
            acceptedButtons: view.hoveredLink ? Qt.NoButton : Qt.LeftButton
            cursorShape: Qt.IBeamCursor
            onClicked: { edit.forceActiveFocus(); edit.cursorPosition = edit.length; }
        }
    }
    Timer { id: saveText; interval: 500; onTriggered: note.desk.update(note.itemId, { text: edit.text }) }

    // ---- resize from the corner
    Ph {
        weight: "bold"
        anchors { right: parent.right; bottom: parent.bottom; margins: 5 }
        icon: Glass.ic.resize
        rotation: 90
        color: Glass.tick
        size: 12
        visible: hover.hovered
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            cursorShape: Qt.SizeFDiagCursor
            property point start; property size from
            onPressed: mouse => { start = mapToItem(null, mouse.x, mouse.y); from = Qt.size(note.pw, note.ph); }
            onPositionChanged: mouse => {
                const p = mapToItem(null, mouse.x, mouse.y);
                note.pw = Math.max(180, from.width + p.x - start.x);
                note.ph = Math.max(120, from.height + p.y - start.y);
            }
            onReleased: note.saveSize()
        }
    }
}
