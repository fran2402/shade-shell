import QtQuick

// Core clocks as a heatmap (usage popover): one row per thread, one column per 10 s over the
// last 10 min, coloured from the slowest clock (dark) to the fastest (orange).
//   cols: [[MHz per thread], ...] oldest first     lo / hi: MHz at the two ends of the scale
Canvas {
    id: heat
    property var cols: []
    property real lo: 400
    property real hi: 5000
    readonly property var stops: [[0, Glass.ctrl], [0.35, Glass.cyan], [0.7, Glass.yellow], [1, Glass.orange]]

    implicitHeight: 112
    onColsChanged: requestPaint()
    onWidthChanged: requestPaint()

    function shade(f) {
        f = Math.max(0, Math.min(1, f));
        for (let i = 1; i < stops.length; i++)
            if (f <= stops[i][0]) {
                const a = stops[i - 1], b = stops[i], t = (f - a[0]) / (b[0] - a[0]);
                return Qt.rgba(a[1].r + (b[1].r - a[1].r) * t, a[1].g + (b[1].g - a[1].g) * t,
                               a[1].b + (b[1].b - a[1].b) * t, 1);
            }
        return stops[stops.length - 1][1];
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const n = 60, rows = cols.length ? cols[0].length : 16, gap = 1.5;
        const cw = (width - gap * (n - 1)) / n, ch = (height - gap * (rows - 1)) / rows;
        const start = n - cols.length;                 // fill from the right: newest is "now"
        for (let c = 0; c < n; c++)
            for (let r = 0; r < rows; r++) {
                const v = c >= start ? cols[c - start][r] : null;
                ctx.fillStyle = v === null || v === undefined ? Qt.rgba(1, 1, 1, 0.03)
                                                              : shade((v - lo) / (hi - lo));
                ctx.fillRect(c * (cw + gap), r * (ch + gap), cw, ch);
            }
    }
}
