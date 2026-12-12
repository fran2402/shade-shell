#!/usr/bin/env python3
"""English Wiktionary's Foreign Word of the Day, with its etymology, as one line of JSON for
the idle screen (Idle.qml). Fetched once a day and cached in ~/.cache/shade/wotd.json.

Output:
    {"date": "2026-11-17", "word": "uitwaaien", "lang": "Dutch", "pos": "verb",
     "defs": ["to go out into the wind to clear your head"],
     "etym": "From uit (“out”) + waaien (“to blow”).", "url": "https://en.wiktionary.org/wiki/…"}
or {"error": "..."}.
"""
import json
import os
import re
import urllib.parse
import urllib.request
from datetime import date
from html.parser import HTMLParser

API = "https://en.wiktionary.org/w/api.php"
CACHE = os.path.expanduser("~/.cache/shade/wotd.json")


def api(**params):
    params.update(format="json", formatversion=2)
    req = urllib.request.Request(API + "?" + urllib.parse.urlencode(params),
                                 headers={"User-Agent": "shade-widgets"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


class Text(HTMLParser):
    """Collects the text of the elements we ask for, by id / class / tag, skipping <style>,
    <sup> (reference marks) and edit links."""
    SKIP = {"style", "sup", "script"}

    def __init__(self):
        super().__init__()
        self.stack = []          # (tag, attrs) of open elements
        self.parts = {}          # key -> list of text pieces
        self.lis = []            # text of each <li> in #FWOTD-rss-description
        self.href = None         # the headword's link

    def keys(self):
        out = set()
        for tag, a in self.stack:
            cls = (a.get("class") or "").split()
            if a.get("id"):
                out.add("#" + a["id"])
            if "headword" in cls:
                out.add("headword")
            if tag == "i":
                out.add("i")
        return out

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in ("br", "img", "hr", "meta", "link", "wbr"):
            return
        self.stack.append((tag, a))
        if tag == "li" and "#FWOTD-rss-description" in self.keys():
            self.lis.append("")
        if tag == "a" and "headword" in self.keys() and self.href is None:
            self.href = a.get("href")

    def handle_endtag(self, tag):
        for i in range(len(self.stack) - 1, -1, -1):
            if self.stack[i][0] == tag:
                del self.stack[i:]
                return

    def handle_data(self, data):
        if any(t in self.SKIP for t, _ in self.stack):
            return
        if any("mw-editsection" in (a.get("class") or "") for _, a in self.stack):
            return
        ks = self.keys()
        for k in ks:
            self.parts.setdefault(k, []).append(data)
        if "#FWOTD-rss-description" in ks and self.lis:
            self.lis[-1] += data
        # a top-level <i> right after the headword: the part of speech
        if ks == {"i"}:
            self.parts.setdefault("pos", []).append(data)

    def text(self, key):
        return clean("".join(self.parts.get(key, [])))


def clean(s):
    return re.sub(r"\s+", " ", s).strip()


def parse_html(html):
    p = Text()
    p.feed(html)
    return p


class Etym(HTMLParser):
    """The prose of an Etymology section: top-level <p>s only (not boxes, not tables), up to
    the next heading (the section's HTML includes its subsections, e.g. the headword line)."""

    def __init__(self):
        super().__init__()
        self.depth = 0           # inside the section's wrapper div
        self.p = 0               # >0 while inside a top-level <p>
        self.skip = 0            # >0 inside <sup>/<style>
        self.headings = 0
        self.out = []

    def handle_starttag(self, tag, attrs):
        if tag in ("br", "img", "hr", "meta", "link", "wbr"):
            return
        cls = dict(attrs).get("class") or ""
        if "mw-heading" in cls:
            self.headings += 1
        if self.p:
            self.p += 1
        elif tag == "p" and self.depth == 1 and self.headings <= 1:
            self.p = 1
            self.out.append(" ")
        if tag in ("sup", "style"):
            self.skip += 1
        self.depth += 1

    def handle_endtag(self, tag):
        self.depth -= 1
        if self.p:
            self.p -= 1
        if tag in ("sup", "style") and self.skip:
            self.skip -= 1

    def handle_data(self, data):
        if self.p and not self.skip:
            self.out.append(data)

    @classmethod
    def text_of(cls, html):
        e = cls()
        e.feed(html)
        return clean("".join(e.out))


def etymology(title, lang):
    """The first Etymology section under the language's heading on the word's entry."""
    secs = api(action="parse", page=title, prop="sections")["parse"]["sections"]
    in_lang = False
    for s in secs:
        name = clean(re.sub(r"<[^>]+>", "", s["line"]))
        if s["toclevel"] == 1:
            in_lang = name == lang
        elif in_lang and name.startswith("Etymology"):
            html = api(action="parse", page=title, prop="text", section=s["index"],
                       disablelimitreport=1, disableeditsection=1)["parse"]["text"]
            return Etym.text_of(html)
    return ""


def fetch(day):
    page = f"Wiktionary:Foreign Word of the Day/{day.year}/{day.strftime('%B')} {day.day}"
    html = api(action="parse", page=page, prop="text", disablelimitreport=1)["parse"]["text"]
    p = parse_html(html)
    word = p.text("headword")
    if not word:
        raise ValueError("no word on " + page)
    lang = p.text("#FWOTD-rss-language")
    href = p.href or ""
    title = urllib.parse.unquote(href.split("/wiki/", 1)[-1].split("#", 1)[0]) or word
    try:
        etym = etymology(title, lang)
    except (OSError, ValueError, KeyError):
        etym = ""
    return {
        "date": day.isoformat(),
        "word": word,
        "lang": lang,
        "pos": p.text("pos"),
        "defs": [clean(t) for t in p.lis if clean(t)][:3],
        "etym": etym,
        "url": "https://en.wiktionary.org/wiki/" + urllib.parse.quote(title),
    }


def main():
    today = date.today()
    try:
        with open(CACHE) as f:
            d = json.load(f)
        if d.get("date") == today.isoformat():
            print(json.dumps(d))
            return
    except (OSError, ValueError):
        pass
    try:
        d = fetch(today)
    except Exception as e:                       # offline etc.: yesterday's word beats nothing
        try:
            with open(CACHE) as f:
                print(f.read().strip())
        except OSError:
            print(json.dumps({"error": str(e)}))
        return
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(d, f)
    print(json.dumps(d))


if __name__ == "__main__":
    main()
