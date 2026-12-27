#!/usr/bin/env python3
"""halo-web.py — look something up, or read a web page as plain text, for Halo (standard library only).

  halo-web.py read <url>     JSON: {title, url, text}  (text ≤ 15 000 chars) or {error}
  halo-web.py look             the question on stdin, one line. JSON: {from, sources: [{title, url, site, date, text}]}
                               or {error}. text: the parts of the page that are about the question
  halo-web.py key | searx      stdin: a Tavily key, or the address of your own SearXNG. An empty line forgets it
  halo-web.py status           JSON: {key: bool, searx: address}

look asks, in this order: your SearXNG if you gave one; Tavily (without an account it is
free and limited; with a key, 1000 searches a month are free); and if neither answers,
Wikipedia, GitHub (for versions) and Stack Exchange (for programming). Only the question
is sent. Pages it reads itself can't be on your own network.

Only http(s); one GET with a 15 s timeout, at most 3 MB; no cookies, no
JavaScript, nothing sent but the request itself. Scripts, styles, navigation
and footers are dropped.
"""
import html
import html.parser
import ipaddress
import json
import os
import re
import socket
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

SKIP = {"script", "style", "noscript", "svg", "nav", "footer", "header", "form", "button", "iframe", "aside"}
BLOCK = {"p", "div", "br", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "section", "article", "pre", "blockquote", "table", "ul", "ol"}


class Text(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out, self.skip, self.title, self.in_title = [], 0, "", False

    def handle_starttag(self, tag, attrs):
        if tag in SKIP:
            self.skip += 1
        elif tag == "title":
            self.in_title = True
        elif tag in BLOCK:
            self.out.append("\n")
        if tag in ("h1", "h2", "h3"):
            self.out.append("## ")
        if tag == "li":
            self.out.append("- ")

    def handle_endtag(self, tag):
        if tag in SKIP and self.skip:
            self.skip -= 1
        elif tag == "title":
            self.in_title = False
        elif tag in BLOCK:
            self.out.append("\n")

    def handle_data(self, data):
        if self.in_title:
            self.title += data
        elif not self.skip:
            self.out.append(data)


AGENT = "Mozilla/5.0 (X11; Linux x86_64) Lumen-Halo/1.0"


def outside(url):
    """Is this address out on the internet, not this computer or the network it's on?"""
    u = urllib.parse.urlsplit(url)
    if u.scheme not in ("http", "https") or not u.hostname:
        return False
    try:
        found = socket.getaddrinfo(u.hostname, u.port or 443, type=socket.SOCK_STREAM)
        return bool(found) and all(ipaddress.ip_address(a[4][0].split("%")[0]).is_global for a in found)
    except (OSError, ValueError):
        return False


class Outside(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not outside(newurl):
            raise urllib.error.URLError("it points into a private network")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def read(url, timeout=15, found=False):
    """found: the address came from a search, not from you, so it has to be on the internet"""
    if not re.match(r"^https?://", url):
        return {"error": "Only web addresses (http or https)."}
    if found and not outside(url):
        return {"error": "Not a public address."}
    go = urllib.request.build_opener(Outside()).open if found else urllib.request.urlopen
    req = urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept": "text/html,text/plain;q=0.9"})
    try:
        with go(req, timeout=timeout) as r:
            kind = r.headers.get("Content-Type", "")
            raw = r.read(3_000_000)
            charset = r.headers.get_content_charset() or "utf-8"
            final = r.geturl()
    except urllib.error.HTTPError as e:
        return {"error": "The site answered %d %s." % (e.code, e.reason)}
    except (urllib.error.URLError, OSError, ValueError) as e:
        return {"error": "Couldn't reach it: %s" % getattr(e, "reason", e)}
    body = raw.decode(charset, "replace")
    if "html" not in kind and "<html" not in body[:2000].lower():
        text = body
        title = final.rsplit("/", 1)[-1]
    else:
        p = Text()
        p.feed(body)
        text, title = "".join(p.out), p.title
    text = html.unescape(text)
    text = re.sub(r"[ \t\r\f\v]+", " ", text)
    text = re.sub(r"\n\s*\n+", "\n\n", text).strip()
    return {"title": re.sub(r"\s+", " ", title).strip(), "url": final, "text": text[:15000]}


# ── looking something up ──
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "lumen", "ai")
FILES = {"key": os.path.join(STATE, "tavily.key"), "searx": os.path.join(STATE, "searx.url")}
TAVILY = os.environ.get("LUMEN_TAVILY_URL", "https://api.tavily.com")
COMMON = set("a an and any are as at be been by can could did do does for from get give had has have how i in into is it its "
             "latest me new now of on or please should some tell than that the their them then there these they this to today "
             "up us was we were what when where which who whom whose why will with would you your".split())
FRESH = re.compile(r"\b(news|headlines|today|tonight|yesterday|this (week|morning)|just (now|happened)|breaking|score|won|died|election|earthquake)\b", re.I)
CODE = re.compile(r"\b(error|exception|traceback|python|javascript|typescript|java|kotlin|rust|golang|c\+\+|sql|css|html|react|node|npm|pip|"
                  r"docker|git|bash|linux|regex|api|compile|segfault|function|qml|qt)\b", re.I)
VERSION = re.compile(r"\b(version|release[ds]?|changelog|update)\b", re.I)


def kept(name):
    try:
        with open(FILES[name], encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def keep(name, value):
    value = value.strip()
    if not value:
        try:
            os.remove(FILES[name])
        except FileNotFoundError:
            pass
        return "forgotten"
    if name == "searx" and not re.match(r"^https?://[^\s/]+", value):
        raise ValueError("The address must start with http:// or https://")
    if name == "key" and not re.fullmatch(r"tvly-[A-Za-z0-9_-]{8,200}", value):
        raise ValueError("That doesn't look like a Tavily key (tvly-…).")
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    fd = os.open(FILES[name], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(value.rstrip("/") + "\n")
    return "saved"


def ask(url, params=None, body=None, headers=None, timeout=10):
    if params:
        url += "?" + urllib.parse.urlencode(params)
    h = {"User-Agent": AGENT, "Accept": "application/json", **(headers or {})}
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        h["Content-Type"] = "application/json"
    with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=h), timeout=timeout) as r:
        return json.loads(r.read(5_000_000))


def words(q):
    return [w for w in dict.fromkeys(re.findall(r"[\w.+#-]+", q.lower())) if w.strip(".-") and w not in COMMON]


def about(text, q, limit, opening=False):
    """The paragraphs that are about the question, in their own order (opening: and always the first)."""
    want = words(q)
    parts = [re.sub(r"\s+", " ", p).strip() for p in re.split(r"\n\s*\n|\n(?=## )", text)]
    parts = [p[:900] for p in parts if len(p) > 40]
    if not parts:
        return text[:limit].strip()
    low = [p.lower() for p in parts]
    weight = {w: 1 / (1 + sum(w in p for p in low)) ** 0.5 for w in want}
    rank = sorted(range(len(parts)), key=lambda i: (not (opening and i == 0), -sum(weight[w] for w in want if w in low[i]), i))
    pick, used = [], 0
    for i in rank:
        if used + len(parts[i]) > limit:
            if used:
                continue
            parts[i] = parts[i][:limit]
        pick.append(i)
        used += len(parts[i])
    return "\n".join(parts[i] for i in sorted(pick))


def source(title, url, text, date=""):
    host = urllib.parse.urlsplit(url).hostname or ""
    return {"title": re.sub(r"\s+", " ", html.unescape(title or "")).strip()[:140] or host, "url": url, "site": re.sub(r"^www\.", "", host), "date": date[:25], "text": text or ""}


def plain(markup):
    p = Text()
    p.feed(markup)
    return "".join(p.out)


def searx(q, base):
    d = ask(base.rstrip("/") + "/search", {"q": q, "format": "json", **({"time_range": "week"} if FRESH.search(q) else {})}, timeout=6)
    return [source(r.get("title"), r["url"], r.get("content") or "", r.get("publishedDate") or "") for r in d.get("results", [])[:5] if r.get("url")]


def tavily(q):
    key = kept("key")
    body = {"query": q[:380], "max_results": 5, "search_depth": "basic", "topic": "news" if FRESH.search(q) else "general"}
    d = ask(TAVILY + "/search", body=body, headers={"Authorization": "Bearer " + key} if key else {"X-Tavily-Access-Mode": "keyless"})
    return [source(r.get("title"), r["url"], r.get("content") or "", r.get("published_date") or "") for r in d.get("results", []) if r.get("url")]


def wikipedia(q):
    d = ask("https://en.wikipedia.org/w/api.php", {"action": "query", "generator": "search", "gsrsearch": " ".join(words(q)) or q, "gsrlimit": 3, "prop": "extracts|info",
                                                   "explaintext": 1, "exlimit": 1, "inprop": "url", "format": "json"})
    pages = sorted((d.get("query") or {}).get("pages", {}).values(), key=lambda p: p.get("index", 9))
    return [source(p["title"], p["fullurl"], p.get("extract") or "", p.get("touched", "")[:10]) for p in pages if p.get("extract")]


def github(q):
    name = " ".join(w for w in words(q) if not VERSION.fullmatch(w) and w != "current")
    if not name or not VERSION.search(q):
        return []
    top = ask("https://api.github.com/search/repositories", {"q": name, "per_page": 1}).get("items") or []
    if not top or top[0]["stargazers_count"] < 50:
        return []
    r = ask("https://api.github.com/repos/%s/releases/latest" % top[0]["full_name"])
    return [source("%s %s" % (top[0]["full_name"], r["tag_name"]), r["html_url"],
                   "The latest release of %s is %s, published %s.\n%s" % (top[0]["full_name"], r["tag_name"], r["published_at"][:10], (r.get("body") or "")[:900]), r["published_at"][:10])]


def stack(q):
    if not CODE.search(q):
        return []
    d = ask("https://api.stackexchange.com/2.3/search/advanced", {"order": "desc", "sort": "relevance", "q": " ".join(words(q)), "site": "stackoverflow", "accepted": "True", "pagesize": 2},
            headers={"Accept-Encoding": "identity"})
    out = []
    for it in d.get("items", []):
        a = ask("https://api.stackexchange.com/2.3/answers/%d" % it["accepted_answer_id"], {"site": "stackoverflow", "filter": "withbody"})
        out += [source(it["title"], it["link"], plain(x["body"])) for x in a.get("items", [])[:1]]
    return out


def together(jobs, wait):
    """Run them all at once; what isn't back in time is left out."""
    out = [None] * len(jobs)

    def run(i, job):
        try:
            out[i] = job()
        except Exception:                       # one site failing is no reason to answer nothing
            pass
    ts = [threading.Thread(target=run, args=(i, j), daemon=True) for i, j in enumerate(jobs)]
    end = time.monotonic() + wait
    for t in ts:
        t.start()
    for t in ts:
        t.join(max(0, end - time.monotonic()))
    return list(out)


def look(q):
    q = re.sub(r"\s+", " ", q).strip()[:400]
    if not q:
        return {"error": "Nothing to look up."}
    found, origin, why = [], "", ""
    home = kept("searx")
    for name, engine in ([("SearXNG", lambda: searx(q, home))] if home else []) + [("Tavily", lambda: tavily(q))]:
        try:
            found = engine()
        except urllib.error.HTTPError as e:
            why = "The search is used up for now." if e.code in (429, 432, 433) else "The search key isn't accepted." if e.code == 401 else "The search answered %d." % e.code
        except (OSError, ValueError, KeyError, TypeError):
            why = "Couldn't reach the internet."
        if found:
            origin = name
            break
    if found:
        # a snippet is often enough; the best pages themselves usually have the number or the date
        release, *pages = together([lambda: github(q)] + [lambda s=s: read(s["url"], 4, True) for s in found[:3]], 4.5)
        for s, p in zip(found, pages):
            if p and len(p.get("text") or "") > 200:
                s["text"] = s["text"][:900] + "\n" + about(p["text"], q, 1100)
        # for "which version", the project's own word before what others wrote about it
        found = (release or []) + [s for s in found if not release or s["url"] != release[0]["url"]]
    else:
        for got in together([lambda: github(q), lambda: stack(q), lambda: wikipedia(q)], 9):
            found += got or []
        origin = "open sources"
    found = [s for s in found if s["text"].strip() and s["url"].startswith(("http://", "https://"))][:5]
    if not found:
        return {"error": why or "Nothing found."}
    room = 6500
    for i, s in enumerate(found):
        s["text"] = about(s["text"], q, min(2100, max(300, room - 300 * (len(found) - i - 1))), s["site"].endswith("wikipedia.org"))
        room -= len(s["text"])
    return {"from": origin, "note": why, "sources": found}


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "read":
        print(json.dumps(read(sys.argv[2])))
    elif sys.argv[1:] == ["look"]:
        print(json.dumps(look(sys.stdin.readline())), flush=True)
        os._exit(0)                             # a slow page may still be loading
    elif sys.argv[1:] in (["key"], ["searx"]):
        try:
            print(keep(sys.argv[1], sys.stdin.readline()))
        except ValueError as e:
            sys.exit(str(e))
    elif sys.argv[1:] == ["status"]:
        print(json.dumps({"key": bool(kept("key")), "searx": kept("searx")}))
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
