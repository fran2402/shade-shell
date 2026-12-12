import QtQuick

// A ring gauge for the idle screen (Idle.qml): frac 0..1 of the way round, a label in the middle.
Item {
    id: ring
    property real frac: 0
    property color tint: Glass.textPrimary
    property string label: Math.round(frac * 100) + ""
    property int thickness: 5
    property int labelSize: 11
    property int labelWeight: Font.DemiBold
    property string unit: ""               // smaller, after the label, on its baseline ("%")
    implicitWidth: 50
    implicitHeight: 50
    onFracChanged: arc.requestPaint()
    onTintChanged: arc.requestPaint()
    Canvas {
        id: arc
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const r = Math.min(width, height) / 2 - ring.thickness / 2, cx = width / 2, cy = height / 2;
            ctx.lineWidth = ring.thickness;
            ctx.lineCap = "round";
            ctx.strokeStyle = Glass.ctrl;
            ctx.beginPath(); ctx.arc(cx, cy, r, 0, 2 * Math.PI); ctx.stroke();
            const f = Math.max(0, Math.min(1, ring.frac));
            if (f <= 0) return;
            ctx.strokeStyle = ring.tint;
            ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + f * 2 * Math.PI); ctx.stroke();
        }
    }
    Item {
        anchors.centerIn: parent
        width: num.width + (ring.unit ? unitText.width + 1 : 0)
        height: num.height
        GText { id: num; text: ring.label; color: Glass.textPrimary; font.pixelSize: ring.labelSize; font.weight: ring.labelWeight }
        GText {
            id: unitText
            visible: !!ring.unit
            x: num.width + 1
            anchors.baseline: num.baseline
            text: ring.unit
            color: Glass.textMuted
            font.pixelSize: Math.round(ring.labelSize * 0.45)
            font.weight: ring.labelWeight
        }
    }
}
