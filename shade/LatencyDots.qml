import QtQuick

// Connection latency over the last 30 min (Wi-Fi popover), design v2 chart: one 1.5 px line per
// host (a failed try breaks the line and marks a red tick on the top edge), grid #2c313a,
// baseline #3e4451, 9 px axis text at the ends and middle.
//   series: [{color, points: [[unix time, ms or null], ...]}, ...]
Canvas {
    property var series: []
    property real scaleMs: 60            // at least this tall, more if a host is slower

    implicitHeight: 96
    onSeriesChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const font = "px '" + Glass.font + "'";
        const top = 14, bottom = height - 14, now = Date.now() / 1000, from = now - 1800;
        const all = [].concat(...series.map(s => s.points.map(p => p[1]))).filter(v => v !== null);
        const topMs = Math.max(scaleMs, ...all);
        const X = t => (t - from) / 1800 * width;
        const Y = v => bottom - Math.min(1, v / topMs) * (bottom - top);

        ctx.lineWidth = 1;
        ctx.strokeStyle = Glass.hair;
        ctx.beginPath(); ctx.moveTo(0, top + 0.5); ctx.lineTo(width, top + 0.5);
        ctx.moveTo(0, Math.round((top + bottom) / 2) + 0.5); ctx.lineTo(width, Math.round((top + bottom) / 2) + 0.5); ctx.stroke();
        ctx.strokeStyle = Glass.ctrl;
        ctx.beginPath(); ctx.moveTo(0, bottom + 0.5); ctx.lineTo(width, bottom + 0.5); ctx.stroke();
        ctx.font = Glass.canvasFont(9);
        ctx.fillStyle = Glass.tick;
        ctx.textAlign = "left";   ctx.fillText(Math.round(topMs) + " ms", 0, top - 4);
        ctx.fillText("-30 m", 0, height - 2);
        ctx.textAlign = "center"; ctx.fillText("-15 m", width / 2, height - 2);
        ctx.textAlign = "right";  ctx.fillText("now", width, height - 2);

        ctx.lineJoin = "round";
        for (const s of series) {
            ctx.strokeStyle = s.color;
            ctx.lineWidth = 1.5;
            let drawing = false;
            ctx.beginPath();
            for (const p of s.points) {
                if (p[0] < from) continue;
                if (p[1] === null) { drawing = false; continue; }
                if (drawing) ctx.lineTo(X(p[0]), Y(p[1])); else ctx.moveTo(X(p[0]), Y(p[1]));
                drawing = true;
            }
            ctx.stroke();
            ctx.strokeStyle = Glass.red;
            ctx.lineWidth = 2;
            for (const p of s.points)
                if (p[0] >= from && p[1] === null) { ctx.beginPath(); ctx.moveTo(X(p[0]), top - 6); ctx.lineTo(X(p[0]), top); ctx.stroke(); }
        }
        if (!all.length) {
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "center";
            ctx.fillText("measuring… one try every 30 s", width / 2, (top + bottom) / 2);
        }
    }
}
