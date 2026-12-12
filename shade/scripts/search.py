#!/usr/bin/env python3
"""Backend for the search launcher (Search.qml), one line of JSON per call.

    search.py docs QUERY  files only (no folders), up to 40: the launcher's "#…"
    search.py nc-index    rebuild the Nextcloud file list (run in the background by searches)
    search.py local QUERY files and folders under ~ and DRIVES (fd), mail subjects / senders from
                          Herald's cache, unit conversions ("5 km in mi", "100 f to c")
    search.py net QUERY   things that need the network: currency ("100 eur in usd",
                          frankfurter.app); for a single word, its full Wiktionary entry in every
                          language it exists in (etymology, pronunciation, senses); and the
                          best-matching Wikipedia article's summary and picture; and, when the
                          query fits: a stock ("NVDA", "nvidia stock"; Yahoo Finance), a coin
                          ("bitcoin", "eth price"; CoinGecko), a team's last / next game
                          ("ajax", "lakers score"; ESPN), "weather paris", "time in tokyo"
                          (Open-Meteo); and search suggestions (flashbang.tech, Google)
    search.py calc EXPR   SymPy: exact / symbolic maths ("integral of x^2 sin x", "d/dx e^(2x)",
                          "solve x^2 - 5x + 6 = 0", "limit sin(x)/x as x->0", "taylor cos x",
                          "factor x^4-1", "det([[1,2],[3,4]])", "sqrt(8)", "50!"), answer as text,
                          LaTeX and a rendered PNG (latex + dvipng) in $XDG_RUNTIME_DIR/shade/calc
    search.py icons       {icon name: file} of full-colour app icons (hicolor, Flatpak, pixmaps,
                          breeze; never the flat "-symbolic" ones Adwaita now uses for apps),
                          cached a day in ~/.cache/shade/icons.json
"""
import time
import glob
import json
import os
import re
import sqlite3
import subprocess
import sys
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
# other local disks searched alongside ~ (only while mounted)
DRIVES = ["/mnt/SAMSUNG-SSD-970-EVO-Plus-2TB"]
SKIP = [".cache", ".local/share/Trash", ".var", ".npm", ".gradle", ".rustup", ".cargo", "node_modules",
        ".git", "go/pkg", ".venv", "venv", "__pycache__", "Android/Sdk"]

# ---- units: factor to a base unit per dimension (temperature handled apart)
UNITS = {
    "length": {"mm": 1e-3, "cm": 1e-2, "m": 1, "km": 1e3, "in": 0.0254, "inch": 0.0254, "inches": 0.0254,
               "ft": 0.3048, "feet": 0.3048, "foot": 0.3048, "yd": 0.9144, "mi": 1609.344, "mile": 1609.344,
               "miles": 1609.344, "nmi": 1852, "au": 1.495978707e11, "ly": 9.4607e15, "pc": 3.0857e16, "kpc": 3.0857e19,
               "mpc": 3.0857e22},
    "mass": {"mg": 1e-6, "g": 1e-3, "kg": 1, "t": 1e3, "lb": 0.45359237, "lbs": 0.45359237, "oz": 0.028349523,
             "st": 6.35029318, "msun": 1.98847e30},
    "time": {"ms": 1e-3, "s": 1, "sec": 1, "min": 60, "h": 3600, "hr": 3600, "hours": 3600, "day": 86400,
             "days": 86400, "week": 604800, "weeks": 604800, "yr": 31557600, "year": 31557600, "years": 31557600,
             "gyr": 3.15576e16},
    "speed": {"m/s": 1, "km/h": 1 / 3.6, "kmh": 1 / 3.6, "mph": 0.44704, "kn": 0.514444, "knots": 0.514444},
    "data": {"b": 1, "kb": 1e3, "mb": 1e6, "gb": 1e9, "tb": 1e12, "kib": 1024, "mib": 1024 ** 2, "gib": 1024 ** 3,
             "tib": 1024 ** 4},
    "area": {"m2": 1, "km2": 1e6, "ha": 1e4, "acre": 4046.8564, "acres": 4046.8564, "ft2": 0.09290304},
    "volume": {"ml": 1e-3, "l": 1, "cl": 1e-2, "gal": 3.785411784, "floz": 0.0295735, "cup": 0.2365882, "m3": 1e3},
    "energy": {"j": 1, "kj": 1e3, "cal": 4.184, "kcal": 4184, "kwh": 3.6e6, "ev": 1.602176634e-19, "erg": 1e-7},
}
TEMP = {"c": "c", "°c": "c", "celsius": "c", "f": "f", "°f": "f", "fahrenheit": "f", "k": "k", "kelvin": "k"}
CONV = re.compile(r"^\s*(-?[\d.,]+)\s*([a-z°/0-9]+)\s+(?:in|to|as|->)\s+([a-z°/0-9]+)\s*$", re.I)


def fmt(x):
    if x == 0:
        return "0"
    if abs(x) >= 1e9 or abs(x) < 1e-4:
        return f"{x:.4g}"
    return f"{x:,.6f}".rstrip("0").rstrip(".")


def convert(q):
    m = CONV.match(q)
    if not m:
        return None
    v, a, b = float(m.group(1).replace(",", "")), m.group(2).lower(), m.group(3).lower()
    if a in TEMP and b in TEMP:
        c = {"c": v, "f": (v - 32) * 5 / 9, "k": v - 273.15}[TEMP[a]]
        out = {"c": c, "f": c * 9 / 5 + 32, "k": c + 273.15}[TEMP[b]]
        return {"text": f"{fmt(v)} {m.group(2)} = {fmt(out)} {m.group(3)}", "value": fmt(out)}
    for table in UNITS.values():
        if a in table and b in table:
            out = v * table[a] / table[b]
            return {"text": f"{fmt(v)} {m.group(2)} = {fmt(out)} {m.group(3)}", "value": fmt(out)}
    return None


def remote_mounts():
    """Mounts under ~ that aren't local disks (sshfs, rclone, …): even stat-ing them can hang."""
    out = []
    try:
        with open("/proc/mounts") as f:
            for line in f:
                _, point, fstype = line.split()[:3]
                if point.startswith(HOME + "/") and (fstype.startswith("fuse") or fstype in ("nfs", "nfs4", "cifs")):
                    out.append(os.path.relpath(point, HOME))
    except OSError:
        pass
    return out


# ---- Nextcloud (rclone WebDAV mount): too slow to walk per keystroke (a full listing takes ~40 s),
# so it is searched from a list kept in NC_INDEX, refreshed in the background every NC_MAX_AGE while
# the mount is up. Results only show while it is mounted (they open through it).
NC_MOUNT = os.path.join(HOME, "Nextcloud")
NC_REMOTE = "nextcloud:"
NC_INDEX = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "shade", "nextcloud.tsv")
NC_MAX_AGE = 30 * 60


def nc_connected():
    """From the mount table, never by touching the mount (a stalled WebDAV mount can hang a stat)."""
    try:
        with open("/proc/mounts") as f:
            return any(line.split()[1] == NC_MOUNT for line in f)
    except OSError:
        return False


def nc_index():
    """`search.py nc-index`: rebuild NC_INDEX (path<TAB>modtime per line, folders end in /). One at
    a time (lock); the old list stays until the new one is complete."""
    import fcntl
    os.makedirs(os.path.dirname(NC_INDEX), exist_ok=True)
    with open(NC_INDEX + ".lock", "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return {"skipped": "already indexing"}
        tmp = NC_INDEX + ".part"
        with open(tmp, "w") as out:
            r = subprocess.run(["rclone", "lsf", "-R", "--format", "pt", "--separator", "\t", "--timeout", "15s",
                                "--contimeout", "10s", NC_REMOTE], stdout=out, stderr=subprocess.DEVNULL, timeout=600)
        if r.returncode != 0:
            os.remove(tmp)
            return {"error": f"rclone exit {r.returncode}"}
        os.replace(tmp, NC_INDEX)
        return {"ok": True}


def nc_refresh_if_stale():
    try:
        fresh = time.time() - os.path.getmtime(NC_INDEX) < NC_MAX_AGE
    except OSError:
        fresh = False
    if not fresh:                        # in the background: this search uses the list there is
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "nc-index"], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def nc_files(q, only_files):
    if not nc_connected():
        return []
    nc_refresh_if_stale()
    out, ql = [], q.lower()
    try:
        with open(NC_INDEX) as f:
            for line in f:
                rel, _, mt = line.rstrip("\n").partition("\t")
                is_dir = rel.endswith("/")
                rel = rel.rstrip("/")
                name = rel.rsplit("/", 1)[-1]
                if ql not in name.lower() or (only_files and is_dir):
                    continue
                try:
                    mtime = time.mktime(time.strptime(mt[:19], "%Y-%m-%d %H:%M:%S"))
                except ValueError:
                    mtime = 0
                out.append({"path": os.path.join(NC_MOUNT, rel), "name": name, "dir": is_dir, "mtime": mtime})
    except OSError:
        return []
    return out


def home_aliases():
    """Links in ~ that point into one of DRIVES (~/Documents -> /mnt/…/Documents): [(target, link)],
    longest target first, so a file found on the drive is shown at its ~ path."""
    out = []
    try:
        with os.scandir(HOME) as it:
            for e in it:
                if e.is_symlink():
                    t = os.path.realpath(e.path)
                    if any(t == d or t.startswith(d + "/") for d in DRIVES):
                        out.append((t, e.path))
    except OSError:
        pass
    return sorted(out, key=lambda a: -len(a[0]))


def via_home(p, aliases):
    for t, link in aliases:
        if p == t or p.startswith(t + "/"):
            return link + p[len(t):]
    return p


def files(q, limit=12, only_files=False):
    if len(q) < 2:
        return []
    cmd = ["fd", "--ignore-case", "--fixed-strings", "--max-results", str(max(60, limit * 2)), "--absolute-path",
           "--one-file-system"] + (["--type", "f"] if only_files else [])
    for s in SKIP + remote_mounts():
        cmd += ["--exclude", s]
    # one fd per root, side by side, each with its own --max-results: a big drive (thousands of
    # Minecraft files) can't use up the budget before ~ is searched
    roots = [HOME] + [d for d in DRIVES if os.path.ismount(d)]   # unmounted: just an empty dir
    procs = [subprocess.Popen(cmd + [q, r], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
             for r in roots]
    lines = []
    for pr in procs:
        try:
            lines += pr.communicate(timeout=2.5)[0].splitlines()
        except subprocess.TimeoutExpired:
            pr.kill()
            pr.communicate()
    out = []
    ql = q.lower()
    aliases = home_aliases()
    for p in lines:
        p = via_home(p.rstrip("/"), aliases)
        name = os.path.basename(p)
        nl = name.lower()
        score = (0 if nl == ql else 1 if nl.startswith(ql) else 2 if ql in nl else 3) * 10 + p.count("/") \
            + (5 if "/." in p else 0)
        try:
            mtime = os.path.getmtime(p)
        except OSError:
            mtime = 0
        out.append({"path": p, "name": name, "dir": os.path.isdir(p), "mtime": mtime, "score": score})
    for f in nc_files(q, only_files):    # Nextcloud, from its index (no network while typing)
        nl, p = f["name"].lower(), f["path"]
        f["score"] = (0 if nl == ql else 1 if nl.startswith(ql) else 2) * 10 + p.count("/") + (5 if "/." in p else 0)
        out.append(f)
    out.sort(key=lambda f: (f["score"], -f["mtime"]))
    return out[:limit]


def mail(q):
    if len(q) < 3:
        return []
    out = []
    like = f"%{q}%"
    try:                                 # only accounts still in Herald's config
        import yaml
        with open(os.path.expanduser("~/.herald/conf.yaml")) as f:
            ids = [src.get("id") for src in (yaml.safe_load(f) or {}).get("sources") or [] if src.get("kind") == "mail"]
    except Exception:
        ids = []
    for db in [os.path.expanduser(f"~/.herald/cached/conf-{i}.db") for i in ids if i]:
        try:
            con = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=1)
            rows = con.execute(
                "SELECT sender, subject, date, message_id, source_id FROM emails "
                "WHERE subject LIKE ? OR sender LIKE ? ORDER BY date DESC LIMIT 6", (like, like)).fetchall()
            con.close()
        except sqlite3.Error:
            continue
        out += [{"from": r[0] or "", "subject": r[1] or "", "date": (r[2] or "")[:10], "msgid": (r[3] or "").strip("<>"),
                 "gmail": r[4] == "default-mail"} for r in rows]
    out.sort(key=lambda m: m["date"], reverse=True)
    return out[:6]


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "shade-search"})
    with urllib.request.urlopen(req, timeout=4) as r:
        return json.load(r)


def currency(q):
    m = re.match(r"^\s*([\d.,]+)\s*([a-z]{3})\s+(?:in|to|as)\s+([a-z]{3})\s*$", q, re.I)
    if not m:
        return None
    v, a, b = float(m.group(1).replace(",", "")), m.group(2).upper(), m.group(3).upper()
    d = fetch("https://api.frankfurter.app/latest?" + urllib.parse.urlencode({"amount": v, "from": a, "to": b}))
    out = d["rates"][b]
    return {"text": f"{fmt(v)} {a} = {fmt(out)} {b}", "value": fmt(out), "note": "ECB rate of " + d.get("date", "")}


WORD = re.compile(r"^\s*(?:define\s+)?([^\W\d_][\w'-]{1,})\s*$", re.I | re.U)
SKIP_SECTIONS = ("Etymology", "Pronunciation", "Anagrams", "References", "See also", "Derived", "Related",
                 "Translations", "Descendants", "Further reading", "Alternative", "Usage", "Synonyms", "Antonyms",
                 "Hypernyms", "Hyponyms", "Coordinate", "Collocations", "Conjugation", "Declension", "Inflection",
                 "Quotations", "Statistics", "Mutation", "Compounds", "Notes")


def define(q):
    """The Wiktionary entry for a single word: per language, etymology, IPA and senses."""
    m = WORD.match(q)
    if not m:
        return None
    from bs4 import BeautifulSoup
    word, d = m.group(1), None
    for cand in dict.fromkeys([word, word.lower()]):
        url = "https://en.wiktionary.org/w/api.php?" + urllib.parse.urlencode(
            {"action": "parse", "page": cand, "prop": "text", "format": "json", "formatversion": 2, "redirects": 1})
        r = {}
        for _ in range(2):                    # once more if busy (it shares the moment with other lookups)
            try:
                r = fetch(url)
                break
            except Exception:
                time.sleep(0.3)
        if "parse" in r:
            d = r
            break
    if not d:
        return None
    root = BeautifulSoup(d["parse"]["text"], "html.parser").select_one(".mw-parser-output")
    if root is None:
        return None
    clean = lambda el: re.sub(r"\s+", " ", el.get_text(" ", strip=True)).replace(" ,", ",").replace(" .", ".") \
        .replace("( ", "(").replace(" )", ")").replace("“ ", "“").replace(" ”", "”").strip()
    langs, cur, sect = [], None, ""
    for el in root.find_all(recursive=False):
        cls = " ".join(el.get("class", []))
        if "mw-heading2" in cls:
            cur = {"lang": clean(el.find("h2") or el), "etym": [], "ipa": [], "senses": []}
            langs.append(cur)
            sect = ""
            continue
        if cur is None:
            continue
        if "mw-heading" in cls:
            sect = clean(el.find(["h3", "h4", "h5"]) or el)
            continue
        if sect.startswith("Etymology") and el.name == "p" and len(cur["etym"]) < 3:
            t = clean(el)
            if t:
                cur["etym"].append(t)
        elif sect.startswith("Pronunciation") and el.name == "ul":
            for ipa in el.select(".IPA")[:3]:
                t = clean(ipa)
                if t and t not in cur["ipa"]:
                    cur["ipa"].append(t)
        elif el.name == "ol" and sect and not sect.startswith(SKIP_SECTIONS):
            defs = []
            for li in el.find_all("li", recursive=False):
                for x in li.find_all(["ul", "ol", "dl", "sup"]):
                    x.decompose()
                t = clean(li)
                if t:
                    defs.append(t)
            if defs and len(cur["senses"]) < 4:
                cur["senses"].append({"pos": re.sub(r"\s*\d+$", "", sect), "defs": defs[:5]})
    langs = [l for l in langs if l["senses"]]
    langs.sort(key=lambda l: l["lang"] != "English")          # English first, then page order
    if not langs:
        return None
    return {"word": d["parse"]["title"], "langs": langs[:8],
            "url": "https://en.wiktionary.org/wiki/" + urllib.parse.quote(d["parse"]["title"])}


def wiki(q):
    """The best-matching Wikipedia article: title, one-line description, summary, picture."""
    if len(q) < 3 or q.startswith(">"):
        return None
    try:
        hits = fetch("https://en.wikipedia.org/w/api.php?" + urllib.parse.urlencode(
            {"action": "opensearch", "search": q, "limit": 1, "namespace": 0, "format": "json"}))
        if not hits[1]:
            return None
        sm = fetch("https://en.wikipedia.org/api/rest_v1/page/summary/" + urllib.parse.quote(hits[1][0].replace(" ", "_")))
    except Exception:
        return None
    if sm.get("type") == "disambiguation" or not sm.get("extract"):
        return None
    return {"title": sm.get("title", ""), "desc": sm.get("description", ""), "extract": sm["extract"],
            "thumb": (sm.get("thumbnail") or {}).get("source", ""),
            "url": ((sm.get("content_urls") or {}).get("desktop") or {}).get("page", "")}


# ---- symbolic maths (SymPy). The input is whatever is typed into search, so it is checked
# against an allow-list of names before SymPy (which evaluates it) ever sees it.
MATH_FUNCS = {"sin", "cos", "tan", "cot", "sec", "csc", "asin", "acos", "atan", "atan2", "sinh", "cosh", "tanh",
              "asinh", "acosh", "atanh", "exp", "log", "ln", "sqrt", "cbrt", "root", "abs", "Abs", "floor", "ceiling",
              "factorial", "binomial", "gamma", "beta", "erf", "zeta", "re", "im", "conjugate", "arg", "sign",
              "diff", "integrate", "limit", "series", "solve", "simplify", "expand", "factor", "apart",
              "together", "cancel", "trigsimp", "nsimplify", "summation", "product", "Matrix",
              "det", "inv", "Eq", "N", "gcd", "lcm", "isprime", "primefactors", "factorint",
              "mod", "Mod", "Max", "Min", "pi", "E", "I", "oo", "inf", "infinity", "e", "i"}
GREEK = {"alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta", "iota", "kappa", "mu", "nu",
         "xi", "rho", "sigma", "tau", "phi", "chi", "psi", "omega"}
WORDS_OK = MATH_FUNCS | GREEK | {"derivative", "integral", "of", "from", "to", "solve", "for", "as", "limit",
                                 "taylor", "series", "around", "at", "factor", "expand", "simplify", "approx", "and"}


def _sympy(q):
    import sympy as sp
    from sympy.parsing.sympy_parser import (parse_expr, standard_transformations,
                                            implicit_multiplication_application, convert_xor, factorial_notation)
    T = standard_transformations + (implicit_multiplication_application, convert_xor, factorial_notation)
    t = q.strip().replace("÷", "/").replace("×", "*").replace("−", "-").replace("→", "->").replace("∞", "oo")
    words = re.findall(r"[A-Za-z_]+", t)
    if not t or "__" in t or any(c in t for c in "\"';`\\{}$#@&|?") or \
            any(w not in WORDS_OK and len(w) > 2 and not re.fullmatch(r"d[a-z]", w) for w in words):
        raise ValueError("not maths")
    ns = {n: getattr(sp, n) for n in MATH_FUNCS if hasattr(sp, n)}
    ns.update({"ln": sp.log, "e": sp.E, "i": sp.I, "oo": sp.oo, "inf": sp.oo, "infinity": sp.oo, "abs": sp.Abs,
               "mod": sp.Mod, "det": lambda m: sp.Matrix(m).det(), "inv": lambda m: sp.Matrix(m).inv(),
               "Matrix": sp.Matrix, "Eq": sp.Eq, "N": sp.N})
    P = lambda s, ev=True: parse_expr(s.strip().replace("^", "**"), local_dict=dict(ns), transformations=T, evaluate=ev)

    def var(e):
        fs = sorted(getattr(e, "free_symbols", set()), key=lambda s: (s.name != "x", s.name))
        return fs[0] if fs else sp.Symbol("x")

    approx = t.lower().startswith("approx ")
    if approx:
        t = t[7:]
    m = re.match(r"^(?:derivative of|d/d([a-z]))\s+(.+)$", t, re.I)
    if m:
        e = P(m.group(2)); x = sp.Symbol(m.group(1)) if m.group(1) else var(e)
        lhs = sp.Derivative(e, x); return lhs, lhs.doit(), approx
    m = re.match(r"^integral of\s+(.+?)(?:\s+d([a-z]))?(?:\s+from\s+(.+?)\s+to\s+(.+))?$", t, re.I)
    if m:
        e = P(m.group(1)); x = sp.Symbol(m.group(2)) if m.group(2) else var(e)
        lhs = sp.Integral(e, (x, P(m.group(3)), P(m.group(4)))) if m.group(3) else sp.Integral(e, x)
        return lhs, lhs.doit(), approx
    m = re.match(r"^limit\s+(?:of\s+)?(.+?)\s+as\s+([a-z])\s*->\s*(.+)$", t, re.I)
    if m:
        e = P(m.group(1)); x = sp.Symbol(m.group(2)); lhs = sp.Limit(e, x, P(m.group(3)))
        return lhs, lhs.doit(), approx
    m = re.match(r"^(?:taylor|series)\s+(?:of\s+)?(.+?)(?:\s+(?:around|at)\s+(.+))?$", t, re.I)
    if m:
        e = P(m.group(1)); x = var(e)
        return e, sp.series(e, x, P(m.group(2)) if m.group(2) else 0, 6), approx
    m = re.match(r"^(factor|expand|simplify)\s+(.+)$", t, re.I)
    if m:
        return P(m.group(2), False), getattr(sp, m.group(1).lower())(P(m.group(2))), approx
    m = re.match(r"^solve\s+(.+?)(?:\s+for\s+([a-z]))?$", t, re.I)
    if m or ("=" in t and "==" not in t):
        body = m.group(1) if m else t
        eqs = []
        for part in [p for p in re.split(r",|\band\b", body) if p.strip()]:
            a, b = (part.split("=", 1) + ["0"])[:2]
            eqs.append(sp.Eq(P(a), P(b)))
        syms = sorted(set().union(*[e.free_symbols for e in eqs]), key=lambda s: (s.name != "x", s.name))
        if m and m.group(2):
            syms = [sp.Symbol(m.group(2))]
        if not syms:
            raise ValueError("nothing to solve for")
        sol = sp.solve(eqs if len(eqs) > 1 else eqs[0], syms if len(eqs) > 1 else syms[0], dict=False)
        return (eqs[0] if len(eqs) == 1 else sp.Tuple(*eqs)), sol, approx
    m = re.match(r"^(det|inv)\s*\((.+)\)$", t, re.I)
    if m:
        M = sp.Matrix(P(m.group(2)))
        lhs = sp.Determinant(M) if m.group(1).lower() == "det" else sp.Inverse(M)
        return lhs, lhs.doit(), approx
    e = P(t, False)
    v = P(t)
    return e, v.doit() if hasattr(v, "doit") else v, approx


def calc(q):
    import hashlib
    import sympy as sp
    if not MATHY.search(q):
        return None
    try:
        lhs, res, approx = _sympy(q)
    except Exception:
        return None
    if isinstance(res, dict):
        res = [sp.Eq(k, v) for k, v in res.items()]
    many = isinstance(res, (list, tuple))
    if many:
        res_tex = ", ".join(sp.latex(r) for r in res) if res else r"\varnothing"
        res_txt = ", ".join(str(r) for r in res) or "no solution"
    else:
        res_tex, res_txt = sp.latex(res), str(res)
    num = ""
    try:
        if not many and getattr(res, "is_number", False) and not res.is_Integer:
            num = str(sp.N(res, 12))
            if approx:
                res_txt, res_tex = num, sp.latex(sp.Float(num, 12))
    except Exception:
        pass
    lhs_tex = sp.latex(lhs)
    if re.fullmatch(r"\s*[\w.]+\s*", q) and not num:
        return None                          # a bare name or number is not a calculation
    if lhs_tex.replace(" ", "") == res_tex.replace(" ", ""):
        lhs_tex = q.strip()                  # e.g. "50!": show what was asked, not its value twice
    res_txt = res_txt.replace("**", "^")
    if many:
        sym = sorted(getattr(lhs, "free_symbols", set()), key=lambda s: (s.name != "x", s.name))
        name = sp.latex(sym[0]) if len(sym) == 1 and res and not isinstance(res[0], sp.Equality) else ""
        sep, rhs = r"\Rightarrow", (name + r" \in \left\{" + res_tex + r"\right\}" if name else res_tex)
    else:
        sep, rhs = "=", res_tex
    tex = lhs_tex + " " + sep + " " + rhs
    # long ones break after the question, so the rendering stays readable
    shown = tex if len(tex) < 70 else r"\begin{aligned} & " + lhs_tex + r" \\ &" + sep + " " + rhs + r" \end{aligned}"
    out_dir = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "shade", "calc")
    os.makedirs(out_dir, exist_ok=True)
    png = os.path.join(out_dir, hashlib.sha1(shown.encode()).hexdigest()[:16] + ".png")
    if not os.path.exists(png):
        try:
            sp.preview("$\\displaystyle " + shown + "$", output="png", viewer="file", filename=png, euler=False,
                       dvioptions=["-D", "200", "-T", "tight", "-bg", "Transparent", "-fg", "rgb 1 1 1"])
        except Exception:
            png = ""
    return {"text": res_txt, "num": num, "tex": res_tex, "full": tex, "png": png}


MATHY = re.compile(r"[=^*/+()\[\]!√∫]|\d\s*[a-z]|\b(?:derivative|integral|d/d[a-z]|taylor|series|solve|limit|factor|expand|"
                   r"simplify|approx|sqrt|sin|cos|tan|log|ln|exp|det|pi)\b", re.I)


# ---- "knowledge" answers, like Spotlight's: stocks, crypto, sports, weather, world clock.
# Each fires only for queries shaped for it, so most searches never reach these services.
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) shade-search"}


def fetch_ua(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.load(r)


TICKER = re.compile(r"^\$?([A-Z]{1,5}(?:[.-][A-Z]{1,2})?)$")
STOCK_WORDS = re.compile(r"^(?:stock|stocks|shares?|price of)\s+(.+)$|^(.+?)\s+(?:stock|stocks|shares?|share price|stock price)$", re.I)


def stock(q):
    m = TICKER.match(q.strip())
    sym = m.group(1) if m else None
    if not sym:
        w = STOCK_WORDS.match(q.strip())
        if not w:
            return None
        name = (w.group(1) or w.group(2)).strip()
        hits = fetch_ua("https://query2.finance.yahoo.com/v1/finance/search?" + urllib.parse.urlencode(
            {"q": name, "quotesCount": 1, "newsCount": 0}))
        quotes = [x for x in hits.get("quotes", []) if x.get("symbol")]
        if not quotes:
            return None
        sym = quotes[0]["symbol"]
    d = fetch_ua(f"https://query1.finance.yahoo.com/v8/finance/chart/{urllib.parse.quote(sym)}?range=1d&interval=5m")
    res = (d.get("chart") or {}).get("result")
    if not res:
        return None
    meta = res[0]["meta"]
    price, prev = meta.get("regularMarketPrice"), meta.get("chartPreviousClose") or meta.get("previousClose")
    if price is None:
        return None
    closes = [c for c in ((res[0].get("indicators") or {}).get("quote") or [{}])[0].get("close") or [] if c is not None]
    chg = price - prev if prev else 0
    return {"symbol": meta.get("symbol", sym), "name": meta.get("longName") or meta.get("shortName") or sym,
            "price": round(price, 2), "currency": meta.get("currency", ""), "change": round(chg, 2),
            "pct": round(100 * chg / prev, 2) if prev else 0, "exchange": meta.get("fullExchangeName", ""),
            "spark": [round(c, 2) for c in closes][-120:], "prev": prev,
            "url": f"https://finance.yahoo.com/quote/{urllib.parse.quote(sym)}"}


COINS = {"btc": "bitcoin", "bitcoin": "bitcoin", "eth": "ethereum", "ethereum": "ethereum", "sol": "solana",
         "solana": "solana", "xrp": "ripple", "ripple": "ripple", "ada": "cardano", "cardano": "cardano",
         "doge": "dogecoin", "dogecoin": "dogecoin", "ltc": "litecoin", "litecoin": "litecoin", "dot": "polkadot",
         "polkadot": "polkadot", "bnb": "binancecoin", "usdt": "tether", "tether": "tether", "xmr": "monero",
         "monero": "monero", "avax": "avalanche-2", "link": "chainlink", "chainlink": "chainlink"}


def crypto(q):
    m = re.match(r"^\s*([a-z]+)(?:\s+(?:price|to eur|in eur|eur|usd|in usd))?\s*$", q.lower())
    if not m or m.group(1) not in COINS:
        return None
    cid = COINS[m.group(1)]
    p = fetch_ua("https://api.coingecko.com/api/v3/simple/price?" + urllib.parse.urlencode(
        {"ids": cid, "vs_currencies": "eur,usd", "include_24hr_change": "true"}))[cid]
    try:
        ch = fetch_ua(f"https://api.coingecko.com/api/v3/coins/{cid}/market_chart?vs_currency=eur&days=1")
        spark = [round(x[1], 2) for x in ch.get("prices", [])][-120:]
    except Exception:
        spark = []
    return {"id": cid, "name": cid.replace("-2", "").capitalize(), "eur": p.get("eur"), "usd": p.get("usd"),
            "pct": round(p.get("eur_24h_change") or 0, 2), "spark": spark,
            "url": f"https://www.coingecko.com/en/coins/{cid}"}


LEAGUES = {"ned.1": "Eredivisie", "ned.2": "Eerste Divisie", "eng.1": "Premier League", "esp.1": "LaLiga",
           "ger.1": "Bundesliga", "ita.1": "Serie A", "fra.1": "Ligue 1", "por.1": "Primeira Liga",
           "cro.1": "HNL", "uefa.champions": "Champions League", "uefa.europa": "Europa League", "usa.1": "MLS",
           "nba": "NBA", "wnba": "WNBA", "nfl": "NFL", "nhl": "NHL", "mlb": "MLB", "mens-college-basketball": "NCAA"}


def sports(q):
    name = re.sub(r"\b(score|scores|result|results|game|match|fixtures?|next game|schedule)\b", "", q, flags=re.I).strip()
    if len(name) < 3 or any(c.isdigit() for c in name):
        return None
    hits = fetch_ua("https://site.web.api.espn.com/apis/common/v3/search?" + urllib.parse.urlencode(
        {"query": name, "limit": 3, "type": "team"})).get("items", [])
    nl = name.lower()
    team = next((t for t in hits if nl in (t.get("displayName") or "").lower() or nl == (t.get("abbreviation") or "").lower()
                 or (t.get("displayName") or "").lower() in nl), None)
    if not team:
        return None
    sport, league, tid = team["sport"], team.get("defaultLeagueSlug") or team.get("league"), team["id"]
    base = f"https://site.api.espn.com/apis/site/v2/sports/{sport}/{league}/teams/{tid}/schedule"

    def events(url):
        try:
            return fetch_ua(url).get("events", [])
        except Exception:
            return []
    evs = events(base) + (events(base + "?fixture=true") if sport == "soccer" else [])
    done = sorted([e for e in evs if e["competitions"][0]["status"]["type"]["completed"]], key=lambda e: e["date"])
    todo = sorted([e for e in evs if not e["competitions"][0]["status"]["type"]["completed"]], key=lambda e: e["date"])

    def score(c):
        s = c.get("score")
        return (s.get("displayValue") if isinstance(s, dict) else s) or ""

    def game(e, played):
        c = e["competitions"][0]
        teams = sorted(c["competitors"], key=lambda t: t.get("homeAway") != "home")      # home first
        out = {"date": e["date"], "status": c["status"]["type"].get("shortDetail", ""),
               "teams": [{"name": t["team"].get("shortDisplayName") or t["team"].get("displayName"),
                          "score": score(t) if played else "", "us": str(t["team"].get("id")) == str(tid),
                          "logo": ((t["team"].get("logos") or [{}])[0].get("href") or t["team"].get("logo") or "")}
                         for t in teams]}
        return out
    logo = next((l.get("href") for l in team.get("logos") or [] if l.get("href")), "")
    return {"team": team["displayName"], "league": LEAGUES.get(league, league.upper()),
            "sport": sport, "logo": logo, "last": game(done[-1], True) if done else None,
            "next": game(todo[0], False) if todo else None,
            "url": next((l.get("href") for l in team.get("links") or [] if l.get("href")), "")}


def suggest(q):
    """Search suggestions (flashbang.tech, Google's): ["dark matter season 2", ...]."""
    if len(q) < 2 or q.startswith(">"):
        return []
    d = fetch_ua("https://flashbang.tech/suggest?" + urllib.parse.urlencode(
        {"q": q, "sp": "google", "site_specific_forward": 1}))
    return [x for x in (d[1] if isinstance(d, list) and len(d) > 1 else []) if x.lower() != q.lower()][:6]


def geocode(name):
    d = fetch("https://geocoding-api.open-meteo.com/v1/search?" + urllib.parse.urlencode({"name": name, "count": 1}))
    r = (d.get("results") or [None])[0]
    return r


WMO = {0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Cloudy", 45: "Fog", 48: "Fog", 51: "Drizzle",
       53: "Drizzle", 55: "Drizzle", 61: "Light rain", 63: "Rain", 65: "Heavy rain", 71: "Light snow", 73: "Snow",
       75: "Heavy snow", 80: "Showers", 81: "Showers", 82: "Heavy showers", 95: "Thunderstorm"}


def weather_in(q):
    m = re.match(r"^\s*weather\s+(?:in\s+)?(.+)$|^\s*(.+?)\s+weather\s*$", q, re.I)
    if not m:
        return None
    r = geocode((m.group(1) or m.group(2)).strip())
    if not r:
        return None
    d = fetch("https://api.open-meteo.com/v1/forecast?" + urllib.parse.urlencode({
        "latitude": r["latitude"], "longitude": r["longitude"], "timezone": "auto", "forecast_days": 4,
        "current": "temperature_2m,weather_code,wind_speed_10m,relative_humidity_2m",
        "daily": "weather_code,temperature_2m_max,temperature_2m_min"}))
    c, dl = d["current"], d["daily"]
    return {"place": r["name"] + (", " + r["country"] if r.get("country") else ""), "temp": round(c["temperature_2m"]),
            "word": WMO.get(c["weather_code"], ""), "wind": round(c["wind_speed_10m"]), "humidity": c["relative_humidity_2m"],
            "days": [{"day": datetime_day(dl["time"][i]), "word": WMO.get(dl["weather_code"][i], ""),
                      "hi": round(dl["temperature_2m_max"][i]), "lo": round(dl["temperature_2m_min"][i])} for i in range(len(dl["time"]))]}


def datetime_day(iso):
    from datetime import date
    return date.fromisoformat(iso).strftime("%a")


def time_in(q):
    m = re.match(r"^\s*(?:time|clock|what time is it)\s+(?:in\s+)?(.+)$|^\s*(.+?)\s+time\s*$", q, re.I)
    if not m:
        return None
    r = geocode((m.group(1) or m.group(2)).strip())
    if not r or not r.get("timezone"):
        return None
    from datetime import datetime
    from zoneinfo import ZoneInfo
    there = datetime.now(ZoneInfo(r["timezone"]))
    here = datetime.now().astimezone()
    diff = (there.utcoffset() - here.utcoffset()).total_seconds() / 3600
    return {"place": r["name"] + (", " + r["country"] if r.get("country") else ""), "time": there.strftime("%H:%M"),
            "date": there.strftime("%A %d %B"), "tz": r["timezone"],
            "diff": ("same time as here" if diff == 0 else f"{abs(diff):g} h {'ahead of' if diff > 0 else 'behind'} you")}


ICON_DIRS = [os.path.expanduser("~/.local/share/icons/hicolor"), os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor"),
             "/var/lib/flatpak/exports/share/icons/hicolor", "/usr/share/icons/hicolor"]
FALLBACK_DIRS = ["/usr/share/pixmaps", "/usr/share/icons/breeze/apps", "/usr/share/icons/breeze-dark/apps"]
ICON_CACHE = os.path.expanduser("~/.cache/shade/icons.json")


def icons():
    try:
        if time.time() - os.path.getmtime(ICON_CACHE) < 86400:
            with open(ICON_CACHE) as f:
                return json.load(f)
    except (OSError, ValueError):
        pass

    def size_rank(path):                     # bigger is better; vector best
        part = path.split("/")
        for p in part:
            if p == "scalable":
                return 10000
            m = re.match(r"^(\d+)x\1(@2)?$", p)
            if m:
                return int(m.group(1)) * (2 if m.group(2) else 1)
        return 48
    best = {}
    for tier, roots in enumerate([ICON_DIRS, FALLBACK_DIRS]):
        for root in roots:
            for path in glob.glob(root + "/**/*.*", recursive=True):
                name, ext = os.path.splitext(os.path.basename(path))
                if ext.lower() not in (".svg", ".png", ".xpm") or name.endswith("-symbolic"):
                    continue
                if tier == 0 and "/apps/" not in path:
                    continue
                rank = (-tier, size_rank(path) if ext.lower() != ".xpm" else 1)
                if name not in best or rank > best[name][0]:
                    best[name] = (rank, path)
    out = {k: v[1] for k, v in best.items()}
    os.makedirs(os.path.dirname(ICON_CACHE), exist_ok=True)
    with open(ICON_CACHE, "w") as f:
        json.dump(out, f)
    return out


def main():
    mode, q = sys.argv[1], " ".join(sys.argv[2:])
    if mode == "nc-index":
        return nc_index()
    if mode == "icons":
        return icons()
    if mode == "local":
        return {"q": q, "files": files(q), "mail": mail(q), "convert": convert(q)}
    if mode == "docs":                   # "#…" in the launcher: files only, and more of them
        return {"q": q, "docs": True, "files": files(q, limit=40, only_files=True), "mail": [], "convert": None}
    if mode == "calc":
        return {"q": q, "calc": calc(q)}
    out = {"q": q, "currency": None, "define": None, "wiki": None, "stock": None, "crypto": None,
           "sports": None, "weather": None, "time": None, "suggest": []}
    try:
        out["currency"] = currency(q)
    except Exception:
        pass
    if not out["currency"]:
        from concurrent.futures import ThreadPoolExecutor
        jobs = {"define": define, "wiki": wiki, "stock": stock, "crypto": crypto, "sports": sports,
                "weather": weather_in, "time": time_in}      # suggestions: fetched by Search.qml itself
        with ThreadPoolExecutor(len(jobs)) as pool:
            futs = {k: pool.submit(f, q) for k, f in jobs.items()}
            for k, fut in futs.items():
                try:
                    out[k] = fut.result()
                except Exception:
                    pass
    return out


if __name__ == "__main__":
    print(json.dumps(main()))
