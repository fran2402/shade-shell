import QtQuick

// A price sparkline (search preview: stocks, crypto): the line, a soft fill under it, and a
// dashed line at the reference (yesterday's close). Green when above it, red when below.
//   values: [..]     ref: reference level (NaN = first value)
Canvas {
    property var values: []
    property real ref: NaN
    implicitHeight: 90
    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values || [];
        if (v.length < 2) return;
        const r = isNaN(ref) ? v[0] : ref;
        const lo = Math.min(r, ...v), hi = Math.max(r, ...v), span = Math.max(1e-9, hi - lo);
        const X = i => i / (v.length - 1) * width, Y = y => 4 + (hi - y) / span * (height - 8);
        const col = v[v.length - 1] >= r ? Glass.green : Glass.red;
        ctx.setLineDash([3, 4]);
        ctx.strokeStyle = Glass.divider;
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, Y(r)); ctx.lineTo(width, Y(r)); ctx.stroke();
        ctx.setLineDash([]);
        ctx.beginPath();
        v.forEach((y, i) => i ? ctx.lineTo(X(i), Y(y)) : ctx.moveTo(X(i), Y(y)));
        ctx.lineTo(width, height); ctx.lineTo(0, height); ctx.closePath();
        const g = ctx.createLinearGradient(0, 0, 0, height);
        g.addColorStop(0, Qt.rgba(col.r, col.g, col.b, 0.3));
        g.addColorStop(1, Qt.rgba(col.r, col.g, col.b, 0));
        ctx.fillStyle = g;
        ctx.fill();
        ctx.beginPath();
        v.forEach((y, i) => i ? ctx.lineTo(X(i), Y(y)) : ctx.moveTo(X(i), Y(y)));
        ctx.strokeStyle = col;
        ctx.lineWidth = 2;
        ctx.stroke();
    }
}
