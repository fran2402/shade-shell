.pragma library
// Color maths for ColorPicker.qml. Everything goes through linear sRGB.
//   OKLab: Björn Ottosson's matrices · CIELAB/LCH: D65 · APCA 0.0.98G · WCAG 2.x
//   Color-vision simulation: Machado, Oliveira & Fernandes 2009 (severity 1.0), linear sRGB
//   Gamut mapping: binary search on OKLCH chroma.
// A color is {r, g, b, a} with channels 0..1 (gamma-encoded sRGB).

function clamp(x, lo, hi) { return x < lo ? lo : x > hi ? hi : x; }
function c01(x) { return clamp(x, 0, 1); }
function mod(a, n) { return ((a % n) + n) % n; }
function fx(x, d) { const s = x.toFixed(d); return s === "-0" || /^-0\.0*$/.test(s) ? s.slice(1) : s; }

// ---- sRGB transfer ----
function lin(c) { return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
function gam(c) { return c <= 0.0031308 ? 12.92 * c : 1.055 * Math.pow(c, 1 / 2.4) - 0.055; }
function toLinear(c) { return [lin(c.r), lin(c.g), lin(c.b)]; }
function fromLinear(l, a) { return { r: c01(gam(l[0])), g: c01(gam(l[1])), b: c01(gam(l[2])), a: a === undefined ? 1 : a }; }
function mul(m, v) {
    return [m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
            m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
            m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2]];
}

// ---- hex / parsing ----
function h2(x) { const s = Math.round(c01(x) * 255).toString(16); return s.length < 2 ? "0" + s : s; }
function hex(c, withAlpha) {
    let s = "#" + h2(c.r) + h2(c.g) + h2(c.b);
    if (withAlpha && c.a < 1) s += h2(c.a);
    return s.toUpperCase();
}
function rgb255(c) { return [Math.round(c01(c.r) * 255), Math.round(c01(c.g) * 255), Math.round(c01(c.b) * 255)]; }
function fromHex(s) {
    s = String(s).trim().replace(/^#/, "");
    if (!/^[0-9a-fA-F]+$/.test(s)) return null;
    if (s.length === 3 || s.length === 4) s = s.split("").map(ch => ch + ch).join("");
    if (s.length !== 6 && s.length !== 8) return null;
    const n = i => parseInt(s.substr(i, 2), 16) / 255;
    return { r: n(0), g: n(2), b: n(4), a: s.length === 8 ? n(6) : 1 };
}
function num(t, scale) {         // "50%" → 0.5 · "128" → 128/scale
    t = String(t).trim();
    if (t.endsWith("%")) return parseFloat(t) / 100;
    return parseFloat(t) / scale;
}
// hex (3/4/6/8, with or without #), rgb()/rgba(), hsl()/hsla(), oklch(), Hyprland rgba(RRGGBBAA) / rgb(RRGGBB)
function parse(text) {
    const s = String(text).trim();
    let m = s.match(/^(?:0x)?#?([0-9a-fA-F]{3,8})$/);
    if (m) return fromHex(m[1]);
    m = s.match(/^rgba?\(\s*([0-9a-fA-F]{6}|[0-9a-fA-F]{8})\s*\)$/);       // Hyprland
    if (m) return fromHex(m[1]);
    m = s.match(/^(rgba?|hsla?|oklch)\(\s*([^)]*)\)$/i);
    if (!m) return null;
    const fn = m[1].toLowerCase();
    const parts = m[2].replace(/\//g, " ").replace(/,/g, " ").trim().split(/\s+/);
    if (parts.length < 3) return null;
    const alpha = parts.length > 3 ? num(parts[3], 1) : 1;
    if (fn.startsWith("rgb"))
        return { r: c01(num(parts[0], 255)), g: c01(num(parts[1], 255)), b: c01(num(parts[2], 255)), a: c01(alpha) };
    if (fn.startsWith("hsl")) {
        const c = hslToRgb(parseFloat(parts[0]), num(parts[1], 100), num(parts[2], 100));
        c.a = c01(alpha); return c;
    }
    const L = num(parts[0], 1), C = parseFloat(parts[1]), H = parseFloat(parts[2]);
    const c = oklchToRgb(L, C, H); c.a = c01(alpha); return c;
}

// ---- HSV / HSL / HWB / CMYK ----
function rgbToHsv(c) {
    const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b), d = mx - mn;
    let h = 0;
    if (d > 1e-9) {
        if (mx === c.r) h = 60 * mod((c.g - c.b) / d, 6);
        else if (mx === c.g) h = 60 * ((c.b - c.r) / d + 2);
        else h = 60 * ((c.r - c.g) / d + 4);
    }
    return { h: h, s: mx > 0 ? d / mx : 0, v: mx };
}
function hsvToRgb(h, s, v, a) {
    h = mod(h, 360) / 60;
    const i = Math.floor(h), f = h - i, p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
    const t3 = [[v, t, p], [q, v, p], [p, v, t], [p, q, v], [t, p, v], [v, p, q]][i % 6];
    return { r: t3[0], g: t3[1], b: t3[2], a: a === undefined ? 1 : a };
}
function rgbToHsl(c) {
    const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b), l = (mx + mn) / 2, d = mx - mn;
    const s = d < 1e-9 ? 0 : d / (1 - Math.abs(2 * l - 1));
    return { h: rgbToHsv(c).h, s: s, l: l };
}
function hslToRgb(h, s, l) {
    const v = l + s * Math.min(l, 1 - l);
    return hsvToRgb(h, v === 0 ? 0 : 2 * (1 - l / v), v);
}
function rgbToHwb(c) { const v = rgbToHsv(c); return { h: v.h, w: Math.min(c.r, c.g, c.b), b: 1 - Math.max(c.r, c.g, c.b) }; }
function rgbToCmyk(c) {
    const k = 1 - Math.max(c.r, c.g, c.b);
    if (k >= 1) return { c: 0, m: 0, y: 0, k: 1 };
    return { c: (1 - c.r - k) / (1 - k), m: (1 - c.g - k) / (1 - k), y: (1 - c.b - k) / (1 - k), k: k };
}

// ---- XYZ / CIELAB / LCH / Display-P3 ----
var M_RGB_XYZ = [[0.4123907992659595, 0.357584339383878, 0.1804807884018343],
                   [0.21263900587151036, 0.715168678767756, 0.07219231536073371],
                   [0.01933081871559185, 0.11919477979462599, 0.9505321522496606]];
var M_XYZ_P3 = [[2.493496911941425, -0.9313836179191239, -0.40271078445071684],
                  [-0.8294889695615747, 1.7626640603183463, 0.023624685841943577],
                  [0.03584583024378447, -0.07617238926804182, 0.9568845240076872]];
var WHITE = [0.95047, 1.0, 1.08883];
function rgbToXyz(c) { return mul(M_RGB_XYZ, toLinear(c)); }
function xyzToLab(x) {
    const f = t => t > 216 / 24389 ? Math.cbrt(t) : (24389 / 27 * t + 16) / 116;
    const fx_ = f(x[0] / WHITE[0]), fy = f(x[1] / WHITE[1]), fz = f(x[2] / WHITE[2]);
    return { L: 116 * fy - 16, a: 500 * (fx_ - fy), b: 200 * (fy - fz) };
}
function polar(a, b) { return { C: Math.hypot(a, b), h: mod(Math.atan2(b, a) * 180 / Math.PI, 360) }; }
function rgbToP3(c) { return mul(M_XYZ_P3, rgbToXyz(c)).map(v => c01(gam(v))); }

// ---- OKLab / OKLCH ----
function linToOklab(l) {
    const L = Math.cbrt(0.4122214708 * l[0] + 0.5363325363 * l[1] + 0.0514459929 * l[2]);
    const M = Math.cbrt(0.2119034982 * l[0] + 0.6806995451 * l[1] + 0.1073969566 * l[2]);
    const S = Math.cbrt(0.0883024619 * l[0] + 0.2817188376 * l[1] + 0.6299787005 * l[2]);
    return { L: 0.2104542553 * L + 0.7936177850 * M - 0.0040720468 * S,
             a: 1.9779984951 * L - 2.4285922050 * M + 0.4505937099 * S,
             b: 0.0259040371 * L + 0.7827717662 * M - 0.8086757660 * S };
}
function oklabToLin(o) {
    const l_ = o.L + 0.3963377774 * o.a + 0.2158037573 * o.b;
    const m_ = o.L - 0.1055613458 * o.a - 0.0638541728 * o.b;
    const s_ = o.L - 0.0894841775 * o.a - 1.2914855480 * o.b;
    const l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s];
}
function oklab(c) { return linToOklab(toLinear(c)); }
function oklch(c) { const o = oklab(c), p = polar(o.a, o.b); return { L: o.L, C: p.C, h: p.h }; }
function lchToLab(L, C, h) { const r = h * Math.PI / 180; return { L: L, a: C * Math.cos(r), b: C * Math.sin(r) }; }
function inGamutLin(l) { const e = 1e-5; return l[0] >= -e && l[0] <= 1 + e && l[1] >= -e && l[1] <= 1 + e && l[2] >= -e && l[2] <= 1 + e; }
function inGamut(L, C, h) { return inGamutLin(oklabToLin(lchToLab(L, C, h))); }
function maxChroma(L, h) {
    if (L <= 0 || L >= 1) return 0;
    let lo = 0, hi = 0.5;
    for (let i = 0; i < 22; i++) { const mid = (lo + hi) / 2; if (inGamut(L, mid, h)) lo = mid; else hi = mid; }
    return lo;
}
// OKLCH → sRGB, chroma reduced by binary search until it fits (keeps L and h)
function oklchToRgb(L, C, h, a) {
    L = c01(L); C = Math.max(0, C);
    if (!inGamut(L, C, h)) C = Math.min(C, maxChroma(L, h));
    return fromLinear(oklabToLin(lchToLab(L, C, h)), a);
}
function oklabToRgb(o, a) { return fromLinear(oklabToLin(o), a); }
function deltaE(c1, c2) { const a = oklab(c1), b = oklab(c2); return Math.hypot(a.L - b.L, a.a - b.a, a.b - b.b); }
function deltaWords(d) { return d < 0.02 ? "barely visible" : d < 0.05 ? "noticeable" : d < 0.15 ? "clearly different" : "very different"; }

// ---- contrast ----
function luminance(c) { const l = toLinear(c); return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]; }
function wcag(c1, c2) {
    const a = luminance(c1), b = luminance(c2);
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}
function wcagGrade(r) { return r >= 7 ? "AAA" : r >= 4.5 ? "AA" : r >= 3 ? "AA large" : "fail"; }
// APCA 0.0.98G-4g: text color on background color → Lc (signed)
function apca(txt, bg) {
    const Y = c => 0.2126729 * Math.pow(c.r, 2.4) + 0.7151522 * Math.pow(c.g, 2.4) + 0.0721750 * Math.pow(c.b, 2.4);
    const clampY = y => y > 0.022 ? y : y + Math.pow(0.022 - y, 1.414);
    const yt = clampY(Y(txt)), yb = clampY(Y(bg));
    if (Math.abs(yb - yt) < 0.0005) return 0;
    let out;
    if (yb > yt) {
        const s = (Math.pow(yb, 0.56) - Math.pow(yt, 0.57)) * 1.14;
        out = s < 0.1 ? 0 : s - 0.027;
    } else {
        const s = (Math.pow(yb, 0.65) - Math.pow(yt, 0.62)) * 1.14;
        out = s > -0.1 ? 0 : s + 0.027;
    }
    return out * 100;
}
var BLACK = { r: 0, g: 0, b: 0, a: 1 }, WHITEC = { r: 1, g: 1, b: 1, a: 1 };
function labelOn(c) { return wcag(c, BLACK) >= wcag(c, WHITEC) ? BLACK : WHITEC; }

// ---- ANSI ----
var CUBE = [0, 95, 135, 175, 215, 255];
function ansi256(c) {           // xterm cube + gray ramp (16..255); 0..15 depend on the terminal theme
    const v = rgb255(c);
    let best = 16, bd = 1e9;
    for (let i = 16; i < 256; i++) {
        let p;
        if (i < 232) { const k = i - 16; p = [CUBE[Math.floor(k / 36)], CUBE[Math.floor(k / 6) % 6], CUBE[k % 6]]; }
        else { const g = 8 + 10 * (i - 232); p = [g, g, g]; }
        const d = (p[0] - v[0]) ** 2 + (p[1] - v[1]) ** 2 + (p[2] - v[2]) ** 2;
        if (d < bd) { bd = d; best = i; }
    }
    return best;
}

// ---- names ----
var CSS = {
    aliceblue: "f0f8ff", antiquewhite: "faebd7", aqua: "00ffff", aquamarine: "7fffd4", azure: "f0ffff",
    beige: "f5f5dc", bisque: "ffe4c4", black: "000000", blanchedalmond: "ffebcd", blue: "0000ff",
    blueviolet: "8a2be2", brown: "a52a2a", burlywood: "deb887", cadetblue: "5f9ea0", chartreuse: "7fff00",
    chocolate: "d2691e", coral: "ff7f50", cornflowerblue: "6495ed", cornsilk: "fff8dc", crimson: "dc143c",
    darkblue: "00008b", darkcyan: "008b8b", darkgoldenrod: "b8860b", darkgray: "a9a9a9", darkgreen: "006400",
    darkkhaki: "bdb76b", darkmagenta: "8b008b", darkolivegreen: "556b2f", darkorange: "ff8c00", darkorchid: "9932cc",
    darkred: "8b0000", darksalmon: "e9967a", darkseagreen: "8fbc8f", darkslateblue: "483d8b", darkslategray: "2f4f4f",
    darkturquoise: "00ced1", darkviolet: "9400d3", deeppink: "ff1493", deepskyblue: "00bfff", dimgray: "696969",
    dodgerblue: "1e90ff", firebrick: "b22222", floralwhite: "fffaf0", forestgreen: "228b22", fuchsia: "ff00ff",
    gainsboro: "dcdcdc", ghostwhite: "f8f8ff", gold: "ffd700", goldenrod: "daa520", gray: "808080",
    green: "008000", greenyellow: "adff2f", honeydew: "f0fff0", hotpink: "ff69b4", indianred: "cd5c5c",
    indigo: "4b0082", ivory: "fffff0", khaki: "f0e68c", lavender: "e6e6fa", lavenderblush: "fff0f5",
    lawngreen: "7cfc00", lemonchiffon: "fffacd", lightblue: "add8e6", lightcoral: "f08080", lightcyan: "e0ffff",
    lightgoldenrodyellow: "fafad2", lightgray: "d3d3d3", lightgreen: "90ee90", lightpink: "ffb6c1", lightsalmon: "ffa07a",
    lightseagreen: "20b2aa", lightskyblue: "87cefa", lightslategray: "778899", lightsteelblue: "b0c4de", lightyellow: "ffffe0",
    lime: "00ff00", limegreen: "32cd32", linen: "faf0e6", maroon: "800000", mediumaquamarine: "66cdaa",
    mediumblue: "0000cd", mediumorchid: "ba55d3", mediumpurple: "9370db", mediumseagreen: "3cb371", mediumslateblue: "7b68ee",
    mediumspringgreen: "00fa9a", mediumturquoise: "48d1cc", mediumvioletred: "c71585", midnightblue: "191970", mintcream: "f5fffa",
    mistyrose: "ffe4e1", moccasin: "ffe4b5", navajowhite: "ffdead", navy: "000080", oldlace: "fdf5e6",
    olive: "808000", olivedrab: "6b8e23", orange: "ffa500", orangered: "ff4500", orchid: "da70d6",
    palegoldenrod: "eee8aa", palegreen: "98fb98", paleturquoise: "afeeee", palevioletred: "db7093", papayawhip: "ffefd5",
    peachpuff: "ffdab9", peru: "cd853f", pink: "ffc0cb", plum: "dda0dd", powderblue: "b0e0e6",
    purple: "800080", rebeccapurple: "663399", red: "ff0000", rosybrown: "bc8f8f", royalblue: "4169e1",
    saddlebrown: "8b4513", salmon: "fa8072", sandybrown: "f4a460", seagreen: "2e8b57", seashell: "fff5ee",
    sienna: "a0522d", silver: "c0c0c0", skyblue: "87ceeb", slateblue: "6a5acd", slategray: "708090",
    snow: "fffafa", springgreen: "00ff7f", steelblue: "4682b4", tan: "d2b48c", teal: "008080",
    thistle: "d8bfd8", tomato: "ff6347", turquoise: "40e0d0", violet: "ee82ee", wheat: "f5deb3",
    white: "ffffff", whitesmoke: "f5f5f5", yellow: "ffff00", yellowgreen: "9acd32"
};
let cssLab = null;
function nearestNames(c, n) {
    if (!cssLab) cssLab = Object.keys(CSS).map(k => { const col = fromHex(CSS[k]); return { name: k, hex: "#" + CSS[k], lab: oklab(col), color: col }; });
    const o = oklab(c);
    return cssLab.map(e => ({ name: e.name, hex: e.hex, color: e.color, d: Math.hypot(o.L - e.lab.L, o.a - e.lab.a, o.b - e.lab.b) }))
                 .sort((x, y) => x.d - y.d).slice(0, n || 3);
}
// plain-words name from OKLCH ("vivid red", "dark muted teal", "light gray")
var HUES = [[10, "pink"], [45, "red"], [65, "orange"], [100, "yellow"], [125, "lime"], [160, "green"],
              [190, "teal"], [215, "cyan"], [265, "blue"], [290, "indigo"], [315, "violet"], [345, "purple"], [361, "pink"]];
function autoName(c) {
    const o = oklch(c);
    if (o.C < 0.025) return o.L > 0.95 ? "white" : o.L < 0.2 ? "black" : (o.L > 0.75 ? "light " : o.L < 0.4 ? "dark " : "") + "gray";
    let hue = "red";
    for (const e of HUES) if (o.h < e[0]) { hue = e[1]; break; }
    if (hue === "orange" && o.L < 0.6) hue = "brown";
    if (hue === "yellow" && o.L < 0.6) hue = "olive";
    const rel = o.C / Math.max(0.001, maxChroma(o.L, o.h));
    let mod_ = rel > 0.85 ? "vivid " : rel < 0.35 ? "muted " : "";
    const light = o.L > 0.85 ? "pale " : o.L > 0.7 ? "light " : o.L < 0.35 ? "very dark " : o.L < 0.5 ? "dark " : "";
    if (light === "pale " && mod_ === "muted ") mod_ = "";
    return (light + mod_ + hue).trim();
}
function feel(c) {
    const o = oklch(c);
    if (o.C < 0.025) return "neutral";
    return (o.h > 200 && o.h < 330) || (o.h > 140 && o.h <= 200 && o.C < 0.12) ? "cool" : (o.h >= 330 || o.h < 110) ? "warm" : "cool";
}
function webSafe(c) { return rgb255(c).every(v => v % 51 === 0); }

// ---- color vision (Machado 2009, severity 1) ----
var CVD = {
    protanopia: [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
    deuteranopia: [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
    tritanopia: [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
};
function simulate(c, kind) {
    if (kind === "normal") return c;
    const l = toLinear(c);
    if (kind === "achromatopsia") { const y = 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]; return fromLinear([y, y, y], c.a); }
    return fromLinear(mul(CVD[kind], l), c.a);
}

// ---- mixing & palettes (all from the picked color) ----
function mixOklab(c1, c2, t) {
    const a = oklab(c1), b = oklab(c2);
    return oklabToRgb({ L: a.L + (b.L - a.L) * t, a: a.a + (b.a - a.a) * t, b: a.b + (b.b - a.b) * t });
}
function mixSrgb(c1, c2, t) { return { r: c1.r + (c2.r - c1.r) * t, g: c1.g + (c2.g - c1.g) * t, b: c1.b + (c2.b - c1.b) * t, a: 1 }; }
function mixOklch(c1, c2, t) {
    const a = oklch(c1), b = oklch(c2);
    let ha = a.h, hb = b.h;
    if (a.C < 0.02) ha = hb; if (b.C < 0.02) hb = ha;
    let dh = hb - ha; if (dh > 180) dh -= 360; if (dh < -180) dh += 360;     // shortest path
    return oklchToRgb(a.L + (b.L - a.L) * t, a.C + (b.C - a.C) * t, ha + dh * t);
}
function steps(n, f) { const out = []; for (let i = 0; i < n; i++) out.push(f(n === 1 ? 0 : i / (n - 1), i)); return out; }
var BASE = { r: 0x1e / 255, g: 0x21 / 255, b: 0x27 / 255, a: 1 };

function palettes(c) {
    const o = oklch(c), H = o.h, C = o.C, L = o.L;
    const grey = oklchToRgb(L, 0, 0);
    const comp = oklchToRgb(L, C, H + 180);
    const okRamp = steps(11, t => { const col = oklchToRgb(0.12 + t * 0.86, C, H); return { c: col, note: fx(wcag(col, BASE), 1) }; });
    const hsl = rgbToHsl(c);
    return {
        oklchRamp: okRamp,
        hslRamp: steps(11, t => ({ c: hslToRgb(hsl.h, hsl.s, 0.05 + t * 0.9) })),
        tints: steps(9, t => ({ c: mixOklab(c, WHITEC, t * 0.95) })),
        tones: steps(9, t => ({ c: mixOklab(c, grey, t * 0.95) })),
        shades: steps(9, t => ({ c: mixOklab(c, BLACK, t * 0.95) })),
        harmonies: [
            { name: "complementary", cs: [c, comp] },
            { name: "analogous", cs: [oklchToRgb(L, C, H - 30), c, oklchToRgb(L, C, H + 30)] },
            { name: "triadic", cs: [c, oklchToRgb(L, C, H + 120), oklchToRgb(L, C, H + 240)] },
            { name: "split", cs: [c, oklchToRgb(L, C, H + 150), oklchToRgb(L, C, H + 210)] }
        ],
        monochrome: steps(10, t => ({ c: oklchToRgb(L, t * Math.max(C, maxChroma(L, H)), H) })),
        uiScale: [0.975, 0.93, 0.87, 0.79, 0.70, 0.61, 0.52, 0.43, 0.34, 0.26].map((l, i) => {
            const peak = 1 - Math.abs(l - 0.6) / 0.6;
            return { c: oklchToRgb(l, Math.min(C, maxChroma(l, H)) * (0.35 + 0.65 * peak), H), note: [50, 100, 200, 300, 400, 500, 600, 700, 800, 900][i] };
        }),
        neutrals: steps(9, t => ({ c: oklchToRgb(0.97 - t * 0.83, Math.min(0.014, C), H) })),
        sequential: steps(9, t => ({ c: t < 0.5 ? mixOklab(oklchToRgb(0.97, C * 0.15, H), c, t * 2)
                                                : mixOklab(c, oklchToRgb(0.18, C * 0.5, H), (t - 0.5) * 2) })),
        diverging: steps(9, t => ({ c: t < 0.5 ? mixOklab(c, oklchToRgb(Math.max(L, 0.8), 0.005, H), t * 2)
                                                : mixOklab(oklchToRgb(Math.max(L, 0.8), 0.005, H), comp, (t - 0.5) * 2) })),
        hueFamily: steps(8, (t, i) => ({ c: oklchToRgb(L, C, H + i * 45) }))
    };
}

// Color-vision rows: simulated color, its simulated triad, six generated hues, merge test
function visionRows(c) {
    const o = oklch(c);
    const triad = [c, oklchToRgb(o.L, o.C, o.h + 120), oklchToRgb(o.L, o.C, o.h + 240)];
    const six = steps(6, (t, i) => oklchToRgb(o.L, o.C, o.h + i * 60));
    return [["normal", "normal vision", "reference"],
            ["protanopia", "protanopia", "no red cones · ~1% of men"],
            ["deuteranopia", "deuteranopia", "no green cones · ~1% of men"],
            ["tritanopia", "tritanopia", "no blue cones · rare"],
            ["achromatopsia", "achromatopsia", "no color · very rare"]].map(r => {
        const t = triad.map(x => simulate(x, r[0]));
        let dmin = 9;
        for (let i = 0; i < 3; i++) for (let j = i + 1; j < 3; j++) dmin = Math.min(dmin, deltaE(t[i], t[j]));
        return { kind: r[0], name: r[1], note: r[2], sim: simulate(c, r[0]), triad: t,
                 six: six.map(x => simulate(x, r[0])), merges: dmin < 0.08, dmin: dmin };
    });
}

// The 19 format rows. Each: [label, [segments]]; the first segment is what the copy button copies.
function formats(c) {
    const v = rgb255(c), hv = rgbToHsv(c), hl = rgbToHsl(c), hw = rgbToHwb(c), k = rgbToCmyk(c);
    const ok = oklab(c), oc = polar(ok.a, ok.b), xyz = rgbToXyz(c), lab = xyzToLab(xyz), lc = polar(lab.a, lab.b);
    const p3 = rgbToP3(c), hx = hex(c, false).slice(1), a = c.a;
    const al = a < 1 ? " / " + fx(a, 2) : "";
    const pct = x => fx(x * 100, 1) + "%", p0 = x => Math.round(x * 100) + "%";
    const n = parseInt(hx, 16), ai = ansi256(c);
    return [
        ["HEX", [hex(c, true)]],
        ["RGB", ["rgb(" + v.join(" ") + al + ")"]],
        ["RGB %", ["rgb(" + pct(c.r) + " " + pct(c.g) + " " + pct(c.b) + al + ")"]],
        ["HSV", ["hsv(" + Math.round(hv.h) + "° " + p0(hv.s) + " " + p0(hv.v) + ")"]],
        ["HSL", ["hsl(" + Math.round(hl.h) + " " + p0(hl.s) + " " + p0(hl.l) + al + ")"]],
        ["HWB", ["hwb(" + Math.round(hw.h) + " " + p0(hw.w) + " " + p0(hw.b) + al + ")"]],
        ["CMYK", ["cmyk(" + p0(k.c) + " " + p0(k.m) + " " + p0(k.y) + " " + p0(k.k) + ")"]],
        ["OKLAB", ["oklab(" + fx(ok.L, 3) + " " + fx(ok.a, 3) + " " + fx(ok.b, 3) + al + ")"]],
        ["OKLCH", ["oklch(" + fx(ok.L, 3) + " " + fx(oc.C, 3) + " " + fx(oc.h, 1) + al + ")"]],
        ["CIELAB", ["lab(" + fx(lab.L, 1) + " " + fx(lab.a, 1) + " " + fx(lab.b, 1) + al + ")"]],
        ["LCH", ["lch(" + fx(lab.L, 1) + " " + fx(lc.C, 1) + " " + fx(lc.h, 1) + al + ")"]],
        ["XYZ D65", ["xyz(" + xyz.map(x => fx(x, 4)).join(" ") + ")"]],
        ["P3", ["color(display-p3 " + p3.map(x => fx(x, 3)).join(" ") + al + ")"]],
        ["HYPRLAND", ["rgba(" + hx.toLowerCase() + h2(a) + ")"]],
        ["PYTHON", ["(" + [c.r, c.g, c.b].map(x => fx(x, 3)).join(", ") + (a < 1 ? ", " + fx(a, 3) : "") + ")"]],
        ["INT", ["0x" + hx, String(n)]],
        ["ANSI 24", ["\\e[38;2;" + v.join(";") + "m"]],
        ["ANSI 256", ["\\e[38;5;" + ai + "m", String(ai)]],
        ["LATEX", ["\\definecolor{pick}{HTML}{" + hx + "}"]]
    ];
}

function headline(c) { const o = oklch(c); return hex(c, true) + " · " + autoName(c) + " · oklch(" + fx(o.L, 2) + " " + fx(o.C, 3) + " " + Math.round(o.h) + ")"; }
function qt(c) { return Qt.rgba(c.r, c.g, c.b, c.a === undefined ? 1 : c.a); }
