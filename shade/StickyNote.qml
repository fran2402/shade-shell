import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// One sticky note (Stickies.qml), dragged by its top strip and resized from the bottom-right
// corner. Its window spans the screen but only takes input (and blur) where the note is:
// moving or resizing a layer surface lags a frame, which makes pointer deltas run away, so the
// window stays put and only the note moves inside it. Frosted glass tinted in the note's colour (blurred by
// the shade-blur layer rule, darkened like the other widgets). Hover the strip for colours,
// a custom one (opens the colour picker), + (new note) and × (click twice to delete). The strip
// lies over the text, which starts at the top.
// Out of editing the note shows rendered: Markdown with LaTeX maths ($…$, $$…$$, \(…\), \[…\]),
// by pandoc + scripts/notemath.lua (equations typeset by latex + dvipng, cached in
// ~/.cache/shade/math). Click it to edit the source again; Esc or clicking away renders it.
PanelWindow {
    id: win
    required property string modelData        // the note's id
    required property var stickies

    readonly property var note: stickies.find(modelData) || ({})
    readonly property color tint: stickies.tintOf(note.color)
    readonly property bool customColor: !!note.color && !stickies.colors[note.color]

    // live geometry while dragging / resizing; saved on release
    property real px: note.x || 0
    property real py: note.y || 0
    property real pw: note.w || 260
    property real ph: note.h || 220

    screen: Quickshell.screens[0]
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore       // x, y are screen coordinates
    exclusiveZone: 0
    color: "transparent"
    mask: Region { item: body }

    WlrLayershell.namespace: "shade-desk"     // blurred via hyprland's shade-blur rule
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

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
        environment: ({ NOTE_FG: win.fg, NOTE_PX: String(Glass.fsLarge + 1) })
        stdout: StdioCollector {
            id: mdOut
            onStreamFinished: {
                const t = md.command[4];
                // no top margins: the first line sits where the editor's does
                if (t === edit.text && mdOut.text.trim()) { win.html = "<style>p, ul, ol, pre, blockquote, h1, h2, h3 { margin-top: 0 }</style>" + mdOut.text; win.htmlFor = t; }
            }
        }
    }

    function save() { stickies.update(modelData, { x: Math.round(px), y: Math.round(py), w: Math.round(pw), h: Math.round(ph) }); }

    Rectangle {
        id: body
        x: Math.round(win.px)
        y: Math.round(win.py)
        width: Math.round(win.pw)
        height: Math.round(win.ph)
        radius: Glass.rControl
        // dark tint: the colour over the blurred, darkened wallpaper, never a solid paper
        // one colour, ribbon included: a thin layer of a saturated tint, so the frosted blur
        // shows through; the colour reads from the tint and the coloured edge
        color: Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.26)
        border.width: Glass.borderWidth
        border.color: Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.85)
        HoverHandler { id: hover }

        // ---- top strip: drag handle + tools
        Rectangle {
            id: strip
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Glass.borderWidth }
            height: 26
            radius: Glass.rControl
            // over the text, which starts at the top: a dark band of the tint while the tools show
            color: hover.hovered ? Qt.rgba(win.tint.r * 0.22, win.tint.g * 0.22, win.tint.b * 0.22, 0.94) : "transparent"
            z: 1

            MouseArea {
                anchors.fill: parent
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point start; property point from
                property bool moved: false
                onPressed: mouse => { start = mapToItem(null, mouse.x, mouse.y); from = Qt.point(win.px, win.py); moved = false; }
                onPositionChanged: mouse => {
                    const p = mapToItem(null, mouse.x, mouse.y);
                    if (Math.abs(p.x - start.x) + Math.abs(p.y - start.y) > 3) moved = true;
                    win.px = Math.max(0, Math.min(win.width - win.pw, from.x + p.x - start.x));
                    win.py = Math.max(0, Math.min(win.height - win.ph, from.y + p.y - start.y));
                }
                // a click that didn't drag edits, as it would on the text under the strip
                onReleased: { if (moved) win.save(); else if (!edit.activeFocus) { edit.forceActiveFocus(); edit.cursorPosition = edit.length; } }
            }
            Ph { weight: "bold"; x: 8; anchors.verticalCenter: parent.verticalCenter; visible: hover.hovered; icon: Glass.ic.grip; color: win.tint; size: 14}

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                visible: hover.hovered
                Repeater {
                    model: Object.keys(win.stickies.colors)
                    Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12; height: 12; radius: 6
                        color: win.stickies.colors[modelData]
                        border.width: win.note.color === modelData ? 2 : 0
                        border.color: Glass.textPrimary
                        MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: win.stickies.update(win.modelData, { color: parent.modelData }) }
                    }
                }
                // custom colour: the colour picker, opened for this note
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; radius: 8
                    color: win.customColor ? win.tint : "transparent"
                    border.width: win.customColor ? 2 : 0
                    border.color: Glass.textPrimary
                    Ph {
                        anchors.centerIn: parent
                        visible: !win.customColor
                        icon: Glass.ic.palette; weight: "bold"; size: 13
                        color: customArea.containsMouse ? Glass.textPrimary : Glass.textBody
                    }
                    MouseArea {
                        id: customArea
                        anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: win.stickies.shell.colorPicker.choose("Use for note", String(win.tint),
                                       hex => win.stickies.update(win.modelData, { color: hex }))
                    }
                }
                Item { width: 4; height: 1 }
                Ph {
                    weight: "bold"
                    icon: Glass.ic.plus; color: addArea.containsMouse ? Glass.textPrimary : Glass.textBody; size: 13
                    MouseArea { id: addArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.stickies.add({ x: win.px, y: win.py }) }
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
                            if (del.armed || !edit.text) win.stickies.remove(win.modelData);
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
                selectionColor: Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.45)
                font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                font.pixelSize: Glass.fsLarge + 1
                Component.onCompleted: { text = win.note.text || ""; win.renderNote(); }
                onActiveFocusChanged: if (!activeFocus) win.renderNote()
                onTextChanged: if (activeFocus) saveText.restart()
                onCursorRectangleChanged: flick.contentY = Math.max(0, Math.min(cursorRectangle.y, contentHeight - flick.height))
                Keys.onEscapePressed: focus = false
                GText { visible: !edit.text && !edit.activeFocus; text: "Write something…"; color: Glass.textFaint; font.pixelSize: Glass.fsLarge + 1 }
            }
            Text {
                id: view
                width: flick.width
                visible: !edit.activeFocus && win.html !== "" && win.htmlFor === edit.text
                textFormat: Text.RichText
                text: win.html
                wrapMode: Text.Wrap
                color: Glass.textPrimary
                linkColor: win.tint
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
        Timer { id: saveText; interval: 500; onTriggered: win.stickies.update(win.modelData, { text: edit.text }) }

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
                onPressed: mouse => { start = mapToItem(null, mouse.x, mouse.y); from = Qt.size(win.pw, win.ph); }
                onPositionChanged: mouse => {
                    const p = mapToItem(null, mouse.x, mouse.y);
                    win.pw = Math.max(180, Math.min(win.width - win.px, from.width + p.x - start.x));
                    win.ph = Math.max(120, Math.min(win.height - win.py, from.height + p.y - start.y));
                }
                onReleased: win.save()
            }
        }
    }
}
