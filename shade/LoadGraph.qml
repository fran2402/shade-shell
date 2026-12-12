import QtQuick

// RAM (filled area) and CPU % (line) over the last `window` seconds (usage popover), both on
// one 0 → 100 % scale: RAM against total RAM (the dashed line), CPU against 100 %. Samples
// come from scripts/sampler.py every 2 s; pauses longer than `gapSec` stay gaps.
//   samples: [[unix time, cpu %, ram bytes], ...]     total: RAM bytes
Canvas {
    property var samples: []
    property real total: 1
    property color ramColor: Pal.primary
    property color cpuColor: Pal.tertiary
    property int window: 300
    property int gapSec: 10
    property var marks: ["-5 min", "-2.5 min", "now"]

    implicitHeight: 110
    onSamplesChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const font = "px '" + Glass.font + "'";
        const top = 14, bottom = height - 14, left = 0, right = width;
        const now = Date.now() / 1000, from = now - window;
        const X = t => left + (t - from) / (now - from) * (right - left);
        const Y = f => bottom - Math.max(0, Math.min(1, f)) * (bottom - top);

        // total RAM: dashed line along the top, labelled
        ctx.strokeStyle = Glass.hair;
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(left, top + 0.5); ctx.lineTo(right, top + 0.5);
        ctx.moveTo(left, Math.round((top + bottom) / 2) + 0.5); ctx.lineTo(right, Math.round((top + bottom) / 2) + 0.5); ctx.stroke();
        ctx.font = Glass.canvasFont(9);
        ctx.fillStyle = Glass.tick;
        ctx.textAlign = "right";
        ctx.fillText((total / 1073741824).toFixed(1) + " GB", right, top - 4);
        ctx.strokeStyle = Glass.ctrl;
        ctx.beginPath(); ctx.moveTo(left, bottom + 0.5); ctx.lineTo(right, bottom + 0.5); ctx.stroke();

        // runs of samples without gaps longer than gapSec
        const pts = (samples || []).filter(s => s[0] >= from);
        const runs = [];
        for (const s of pts) {
            if (!runs.length || s[0] - runs[runs.length - 1].slice(-1)[0][0] > gapSec) runs.push([]);
            runs[runs.length - 1].push(s);
        }
        for (const run of runs) {
            if (run.length < 2) continue;
            ctx.beginPath();                              // RAM area
            ctx.moveTo(X(run[0][0]), bottom);
            for (const s of run) ctx.lineTo(X(s[0]), Y(s[2] / total));
            ctx.lineTo(X(run[run.length - 1][0]), bottom);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(ramColor.r, ramColor.g, ramColor.b, 0.18);
            ctx.fill();
            ctx.beginPath();
            run.forEach((s, i) => i ? ctx.lineTo(X(s[0]), Y(s[2] / total)) : ctx.moveTo(X(s[0]), Y(s[2] / total)));
            ctx.strokeStyle = ramColor;
            ctx.lineWidth = 1.5;
            ctx.stroke();
            ctx.beginPath();                              // CPU line
            run.forEach((s, i) => i ? ctx.lineTo(X(s[0]), Y(s[1] / 100)) : ctx.moveTo(X(s[0]), Y(s[1] / 100)));
            ctx.strokeStyle = cpuColor;
            ctx.lineWidth = 1.5;
            ctx.stroke();
        }
        if (pts.length < 2) {
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "center";
            ctx.fillText("collecting…", (left + right) / 2, (top + bottom) / 2);
        }

        ctx.fillStyle = Glass.tick;
        ctx.font = Glass.canvasFont(9);
        ctx.textAlign = "left";   ctx.fillText(marks[0], left, height - 3);
        ctx.textAlign = "center"; ctx.fillText(marks[1], (left + right) / 2, height - 3);
        ctx.textAlign = "right";  ctx.fillText(marks[2], right, height - 3);
    }
}
