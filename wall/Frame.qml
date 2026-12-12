import QtQuick
import QtQuick.Effects

// One monitor's wallpaper: the image cover-scaled to the screen, blurred everywhere,
// with a sharp rounded "window" where your windows live, outlined like a Hyprland border.
//   reserved = [left, top, right, bottom] px the bars reserve (from hyprctl monitors)
Item {
    id: frame

    property url source
    property var reserved: [0, 0, 0, 0]
    property int gap: 8
    property var adjust: [0, 0, 0, 0]  // extra px per side [left, top, right, bottom]; negative = closer to the edge
    property real blur: 1.0           // 0..1 of blurMax
    property int blurMax: 64
    property url frost                // pre-blurred image (Hyprland's blur), used instead when it fits
    property real frostAspect: 0      // its width / height
    property real dim: 0.04           // how much darker the blurred margin is
    property color outline: "#aa959ba4"
    property int outlineWidth: 2
    property int rounding: 5

    readonly property real l: Math.max(0, (reserved[0] || 0) + gap + (adjust[0] || 0))
    readonly property real t: Math.max(0, (reserved[1] || 0) + gap + (adjust[1] || 0))
    readonly property real r: Math.max(0, (reserved[2] || 0) + gap + (adjust[2] || 0))
    readonly property real b: Math.max(0, (reserved[3] || 0) + gap + (adjust[3] || 0))

    Rectangle { anchors.fill: parent; color: "#16161a" }   // until the image has loaded

    Image {
        id: img
        anchors.fill: parent
        source: frame.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
        mipmap: true
        visible: false
    }

    Image {
        id: frostImg
        anchors.fill: parent
        source: frame.frost
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
        visible: false
    }
    readonly property bool useFrost: frostImg.status === Image.Ready && height > 0
        && Math.abs(frostAspect - width / height) < 0.01

    // blurred margin (whole screen; the sharp window is drawn on top)
    MultiEffect {
        anchors.fill: parent
        source: frame.useFrost ? frostImg : img
        autoPaddingEnabled: false
        blurEnabled: !frame.useFrost
        blur: frame.blur
        blurMax: frame.blurMax
        blurMultiplier: 1.0
        brightness: -frame.dim
        visible: frame.useFrost || img.status === Image.Ready
    }

    // rounded mask for the sharp window
    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle {
            x: frame.l
            y: frame.t
            width: frame.width - frame.l - frame.r
            height: frame.height - frame.t - frame.b
            radius: frame.rounding
            color: "white"
        }
    }

    MultiEffect {
        anchors.fill: parent
        source: img
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        visible: img.status === Image.Ready
    }

    // outline, same as hyprland's active_border / border_size / rounding
    Rectangle {
        x: frame.l
        y: frame.t
        width: frame.width - frame.l - frame.r
        height: frame.height - frame.t - frame.b
        radius: frame.rounding
        color: "transparent"
        border.width: frame.outlineWidth
        border.color: frame.outline
    }
}
