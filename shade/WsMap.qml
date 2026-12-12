import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// A workspace drawn like the screen (workspaces popover, Super+Tab switcher): the wallpaper,
// and each window at its real position as a live capture over a blurred, darkened slice of the
// wallpaper (what Hyprland's blur shows behind see-through windows like kitty).
//   ws: {windows: [{address, class, x, y, w, h}]} from scripts/workspaces.py
Item {
    id: mm
    property var ws: null
    property var mon: ({ lw: 1920, lh: 1080 })       // the workspace's monitor (logical size)
    property string wallUrl: ""
    property bool captures: false
    property bool live: false
    property int blurMax: 32
    readonly property var m: mon
    readonly property real s: Math.min(width / m.lw, height / m.lh)

    function norm(a) { return String(a || "").replace(/^0x/, "").toLowerCase(); }
    function captureHandle(addr) {          // the Wayland toplevel to capture
        const a = norm(addr), ts = ToplevelManager.toplevels.values;
        for (let i = 0; i < ts.length; i++) {
            const h = ts[i].HyprlandToplevel;
            if (h && norm(h.address) === a) return ts[i];
        }
        const hs = Hyprland.toplevels.values;
        for (let i = 0; i < hs.length; i++) if (norm(hs[i].address) === a) return hs[i].wayland || null;
        return null;
    }
    function initial(c) { return (c || "?").replace(/^org\.[a-z]+\./i, "").charAt(0); }

    Item {
        id: area
        x: (mm.width - mm.m.lw * mm.s) / 2
        y: (mm.height - mm.m.lh * mm.s) / 2
        width: mm.m.lw * mm.s
        height: mm.m.lh * mm.s
        clip: true

        Rectangle { anchors.fill: parent; color: Glass.solidBase }   // solid base: never see-through

        Image {   // the wallpaper, as on screen
            id: wallImg
            anchors.fill: parent
            source: mm.wallUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 640
            asynchronous: true
            smooth: true
        }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, wallImg.status === Image.Ready ? 0.15 : 0.35) }

        Repeater {
            model: mm.ws ? mm.ws.windows.slice().reverse() : []   // least recent first, focused on top
            Item {
                id: win
                required property var modelData
                readonly property var src: mm.captures ? mm.captureHandle(modelData.address) : null
                readonly property color c: Glass.appColor(modelData.class)
                x: modelData.x * mm.s
                y: modelData.y * mm.s
                width: Math.max(4, modelData.w * mm.s)
                height: Math.max(4, modelData.h * mm.s)
                clip: true

                Rectangle { anchors.fill: parent; color: Glass.solidRaised }   // solid base under see-through windows

                // what Hyprland's blur shows behind this window: blurred, darkened wallpaper slice
                MultiEffect {
                    x: -win.x
                    y: -win.y
                    width: area.width
                    height: area.height
                    source: wallImg
                    visible: wallImg.status === Image.Ready
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1.0
                    blurMax: mm.blurMax
                }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.28) }   // = hyprland blur brightness 0.72

                GText {
                    visible: !cap.hasContent && win.width > 24
                    anchors.centerIn: parent
                    text: mm.initial(win.modelData.class)
                    color: win.c
                    font.pixelSize: Math.max(9, Math.min(28, win.height / 3))
                }
                ScreencopyView {
                    id: cap
                    anchors.fill: parent
                    captureSource: win.src
                    live: mm.live && win.src !== null
                    visible: hasContent
                    // The capture is drawn as a plain copy, alpha included: kitty's transparent
                    // background would punch a hole through the whole popup. Rendering it into
                    // its own layer first makes it blend over the backdrop like a normal image.
                    layer.enabled: true
                }
                Rectangle {   // border, like hyprland's
                    anchors.fill: parent
                    color: "transparent"
                    radius: Math.min(Glass.rControl, win.width / 4)
                    border.width: 1
                    border.color: Glass.border
                }
            }
        }
    }
}
