import QtQuick

// A few series as lines over a time window (temperatures in the usage popover), with an
// optional dashed limit line.
//   samples: [[unix time, v1, v2, ...], ...]     colors: one per series
//   lo / hi: the y range     limit: value for the dashed line (NaN = none), limitLabel
Canvas {
    property var samples: []
    property var colors: []
    property int window: 3600
    property real lo: 20
    property real hi: 95
    property real limit: NaN
    property string limitLabel: ""
    property string waitText: "collecting… one point every 30 s"

    implicitHeight: 110
    onSamplesChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const font = "px '" + Glass.font + "'";
        const top = 14, bottom = height - 2;
        const now = Date.now() / 1000, from = now - window;
        const X = t => (t - from) / window * width;
        const Y = v => bottom - (Math.max(lo, Math.min(hi, v)) - lo) / (hi - lo) * (bottom - top);

        ctx.strokeStyle = Glass.hair;
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, top + 0.5); ctx.lineTo(width, top + 0.5);
        ctx.moveTo(0, Math.round((top + bottom) / 2) + 0.5); ctx.lineTo(width, Math.round((top + bottom) / 2) + 0.5); ctx.stroke();
        ctx.strokeStyle = Glass.ctrl;
        ctx.beginPath(); ctx.moveTo(0, bottom - 0.5); ctx.lineTo(width, bottom - 0.5); ctx.stroke();
        if (!isNaN(limit)) {
            ctx.strokeStyle = Glass.red;
            ctx.globalAlpha = 0.7;
            ctx.setLineDash([3, 4]);
            ctx.beginPath(); ctx.moveTo(0, Math.round(Y(limit)) + 0.5); ctx.lineTo(width, Math.round(Y(limit)) + 0.5); ctx.stroke();
            ctx.setLineDash([]);
            ctx.globalAlpha = 1;
            ctx.font = Glass.canvasFont(9);
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "right";
            ctx.fillText(limitLabel, width, Y(limit) - 4);
        }
        for (let i = 0; i < colors.length; i++) {
            const pts = samples.filter(s => s[i + 1] !== null && s[i + 1] !== undefined);
            if (pts.length < 2) continue;
            ctx.beginPath();
            pts.forEach((s, k) => k ? ctx.lineTo(X(s[0]), Y(s[i + 1])) : ctx.moveTo(X(s[0]), Y(s[i + 1])));
            ctx.strokeStyle = colors[i];
            ctx.lineWidth = 1.5;
            ctx.stroke();
        }
        if (samples.length < 2) {
            ctx.font = Glass.canvasFont(9);
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "center";
            ctx.fillText(waitText, width / 2, (top + bottom) / 2);
        }
    }
}
