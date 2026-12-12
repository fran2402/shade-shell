import QtQuick

// Disk I/O over the last hour (usage popover): reads as an area above the middle line, writes
// mirrored below it, both on the same scale (the busier of the two fills its half).
//   samples: [[unix time, read B/s, write B/s], ...] every 30 s
Canvas {
    property var samples: []
    property color readColor: Pal.primary
    property color writeColor: Pal.tertiary

    implicitHeight: 120
    onSamplesChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const font = "px '" + Glass.font + "'";
        const mid = Math.round(height / 2) + 0.5, half = height / 2 - 14;
        const now = Date.now() / 1000, from = now - 3600;
        const X = t => (t - from) / 3600 * width;
        const top = Math.max(1, ...samples.map(s => Math.max(s[1], s[2])));

        function area(i, sign, col) {
            if (samples.length < 2) return;
            ctx.beginPath();
            ctx.moveTo(X(samples[0][0]), mid);
            for (const s of samples) ctx.lineTo(X(s[0]), mid - sign * s[i] / top * half);
            ctx.lineTo(X(samples[samples.length - 1][0]), mid);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, 0.18);
            ctx.fill();
            ctx.beginPath();
            samples.forEach((s, k) => k ? ctx.lineTo(X(s[0]), mid - sign * s[i] / top * half)
                                        : ctx.moveTo(X(s[0]), mid - sign * s[i] / top * half));
            ctx.strokeStyle = col;
            ctx.lineWidth = 1.5;
            ctx.stroke();
        }
        area(1, 1, readColor);
        area(2, -1, writeColor);

        ctx.strokeStyle = Glass.ctrl;          // the baseline both halves grow from
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(width, mid); ctx.stroke();
        ctx.font = Glass.canvasFont(9);
        ctx.fillStyle = Glass.tick;
        ctx.textAlign = "left";
        ctx.fillText("read", 0, 10);
        ctx.fillText("write", 0, height - 2);
        if (samples.length < 2) {
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "center";
            ctx.fillText("collecting… one point every 30 s", width / 2, mid - 6);
        }
    }
}
