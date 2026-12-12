import QtQuick

// A body's path across the sky (weather widget), like macOS: a dashed arc from rise to set
// over a horizon line, solid up to where it is now, with the body on it — the sun, or the
// moon drawn in its current phase.
//   frac: 0..1 along today's pass, or < 0 when it isn't up (just the dashed path)
//   kind: "sun" | "moon"     phase: 0 new, .25 first quarter, .5 full, .75 last quarter
Canvas {
    property real frac: -1
    property string kind: "sun"
    property real phase: 0

    implicitHeight: 56
    onFracChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onWidthChanged: requestPaint()

    onTintChanged: requestPaint()             // the wallpaper accent changed
    readonly property color tint: kind === "moon" ? Pal.secondary : Pal.primary

    // the lit part of the moon: the bright half's edge plus the terminator (an ellipse)
    function moonDisc(ctx, cx, cy, r) {
        ctx.fillStyle = Glass.ctrl;
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, 2 * Math.PI);
        ctx.fill();
        const waxing = phase < 0.5, k = Math.cos(2 * Math.PI * phase), side = waxing ? 1 : -1;
        ctx.fillStyle = Glass.textPrimary;
        ctx.beginPath();
        for (let i = 0; i <= 24; i++) {            // limb: top → bottom on the lit side
            const a = Math.PI * i / 24;
            const x = cx + side * r * Math.sin(a), y = cy - r * Math.cos(a);
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        for (let i = 0; i <= 24; i++) {            // terminator: bottom → top
            const a = Math.PI * i / 24;
            ctx.lineTo(cx + side * k * r * Math.sin(a), cy + r * Math.cos(a));
        }
        ctx.fill();
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const x0 = 8, x1 = width - 8, base = height - 4, peak = height - 14;
        const at = f => [x0 + f * (x1 - x0), base - peak * Math.sin(Math.PI * f)];

        ctx.strokeStyle = Glass.divider;
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(0, base);
        ctx.lineTo(width, base);
        ctx.stroke();

        ctx.setLineDash([3, 4]);
        ctx.strokeStyle = Glass.textFaint;
        ctx.beginPath();
        for (let i = 0; i <= 48; i++) {
            const p = at(i / 48);
            if (i === 0) ctx.moveTo(p[0], p[1]); else ctx.lineTo(p[0], p[1]);
        }
        ctx.stroke();
        ctx.setLineDash([]);
        if (frac < 0 || frac > 1) {
            if (kind === "moon") {                 // not up: its phase, waiting at the next rise
                ctx.globalAlpha = 0.5;
                const r = at(0);
                moonDisc(ctx, r[0] + 7, r[1] - 7, 7);
            }
            return;
        }

        ctx.strokeStyle = tint;
        ctx.lineWidth = 2.5;
        ctx.beginPath();
        const steps = Math.max(1, Math.round(48 * frac));
        for (let i = 0; i <= steps; i++) {
            const p = at(frac * i / steps);
            if (i === 0) ctx.moveTo(p[0], p[1]); else ctx.lineTo(p[0], p[1]);
        }
        ctx.stroke();

        const b = at(frac);
        if (kind === "moon") {
            moonDisc(ctx, b[0], b[1], 7);
            return;
        }
        ctx.fillStyle = Qt.rgba(Pal.primary.r, Pal.primary.g, Pal.primary.b, 0.3);
        ctx.beginPath();
        ctx.arc(b[0], b[1], 9, 0, 2 * Math.PI);
        ctx.fill();
        ctx.fillStyle = Pal.primary;
        ctx.beginPath();
        ctx.arc(b[0], b[1], 5, 0, 2 * Math.PI);
        ctx.fill();
    }
}
