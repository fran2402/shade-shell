import QtQuick

// A thin line graph for the idle screen (Idle.qml). Scales to its values unless floor / ceil are set.
Canvas {
    property var values: []
    property color tint: Glass.textPrimary
    property bool dashed: false
    property real floor: NaN
    property real ceil: NaN
    implicitHeight: 34
    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values || [];
        if (v.length < 2) return;
        const lo = isNaN(floor) ? Math.min(...v) : floor;
        const hi = Math.max(isNaN(ceil) ? Math.max(...v) : ceil, lo + 1e-6);
        const X = i => i / (v.length - 1) * width, Y = y => 2 + (hi - Math.min(hi, y)) / (hi - lo) * (height - 4);
        ctx.setLineDash(dashed ? [3, 4] : []);
        ctx.strokeStyle = tint;
        ctx.lineWidth = 1.5;
        ctx.lineJoin = "round";
        ctx.beginPath();
        v.forEach((y, i) => i ? ctx.lineTo(X(i), Y(y)) : ctx.moveTo(X(i), Y(y)));
        ctx.stroke();
    }
}
