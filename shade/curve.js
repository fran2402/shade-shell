.pragma library
// Smooth curves and tick labels for the Canvas graphs (MetricGraph.qml).

// Adds a smooth path through the points (xs[i], ys[i]) to ctx, starting with moveTo. Monotone
// cubic interpolation (Fritsch–Carlson): smooth, but never overshoots the data, so it doesn't dip
// below a 0 floor or invent peaks between points.
// The values are smoothed first (see smooth): forecasts come quantised (temperature to 0.1°), and
// over a small range those flat runs would draw as a staircase.
function trace(ctx, xs, ys) {
    ys = smooth(ys, 2);
    const n = xs.length;
    ctx.moveTo(xs[0], ys[0]);
    if (n < 2) return;
    const h = [], d = [];
    for (let i = 0; i < n - 1; i++) {
        h.push(xs[i + 1] - xs[i]);
        d.push((ys[i + 1] - ys[i]) / h[i]);
    }
    const m = [d[0]];
    for (let i = 1; i < n - 1; i++) {
        if (d[i - 1] * d[i] <= 0) { m.push(0); continue; }        // a turn: flat there
        const w1 = 2 * h[i] + h[i - 1], w2 = h[i] + 2 * h[i - 1];
        m.push((w1 + w2) / (w1 / d[i - 1] + w2 / d[i]));
    }
    m.push(d[n - 2]);
    for (let i = 0; i < n - 1; i++)
        ctx.bezierCurveTo(xs[i] + h[i] / 3, ys[i] + m[i] * h[i] / 3,
                          xs[i + 1] - h[i] / 3, ys[i + 1] - m[i + 1] * h[i] / 3,
                          xs[i + 1], ys[i + 1]);
}

// Gaussian smoothing over neighbouring points (sigma in points); near the ends the kernel is
// cut off and renormalised, so the first and last values don't get pulled toward zero.
function smooth(ys, sigma) {
    const r = Math.ceil(3 * sigma), out = [];
    for (let i = 0; i < ys.length; i++) {
        let s = 0, w = 0;
        for (let j = Math.max(0, i - r); j <= Math.min(ys.length - 1, i + r); j++) {
            const k = Math.exp(-((j - i) * (j - i)) / (2 * sigma * sigma));
            s += k * ys[j];
            w += k;
        }
        out.push(s / w);
    }
    return out;
}

// Tick labels for a graph from step times ["Now", "21:00", "21:15", ...]: the first, then every
// other whole hour as "HH", "" elsewhere (MetricGraph's labels).
function hourTicks(times) {
    return times.map((t, i) => i === 0 ? t
        : t.endsWith(":00") && +t.slice(0, 2) % 2 === 0 ? t.slice(0, 2) : "");
}

// MetricGraph marks from weather.py's `marks` (sunrise / sunset / moonrise / moonset): the sun or
// moon icon, an up / down arrow for rise / set, the time. `ic` is Glass.ic, `sun` / `moon` the
// colours (a .pragma library can't read the QML singletons itself).
function skyMarks(marks, ic, sun, moon) {
    return (marks || []).map(m => {
        const isSun = m.kind.startsWith("sun");
        return { at: m.at, text: m.time, icon: isSun ? ic.sunHorizon : ic.moon,
                 badge: m.kind.endsWith("rise") ? ic.arrowUp : ic.arrowDown, color: isSun ? sun : moon };
    });
}

// Temperature colours, one per °C from -20 to 40 (violet → blue → white at 0 → green → yellow →
// orange → red → pink); tempColor(t) blends between the two around t and clamps at the ends.
const TEMPS = [
    [124, 58, 237], [117, 65, 237], [111, 72, 238], [104, 79, 239], [98, 86, 240], [91, 94, 241],
    [85, 101, 242], [78, 108, 243], [72, 115, 244], [65, 122, 245],                    // -20 … -11
    [59, 130, 246], [77, 141, 246], [95, 153, 247], [113, 164, 248], [131, 176, 249], [149, 188, 250],
    [167, 199, 251], [185, 211, 252], [203, 222, 253], [221, 234, 254],                // -10 … -1
    [239, 246, 255], [216, 239, 242], [194, 233, 229], [172, 227, 217], [149, 221, 204], [127, 215, 192],
    [105, 209, 179], [82, 203, 166], [60, 197, 154], [38, 191, 141],                   // 0 … 9
    [16, 185, 129], [39, 187, 123], [63, 190, 118], [86, 192, 113], [110, 195, 108], [134, 198, 103],
    [157, 200, 97], [181, 203, 92], [204, 205, 87], [228, 208, 82],                    // 10 … 19
    [252, 211, 77], [251, 201, 76], [250, 191, 75], [249, 182, 75], [248, 172, 74], [247, 163, 74],
    [246, 153, 73], [245, 144, 72], [245, 134, 72], [244, 125, 71],                    // 20 … 29
    [243, 115, 71], [242, 106, 70], [241, 96, 69], [240, 87, 69], [239, 77, 68], [239, 68, 68],
    [238, 68, 85], [237, 69, 102], [237, 70, 119], [236, 71, 136],                     // 30 … 39
    [236, 72, 153]                                                                      // 40
];

function tempColor(t) {
    const f = Math.max(0, Math.min(TEMPS.length - 1, t + 20)), i = Math.min(TEMPS.length - 2, Math.floor(f)), k = f - i;
    const a = TEMPS[i], b = TEMPS[i + 1];
    return Qt.rgba((a[0] + (b[0] - a[0]) * k) / 255, (a[1] + (b[1] - a[1]) * k) / 255, (a[2] + (b[2] - a[2]) * k) / 255, 1);
}
