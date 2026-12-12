import QtQuick

// Reveal hover (Windows 10 Fluent). Over the hovered row / tile / button a soft light follows
// the cursor; and every reveal surface within `reach` of the cursor (hovered or not) lights its
// outline near it, so the light seeps across gaps onto the neighbours. Fades in and out.
// Put `UiReveal {}` as the FIRST child of the Rectangle that draws the hover (so it sits under
// the content). The fill tracks hover on `area` (default: that Rectangle); when the hover
// belongs to another item (a background Rectangle beside the row's content), set `area`.
// UiRow, UiTile, UiButton and UiIconButton have it built in. The cursor comes from Reveal
// (one tracker per window).
//   shader: shaders/reveal.frag (rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150"
//   --hlsl 50 --msl 12 -o shaders/reveal.frag.qsb shaders/reveal.frag)
ShaderEffect {
    id: r
    enabled: Glass.reveal
    property Item area: parent
    property real radius: parent ? parent.radius || 0 : 0
    property real border: parent && parent.border && parent.border.width > 0 ? parent.border.width : 1
    property real reach: Glass.revealReach
    property color glow: Glass.revealGlow
    property color edge: Glass.revealEdge
    readonly property bool hovered: hover.hovered

    // the window's cursor (Reveal) in this item's coordinates; kept while fading out
    readonly property var win: Reveal.tracker(r.Window.contentItem)
    property point mouse: Qt.point(-1e4, -1e4)
    readonly property bool near: {
        if (!enabled || !win || !win.hovered || !parent || !parent.visible) return false;
        const p = mapFromItem(win.parent, win.point.position);
        const dx = Math.max(0, -p.x, p.x - width), dy = Math.max(0, -p.y, p.y - height);
        return dx * dx + dy * dy < reach * reach;
    }
    onNearChanged: track()
    Connections {
        target: r.near ? r.win : null
        function onPointChanged() { r.track(); }
    }
    function track() { if (near) mouse = mapFromItem(win.parent, win.point.position); }

    property real fillStrength: hover.hovered && enabled ? 1 : 0
    property real edgeStrength: near ? 1 : 0
    readonly property size size: Qt.size(width, height)

    anchors.fill: parent
    visible: fillStrength > 0 || edgeStrength > 0
    fragmentShader: "shaders/reveal.frag.qsb"

    Behavior on fillStrength { enabled: !Glass.reducedMotion; NumberAnimation { duration: Glass.motionMs * 2; easing.type: Easing.OutCubic } }
    Behavior on edgeStrength { enabled: !Glass.reducedMotion; NumberAnimation { duration: Glass.motionMs * 2; easing.type: Easing.OutCubic } }

    // the fill: on the area, not on this item (the area stays hovered while any child is)
    HoverHandler { id: hover; parent: r.area }
}
