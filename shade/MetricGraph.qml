import QtQuick
import "curve.js" as Curve

// One series as a curve (weather widget): a y axis on the left, faint gridlines, a
// soft fill under the smooth line, the times along the bottom. Temperature is coloured by its
// value on a fixed scale (Curve.tempColor, -20 … 40 °C); other series use a single tint.
//   values: [now, +15 min, ...] labels: one per value, "" for none (Curve.hourTicks makes them
//   from times); a label too close to the one before it is skipped
//   floor / ceil: fixed axis ends (e.g. 0 and 100 for percentages); NaN = fit the data
//   warmth: colour by value in °C (Curve.tempColor) instead of `tint`
//   marks: [{at, icon, badge, color, text}]: a dashed line at step `at` (fractional), its icon,
//   a small badge icon (e.g. an arrow) and text above the plot (Curve.skyMarks: sun / moon)
//   unit / times: hovering shows the nearest step's value to 1 decimal + unit, after its time
Canvas {
    id: g
    property var values: []
    property var marks: []
    property var labels: []
    property real floor: NaN
    property real ceil: NaN
    property bool warmth: false
    property color tint: Pal.primary
    property string unit: ""
    property var times: []

    // the drawn curve's points [[x, y], …] (set while painting), for the hover readout
    property var points: []

    // where the plot sits (set while painting), for the marks' labels
    property real plotLeft: 0
    property real plotRight: width
    property var markRows: []           // which label row each mark's label sits on (0 = top)

    implicitHeight: marks.length ? 128 : 104
    onValuesChanged: requestPaint()
    onMarksChanged: requestPaint()
    onTintChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values.map(x => Number(x) || 0), n = v.length;
        if (n < 2) return;

        const bottom = height - 16, right = width - 26, font = "px '" + Glass.font + "'";
        const dLo = Math.min(...v), dHi = Math.max(...v);
        let lo = isNaN(floor) ? dLo : Math.min(floor, dLo), hi = isNaN(ceil) ? dHi : Math.max(ceil, dHi);
        if (hi - lo < 1e-9) hi = lo + 1;

        // y axis: up to 4 ticks on 1/2/5 × 10^k steps; its width sets where the plot starts
        const raw = (hi - lo) / 3, mag = Math.pow(10, Math.floor(Math.log10(raw)));
        const step = [1, 2, 5, 10].map(m => m * mag).find(st => st >= raw) || raw;
        const ticks = [];
        for (let t = Math.ceil(lo / step) * step; t <= hi + 1e-9; t += step) ticks.push(t);
        const tickDec = step < 1 ? 1 : 0;
        ctx.font = Glass.canvasFont(10);
        const left = 8 + Math.max(...ticks.map(t => ctx.measureText(t.toFixed(tickDec)).width));
        const X = i => left + i * (right - left) / (n - 1);
        plotLeft = left;
        plotRight = right;

        // the marks' labels go in rows above the plot: each on the first row where it clears
        // the label before it (icon 11 + badge 8 + gaps ≈ 23 px, then the time)
        ctx.font = Glass.canvasFont(9);
        const ends = [];
        markRows = marks.map(m => {
            const w = 23 + ctx.measureText(m.text || "").width, x0 = X(m.at) - w / 2;
            let r = ends.findIndex(e => e + 4 <= x0);
            if (r < 0) { r = ends.length; ends.push(0); }
            ends[r] = x0 + w;
            return r;
        });
        const top = marks.length ? 12 + 12 * ends.length : 8;
        ctx.font = Glass.canvasFont(10);
        const Y = t => top + (hi - t) / (hi - lo) * (bottom - top);

        // marks: dashed lines behind the curve, their labels are the Repeater below
        ctx.setLineDash([2, 3]);
        ctx.lineWidth = 1;
        for (const m of marks) {
            const x = Math.round(X(m.at)) + 0.5;
            ctx.strokeStyle = m.color || Glass.divider;
            ctx.globalAlpha = 0.55;
            ctx.beginPath(); ctx.moveTo(x, top - 6); ctx.lineTo(x, bottom); ctx.stroke();
        }
        ctx.globalAlpha = 1;
        ctx.setLineDash([]);

        ctx.textAlign = "right";
        ctx.lineWidth = 1;
        for (const t of ticks) {
            ctx.strokeStyle = Glass.hair;
            ctx.beginPath();
            ctx.moveTo(left, Math.round(Y(t)) + 0.5);
            ctx.lineTo(right, Math.round(Y(t)) + 0.5);
            ctx.stroke();
            ctx.fillStyle = Glass.tick;
            ctx.fillText(t.toFixed(tickDec), left - 5, Y(t) + 3);
        }

        const xs = v.map((_, i) => X(i)), ys = v.map(Y);
        const drawnYs = Curve.smooth(ys, 2);              // where Curve.trace draws the line
        points = xs.map((x, i) => [x, drawnYs[i]]);
        const trace = () => Curve.trace(ctx, xs, ys);
        // the line: one tint, or (warmth) each point's temperature colour, blended along x
        let line = tint;
        if (warmth) {
            line = ctx.createLinearGradient(left, 0, right, 0);
            for (let i = 0; i < n; i++) line.addColorStop(i / (n - 1), Curve.tempColor(v[i]));
        }
        ctx.beginPath();
        trace();
        ctx.lineTo(X(n - 1), bottom);
        ctx.lineTo(X(0), bottom);
        ctx.closePath();
        if (warmth) {                    // the line's colours, faint (a canvas can't fade one gradient by another)
            ctx.globalAlpha = 0.16;
            ctx.fillStyle = line;
        } else {
            const fill = ctx.createLinearGradient(0, top, 0, bottom);
            fill.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, 0.28));
            fill.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 0.02));
            ctx.fillStyle = fill;
        }
        ctx.fill();
        ctx.globalAlpha = 1;

        ctx.beginPath();
        trace();
        ctx.lineWidth = 3;
        ctx.lineCap = "round";
        ctx.strokeStyle = line;
        ctx.stroke();

        // times along the bottom
        ctx.font = Glass.canvasFont(10);
        ctx.fillStyle = Glass.textMuted;
        let lastX = -1e9;
        for (let i = 0; i < n; i++) {
            const shown = String(labels[i] || "");
            if (!shown || X(i) - lastX < 30) continue;
            lastX = X(i);
            ctx.textAlign = i === 0 ? "left" : "center";
            ctx.fillText(shown, i === 0 ? X(0) - 4 : X(i), bottom + 13);
        }
    }

    // the marks' labels: icon, badge and time, centred over their line (kept inside the graph)
    Repeater {
        model: g.values.length > 1 ? g.marks : []
        Row {
            required property var modelData
            required property int index
            readonly property real lineX: g.plotLeft + modelData.at * (g.plotRight - g.plotLeft) / (g.values.length - 1)
            x: Math.max(0, Math.min(g.width - width, lineX - width / 2))
            y: (g.markRows[index] || 0) * 12
            spacing: 2
            Ph { icon: modelData.icon; weight: "bold"; size: 11; color: modelData.color || Glass.textMuted; anchors.verticalCenter: parent.verticalCenter }
            Ph { visible: !!modelData.badge; icon: modelData.badge || Glass.ic.x; weight: "bold"; size: 8; color: modelData.color || Glass.textMuted; anchors.verticalCenter: parent.verticalCenter }
            GText { text: modelData.text || ""; color: Glass.textMuted; font.pixelSize: Glass.fs(9); anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // hover: a dot on the curve at the nearest step and a chip above it with the value
    HoverHandler { id: hover }
    readonly property int hoverIndex: {
        const n = points.length;
        if (!hover.hovered || n < 2) return -1;
        const f = (hover.point.position.x - plotLeft) / (plotRight - plotLeft);
        return Math.max(0, Math.min(n - 1, Math.round(f * (n - 1))));
    }
    Rectangle {
        id: dot
        visible: g.hoverIndex >= 0
        readonly property var p: g.points[Math.max(0, g.hoverIndex)] || [0, 0]
        readonly property real value: Number(g.values[Math.max(0, g.hoverIndex)]) || 0
        x: p[0] - width / 2
        y: p[1] - height / 2
        width: 9; height: 9; radius: 4.5
        color: g.warmth ? Curve.tempColor(value) : g.tint
        border.width: 2
        border.color: Glass.solidBase
    }
    Rectangle {
        visible: dot.visible
        x: Math.max(0, Math.min(g.width - width, dot.p[0] - width / 2))
        y: dot.p[1] - height - 8 >= 0 ? dot.p[1] - height - 8 : dot.p[1] + 8
        width: chip.implicitWidth + 12
        height: chip.implicitHeight + 6
        radius: Glass.rChip
        color: Glass.panelSolid
        border.width: 1
        border.color: Glass.ctrl
        GText {
            id: chip
            anchors.centerIn: parent
            readonly property string time: g.times[g.hoverIndex] || ""
            text: (time ? time + "  " : "") + dot.value.toFixed(1) + g.unit
            color: Glass.textPrimary
            font.pixelSize: Glass.fs(11)
            font.weight: Font.Bold
        }
    }
}
