.pragma library
// Screenshot annotations (Shot.qml): drawn straight on the frozen screen while selecting, and
// again into the export canvas for copy / save. Coordinates are global logical px.
//   {t: "arrow", x1, y1, x2, y2, c, w} · {t: "rect" | "ellipse" | "blur", x, y, wd, ht, c, w}
//   {t: "hl", p: [[x, y], …], c, w} · {t: "step", x, y, n, c, w} · {t: "text", x, y, s, c, w}

function arrow(g, a) {
    const dx = a.x2 - a.x1, dy = a.y2 - a.y1, len = Math.hypot(dx, dy);
    if (len < 1) return;
    const ux = dx / len, uy = dy / len, hl = Math.min(len * 0.6, 8 + a.w * 4), hw = hl * 0.6;
    const bx = a.x2 - ux * hl, by = a.y2 - uy * hl;
    g.beginPath(); g.moveTo(a.x1, a.y1); g.lineTo(bx, by); g.stroke();
    g.beginPath(); g.moveTo(a.x2, a.y2);
    g.lineTo(bx - uy * hw, by + ux * hw); g.lineTo(bx + uy * hw, by - ux * hw);
    g.closePath(); g.fill();
}

// pixelate: each 10 px block is one source pixel of the frozen frame, scaled up
// src = {url, x, y, k}: the frame's image, the global position of its top-left, image px per logical px
function pixelate(g, a, src) {
    if (!src) return;
    const b = 10;
    for (let y = a.y; y < a.y + a.ht; y += b)
        for (let x = a.x; x < a.x + a.wd; x += b) {
            const w = Math.min(b, a.x + a.wd - x), h = Math.min(b, a.y + a.ht - y);
            const sx = Math.floor((x + w / 2 - src.x) * src.k), sy = Math.floor((y + h / 2 - src.y) * src.k);
            g.drawImage(src.url, sx, sy, 1, 1, x, y, w, h);
        }
}

function stepRadius(a) { return 9 + a.w * 2.5; }
// text on an ink fill: dark on light inks, white on dark ones (the inks follow the wallpaper)
function onInk(hex) {
    const h = String(hex).replace("#", "");
    if (h.length < 6) return "white";
    const c = [0, 2, 4].map(i => parseInt(h.substr(i, 2), 16) / 255).map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] > 0.3 ? "#1e2127" : "white";
}
function textFont(a) { return 12 + a.w * 2; }

function draw(g, anns, src) {
    for (const a of anns) {
        g.save();
        g.lineCap = "round"; g.lineJoin = "round";
        g.strokeStyle = a.c; g.fillStyle = a.c; g.lineWidth = a.w;
        if (a.t === "blur") pixelate(g, a, src);
        else if (a.t === "rect") { g.beginPath(); g.rect(a.x, a.y, a.wd, a.ht); g.stroke(); }
        else if (a.t === "ellipse") { g.beginPath(); g.ellipse(a.x, a.y, a.wd, a.ht); g.stroke(); }
        else if (a.t === "arrow") arrow(g, a);
        else if (a.t === "hl") {
            g.globalAlpha = 0.38; g.lineWidth = a.w * 5; g.lineCap = "butt";
            g.beginPath(); g.moveTo(a.p[0][0], a.p[0][1]);
            for (const p of a.p) g.lineTo(p[0], p[1]);
            g.stroke();
        } else if (a.t === "step") {
            const r = stepRadius(a);
            g.beginPath(); g.arc(a.x, a.y, r, 0, 2 * Math.PI); g.fill();
            g.fillStyle = onInk(a.c);
            g.font = "bold " + Math.round(r * 1.1) + "px 'Maple Mono'";
            g.textAlign = "center"; g.textBaseline = "middle";
            g.fillText(String(a.n), a.x, a.y + 1);
        } else if (a.t === "text") {
            const fs = textFont(a), padX = fs * 0.7, padY = fs * 0.45;
            g.font = fs + "px 'Maple Mono'";
            const bw = g.measureText(a.s).width + 2 * padX, bh = fs + 2 * padY;
            g.beginPath(); g.roundedRect(a.x, a.y, bw, bh, 5, 5); g.fill();
            g.fillStyle = onInk(a.c);
            g.textBaseline = "middle"; g.textAlign = "left";
            g.fillText(a.s, a.x + padX, a.y + bh / 2 + 1);
        }
        g.restore();
    }
}

function tiny(a) {
    if (a.t === "arrow") return Math.hypot(a.x2 - a.x1, a.y2 - a.y1) < 4;
    if (a.t === "hl") return a.p.length < 2;
    if (a.t === "step" || a.t === "text") return false;
    return a.wd < 3 && a.ht < 3;
}
function nextStep(anns) { let n = 0; for (const a of anns) if (a.t === "step") n = Math.max(n, a.n); return n + 1; }
