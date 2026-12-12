import QtQuick

// Power over the last 24 h (battery popover), stacked areas from scripts/loadlog.py (every
// 5 min): the APU package (CPU + iGPU) at the bottom, the rest of the laptop on top of it
// while on battery (what the battery gives minus the APU), and the charge rate while
// charging. Gaps (the shade wasn't running) stay gaps.
//   samples: [[t, cpu, ram, apu W, battery W, charging 0/1], ...]
Canvas {
    property var samples: []
    property color apuColor: Pal.primary
    property color restColor: Pal.tertiary
    property color chargeColor: Pal.secondary

    implicitHeight: 120
    onSamplesChanged: requestPaint()
    onWidthChanged: requestPaint()

    // per sample: [t, apu, rest, charge] in W
    function layers(s) {
        const apu = s[3] || 0, bat = s[4] || 0, charging = !!s[5];
        return [s[0], apu, charging ? 0 : Math.max(0, bat - apu), charging ? bat : 0];
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const font = "px '" + Glass.font + "'";
        const top = 14, bottom = height - 16, now = Date.now() / 1000, from = now - 86400;
        const X = t => (t - from) / 86400 * width;
        const pts = samples.filter(s => s.length >= 6 && s[0] >= from).map(layers);
        const peak = Math.max(10, ...pts.map(p => p[1] + p[2] + p[3]));
        const Y = w => bottom - w / peak * (bottom - top);

        const runs = [];
        for (const p of pts) {
            if (!runs.length || p[0] - runs[runs.length - 1].slice(-1)[0][0] > 900) runs.push([]);
            runs[runs.length - 1].push(p);
        }
        // a band between the stack below (sum of layers < k) and the top of layer k
        function band(run, k, col) {
            const below = p => p.slice(1, k).reduce((a, b) => a + b, 0);
            ctx.beginPath();
            run.forEach((p, i) => i ? ctx.lineTo(X(p[0]), Y(below(p) + p[k])) : ctx.moveTo(X(p[0]), Y(below(p) + p[k])));
            for (let i = run.length - 1; i >= 0; i--) ctx.lineTo(X(run[i][0]), Y(below(run[i])));
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, 0.75);
            ctx.fill();
        }
        // design v2 chart: grid #2c313a, baseline #3e4451, 9 px axis text at the ends and middle
        ctx.strokeStyle = Glass.hair;
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, top + 0.5); ctx.lineTo(width, top + 0.5);
        ctx.moveTo(0, Math.round((top + bottom) / 2) + 0.5); ctx.lineTo(width, Math.round((top + bottom) / 2) + 0.5); ctx.stroke();
        ctx.font = Glass.canvasFont(9);
        ctx.fillStyle = Glass.tick;
        ctx.textAlign = "center";
        for (let i = 1; i < runs.length; i++) {     // the shade wasn't running (suspended, shut down)
            const a = X(runs[i - 1][runs[i - 1].length - 1][0]), b = X(runs[i][0][0]);
            if (b - a > 60) ctx.fillText("suspended", (a + b) / 2, (top + bottom) / 2 + 3);
        }
        for (const run of runs) {
            if (run.length < 2) continue;
            band(run, 1, apuColor);
            band(run, 2, restColor);
            band(run, 3, chargeColor);
        }

        ctx.strokeStyle = Glass.ctrl;
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, bottom + 0.5); ctx.lineTo(width, bottom + 0.5); ctx.stroke();
        ctx.font = Glass.canvasFont(9);
        ctx.fillStyle = Glass.tick;
        ctx.textAlign = "left";
        ctx.fillText(Math.round(peak) + " W", 0, 10);
        ctx.textAlign = "left";   ctx.fillText("-24 h", 0, height - 2);
        ctx.textAlign = "center"; ctx.fillText("-12 h", width / 2, height - 2);
        ctx.textAlign = "right";  ctx.fillText("now", width, height - 2);
        if (pts.length < 2) {
            ctx.fillStyle = Glass.tick;
            ctx.textAlign = "center";
            ctx.fillText("collecting… one point every 5 min", width / 2, (top + bottom) / 2);
        }
    }
}
