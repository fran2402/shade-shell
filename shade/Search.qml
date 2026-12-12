import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Search (SUPER+Space → `qs -c shade ipc call search toggle`), in the spirit of Spotlight.
// Finds, as you type: apps (ranked by match and how often you open them), a calculator
// (instant for arithmetic, then SymPy for symbolic maths, rendered as LaTeX), unit / currency
// conversions, the full Wiktionary entry of a word (every language, with etymology), a
// Wikipedia summary, open windows, system actions, files and folders under ~, calendar
// events, mail (Herald's cache), and the web.
// A preview of the selected result sits on the right.
//   ↑↓ move · Tab next section · Enter open · Ctrl+Enter show in folder (elio)
//   Ctrl+C copy (result, path, title) · Esc clear, then close · ">cmd" runs cmd in kitty
// Backend: scripts/search.py (files, mail, units, full-colour icons; currency and definitions
// over the network). App icons come from the apps' own full-colour icons, not the theme's
// flat symbolic ones.
Scope {
    id: sp
    required property var shell
    property bool open: false
    property string query: ""
    property int sel: 0
    property string armed: ""           // a risky system action waiting for a second Enter
    property var local: ({ q: "", files: [], mail: [], convert: null })
    property var net: ({ q: "", currency: null, define: null, wiki: null, stock: null, crypto: null, sports: null, weather: null, time: null })
    property var symb: ({ q: "", calc: null })   // SymPy answer for the current query

    property var iconMap: ({})         // icon name → full-colour file (search.py icons)
    function appIcon(name) {
        if (!name) return "";
        if (name.startsWith("/")) return "file://" + name;
        if (iconMap[name]) return "file://" + iconMap[name];
        return Quickshell.iconPath(name, true);
    }

    // the app a window belongs to: its StartupWMClass, id or name, ignoring case
    // ("com.anthropic.Claude" → Claude), then Quickshell's own guess
    function windowEntry(cls) {
        if (!cls) return null;
        const c = cls.toLowerCase(), last = c.split(".").pop();
        const apps = DesktopEntries.applications.values;
        for (const e of apps) if ((e.startupClass || "").toLowerCase() === c || (e.id || "").toLowerCase() === c) return e;
        for (const e of apps) if ((e.id || "").toLowerCase().split(".").pop() === last || (e.name || "").toLowerCase() === last) return e;
        return DesktopEntries.heuristicLookup(cls);
    }

    readonly property string q: query.trim()
    readonly property string ql: q.toLowerCase()

    // ---------------- sources
    function score(text, extra) {
        const t = (text || "").toLowerCase();
        if (!ql || !t) return 0;
        if (t === ql) return 100;
        if (t.startsWith(ql)) return 85;
        if (t.split(/[\s\-_.]+/).some(w => w.startsWith(ql))) return 70;
        if (t.includes(ql)) return 50;
        if ((extra || "").toLowerCase().includes(ql)) return 30;
        let i = 0;                                       // letters in order: "vsc" → "Visual Studio Code"
        for (const c of t) if (c === ql[i]) i++;
        return i === ql.length && ql.length > 1 ? 15 : 0;
    }
    function launches(key) { return (stats.launches || {})[key] || 0; }
    function used(key) {
        const l = Object.assign({}, stats.launches || {});
        l[key] = (l[key] || 0) + 1;
        stats.launches = l;
    }

    readonly property var apps: {
        if (!q) return [];
        const out = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue;
            const s = score(e.name, [e.genericName, e.comment, (e.keywords || []).join(" "), e.id].join(" "));
            if (s > 0) out.push({ kind: "app", entry: e, title: e.name, sub: e.genericName || e.comment || "",
                                  img: appIcon(e.icon), glyph: Glass.ic.apps, key: "app:" + e.id,
                                  rank: s + Math.min(25, 8 * Math.log(1 + launches("app:" + e.id))) });
        }
        return out.sort((a, b) => b.rank - a.rank).slice(0, 6);
    }
    readonly property var windows: {
        if (!q) return [];
        return Hyprland.toplevels.values.map(t => {
            const o = t.lastIpcObject || {};
            const s = Math.max(score(t.title), score(o.class || ""));
            const de = sp.windowEntry(o.class);
            return { kind: "window", title: t.title, sub: (o.class || "") + (o.workspace ? " · workspace " + o.workspace.name : ""),
                     glyph: Glass.ic.window, img: de ? appIcon(de.icon) : "", address: String(t.address), rank: s };
        }).filter(w => w.rank > 0).sort((a, b) => b.rank - a.rank).slice(0, 4);
    }
    readonly property var system: {
        if (!q) return [];
        const acts = [
            ["Lock screen", "lock", Glass.ic.lock, "confirm:lock", false],
            ["Sleep", "suspend", Glass.ic.night, "confirm:sleep", false],
            ["Restart", "reboot", Glass.ic.refresh, "confirm:restart", false],
            ["Shut down", "power off poweroff", Glass.ic.power, "confirm:shutdown", false],
            ["Log out", "exit quit sign out", Glass.ic.signOut, "confirm:logout", false],
            ["Wi-Fi on", "wireless network", Glass.ic.wifi, ["nmcli", "radio", "wifi", "on"], false],
            ["Wi-Fi off", "wireless network", Glass.ic.wifiOff, ["nmcli", "radio", "wifi", "off"], false],
            ["Bluetooth on", "bt", Glass.ic.bt, ["bluetoothctl", "power", "on"], false],
            ["Bluetooth off", "bt", Glass.ic.btOff, ["bluetoothctl", "power", "off"], false],
            [shell.dnd ? "Turn off Do Not Disturb" : "Do Not Disturb", "dnd focus quiet notifications", Glass.ic.dnd, "dnd", false],
            ["Screenshot (region)", "capture snip", Glass.ic.camera, ["sh", "-c", "sleep 0.3; ~/.config/hypr/trim_screenshot.sh"], false],
            ["Pick a color", "eyedropper color picker", Glass.ic.eyedropper, ["hyprpicker", "-a"], false],
            ["Clipboard history", "paste copy", Glass.ic.clipboard, "clipboard", false],
            ["Quick settings", "shade control centre center", Glass.ic.tune, "shade", false]
        ];
        return acts.map(a => ({ kind: "system", title: a[0], sub: String(a[3]).startsWith("confirm:") ? "System · asks first" : "System", glyph: a[2],
                                cmd: a[3], risky: a[4], rank: score(a[0], a[1]) }))
                   .filter(a => a.rank > 0).sort((a, b) => b.rank - a.rank).slice(0, 4);
    }
    readonly property var calc: {
        const sy = symb.q === q ? symb.calc : null;
        if (sy) return { kind: "calc", title: sy.text, sub: sy.num ? "≈ " + sy.num : "exact", glyph: Glass.ic.calc,
                         value: sy.text, tex: sy.full, png: sy.png, num: sy.num, rank: 200 };
        // arithmetic and Math: 2*(3+4), 2^10, sqrt(2), sin(pi/4), 15% of 80
        let e = ql.replace(/(\d+(?:\.\d+)?)\s*% of\s*/g, "($1/100)*").replace(/×/g, "*").replace(/÷/g, "/").replace(/\^/g, "**");
        if (!/\d/.test(e) || !/^[\d\s+\-*/().,%a-z]*$/.test(e) || !/[+\-*/%(]|[a-z]{2}/.test(e)) return null;
        const words = e.match(/[a-z]+/g) || [];
        const ok = ["sqrt", "sin", "cos", "tan", "asin", "acos", "atan", "log", "ln", "exp", "abs", "pi", "e", "round", "floor", "ceil"];
        if (words.some(w => !ok.includes(w))) return null;
        e = e.replace(/\bln\b/g, "log").replace(/\blog\b(?=\()/g, "log").replace(/\bpi\b/g, "PI").replace(/\be\b/g, "E")
             .replace(/\b(sqrt|sin|cos|tan|asin|acos|atan|log|exp|abs|round|floor|ceil|PI|E)\b/g, "Math.$1");
        try {
            const v = Function('"use strict"; return (' + e + ");")();
            if (typeof v !== "number" || !isFinite(v) || String(v) === q) return null;
            const txt = Math.abs(v) >= 1e12 || (Math.abs(v) < 1e-6 && v !== 0) ? v.toExponential(6) : String(+v.toPrecision(12));
            return { kind: "calc", title: txt, sub: q + " =", glyph: Glass.ic.calc, value: txt, rank: 200 };
        } catch (err) { return null; }
    }
    readonly property var conversions: {
        const out = [];
        const c = local.q === q ? local.convert : null, cur = net.q === q ? net.currency : null;
        if (c) out.push({ kind: "calc", title: c.text, sub: "Conversion", glyph: Glass.ic.leftRight, value: c.value, rank: 190 });
        if (cur) out.push({ kind: "calc", title: cur.text, sub: cur.note, glyph: Glass.ic.currency, value: cur.value, rank: 190 });
        return out;
    }
    readonly property var definition: {
        const d = net.q === q ? net.define : null;
        if (!d) return [];
        const s0 = ((d.langs[0] || {}).senses || [])[0] || { defs: [""] };
        return [{ kind: "define", title: d.word, sub: d.langs.map(l => l.lang).join(", "), glyph: Glass.ic.book, def: d,
                  first: s0.defs[0], rank: 40 }];
    }
    // answers, like Spotlight's: stock, coin, a team's games, weather / time somewhere
    function signed(x, unit) { return (x > 0 ? "+" : x < 0 ? "−" : "") + Math.abs(x) + (unit || ""); }
    function game(g) {
        const t = g.teams;
        return t.length === 2 ? (g.teams[0].score !== "" ? t[0].name + " " + t[0].score + " – " + t[1].score + " " + t[1].name
                                                           : t[0].name + " – " + t[1].name) : "";
    }
    readonly property var answers: {
        if (net.q !== q) return [];
        const out = [];
        const st = net.stock, cr = net.crypto, sp_ = net.sports, we = net.weather, tm = net.time;
        if (st) out.push({ sec: "Stocks", kind: "stock", title: st.symbol + "  " + st.price + " " + st.currency,
                           sub: signed(st.pct, "%") + " · " + st.name, glyph: Glass.ic.stocks, a: st, url: st.url, rank: 180 });
        if (cr) out.push({ sec: "Crypto", kind: "crypto", title: cr.name + "  €" + cr.eur.toLocaleString(Qt.locale("en_US"), "f", cr.eur < 10 ? 4 : 2),
                           sub: signed(cr.pct, "%") + " 24 h · $" + cr.usd, glyph: Glass.ic.coins, a: cr, url: cr.url, rank: 180 });
        if (sp_) out.push({ sec: "Sports", kind: "sports", title: sp_.last ? game(sp_.last) : sp_.team,
                            sub: sp_.league + (sp_.last ? " · " + Qt.formatDate(new Date(sp_.last.date), "d MMM") : ""),
                            glyph: Glass.ic.trophy, img: sp_.logo, a: sp_, url: sp_.url, rank: 170 });
        if (we) out.push({ sec: "Weather", kind: "weather", title: we.place + "  " + we.temp + "° " + we.word,
                           sub: "wind " + we.wind + " km/h · humidity " + we.humidity + "%", glyph: Glass.ic.wCloud, a: we, rank: 170 });
        if (tm) out.push({ sec: "World Clock", kind: "worldtime", title: tm.time + " in " + tm.place, sub: tm.date + " · " + tm.diff,
                           glyph: Glass.ic.clock, a: tm, value: tm.time, rank: 170 });
        return out;
    }
    readonly property var wikipedia: {
        const w = net.q === q ? net.wiki : null;
        if (answers.some(x => x.kind === "weather" || x.kind === "worldtime")) return [];    // "time in tokyo" isn't an article
        return w ? [{ kind: "wikipedia", title: w.title, sub: w.desc || "Wikipedia", glyph: Glass.ic.globe, w: w, rank: 35 }] : [];
    }
    // "#report" searches documents only: files under ~ and the drives, nothing else
    readonly property bool docsOnly: q.startsWith("#")
    readonly property string fq: docsOnly ? q.slice(1).trim() : q          // what the file search gets
    readonly property var files: (local.q === fq && !!local.docs === docsOnly ? local.files : []).map(f => ({
        kind: f.dir ? "folder" : "file", title: f.name, sub: f.path.replace(Quickshell.env("HOME"), "~"),
        glyph: f.dir ? Glass.ic.folder : /\.(png|jpe?g|gif|webp|svg)$/i.test(f.name) ? Glass.ic.image : Glass.ic.file,
        path: f.path, rank: 60 - f.score }))
    readonly property var events: {
        if (q.length < 2) return [];
        const out = [], days = (shell.cal && shell.cal.days) || {};
        for (const d of Object.keys(days).sort())
            for (const e of days[d])
                if (score(e.title) > 0 && !out.some(o => o.title === e.title && o.day === d))
                    out.push({ kind: "event", title: e.title, day: d, ev: e, glyph: Glass.ic.cal,
                               sub: Qt.formatDate(new Date(d + "T00:00:00"), "ddd d MMM") + (e.allday ? " · all day" : " · " + e.start + "–" + e.end),
                               rank: score(e.title) });
        return out.slice(0, 4);
    }
    readonly property var mails: (local.q === q ? local.mail : []).map(m => ({
        kind: "mail", title: m.subject || "(no subject)", sub: m.from + " · " + m.date, glyph: Glass.ic.mail, m: m, rank: 20 }))
    // web searches go through flashbang (bang redirects: "!w …", "!yt …"; Google otherwise)
    function webSearch(text) { Quickshell.execDetached(["xdg-open", "https://flashbang.tech/?q=" + encodeURIComponent(text)]); }
    // suggestions come straight from flashbang (no helper process, 60 ms after the last key),
    // so they keep up with typing; a newer keystroke cancels the request still out
    property var sugg: ({ q: "", list: [] })
    property var suggReq: null
    function fetchSuggest(text) {
        if (suggReq) suggReq.abort();
        const x = new XMLHttpRequest();
        suggReq = x;
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || x.status !== 200) return;
            try {
                const d = JSON.parse(x.responseText);
                sp.sugg = { q: text, list: (d[1] || []).filter(t => t.toLowerCase() !== text.toLowerCase()).slice(0, 6) };
            } catch (e) {}
        };
        x.open("GET", "https://flashbang.tech/suggest?q=" + encodeURIComponent(text) + "&sp=google&site_specific_forward=1");
        x.send();
    }
    Timer {
        id: suggLater; interval: 60
        onTriggered: if (sp.q.length >= 2 && !sp.q.startsWith(">") && !sp.docsOnly && !sp.looksMath(sp.q)) sp.fetchSuggest(sp.q)
    }
    readonly property var suggestions: (sugg.q === q ? sugg.list : []).map(t => ({
        kind: "suggest", title: t, sub: "Search", glyph: Glass.ic.search, text: t, rank: 5 }))
    readonly property var web: q ? [{ kind: "web", title: "Search the web for “" + q + "”", sub: "flashbang · Google", glyph: Glass.ic.globe, rank: 1 },
                                    { kind: "wiki", title: "Look up “" + q + "” on Wikipedia", sub: "Wikipedia", glyph: Glass.ic.book, rank: 1 }] : []
    // "photos.google.com", "localhost:8080/x", "https://…" open directly; a bare "name.ext" that's
    // really a file extension (main.py, notes.md) stays a search unless a scheme, www. or path says otherwise
    readonly property string site: {
        if (/^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(q)) return q;
        const m = /^((?:[a-z0-9-]+\.)+([a-z]{2,63})|localhost|\d{1,3}(?:\.\d{1,3}){3})(:\d{1,5})?([\/?#]\S*)?$/i.exec(q);
        if (!m) return "";
        const fileExt = /^(py|md|sh|rs|js|ts|qml|json|txt|log|conf|cfg|ini|toml|yaml|yml|pdf|png|jpe?g|gif|svg|zip|tar|gz|mov|mp[34]|c|h|cc|cpp|go|so|pl|rb|lua|kt|java|html?|css)$/i;
        if (m[2] && fileExt.test(m[2]) && !m[3] && !m[4] && !/^www\./i.test(q)) return "";
        return (/^(localhost|\d)/i.test(q) ? "http://" : "https://") + q;
    }
    readonly property var website: site ? [{ kind: "site", title: q, sub: "Open " + site, glyph: Glass.ic.globe, url: site, rank: 250 }] : []
    readonly property var command: q.startsWith(">") && q.length > 1
        ? [{ kind: "cmd", title: "Run " + q.slice(1).trim(), sub: "in kitty", glyph: Glass.ic.terminal, rank: 300 }] : []

    // ---------------- the list: sections in Spotlight's spirit, best guess on top
    readonly property var rows: {
        if (!q) return [];
        if (docsOnly) {
            const docs = files.filter(r => r.kind === "file");
            return docs.length ? [{ header: "Documents" }].concat(docs.map((r, i) => Object.assign({}, r, { pi: i }))) : [];
        }
        const pools = [apps, windows, system, files.slice(0, 1)];
        const best = [].concat(...pools).filter(r => r.rank >= 50).sort((a, b) => b.rank - a.rank)[0];
        const sections = [
            ["", command],
            ["Website", website],
            ["Calculator", calc ? [calc] : []],
            ["Conversion", conversions],
            ["Stocks", answers.filter(a => a.sec === "Stocks")],
            ["Crypto", answers.filter(a => a.sec === "Crypto")],
            ["Sports", answers.filter(a => a.sec === "Sports")],
            ["Weather", answers.filter(a => a.sec === "Weather")],
            ["World Clock", answers.filter(a => a.sec === "World Clock")],
            ["Top Hit", best ? [best] : []],
            ["Applications", apps.filter(r => r !== best)],
            ["Windows", windows.filter(r => r !== best)],
            ["System", system.filter(r => r !== best)],
            ["Definition", definition],
            ["Wikipedia", wikipedia],
            ["Folders", files.filter(r => r.kind === "folder" && r !== best).slice(0, 4)],
            ["Documents", files.filter(r => r.kind === "file" && r !== best).slice(0, 6)],
            ["Events", events],
            ["Mail", mails],
            ["Suggestions", suggestions],
            ["Web", web]
        ];
        const out = [];
        let n = 0;
        for (const [name, list] of sections) {
            if (!list.length) continue;
            if (name) out.push({ header: name });
            for (const r of list) out.push(Object.assign({}, r, { pi: n++ }));   // pi: position among the picks
        }
        return out;
    }
    readonly property var picks: rows.filter(r => !r.header)
    readonly property var current: picks[Math.min(sel, picks.length - 1)] || null

    function move(d) { sel = Math.max(0, Math.min(picks.length - 1, sel + d)); armed = ""; }
    function nextSection() {
        const i = rows.findIndex(r => r.pi === sel);
        for (let k = i + 1; k < rows.length - 1; k++)
            if (rows[k].header) { sel = rows[k + 1].pi; return; }
        sel = 0;
    }

    // ---------------- doing things
    function run(r, reveal) {
        if (!r) return;
        const ex = cmd => Quickshell.execDetached(cmd);
        switch (r.kind) {
        case "app": r.entry.execute(); used(r.key); break;
        case "window": ex(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:' + (r.address.startsWith("0x") ? "" : "0x") + r.address + '" })']); break;
        case "file": ex(reveal ? ["kitty", "-e", "elio", r.path] : ["xdg-open", r.path]); used("path:" + r.path); break;
        case "folder": ex(["kitty", "-e", "elio", r.path]); used("path:" + r.path); break;
        case "calc": ex(["wl-copy", "--", r.value]); break;
        case "define": ex(["xdg-open", r.def.url]); break;
        case "wikipedia": ex(["xdg-open", r.w.url]); break;
        case "site": ex(["xdg-open", r.url]); break;
        case "stock": case "crypto": case "sports": if (r.url) ex(["xdg-open", r.url]); break;
        case "weather": ex(["wl-copy", "--", r.title]); break;
        case "worldtime": ex(["wl-copy", "--", r.value]); break;
        case "event": shell.select(new Date(r.day + "T00:00:00")); shell.setOpen(true); break;
        case "mail":
            if (r.m.gmail && r.m.msgid) ex(["xdg-open", "https://mail.google.com/mail/u/0/#search/rfc822msgid%3A" + encodeURIComponent(r.m.msgid)]);
            else ex(["kitty", "--class", "herald", "-e", "herald"]);
            break;
        case "web": webSearch(q); break;
        case "suggest": webSearch(r.text); break;
        case "wiki": ex(["xdg-open", "https://en.wikipedia.org/w/index.php?search=" + encodeURIComponent(q)]); break;
        case "cmd": ex(["kitty", "--hold", "-e", "sh", "-c", q.slice(1).trim()]); break;
        case "system":
            if (r.risky && armed !== r.title) { armed = r.title; return; }    // ask once more
            if (typeof r.cmd === "string" && r.cmd.startsWith("confirm:")) { close(); shell.confirmAsk(r.cmd.slice(8)); return; }
            if (r.cmd === "dnd") shell.dnd = !shell.dnd;
            else if (r.cmd === "clipboard") Quickshell.execDetached(["qs", "-c", "shade", "ipc", "call", "clipboard", "show"]);
            else if (r.cmd === "shade") shell.setOpen(true);
            else ex(r.cmd);
            break;
        }
        close();
    }
    function copyOf(r) {
        if (!r) return "";
        if (r.kind === "calc") return r.tex ? "$$" + r.tex + "$$" : r.value;     // markdown + LaTeX
        if (r.kind === "define") return r.title + ": " + r.first;
        if (r.kind === "wikipedia") return r.w.extract;
        return r.path ? r.path : r.title;
    }

    function looksMath(t) {
        return /[=^*\/+()\[\]!]|\d\s*[a-z]|\b(derivative|integral|d\/d[a-z]|taylor|series|solve|limit|factor|expand|simplify|approx|sqrt|sin|cos|tan|log|ln|exp|det|inv|pi)\b/i.test(t);
    }
    function toggle() { open ? close() : show(); }
    function show() { query = ""; sel = 0; armed = ""; try { Hyprland.refreshToplevels(); } catch (e) {} open = true; }
    function close() { open = false; }

    // ---------------- backend
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/shade/search.json"
        printErrors: false
        onAdapterUpdated: writeAdapter()
        JsonAdapter { id: stats; property var launches: ({}) }
    }
    Process {
        id: iconProc
        running: true
        command: ["python3", sp.shell.dir + "/scripts/search.py", "icons"]
        stdout: StdioCollector { onStreamFinished: { try { sp.iconMap = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: localProc
        stdout: StdioCollector { onStreamFinished: { try { sp.local = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: calcProc
        stdout: StdioCollector { onStreamFinished: { try { sp.symb = JSON.parse(text); } catch (e) {} } }
    }
    Timer {
        id: calcLater; interval: 250
        // anything that looks like maths goes to SymPy (search.py checks it before evaluating)
        onTriggered: if (sp.looksMath(sp.q) && !sp.q.startsWith(">") && !sp.docsOnly) {
            calcProc.running = false;
            calcProc.command = ["python3", sp.shell.dir + "/scripts/search.py", "calc", sp.q];
            calcProc.running = true;
        }
    }
    Process {
        id: netProc
        stdout: StdioCollector { onStreamFinished: { try { sp.net = JSON.parse(text); } catch (e) {} } }
    }
    Timer {
        id: localLater; interval: 120
        onTriggered: if (sp.fq && !sp.q.startsWith(">")) {
            localProc.running = false;
            localProc.command = ["python3", sp.shell.dir + "/scripts/search.py", sp.docsOnly ? "docs" : "local", sp.fq];
            localProc.running = true;
        }
    }
    Timer {
        id: netLater; interval: 450
        // currency, Wiktionary, Wikipedia, answers, suggestions (3+ characters, not maths or a command)
        onTriggered: if (sp.q.length >= 3 && !sp.q.startsWith(">") && !sp.docsOnly && !sp.calc && !sp.looksMath(sp.q)) {
            netProc.running = false;
            netProc.command = ["python3", sp.shell.dir + "/scripts/search.py", "net", sp.q];
            netProc.running = true;
        }
    }
    onQueryChanged: { sel = 0; armed = ""; localLater.restart(); netLater.restart(); calcLater.restart(); suggLater.restart(); }

    IpcHandler {
        target: "search"
        function toggle(): void { sp.toggle(); }
        function show(): void { sp.show(); }
        function hide(): void { sp.close(); }
    }

    // grows out of the wallpaper frame's bottom edge, centred under the bottom bar's middle
    // (the utilities' GlassWindow: same size, slide, blur and click-outside-to-close)
    GlassWindow {
        id: win
        open: sp.open
        namespace: "shade-search"
        screen: sp.shell.focusedScreen()
        along: (fb.L + fb.W - fb.R) / 2
        onDismissed: sp.close()
        onOpened: { field.text = ""; field.forceActiveFocus(); }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // search field
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Ph { weight: "bold"; icon: Glass.ic.search; color: Glass.textFaint; size: 18 }
                TextInput {
                    id: field
                    Layout.fillWidth: true
                    color: Glass.textPrimary
                    font.family: Glass.font; font.styleName: ""; font.weight: Glass.wBody
                    font.pixelSize: Glass.fsLarge + 4
                    selectionColor: Glass.soft(Pal.primary, 0.12)
                    onTextChanged: sp.query = text
                    GText { visible: !field.text; text: "Search apps, files, the web…"; color: Glass.tick; font.pixelSize: Glass.fsLarge + 4 }
                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        if (event.key === Qt.Key_Escape) { if (field.text) field.text = ""; else sp.close(); }
                        else if (event.key === Qt.Key_Down) sp.move(1);
                        else if (event.key === Qt.Key_Up) sp.move(-1);
                        else if (event.key === Qt.Key_Tab) sp.nextSection();
                        // ← → work the preview (language tabs, scrolling) when it has something to work
                        else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && preview.arrow(event.key === Qt.Key_Right ? 1 : -1)) {}
                        else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) preview.page(event.key === Qt.Key_PageDown ? 1 : -1);
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) sp.run(sp.current, ctrl);
                        else if (ctrl && event.key === Qt.Key_C && !field.selectedText) {
                            Quickshell.execDetached(["wl-copy", "--", sp.copyOf(sp.current)]);
                            sp.close();
                        } else return;
                        event.accepted = true;
                    }
                }
                GText { visible: !!sp.armed; text: "Enter again to " + sp.armed.toLowerCase(); color: Glass.red; font.pixelSize: Glass.fs(12) }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

            // nothing typed yet
            Item {
                visible: sp.rows.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                GText {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: sp.q ? "No results" : "Apps · windows · files · calculator · conversions · weather · stocks\n“>” runs a command · “#” searches documents only · a domain opens the site"
                    color: Glass.tick
                    font.pixelSize: Glass.fs(12)
                    lineHeight: 1.4
                }
            }

            RowLayout {
                visible: sp.rows.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                    // results
                    ListView {
                        id: list
                        Layout.preferredWidth: 360
                        Layout.fillHeight: true
                        clip: true
                        model: sp.rows
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool on: !modelData.header && modelData.pi === sp.sel
                            width: list.width
                            height: modelData.header ? 26 : 38
                            onOnChanged: if (on) list.positionViewAtIndex(index, ListView.Contain)
                            GText {
                                visible: !!row.modelData.header
                                x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                                text: row.modelData.header || ""
                                color: Glass.tick
                                font.pixelSize: Glass.fs(11)
                            }
                            Rectangle {
                                visible: !row.modelData.header
                                anchors.fill: parent
                                radius: Glass.rControl
                                color: row.on ? Glass.soft(Pal.primary, 0.12) : (rowArea.containsMouse ? Glass.hoverBg : "transparent")
                                UiReveal {}
                                Rectangle {                     // the selection bar
                                    visible: row.on
                                    x: 0; y: 6
                                    width: 3; height: parent.height - 12
                                    radius: 1.5
                                    color: Pal.primary
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10
                                    Item {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        Image {
                                            id: rowImg
                                            anchors.fill: parent
                                            visible: !!row.modelData.img && status === Image.Ready
                                            source: row.modelData.img || ""
                                            sourceSize.width: 44
                                            sourceSize.height: 44
                                            asynchronous: true
                                        }
                                        Ph {
                                            weight: "bold"
                                            anchors.centerIn: parent
                                            visible: !rowImg.visible
                                            icon: row.modelData.glyph || ""
                                            color: row.on ? Glass.textPrimary : Glass.textBody
                                            size: 16
                                        }
                                    }
                                    GText { Layout.fillWidth: true; text: row.modelData.title || ""; color: Glass.textPrimary; elide: Text.ElideRight }
                                    GText { Layout.maximumWidth: 150; text: row.modelData.sub || ""; color: row.on ? Glass.textBody : Glass.tick; font.pixelSize: Glass.fs(11); elide: Text.ElideMiddle }
                                }
                                MouseArea {
                                    id: rowArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { if (sp.sel === row.modelData.pi) sp.run(sp.current, false); else sp.sel = row.modelData.pi; }
                                    onDoubleClicked: { sp.sel = row.modelData.pi; sp.run(sp.current, false); }
                                }
                            }
                        }
                    }

                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

                // preview of the selected result
                SearchPreview {
                    id: preview
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    item: sp.current
                    launches: sp.current && sp.current.key ? sp.launches(sp.current.key) : 0
                }
            }
        }
    }
}
