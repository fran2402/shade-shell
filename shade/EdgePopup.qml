import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// A popup that grows out of the wallpaper frame (wall config): its body is the frame's own
// blurred wallpaper, sampled at the same screen position so it is seamless with the band
// behind the bars; the frame outline continues around it, with concave fillets where it
// joins the frame edge. It slides out of the edge when opened and back in when closed.
//
//   edge     "top" | "bottom" | "left" | "right" — the frame edge it grows from, or a corner
//            "top-left" | "top-right" | "bottom-left" | "bottom-right" — attached along both edges
//   along    edges only: centre along that edge (screen px from the left / top); -1 = far end
//   bodyLength × bodyDepth   size of the body: along the edge × into the window
//            (corners: width × height)
//   pad      inset of the content inside the body
//   cutout   an item of the content to leave see-through and click-through (a window placed
//            behind it shows and takes the input); cutoutScreen is its rectangle on the screen
// Children are the content; they fill the body minus `pad`.
PanelWindow {
    id: w

    property bool open: false
    property string edge: "top"
    property real along: -1
    property real bodyLength: 320
    property real bodyDepth: 200
    property int pad: 0
    property string namespace: "shade-edge"
    property bool exclusiveFocus: false         // Exclusive (utilities) vs OnDemand (popovers)
    property bool grabFocus: true               // click outside → dismissed()
    default property alias contentData: inner.data
    readonly property alias body: inner
    signal dismissed()
    signal opened()

    // ---- geometry ----
    readonly property var fb: WallFrame.bandsFor(w.screen)
    readonly property bool corner: edge.indexOf("-") > 0
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool atLeft: edge === "left" || edge.endsWith("-left")
    readonly property bool atTop: edge === "top" || edge.startsWith("top-")
    readonly property int fillet: Glass.popFillet
    readonly property int radius: Glass.popRadius
    readonly property real ow: WallFrame.outlineWidth
    readonly property real o: ow / 2                                 // stroke centre on the frame line
    readonly property real lenW: corner ? bodyLength + fillet : bodyLength + 2 * fillet   // window size along the edge (corner: width)
    readonly property real depW: corner ? bodyDepth + fillet : bodyDepth                 // into the frame (corner: height)
    // edges: the inner span, kept `inset` clear of the frame's corners, and where the popup sits on it
    property int inset: Glass.s5
    readonly property real spanLo: (vertical ? fb.T : fb.L) + WallFrame.rounding + inset
    readonly property real spanHi: (vertical ? fb.H - fb.B : fb.W - fb.R) - WallFrame.rounding - inset
    readonly property real start: {
        const want = along < 0 ? spanHi - lenW : along - lenW / 2;
        return Math.round(Math.max(spanLo, Math.min(spanHi - lenW, want)));
    }
    readonly property real winW: vertical ? depW : lenW
    readonly property real winH: vertical ? lenW : depW
    // window origin on the screen
    readonly property real winX: corner ? (atLeft ? fb.L : fb.W - fb.R - winW)
                               : edge === "left" ? fb.L : edge === "right" ? fb.W - fb.R - winW : start
    readonly property real winY: corner ? (atTop ? fb.T : fb.H - fb.B - winH)
                               : edge === "top" ? fb.T : edge === "bottom" ? fb.H - fb.B - winH : start

    // ---- open / close: slide out of the edge (corners: out of the corner) ----
    property real reveal: 0
    visible: open || reveal > 0
    onOpenChanged: {
        anim.stop();
        anim.to = open ? 1 : 0;
        anim.duration = Glass.reducedMotion ? 1 : (open ? Glass.openMs + 60 : Glass.closeMs + 40);
        anim.easing.type = open ? Easing.OutCubic : Easing.InCubic;
        anim.start();
        if (open) w.opened();
    }
    NumberAnimation { id: anim; target: w; property: "reveal" }

    anchors { top: true; left: true }
    margins { top: winY; left: winX }
    exclusionMode: ExclusionMode.Ignore
    // input: everything but the cutout
    mask: Region {
        item: fullArea
        Region {
            intersection: Intersection.Subtract
            x: w.cutoutRect.x; y: w.cutoutRect.y
            width: w.cutoutOpen ? w.cutoutRect.width : 0; height: w.cutoutOpen ? w.cutoutRect.height : 0
        }
    }
    implicitWidth: winW
    implicitHeight: winH
    color: "transparent"
    WlrLayershell.namespace: w.namespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None
                                 : exclusiveFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    // revealed body size (never smaller than the corners need)
    readonly property real minBody: ow + fillet + radius + ow
    readonly property real dep: Math.max(minBody, bodyDepth * reveal)          // edges: depth · corners: height
    readonly property real wid: Math.max(minBody, bodyLength * reveal)         // corners: width

    // The shape is written in a canonical frame — edges: `a` along the top edge, `d` down into
    // the window; corners: the top-left corner, `u` right, `v` down — then mapped onto the real
    // edge / corner. Mirrored mappings flip the arcs' sweep.
    function map(u, v) {
        if (corner) return Qt.point(atLeft ? u : winW - u, atTop ? v : winH - v);
        return edge === "top" ? Qt.point(u, v) : edge === "bottom" ? Qt.point(u, winH - v)
             : edge === "left" ? Qt.point(v, u) : Qt.point(winW - v, u);
    }
    readonly property bool mirrored: corner ? atLeft !== atTop : (edge === "bottom" || edge === "left")
    function svg(cmds) {
        let out = "";
        for (const c of cmds) {
            if (c[0] === "Z") { out += "Z "; continue; }
            const p = map(c[1], c[2]);
            if (c[0] === "A") out += "A " + c[3] + " " + c[3] + " 0 0 " + ((c[4] !== mirrored) ? 1 : 0) + " " + p.x + " " + p.y + " ";
            else out += c[0] + " " + p.x + " " + p.y + " ";
        }
        return out;
    }
    // [cmd, u, v, radius, clockwise]
    readonly property var fillCmds: {
        const F = fillet, R = radius, q = o;
        if (corner) {
            const W = wid, H = dep;
            return [["M", 0, 0], ["L", W + F, 0], ["L", W + F, q], ["A", W, q + F, F, false],
                    ["L", W, H - R], ["A", W - R, H, R, true], ["L", q + F, H], ["A", q, H + F, F, false],
                    ["L", 0, H + F], ["Z", 0, 0]];
        }
        const L = lenW, D = dep;
        return [["M", 0, 0], ["L", L, 0], ["L", L, q], ["A", L - F, q + F, F, false],
                ["L", L - F, D - q - R], ["A", L - F - R, D - q, R, true], ["L", F + R, D - q],
                ["A", F, D - q - R, R, true], ["L", F, q + F], ["A", 0, q, F, false], ["Z", 0, 0]];
    }
    readonly property var lineCmds: {
        const F = fillet, R = radius, q = o;
        if (corner) {
            const W = wid, H = dep;
            return [["M", W + F, q], ["A", W, q + F, F, false], ["L", W, H - R], ["A", W - R, H, R, true],
                    ["L", q + F, H], ["A", q, H + F, F, false]];
        }
        const L = lenW, D = dep;
        return [["M", 0, q], ["A", F, q + F, F, true], ["L", F, D - q - R], ["A", F + R, D - q, R, false],
                ["L", L - F - R, D - q], ["A", L - F, D - q - R, R, false], ["L", L - F, q + F], ["A", L, q, F, true]];
    }

    // ---- body: the frame's blurred wallpaper (as Hyprland blurs it), masked to the popup shape ----
    Item {
        id: wallLayer
        anchors.fill: parent
        visible: false
        layer.enabled: true
        clip: true
        Image {
            id: img
            x: -w.winX
            y: -w.winY
            width: w.fb.W
            height: w.fb.H
            // Hyprland's blur baked (WallFrame.frostUrl) when it fits this screen, else blurred below
            readonly property bool frosted: WallFrame.frostUrl !== "" && w.fb.H > 0
                && Math.abs(WallFrame.frostAspect - w.fb.W / w.fb.H) < 0.01
            source: frosted ? WallFrame.frostUrl : WallFrame.wallUrl
            cache: !frosted
            sourceSize: Qt.size(w.fb.W, w.fb.H)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            visible: false
        }
        MultiEffect {
            x: img.x; y: img.y; width: img.width; height: img.height
            source: img
            autoPaddingEnabled: false
            blurEnabled: !img.frosted
            blur: WallFrame.blur
            blurMax: WallFrame.blurMax
            blurMultiplier: 1.0
            brightness: -WallFrame.dim
        }
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "white"
                strokeColor: "transparent"
                strokeWidth: 0
                fillRule: ShapePath.OddEvenFill          // the cutout's subpath makes a hole
                PathSvg { path: w.svg(w.fillCmds) + w.holeSvg }
            }
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: wallLayer
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    // ---- the frame outline, continued around the popup ----
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Glass.border          // Settings → Appearance → Outline color, as the frame and windows
            strokeWidth: w.ow
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: w.svg(w.lineCmds) }
        }
    }

    // ---- content: slides with the body, clipped to it ----
    Item {
        id: clipper
        // the body rectangle (edges: between the fillets), cut to what is revealed
        readonly property point p0: w.corner ? w.map(0, 0) : w.map(w.fillet, 0)
        readonly property point p1: w.corner ? w.map(w.wid, w.dep) : w.map(w.lenW - w.fillet, w.dep)
        x: Math.min(p0.x, p1.x); y: Math.min(p0.y, p1.y)
        width: Math.abs(p1.x - p0.x); height: Math.abs(p1.y - p0.y)
        clip: w.reveal < 1
        Item {
            id: inner
            // full-size content, pushed back toward the edge / corner by what is not revealed yet
            readonly property real hideD: w.bodyDepth - w.dep
            readonly property real hideL: w.corner ? w.bodyLength - w.wid : 0
            readonly property real fullW: w.vertical ? w.bodyDepth : w.bodyLength
            readonly property real fullH: w.vertical ? w.bodyLength : w.bodyDepth
            x: w.pad - (w.atLeft ? (w.corner ? hideL : w.vertical ? hideD : 0) : 0)
            y: w.pad - (w.atTop ? hideD : 0)
            width: fullW - 2 * w.pad
            height: fullH - 2 * w.pad
            opacity: Math.min(1, w.reveal * 1.6)
        }
    }

    // ---- cutout ----
    property Item cutout: null
    property real cutoutRadius: 0
    property bool cutoutOpen: true                         // measured always, see-through only while open
    property rect cutoutRect: Qt.rect(0, 0, 0, 0)          // window coordinates; empty = none
    readonly property rect cutoutScreen: Qt.rect(fb.x + winX + cutoutRect.x, fb.y + winY + cutoutRect.y,
                                                 cutoutRect.width, cutoutRect.height)
    // layouts move it without telling anyone: measure it again while shown (only once fully out)
    function updateCutout() {
        const r = cutout && cutout.visible && reveal >= 1 && cutout.width > 0
                ? cutout.mapToItem(null, 0, 0, cutout.width, cutout.height) : Qt.rect(0, 0, 0, 0);
        const q = Qt.rect(Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height));
        if (q.x !== cutoutRect.x || q.y !== cutoutRect.y || q.width !== cutoutRect.width || q.height !== cutoutRect.height)
            cutoutRect = q;
    }
    Timer { interval: 200; repeat: true; triggeredOnStart: true; running: w.visible; onTriggered: w.updateCutout() }
    readonly property string holeSvg: {
        const r = cutoutRect, k = Math.min(cutoutRadius, r.width / 2, r.height / 2);
        if (!cutoutOpen || r.width <= 0 || r.height <= 0) return "";
        const x0 = r.x, y0 = r.y, x1 = r.x + r.width, y1 = r.y + r.height;
        return "M " + (x0 + k) + " " + y0 + " L " + (x1 - k) + " " + y0 + " A " + k + " " + k + " 0 0 1 " + x1 + " " + (y0 + k)
             + " L " + x1 + " " + (y1 - k) + " A " + k + " " + k + " 0 0 1 " + (x1 - k) + " " + y1
             + " L " + (x0 + k) + " " + y1 + " A " + k + " " + k + " 0 0 1 " + x0 + " " + (y1 - k)
             + " L " + x0 + " " + (y0 + k) + " A " + k + " " + k + " 0 0 1 " + (x0 + k) + " " + y0 + " Z";
    }
    Item { id: fullArea; anchors.fill: parent }

    HyprlandFocusGrab {
        active: w.open && w.grabFocus
        windows: [w]
        onCleared: w.dismissed()
    }
}
