#!/usr/bin/env python3
"""study.py — Lumen's study companion: your Academics folder, past papers (PYQs),
VTOP's lecture plans and syllabi, and your progress. Standard library only.

  study.py courses                 your current courses, each with its Academics folder
  study.py pyq sync [--force]      fetch the MIC PYQ list (at most once every 20 h unless
                                   --force) and download new papers for your courses into
                                   <course>/Exams & Question Papers/PYQs/  → {new: [...]}
  study.py pyq list                every paper Lumen knows for your courses, with "done"
  study.py done <paper-id> [--undo]          mark a paper practised
  study.py addpaper <code> <file>… [--exam CAT 1] [--year 2025] [--slot B2]
                                   copy your own papers into <course>/Exams & Question Papers/Added
  study.py addcard <code> <question> <answer>  a flashcard of your own (flashcards.json)
  study.py pick [title] [--folder] a file picker (kdialog / zenity)
  study.py lectures sync [--force] VTOP's lecture plan for each course (date, slot, topic)
                                   and its syllabus PDF (into <course>/Syllabus/) → lectures.json;
                                   notes which files the teacher uploaded → materials.json
  study.py materials <code> [--get <id>|all]
                                   those files; --get saves them into the course's notes folder
  study.py missed                  classes you were marked absent for (from the attendance
                                   history), with that day's topic from the lecture plan
  study.py attendance [75]         classes left this semester per course, how many you can still miss
                                   and end at that minimum, and when you're back at it
  study.py topics <code>           what comes up: the course's topics.json if it has one, else how often
                                   each lecture-plan (or syllabus) topic shows up in its past papers
  study.py mock <code> <CAT 1|CAT 2|FAT>     a timed mock test from the course's mock.json (real past
                                   questions with answers), else one of its past papers; --resume: the running one
  study.py mockdone [scores]       ends it; the marks stay with the course
  study.py index                   (re)build the text index of your notes and PDFs (incremental)
  study.py search <words…>         files by name and by what's inside them
  study.py ask <question>          the pages of your notes and books that answer it best
  study.py classify <file>         which course and subfolder a file probably belongs in
  study.py file <file> <code> <subfolder>    move it there (never overwrites: adds " (2)")
  study.py recent [n]              files in Academics you opened or changed lately
  study.py newsem <semester name> [--apply]  the folder tree for a new semester (preview by default)
  study.py backup                  the nightly vault backup: last run, last commit, repo size
  study.py ocr <folder>            text from photos of papers (tesseract), kept next to them as .txt
  study.py cards <code>            flashcards from the course's cheat sheets (and flashcards.json)
  study.py review <code> <card-id> <0-3>     spaced repetition: again / hard / good / easy
  study.py log <code> <minutes>    a study session; study.py stats → minutes per course per week
  study.py module <code> <n> [--undo]        a syllabus module revised
  study.py events                  upcoming campus events (VTOP, public)
  study.py buses [stop]            bus routes and their stops
  study.py overview                everything the Study app shows, in one JSON

State: ~/.local/state/lumen/study/ (700). Downloads only from the paper collections
(MIC, AmazeCC, ExamCooker, GitHub) and from your own AmazeCC API.
"""
import datetime as dt
import difflib
import glob
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
ACAD = os.environ.get("LUMEN_ACADEMICS") or os.path.join(HOME, "Academics")
LSTATE = os.path.join(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", "lumen")
STATE = os.path.join(LSTATE, "study")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "lumen", "study")
API = os.environ.get("LUMEN_AMAZECC_API") or "http://127.0.0.1:3000"
PYQ_SITE = "https://pyq.microsoftinnovationsclub.in"
UA = "Lumen-study/1.0 (personal study helper; one fetch a day)"

SUBS = ["Lecture Slides & Notes", "Exams & Question Papers", "Assignments & Labs",
        "Revision & Cheat Sheets", "Syllabus", "Practice Problems"]
PYQ_DIR = os.path.join("Exams & Question Papers", "PYQs")
# folders never indexed or searched: Unity/IDE build output, VCS, caches
SKIP_DIRS = {".git", "Library", "Temp", "Logs", "obj", "Build", "Builds", "node_modules", "__pycache__",
             ".gradle", ".idea", ".vs", ".vscode", "UserSettings", "MemoryCaptures", "Packages", ".cache"}
SKIP_EXT = {".meta", ".cs", ".pyc", ".dll", ".bin", ".hlsl", ".shadergraph", ".shadersubgraph",
            ".mvfrm", ".asset", ".prefab", ".unity", ".mat", ".anim", ".controller"}
TEXT_EXT = {".md", ".txt", ".tex", ".java", ".c", ".py", ".sql"}
# the same course under another name on the PYQ site
ALIASES = {
    "modelsofcomputation": ["theoryofcomputation", "automatatheory", "formallanguagesandautomata"],
    "databasesystems": ["databasemanagementsystems", "databasemanagementsystem"],
    "operatingsystems": ["operatingsystem"],
    "problemsolvingusingjava": ["javaprogramming", "programminginjava"],
    # older courses that this one joins or renames: part of their papers is outside your syllabus
    "embeddedsystemsarchitecture": ["embeddedsystems"],
    "fundamentalsofartificialintelligenceandmachinelearning": ["artificialintelligence", "machinelearning"],
    "discretemathematicsandlinearalgebra": ["discretemathematicsandgraphtheory", "complexvariablesandlinearalgebra"],
}
# short names the paper collections file courses under (whole words only)
NICKNAMES = {
    "modelsofcomputation": ["toc", "moc", "automata", "theory of computation"],
    "databasesystems": ["dbms", "database systems", "database management"],
    "operatingsystems": ["os", "operating systems", "operating system"],
    "problemsolvingusingjava": ["java"],
    "fundamentalsofaugmentedandvirtualreality": ["ar vr", "arvr", "augmented reality", "virtual reality"],
    "embeddedsystemsarchitecture": ["embedded systems"],
    "fundamentalsofartificialintelligenceandmachinelearning": ["ai", "ml", "artificial intelligence", "machine learning"],
    "discretemathematicsandlinearalgebra": ["discrete maths", "discrete mathematics", "dmgt", "cvla", "complex variables and linear algebra"],
}
# the paper collections (docs/STUDY.md): name → what Lumen calls it
GITHUB = [("Nirant07/VIT-Papers", "main", "VIT-Papers"), ("puneet-chandna/VIT-PYQPs-Paaji", "main", "VIT-PYQPs-Paaji")]
EXAMCOOKER = "https://examcooker.acmvit.in"


# ── basics ──────────────────────────────────────────────────────────────────

def out(o):
    print(json.dumps(o, ensure_ascii=False))


def read_json(p, default=None):
    try:
        with open(p) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def write_json(p, o):
    os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        json.dump(o, f, ensure_ascii=False)
    os.chmod(tmp, 0o600)
    os.replace(tmp, p)


def norm(s):
    return re.sub(r"[^a-z0-9]", "", (s or "").lower().replace("&", "and"))


def safe_name(s):
    return re.sub(r"[^A-Za-z0-9._ ()&,+-]+", "_", s).strip(" .") or "file"


def unique_path(p):
    if not os.path.exists(p):
        return p
    root, ext = os.path.splitext(p)
    n = 2
    while os.path.exists("%s (%d)%s" % (root, n, ext)):
        n += 1
    return "%s (%d)%s" % (root, n, ext)


def now_ms():
    return int(time.time() * 1000)


def fetch(url, timeout=40, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=dict({"User-Agent": UA}, **(headers or {})))
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read(), r.headers.get_content_type()


# ── courses ↔ folders ──────────────────────────────────────────────────────

def snapshot():
    return read_json(os.path.join(LSTATE, "amazecc-data.json"), {}) or {}


def current_semester_dir():
    if not os.path.isdir(ACAD):
        return None
    dirs = [d for d in os.listdir(ACAD) if d.startswith("Semester") and os.path.isdir(os.path.join(ACAD, d))]
    cur = [d for d in dirs if "(Current)" in d]
    if cur:
        return os.path.join(ACAD, cur[0])
    nums = sorted(dirs, key=lambda d: int((re.findall(r"\d+", d) or ["0"])[0]))
    return os.path.join(ACAD, nums[-1]) if nums else None


def courses():
    snap, sem = snapshot(), current_semester_dir()
    folders = sorted(os.listdir(sem)) if sem else []
    seen, out_ = {}, []
    for c in snap.get("courses", []):
        code = c.get("code") or ""
        if not code or code in seen:
            if code in seen:
                seen[code]["ids"].append(c["id"])
                seen[code]["kinds"].append(c.get("kind"))
            continue
        folder = next((f for f in folders if f.upper().startswith(code.upper())), None) \
            or next((f for f in folders if norm(c.get("title")) and norm(c.get("title")) in norm(f)), None)
        e = {"code": code, "title": re.sub(r"\s+", " ", c.get("title") or "").strip(), "ids": [c["id"]],
             "kinds": [c.get("kind")], "faculty": c.get("faculty") or "", "slots": c.get("slots") or [],
             "folder": os.path.join(sem, folder) if folder else None}
        seen[code] = e
        out_.append(e)
    return out_


def course_of(code):
    return next((c for c in courses() if c["code"].upper() == code.upper()), None)


# ── PYQs ────────────────────────────────────────────────────────────────────

def exam_type(s):
    s = (s or "").upper()
    if "FAT" in s:
        return "FAT"
    m = re.search(r"CAT\s*-?\s*(I{1,2}|[12])\b", s)
    if m:
        return "CAT " + ("1" if m.group(1) in ("1", "I") else "2")
    return s.strip() or "Paper"


def paper_matches(course, p):
    pc = re.sub(r"[A-Z]$", "", (p.get("courseCode") or "").upper())
    if pc and pc == re.sub(r"[A-Z]$", "", course["code"].upper()):
        return True
    t, pt = norm(course["title"]), norm(p.get("courseTitle"))
    return bool(pt) and (pt == t or pt in ALIASES.get(t, []))


def drive_id(url):
    m = re.search(r"/d/([A-Za-z0-9_-]{10,})", url or "") or re.search(r"[?&]id=([A-Za-z0-9_-]{10,})", url or "")
    return m.group(1) if m else None


def download_drive(fid, dest):
    for url in ("https://drive.google.com/uc?export=download&id=" + fid,
                "https://drive.usercontent.google.com/download?export=download&confirm=t&id=" + fid):
        try:
            body, _ = fetch(url, timeout=90)
        except (urllib.error.URLError, TimeoutError, OSError):
            continue
        if body[:5] == b"%PDF-" or body[:4] in (b"\x89PNG", b"\xff\xd8\xff\xe0", b"\xff\xd8\xff\xe1"):
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(dest + ".part", "wb") as f:
                f.write(body)
            os.replace(dest + ".part", dest)
            return True
    return False


def pyq_state():
    st = read_json(os.path.join(STATE, "pyq.json"), {"fetchedAt": 0, "papers": []})
    if follow_moved(st.get("papers", [])):
        write_json(os.path.join(STATE, "pyq.json"), st)
    return st


def follow_moved(papers):
    """Papers whose folder was renamed (a new semester: "(Current)" goes) or that you
    moved within their course: found again by name and contents. True if any changed."""
    lost = {}
    for p in papers:
        if p.get("path") and not p.get("gone") and not os.path.exists(p["path"]):
            lost.setdefault((p.get("code") or "").upper(), []).append(p)
    if not lost or not os.path.isdir(ACAD):
        return False
    for code, ps in lost.items():
        by_name, by_hash = {}, None
        for sem in sorted(os.listdir(ACAD)):
            for d in glob.glob(os.path.join(glob.escape(os.path.join(ACAD, sem)), glob.escape(code) + "*")) if code else []:
                for root, _, files in os.walk(os.path.join(d, "Exams & Question Papers")):
                    for f in files:
                        by_name.setdefault(f, []).append(os.path.join(root, f))
        for p in ps:
            want = p.get("sha1")
            hit = next((x for x in by_name.get(os.path.basename(p["path"]), []) if not want or sha1_file(x) == want), None)
            if not hit and want:
                if by_hash is None:
                    by_hash = {sha1_file(x): x for xs in by_name.values() for x in xs}
                hit = by_hash.get(want)
            if hit:
                p["path"] = hit
            else:
                p["gone"] = True                    # you deleted it: don't look again
    return True


def progress():
    return read_json(os.path.join(STATE, "progress.json"), {}) or {}


def save_progress(p):
    write_json(os.path.join(STATE, "progress.json"), p)


def sha1_file(path):
    import hashlib
    h = hashlib.sha1()
    try:
        with open(path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
    except OSError:
        return ""
    return h.hexdigest()


def course_words(c):
    """lowercase phrases a collection might file this course under."""
    key = norm(c["title"])
    out = {c["title"].lower(), c["code"].lower()} | set(NICKNAMES.get(key, []))
    abbr = re.findall(r"\(([A-Za-z-]{2,8})\)", os.path.basename(c["folder"] or ""))
    out |= {a.lower().replace("-", " ") for a in abbr}
    return out


def folder_matches(c, path):
    """a GitHub collection's folder ("all papers/DBMS ( Database management systems)/CAT1") for this course?"""
    folder = os.path.dirname(path)
    if re.search(r"(?i)\bPM[A-Z]{2,3}\d{3}", folder):          # postgraduate (MCA…) versions: a different syllabus
        return False
    text = " " + re.sub(r"[^a-z0-9]+", " ", folder.lower()) + " "
    return any(" %s " % re.sub(r"[^a-z0-9]+", " ", w).strip() in text for w in course_words(c) if w.strip())


def add_paper(st, known, hashes, c, pid, ex, yr, slot, source, view, fetcher, extra=None):
    """download one paper (fetcher(dest) → bool), unless an identical file is already there."""
    name = safe_name("%s %s%s" % (ex, yr or "year unknown", (" Slot " + slot) if slot else "")) + ".pdf"
    dest = unique_path(os.path.join(c["folder"], PYQ_DIR, name))
    if not fetcher(dest):
        return None
    h = sha1_file(dest)
    if h in hashes:                                       # the same paper from another collection
        os.remove(dest)
        known[pid] = {"id": pid, "code": c["code"], "duplicateOf": hashes[h], "path": "", "exam": ex, "year": yr, "slot": slot}
        return None
    rec = dict({"id": pid, "code": c["code"], "course": c["title"], "exam": ex, "year": yr, "slot": slot, "path": dest,
                "view": view, "source": source, "added": now_ms(), "sha1": h}, **(extra or {}))
    known[pid] = rec
    hashes[h] = pid
    return rec


def download_url(url, dest):
    try:
        body, _ = fetch(url, timeout=90)
    except (urllib.error.URLError, TimeoutError, OSError):
        return False
    if body[:5] != b"%PDF-":
        return False
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest + ".part", "wb") as f:
        f.write(body)
    os.replace(dest + ".part", dest)
    return True


def own_hashes(cs):
    """your own papers' contents (cached by path and time), so nothing you have is fetched again."""
    cache = os.path.join(CACHE, "own-hashes.json")
    old, new = read_json(cache, {}) or {}, {}
    for c in cs:
        if not c["folder"]:
            continue
        for root, dirs, files in os.walk(os.path.join(c["folder"], "Exams & Question Papers")):
            dirs[:] = [d for d in dirs if d != "PYQs"]
            for f in files:
                if f.lower().endswith(".pdf"):
                    p = os.path.join(root, f)
                    m = os.path.getmtime(p)
                    new[p] = old[p] if old.get(p, {}).get("m") == m else {"m": m, "h": sha1_file(p)}
    write_json(cache, new)
    return {v["h"]: "own:" + k for k, v in new.items() if v.get("h")}


def from_mic(st, known, hashes, cs, force, budget):
    cache = os.path.join(CACHE, "manifest.json")
    manifest = read_json(cache)
    if force or not manifest or time.time() * 1000 - st.get("fetchedAt", 0) > 20 * 3600000:
        try:
            body, _ = fetch(PYQ_SITE + "/api/manuscripts", timeout=60)
            manifest = json.loads(body)
            os.makedirs(CACHE, exist_ok=True)
            write_json(cache, manifest)
        except (urllib.error.URLError, TimeoutError, OSError, ValueError) as e:
            if not manifest:
                raise RuntimeError("MIC PYQs: %s" % getattr(e, "reason", e))
    new = []
    for c in cs:
        for p in manifest:
            if (p.get("status") or "VERIFIED").upper() != "VERIFIED" or not paper_matches(c, p):
                continue
            pid = "mic:" + str(p.get("id"))
            if pid in known or budget[0] <= 0:
                continue
            fid = drive_id(p.get("downloadUrl"))
            if not fid:
                continue
            budget[0] -= 1
            time.sleep(1)
            ex, yr = exam_type(p.get("examType") or p.get("term")), str(p.get("academicYear") or "").replace("UnknownYear", "")
            r = add_paper(st, known, hashes, c, pid, ex, yr, p.get("slot") or "", "MIC PYQs (vhelp)", p.get("downloadUrl"),
                          lambda d: download_drive(fid, d), {"sourceCode": p.get("courseCode"), "sourceTitle": p.get("courseTitle")})
            if r:
                new.append(r)
    # each course's codes in the collection (old curriculum: BCSE302L for BACSE202)
    return new, {c["code"]: sorted({p.get("courseCode") for p in manifest if p.get("courseCode") and paper_matches(c, p)}) for c in cs}


def from_examcooker(st, known, hashes, cs, codes, budget):
    """ExamCooker (ACM-VIT): its public course pages, each paper page names its PDF."""
    new = []
    for c in cs:
        for code in sorted({c["code"]} | set(codes.get(c["code"], []))):
            try:
                body, _ = fetch(EXAMCOOKER + "/past_papers/" + urllib.parse.quote(code), timeout=40)
            except (urllib.error.URLError, TimeoutError, OSError):
                continue
            time.sleep(1)
            for pid_ in sorted(set(re.findall(r"/past_papers/%s/paper/([0-9a-f-]{36})" % re.escape(code), body.decode("utf-8", "replace")))):
                pid = "ec:" + pid_
                if pid in known or budget[0] <= 0:
                    continue
                try:
                    page, _ = fetch(EXAMCOOKER + "/past_papers/%s/paper/%s" % (code, pid_), timeout=40)
                except (urllib.error.URLError, TimeoutError, OSError):
                    continue
                txt = page.decode("utf-8", "replace").replace('\\"', '"')
                m = re.search(r'"fileUrl":"(https://[^"]+\.pdf)","fileName":"([^"]+)"', txt)
                if not m:
                    continue
                url, fname = m.group(1), m.group(2)
                ex, yr, slot = paper_fields(fname)
                budget[0] -= 1
                time.sleep(1)
                r = add_paper(st, known, hashes, c, pid, ex, yr, slot, "ExamCooker", EXAMCOOKER + "/past_papers/%s/paper/%s" % (code, pid_),
                              lambda d: download_url(url, d), {"sourceTitle": fname})
                if r:
                    new.append(r)
    return new


QBANK = "https://api.amazecc.com/api/qbank"


def from_qbank(st, known, hashes, cs, budget):
    """AmazeCC's own question bank: papers students upload, once they're approved."""
    new = []
    for c in cs:
        body, _ = fetch(QBANK + "/papers?course=" + urllib.parse.quote(c["code"]), timeout=40)
        for p in (json.loads(body) or {}).get("data") or []:
            sid = str(p.get("source_id") or "")
            pid = "aq:" + sid
            if not re.fullmatch(r"[0-9a-f-]{36}", sid) or p.get("approval_status") != "APPROVED" or pid in known or budget[0] <= 0:
                continue
            ex = exam_type(p.get("source_type"))
            slot = (re.findall(r"\b[A-G][12]\b", (p.get("title") or "").upper()) or [""])[0]
            url = p.get("file_url") or ""
            did = drive_id(url)
            budget[0] -= 1
            time.sleep(1)
            r = add_paper(st, known, hashes, c, pid, ex if ex in ("CAT 1", "CAT 2", "FAT") else "Paper", str(p.get("exam_year") or ""), slot, "AmazeCC",
                          url if url.startswith("https://") else "https://amazecc.com",
                          (lambda d, i=did: download_drive(i, d)) if did else (lambda d, i=sid: download_url(QBANK + "/papers/download/" + i, d)),
                          {"sourceTitle": p.get("title") or ""})
            if r:
                new.append(r)
        time.sleep(0.5)
    return new


def github_tree(repo, branch):
    """a repo's PDF paths: cached a day; through your gh login when there is one (GitHub
    allows 60 anonymous requests an hour, shared by everything on this computer)."""
    cache = os.path.join(CACHE, "gh-" + repo.replace("/", "_") + ".json")
    c = read_json(cache)
    if c and time.time() - c.get("at", 0) < 20 * 3600:
        return c["paths"]
    api = "repos/%s/git/trees/%s?recursive=1" % (repo, branch)
    data = None
    if shutil.which("gh"):
        try:
            r = subprocess.run(["gh", "api", api], capture_output=True, text=True, timeout=90)
            if r.returncode == 0:
                data = json.loads(r.stdout)
        except (OSError, subprocess.TimeoutExpired, ValueError):
            data = None
    if data is None:
        body, _ = fetch("https://api.github.com/" + api, timeout=60)      # raises: reported by the caller
        data = json.loads(body)
    paths = [t["path"] for t in data.get("tree", []) if t.get("type") == "blob" and t["path"].lower().endswith(".pdf")]
    write_json(cache, {"at": time.time(), "paths": paths})
    return paths


def from_github(st, known, hashes, cs, budget, errors):
    new = []
    for repo, branch, label in GITHUB:
        try:
            tree = github_tree(repo, branch)
        except (urllib.error.URLError, TimeoutError, OSError, ValueError) as e:
            errors.append("%s: %s" % (label, getattr(e, "reason", e)))
            continue
        for c in cs:
            for path in tree:
                if not folder_matches(c, path):
                    continue
                pid = "gh:%s:%s" % (repo, path)
                if pid in known or budget[0] <= 0:
                    continue
                ex, yr, slot = paper_fields(path)
                if ex == "Paper" and re.search(r"(?i)note|module|unit|lecture|ppt|book", path):
                    continue                                  # notes, not a question paper
                budget[0] -= 1
                url = "https://raw.githubusercontent.com/%s/%s/%s" % (repo, branch, urllib.parse.quote(path))
                r = add_paper(st, known, hashes, c, pid, ex, yr, slot, label + " (GitHub)", "https://github.com/%s/blob/%s/%s" % (repo, branch, urllib.parse.quote(path)),
                              lambda d: download_url(url, d), {"sourceTitle": path})
                if r:
                    new.append(r)
    return new


def cmd_pyq_sync(force=False):
    st = pyq_state()
    cs = [c for c in courses() if c["folder"]]
    known = {p["id"]: p for p in st.get("papers", [])}
    # a file that's gone (you deleted it) isn't fetched again; one that was never saved is retried
    hashes = own_hashes(cs)
    for p in known.values():
        if p.get("sha1"):
            hashes.setdefault(p["sha1"], p["id"])
        elif p.get("path") and os.path.exists(p["path"]):
            p["sha1"] = sha1_file(p["path"])
            hashes.setdefault(p["sha1"], p["id"])
    budget, new, errors = [120], [], []
    try:
        n, codes = from_mic(st, known, hashes, cs, force, budget)
        new += n
    except RuntimeError as e:
        errors.append(str(e))
        codes = {}
    for name, fn in (("AmazeCC", lambda: from_qbank(st, known, hashes, cs, budget)),
                     ("ExamCooker", lambda: from_examcooker(st, known, hashes, cs, codes, budget)),
                     ("GitHub", lambda: from_github(st, known, hashes, cs, budget, errors))):
        try:
            new += fn()
        except Exception as e:                               # one collection failing doesn't stop the others
            errors.append("%s: %s" % (name, e))
    st["fetchedAt"] = now_ms()
    st["papers"] = sorted(known.values(), key=lambda r: (r["code"], r.get("exam", ""), r.get("year", "")))
    write_json(os.path.join(STATE, "pyq.json"), st)
    out({"ok": True, "new": new, "errors": errors, "total": sum(1 for p in known.values() if p.get("path")),
         "more": budget[0] <= 0, "fetchedAt": st["fetchedAt"]})


def paper_fields(path):
    """exam, year, slot from a paper's name or folders ("…/CAT 1/… Slot C1 - 2022 …")."""
    low = path.replace("_", " ")
    tail = os.path.basename(low)
    ex = exam_type(tail) if re.search(r"(?i)\b(cat|fat)", tail) else exam_type(os.path.basename(os.path.dirname(low)))
    if ex not in ("CAT 1", "CAT 2", "FAT"):
        ex = "Model paper" if re.search(r"(?i)model", low) else "Paper"
    yr = (re.findall(r"\b(20\d\d)\b", tail) or [""])[0]
    slot = (re.findall(r"(?i)slot[ -]*([A-Z]{1,3}\d{1,2}(?:\+[A-Z]{1,3}\d{1,2})?)", tail) or [""])[0].upper()
    return ex, yr, slot


def all_papers():
    st, prog = pyq_state(), progress()
    done = prog.get("pyqDone", {})
    own, keys = [], []
    for c in courses():
        if not c["folder"]:
            continue
        base = os.path.join(c["folder"], "Exams & Question Papers")
        for root, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d != "PYQs"]
            for f in files:
                path = os.path.join(root, f)
                # your own papers: the PDFs (photos and revision notes aren't papers to tick off)
                added = os.path.basename(root) == "Added"
                if not (f.lower().endswith(".pdf") or (added and f.lower().endswith((".png", ".jpg", ".jpeg")))) \
                        or re.search(r"(?i)revision|notes|solution|plan|syllabus", f):
                    continue
                ex, yr, slot = paper_fields(path)
                rec = {"code": c["code"], "course": c["title"], "exam": ex, "year": yr, "slot": slot, "path": path}
                if re.search(r"(?i)answer ?key|\bkey\b|scheme", f):
                    keys.append(rec)
                    continue
                oid = "own:" + path
                own.append(dict(rec, id=oid, source="your folder", done=oid in done, exists=True))
    sig = lambda p: (p["code"], p["exam"], p["year"], p["slot"])
    mine = {sig(p) for p in own if p["year"] and p["slot"]}
    papers = []
    for p in st.get("papers", []):
        if not p.get("path"):
            continue                                      # a duplicate seen in another collection
        # a downloaded copy of a paper you already had: keep the file, don't list it twice
        if p["year"] and p["slot"] and sig(p) in mine:
            continue
        papers.append(dict(p, done=p["id"] in done, exists=os.path.exists(p["path"])))
    allp = papers + own
    for p in allp:
        # one year per paper, four digits ("2025-26" → 2025; "year unknown", "Slot" → none)
        y = (re.findall(r"20\d\d", str(p.get("year") or "")) or [""])[0]
        p["year"] = y if y and 2015 <= int(y) <= time.localtime().tm_year + 1 else ""   # not a stray number from a file name
        k = next((k for k in keys if sig(k) == sig(p)), None)
        if k:
            p["key"] = k["path"]
    return allp


def cmd_pyq_list():
    out({"ok": True, "papers": all_papers(), "fetchedAt": pyq_state().get("fetchedAt", 0)})


def cmd_add_paper(paths, code, exam="", year="", slot=""):
    """your own papers (a PDF or photos): copied — never moved — into the course's PYQs folder
    with a clean name; exam/year/slot read from the name when not given."""
    c = course_of(code)
    if not c or not c["folder"]:
        return out({"ok": False, "error": "No folder for " + code})
    added = []
    for src in paths:
        if not os.path.isfile(src):
            continue
        ext = os.path.splitext(src)[1].lower()
        if ext not in (".pdf", ".png", ".jpg", ".jpeg"):
            continue
        ex, yr, sl = paper_fields(src)
        ex, yr, sl = exam or ex, year or yr, (slot or sl).upper()
        name = safe_name("%s %s%s" % (ex if ex != "Paper" else "Paper", yr or "year unknown", (" Slot " + sl) if sl else "")) + ext
        dest = unique_path(os.path.join(c["folder"], "Exams & Question Papers", "Added", name))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copy2(src, dest)
        added.append(dest)
    out({"ok": bool(added), "added": added, "error": "" if added else "No PDF or image to add"})


def cmd_add_card(code, q, a):
    """a flashcard of your own, into the course's Revision & Cheat Sheets/flashcards.json."""
    c = course_of(code)
    if not c or not c["folder"]:
        return out({"ok": False, "error": "No folder for " + code})
    q, a = q.strip(), a.strip()
    if not q or not a:
        return out({"ok": False, "error": "A card needs a question and an answer"})
    d = os.path.join(c["folder"], existing_sub(c["folder"], "Revision & Cheat Sheets"))
    fj = os.path.join(d, "flashcards.json")
    cards = read_json(fj, []) or []
    cards.append({"q": q, "a": a, "added": now_ms()})
    os.makedirs(d, exist_ok=True)
    with open(fj + ".tmp", "w") as f:
        json.dump(cards, f, ensure_ascii=False, indent=1)
    os.replace(fj + ".tmp", fj)
    out({"ok": True, "total": len(cards)})


def cmd_pick(title, folders=False):
    """a file (or folder) picker; prints the chosen paths."""
    if shutil.which("kdialog"):
        cmd = ["kdialog", "--title", title] + (["--getexistingdirectory", HOME] if folders else ["--multiple", "--separate-output", "--getopenfilename", HOME + "/Downloads", "*.pdf *.png *.jpg *.jpeg *.md *.pptx *.docx|Documents and images"])
    else:
        cmd = ["zenity", "--file-selection", "--title=" + title] + (["--directory"] if folders else ["--multiple", "--separator=\n"])
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    except (OSError, subprocess.TimeoutExpired):
        return out({"ok": False, "paths": []})
    out({"ok": r.returncode == 0, "paths": [p for p in r.stdout.splitlines() if p.strip()]})


def cmd_done(pid, undo=False):
    prog = progress()
    d = prog.setdefault("pyqDone", {})
    if undo:
        d.pop(pid, None)
    else:
        d[pid] = now_ms()
    save_progress(prog)
    out({"ok": True})


# ── VTOP through your AmazeCC API ───────────────────────────────────────────

def amazecc():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import amazecc as A                                   # its login, keyring and session cache
    return A


def vtop_session(A, fresh=False):
    creds = A.secret_get()
    if not creds:
        raise RuntimeError("Sign in to VTOP first (Settings → AmazeCC)")
    s = A.session(API, creds, fresh=fresh)
    return {"cookies": s["cookies"], "csrf": s["csrf"], "authorizedID": s["authorizedID"]}


def course_page(A, base, fd):
    return (A.post(API, "course-page", dict(base, formData=fd), timeout=120) or {}).get("results") or {}


def name_key(s):
    """a teacher's name for comparing: "12345 - Dr. A B - SCOPE" and "A B" alike."""
    parts = [p for p in re.split(r"\s+-\s+", s or "") if not re.fullmatch(r"\d+", p.strip())]
    return re.sub(r"[^a-z]", "", re.sub(r"(?i)\b(dr|prof|mr|mrs|ms)\b\.?", "", parts[0] if parts else "").lower())


def class_rows(r):
    """the classes a course page offers: (class id, kind of course)"""
    got = [x.get("classId") for x in r.get("classOptions") or []]
    return [x for x in got or [x.get("Class Id") for t in r.get("tables") or [] for x in t.get("rows", [])] if x]


def find_classes(A, base, sem, c):
    """Your classes on VTOP's course page → {class id: {course, slot, faculty, lab}}.
    VTOP only opens a class through its slot and teacher. Neither is known when the
    timetable has no slots yet, so every slot is tried until your class id turns up."""
    want, found = set(c["ids"]), {}
    emp, name, mine = (re.findall(r"\d{4,}", c["faculty"]) or [""])[0], name_key(c["faculty"]), set(c["slots"])
    r1 = course_page(A, base, {"semesterSubId": sem})
    for o in r1.get("selectOptions", {}).get("courseCode", []):
        if not o["value"] or not o["text"].upper().startswith(c["code"].upper()):
            continue
        fd = {"semesterSubId": sem, "courseCode": o["value"]}
        lab = o["text"].rstrip().endswith(("LO", "ELA", "LA"))
        slots = [s for s in course_page(A, base, fd).get("selectOptions", {}).get("slotId", []) if s["value"]]
        # teachers named like yours (VTOP spells names differently from page to page); the class id decides
        tries = []
        for s in slots:
            for f in course_page(A, base, dict(fd, slotId=s["value"])).get("selectOptions", {}).get("faculty", []):
                if f["value"]:
                    same = 1.0 if emp and emp in (f["value"] + " " + f["text"]) else difflib.SequenceMatcher(None, name_key(f["text"]), name).ratio()
                    if same >= 0.6 or not name:
                        tries.append((-same, not (set(re.split(r"[+/ ]+", s["text"])) & mine), len(tries), s["value"], f["value"]))
            if tries and min(tries)[0] <= -0.95 and mine & set(re.split(r"[+/ ]+", s["text"])):
                break                                                                    # no need to ask about the other slots
        for _, _, _, slot, fac in sorted(tries):
            hit = next((i for i in class_rows(course_page(A, base, dict(fd, slotId=slot, faculty=fac))) if i in want), None)
            if hit:
                found[hit] = {"course": o["value"], "slot": slot, "faculty": fac, "lab": lab}
                break
    return found


def class_pages(A, base, sem, c, force=False):
    """each of your classes in a course: (class id, where it is, its page)"""
    p = os.path.join(STATE, "classes.json")
    known = read_json(p, {}) or {}
    # a class VTOP doesn't list yet takes minutes of asking: again once a week, or when the timetable changes
    looked, key = known.setdefault("looked", {}), ",".join(c["ids"] + c["slots"])
    e = looked.get(c["code"]) or {}
    if not all(i in known for i in c["ids"]) and (force or e.get("key") != key or now_ms() - e.get("at", 0) > 7 * 86400000):
        known.update(find_classes(A, base, sem, c))
        looked[c["code"]] = {"key": key, "at": now_ms()}
        write_json(p, known)
    for i in c["ids"]:
        k = known.get(i)
        if k:
            yield i, k, course_page(A, base, {"viewDetail": True, "semSubId": sem, "erpId": k["faculty"], "classId": i,
                                              "slotId": k["slot"], "faculty": k["faculty"]})


def plan_rows(cid, k, page):
    """a class page's lectures, and the files the teacher put with them"""
    rows, files = [], []

    def iso(d):
        try:
            return dt.datetime.strptime(d or "", "%d-%m-%Y").date().isoformat()
        except ValueError:
            return ""
    kind = "lab" if k["lab"] else "theory"
    got = (page.get("materials") or {}).get("rows")
    if got is None:                                            # an older AmazeCC API: only the page's tables
        got = [{"date": x.get("Date"), "slot": x.get("Day Order/ Slot"), "topic": x.get("Topic")}
               for t in page.get("tables", []) if "Topic" in t.get("headers", []) for x in t.get("rows", [])]
    for x in got:
        d, topic = iso(x.get("date")), re.sub(r"\s+", " ", x.get("topic") or "").strip()
        if d:
            rows.append({"date": d, "slot": (x.get("slot") or "").split("/")[-1].strip(), "topic": topic, "classId": cid, "kind": kind})
        for m in x.get("materials") or []:
            if m.get("materialId"):
                # VTOP numbers the files of each lecture alike (19, 20, …): only class + day + number is one file
                files.append({"id": ":".join((cid, m.get("materialDate") or d, str(m["materialId"]))), "ref": m["materialId"], "label": m.get("label") or "", "date": d, "topic": topic, "kind": kind, "classId": cid,
                              "materialDate": m.get("materialDate") or "", "classRef": m.get("classId") or cid, "sem": m.get("semSubId") or ""})
    return rows, files


def save_syllabus(c):
    """The course's syllabus PDF from VTOP's curriculum page, into <course>/Syllabus/."""
    if not c["folder"]:
        return None
    A = amazecc()
    base = vtop_session(A)
    req = urllib.request.Request(API + "/api/curriculum/syllabus", data=json.dumps(dict(base, courseCode=c["code"])).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            body = r.read()
    except (urllib.error.URLError, TimeoutError, OSError):
        return None
    # one PDF, or a zip of them (a course with theory and lab: one syllabus each)
    files = []
    if body[:5] == b"%PDF-":
        files.append(("%s Syllabus (VTOP).pdf" % c["code"], body))
    elif body[:4] == b"PK\x03\x04":
        import io, zipfile
        try:
            with zipfile.ZipFile(io.BytesIO(body)) as z:
                for info in z.infolist():
                    if info.filename.lower().endswith(".pdf") and info.file_size < 30 * 2**20:
                        data = z.read(info)
                        if data[:5] == b"%PDF-":
                            # BACSE106_OPERATING-SYSTEMS_ELA_1.0_80_BACSE106.pdf → "BACSE106 Syllabus ELA (VTOP).pdf"
                            kind = (re.findall(r"_(E?TH|E?LA|LO|TH|SS)_", info.filename) or [""])[0]
                            files.append(("%s Syllabus%s (VTOP).pdf" % (c["code"], " " + kind if kind else ""), data))
        except zipfile.BadZipFile:
            return None
    saved = None
    for name, data in files:
        dest = os.path.join(c["folder"], "Syllabus", safe_name(name))
        if not (os.path.exists(dest) and open(dest, "rb").read() == data):
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(dest, "wb") as f:
                f.write(data)
        saved = dest
    return saved


def cmd_lectures_sync(force=False):
    A = amazecc()
    try:
        base = vtop_session(A)
    except Exception as e:
        return out({"ok": False, "error": str(e)})
    sem = snapshot().get("semester") or A.default_semester()       # the semester your courses are from
    st = read_json(os.path.join(STATE, "lectures.json"), {}) or {}
    mats = read_json(os.path.join(STATE, "materials.json"), {}) or {}
    got = read_json(os.path.join(STATE, "syllabi.json"), {}) or {}          # code → when its syllabus was last fetched
    errors, syllabi, fresh, quiet = [], [], [], 0
    for c in courses():
        if quiet >= 2:
            errors.append("VTOP stopped answering; the rest is tried next time")
            break
        rows, files, pages = [], [], 0
        try:
            for cid, k, page in class_pages(A, base, sem, c, force):
                r, f = plan_rows(cid, k, page)
                rows, files, pages = rows + r, files + f, pages + 1
        except Exception as e:                            # one course failing doesn't stop the rest
            errors.append("%s: %s" % (c["code"], e))
            quiet = quiet + 1 if "timed out" in str(e).lower() else 0
            continue
        quiet = 0
        rows.sort(key=lambda r: r["date"])
        if rows:
            st[c["code"]] = {"title": c["title"], "rows": rows, "fetchedAt": now_ms()}
        elif not st.get(c["code"], {}).get("rows"):
            st[c["code"]] = {"title": c["title"], "rows": [], "fetchedAt": now_ms(),
                             "missing": "Your teacher hasn't published a lecture plan on VTOP yet" if pages else "VTOP doesn't show your class on its course page yet"}
        if pages:
            had = {m["id"] for m in mats.get(c["code"], {}).get("files", [])}
            fresh += [dict(f, code=c["code"], course=c["title"]) for f in files if f["id"] not in had]
            mats[c["code"]] = {"title": c["title"], "sem": sem, "files": files, "fetchedAt": now_ms()}
        have = c["folder"] and glob.glob(os.path.join(glob.escape(c["folder"]), "Syllabus", "*(VTOP).pdf"))
        if have and not force and now_ms() - got.get(c["code"], 0) < 30 * 86400000:
            continue
        try:
            p = save_syllabus(c)
            if p:
                syllabi.append(p)
                got[c["code"]] = now_ms()
        except Exception as e:
            errors.append("%s syllabus: %s" % (c["code"], e))
    write_json(os.path.join(STATE, "lectures.json"), st)
    write_json(os.path.join(STATE, "materials.json"), mats)
    write_json(os.path.join(STATE, "syllabi.json"), got)
    out({"ok": not errors or bool(st), "courses": {k: len(v["rows"]) for k, v in st.items()}, "syllabi": syllabi,
         "newFiles": [{"code": f["code"], "course": f["course"], "topic": f["topic"]} for f in fresh], "errors": errors})


# ── the teacher's files ─────────────────────────────────────────────────────

FILE_KINDS = ((b"%PDF-", ".pdf"), (b"\xd0\xcf\x11\xe0", ".ppt"), (b"\x89PNG", ".png"), (b"\xff\xd8\xff", ".jpg"))


def material_ext(body, name):
    """from what the file is, not what it's called; None when it isn't study material"""
    for magic, ext in FILE_KINDS:
        if body.startswith(magic):
            low = os.path.splitext(name)[1].lower()
            return low if ext == ".ppt" and low in (".ppt", ".doc", ".xls") else ext
    if body.startswith(b"PK\x03\x04"):
        import io, zipfile
        try:
            names = zipfile.ZipFile(io.BytesIO(body)).namelist()
        except zipfile.BadZipFile:
            return None
        return next((e for d, e in (("ppt/", ".pptx"), ("word/", ".docx"), ("xl/", ".xlsx")) if any(n.startswith(d) for n in names)), ".zip")
    return None


def material_path(c, m, ext):
    sub = existing_sub(c["folder"], "Lecture Slides & Notes")
    nth = (re.findall(r"\b[IVX]+$", m["label"].strip()) or ["I"])[0]           # "Reference Material II": the lecture's second file
    base = " ".join(x for x in (m["date"], m["topic"][:70].strip(), "(lab)" if m["kind"] == "lab" else "", nth if nth != "I" else "") if x)
    return os.path.join(c["folder"], sub, "From your teacher", (safe_name(base) or "Material") + ext)


def cmd_materials(code, get=None):
    """the teacher's files of a course; get: one id, or "all" new ones"""
    c = course_of(code)
    if not c:
        return out({"ok": False, "error": "Unknown course " + code})
    p = os.path.join(STATE, "materials.json")
    mats = read_json(p, {}) or {}
    e = mats.get(c["code"]) or {}
    got = read_json(os.path.join(STATE, "materials-got.json"), {}) or {}
    saved, errors = [], []
    if get:
        if not c["folder"]:
            return out({"ok": False, "error": "This course has no folder in Academics yet"})
        todo = [m for m in e.get("files", []) if (get == "all" and m["id"] not in got) or str(m["id"]) == get]
        if todo:
            try:
                A = amazecc()
                base = vtop_session(A)
                api = A.newer(API) or API
            except Exception as x:
                return out({"ok": False, "error": str(x)})
        for m in todo:
            try:
                req = urllib.request.Request(api + "/api/course-page/material", method="POST", headers={"Content-Type": "application/json"},
                                             data=json.dumps(dict(base, action="reference-material", semSubId=m["sem"] or e.get("sem"), classId=m["classRef"],
                                                                  materialId=m["ref"], materialDate=m["materialDate"])).encode())
                with urllib.request.urlopen(req, timeout=120) as r:
                    body = r.read(80 * 2**20 + 1)
                    name = r.headers.get_filename() or ""
                ext = material_ext(body, name) if len(body) <= 80 * 2**20 else None
                if not ext:
                    raise ValueError("VTOP didn't send a file that can be opened")
                dest = material_path(c, m, ext)
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                if not (os.path.exists(dest) and open(dest, "rb").read() == body):
                    dest = unique_path(dest)
                    with open(dest, "wb") as f:
                        f.write(body)
                got[m["id"]] = dest
                saved.append(dest)
            except (urllib.error.URLError, TimeoutError, OSError, ValueError) as x:
                errors.append("%s: %s" % (m["topic"][:40] or m["id"], x))
        write_json(os.path.join(STATE, "materials-got.json"), got)
    files = [{"id": m["id"], "label": m["label"], "date": m["date"], "topic": m["topic"], "kind": m["kind"], "path": got.get(m["id"], ""),
              "exists": os.path.exists(got.get(m["id"], ""))} for m in e.get("files", [])]
    out({"ok": not errors, "code": c["code"], "checked": e.get("fetchedAt", 0), "files": files, "saved": saved, "error": "; ".join(errors)[:300]})


def lectures():
    return read_json(os.path.join(STATE, "lectures.json"), {}) or {}


def cmd_missed():
    """Absent days (attended stayed the same while the total went up) → that day's topic."""
    hist = (read_json(os.path.join(LSTATE, "amazecc-history.json"), {}) or {}).get("attendance", {})
    lec, cs = lectures(), courses()
    by_id = {i: c for c in cs for i in c["ids"]}
    days = sorted(hist)
    missed = []
    for a, b in zip(days, days[1:]):
        for cid, cur in hist[b].items():
            prev = hist[a].get(cid)
            if not prev or cid not in by_id:
                continue
            gone = (cur[1] - prev[1]) - (cur[0] - prev[0])
            if gone <= 0:
                continue
            c = by_id[cid]
            # the class(es) between the two snapshots: (a, b]
            rows = [r for r in lec.get(c["code"], {}).get("rows", []) if a < r["date"] <= b and r.get("classId") == cid]
            missed.append({"code": c["code"], "course": c["title"], "from": a, "to": b, "count": gone,
                           "topics": [r["topic"] for r in rows][-gone:] if rows else []})
    out({"ok": True, "missed": missed, "since": days[0] if days else None})


def class_units(cls):
    """how much one class adds to VTOP's count: a lab sits in two slots and counts twice"""
    return max(1, round((cls["end"] - cls["start"]) / 50)) if cls.get("kind") == "lab" else 1


def upcoming_classes(snap, today):
    """every class still to come this semester: [(date, class)], by the academic calendar"""
    names = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
    res = []
    for x in sorted((d for d in snap.get("days", []) if d.get("kind") == "instructional" and d["date"] >= today.isoformat()), key=lambda d: d["date"]):
        # a Saturday that follows another day's timetable ("Day Order")
        wd = str(x["order"]).upper()[:3] if x.get("order") else names[dt.date.fromisoformat(x["date"]).weekday()]
        res += [(x["date"], cls) for cls in snap.get("week", {}).get(wd, [])]
    return res


def plan_attendance(c, coming, need):
    """one course's rest of the semester: coming = [(date, units)], need = the minimum in %"""
    a, t, need = c.get("attended") or 0, c.get("total") or 0, need / 100
    left, back = sum(u for _, u in coming), None
    x, y = a, t
    for d, u in coming:                                         # attending everything: when is the minimum reached?
        if y and x / y >= need - 1e-9:
            break
        x, y = x + u, y + u
        if x / y >= need - 1e-9:
            back = d
            break
    spare = a + left - need * (t + left)                        # classes you can miss and still end at the minimum
    unit = max([u for _, u in coming] or [1])                   # a lab is missed as a whole
    can = int((spare + 1e-9) // unit) if spare > -1e-9 else -1
    return {"left": len(coming), "canMiss": min(can, len(coming)), "needAll": can < 0, "back": back, "next": coming[0][0] if coming else None,
            "below": bool(t) and a / t < need - 1e-9, "endPct": round(100 * (a + left) / (t + left), 1) if t + left else None}


def cmd_attendance(need=75):
    """what's left this semester per course: canMiss and left are sessions (a lab is one)"""
    snap = snapshot()
    coming = upcoming_classes(snap, dt.date.today())
    rows = []
    for c in snap.get("courses", []):
        mine = [(d, class_units(cls)) for d, cls in coming if cls["id"] == c["id"]]
        rows.append(dict({"id": c["id"], "code": c["code"], "title": c["title"], "kind": c.get("kind"), "pct": c.get("pct"),
                          "attended": c.get("attended") or 0, "total": c.get("total") or 0}, **plan_attendance(c, mine, need)))
    out({"ok": True, "lastDay": coming[-1][0] if coming else None, "resumes": coming[0][0] if coming else None, "courses": rows})


def words(s):
    stop = {"and", "the", "of", "to", "in", "for", "on", "with", "a", "an", "using", "its", "from", "into", "by", "or", "vs"}
    return [w for w in re.findall(r"[a-z][a-z0-9+#-]{2,}", s.lower()) if w not in stop]


def pdf_text(path, ocr=True):
    try:
        r = subprocess.run(["pdftotext", "-q", "-layout", path, "-"], capture_output=True, text=True, timeout=60)
        text = r.stdout
    except (OSError, subprocess.TimeoutExpired):
        text = ""
    if len(text.strip()) > 80 or not ocr:
        return text
    # a scanned paper: OCR its first 6 pages once (tesseract), cached by file and mtime
    import hashlib
    key = hashlib.sha1(("%s:%s" % (path, os.path.getmtime(path))).encode()).hexdigest()
    cached = os.path.join(CACHE, "ocr", key + ".txt")
    if os.path.exists(cached):
        return open(cached, errors="replace").read()
    import tempfile
    pages = []
    with tempfile.TemporaryDirectory() as tmp:
        try:
            subprocess.run(["pdftoppm", "-r", "200", "-l", "6", "-png", path, os.path.join(tmp, "p")], capture_output=True, timeout=180)
            for img in sorted(glob.glob(os.path.join(tmp, "p*.png"))):
                pages.append(subprocess.run(["tesseract", img, "-", "-l", "eng"], capture_output=True, text=True, timeout=120).stdout)
        except (OSError, subprocess.TimeoutExpired):
            return text
    text = "\f".join(pages)
    os.makedirs(os.path.dirname(cached), exist_ok=True)
    with open(cached, "w") as f:
        f.write(text)
    return text


def exam_pack(c):
    """a hand-checked topic table saved with the course's revision notes (topics.json)"""
    if not c or not c["folder"]:
        return None
    for p in sorted(glob.glob(os.path.join(glob.escape(c["folder"]), "*", "topics.json"))):
        d = read_json(p, None)
        if isinstance(d, dict) and isinstance(d.get("topics"), list) and isinstance(d.get("papers"), dict):
            return dict(d, dir=os.path.dirname(p))
    return None


def syllabus_topics(c):
    """[{module, topic}] from the course's syllabus PDF, when there's no lecture plan"""
    res = []
    for p in sorted(glob.glob(os.path.join(glob.escape(c["folder"] or "/nowhere"), "Syllabus", "*.pdf"))):
        if re.search(r"\b(ELA|LA|LO)\b", os.path.basename(p)):
            continue
        res = parse_syllabus(pdf_text(p, ocr=False))
        if res:
            break
    return res


def parse_syllabus(text):
    res, seen = [], set()
    for num_, body in re.findall(r"(?ms)^\s*Module\s*:\s*(\d)\b[^\n]*\n(.*?)(?=^\s*Module\s*:\s*\d|^\s*Total\s+(?:Lecture|hours)|^\s*(?:Text\s*Book|Reference)|\Z)", text):
        body = re.sub(r"(?m)^.*Proceedings of the .*$", "", body)
        body = re.sub(r"-\s*\n\s*", " - ", body)
        body = re.sub(r"\s+", " ", body)
        for t in re.split(r"\s*[-–—]\s+|\s+[-–—]\s*|[;:.]\s+|,\s*(?![^()]*\))", body):
            t = t.strip(" .;,-–")
            k = norm(t)
            if len(t) > 3 and len(t) < 90 and words(t) and k not in seen and "contemporary" not in t.lower():
                seen.add(k)
                res.append({"module": int(num_), "topic": t})
    return res


def cmd_topics(code):
    c = course_of(code)
    pack = exam_pack(c)
    if pack:
        n = pack["papers"]
        tot = sum(n.values())
        rows = []
        for t in pack["topics"]:
            by = {"FAT": t.get("fat") or 0, "CAT 1": t.get("cat1") or 0, "CAT 2": t.get("cat2") or 0}
            if isinstance(t.get("fat"), list):
                by["FAT"] = len(t["fat"])
            rows.append({"topic": t["topic"], "module": t.get("module"), "papers": sum(by.values()), "by": by, "marks": t.get("marks", ""),
                         "asks": t.get("asks", ""), "book": t.get("book") or {}, "exams": [k for k, v in by.items() if v]})
            if isinstance(t.get("of"), dict):            # a course that joins two older ones: only some papers could ask it
                rows[-1]["of"] = {k: t["of"].get(j, 0) for k, j in (("FAT", "FAT"), ("CAT 1", "CAT-1"), ("CAT 2", "CAT-2"))}
        rows.sort(key=lambda r: -(3 * r["by"]["FAT"] + r["by"]["CAT 1"] + r["by"]["CAT 2"]))
        guides = sorted(f for f in glob.glob(os.path.join(glob.escape(pack["dir"]), "*.pdf")))
        return out({"ok": True, "code": code, "source": "pack", "note": pack.get("note", ""), "papersRead": tot, "papersTotal": tot,
                    "of": {"FAT": n.get("FAT", 0), "CAT 1": n.get("CAT-1", 0), "CAT 2": n.get("CAT-2", 0)}, "topics": rows,
                    "new": [x if isinstance(x, dict) else {"topic": x} for x in pack.get("new", [])], "guides": guides})
    rows, source = [dict(r, topic=part) for r in lectures().get(code, {}).get("rows", []) if r.get("kind") != "lab"
                    for part in re.split(r"\s+[-–]\s+|;|,(?![^()]*\))", r["topic"])], "plan"
    if not rows and c:
        rows, source = syllabus_topics(c), "syllabus"
    papers = [p for p in pyq_state().get("papers", []) if p["code"] == code and os.path.exists(p.get("path") or "")]
    texts = [(p, pdf_text(p["path"]).lower()) for p in papers]
    texts = [(p, t) for p, t in texts if t.strip()]
    res = []
    for r in rows:
        kw = words(r["topic"])
        if not kw:
            continue
        hits = [p for p, t in texts if sum(1 for w in kw if w in t) >= max(1, (len(kw) + 1) // 2)]
        by = {}
        for p in hits:
            by[p["exam"]] = by.get(p["exam"], 0) + 1
        res.append({"topic": r["topic"].strip(), "module": r.get("module"), "date": r.get("date", ""), "papers": len(hits), "by": by,
                    "exams": sorted(by)})
    seen, uniq = set(), []
    for x in sorted(res, key=lambda x: -x["papers"]):
        k = norm(x["topic"])
        if k and k not in seen:
            seen.add(k)
            uniq.append(x)
    out({"ok": True, "code": code, "source": source if uniq else "", "papersRead": len(texts), "papersTotal": len(papers), "topics": uniq[:60]})


# ── search index ────────────────────────────────────────────────────────────

def walk_academics():
    for root, dirs, files in os.walk(ACAD):
        # a Unity project: its Assets are code and art, not study material
        if "ProjectSettings" in dirs and "Assets" in dirs:
            dirs[:] = []
            continue
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")]
        for f in files:
            if f.startswith(".") or os.path.splitext(f)[1].lower() in SKIP_EXT:
                continue
            yield os.path.join(root, f)


def page_index():
    """every page of your notes, books and papers, searchable by words (SQLite FTS)"""
    import sqlite3
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    p = os.path.join(CACHE, "pages.db")
    db = sqlite3.connect(p, timeout=20)
    os.chmod(p, 0o600)
    db.execute("CREATE TABLE IF NOT EXISTS files(path TEXT PRIMARY KEY, m REAL, pages INT)")
    db.execute("CREATE VIRTUAL TABLE IF NOT EXISTS pages USING fts5(text, path UNINDEXED, page UNINDEXED, head UNINDEXED, tokenize='porter unicode61')")
    return db


def file_pages(path):
    """[(page, heading, text)]: a PDF's pages; a text file's sections (page 0)"""
    ext = os.path.splitext(path)[1].lower()
    squash = lambda s: re.sub(r"\s+", " ", s).strip()
    if ext == ".pdf":
        # (OCR only for question papers: slides are usually text already, and OCR is slow)
        text = pdf_text(path, ocr="Exams & Question Papers" in path)
        parts = text.split("\f")
        return [(i + 1 if len(parts) > 1 else 0, "", squash(t)) for i, t in enumerate(parts) if len(t.strip()) > 20]
    try:
        text = open(path, errors="replace").read(4000000)
    except OSError:
        return []
    res, secs = [], []                   # [heading, text]
    for sec in re.split(r"(?m)^(?=#{1,4} )", text) if ext == ".md" else [text]:
        m = re.match(r"#{1,4} +(.+)", sec)
        head = re.sub(r"[*`\\]", "", m.group(1)).strip() if m else ""
        if secs and len(secs[-1][1].strip()) < 160:      # a heading with nothing under it belongs to the next part
            secs[-1] = [head or secs[-1][0], secs[-1][1] + sec]
        else:
            secs.append([head, sec])
    for head, sec in secs:
        s = squash(sec)
        res += [(0, head, s[i:i + 3000]) for i in range(0, len(s), 3000) if s[i:i + 3000].strip()]
    return res


def cmd_index(quiet=False):
    db = page_index()
    had = {p: (m, n) for p, m, n in db.execute("SELECT path, m, pages FROM files")}
    fresh, live = 0, set()
    for path in sorted(walk_academics(), key=lambda p: "Exams & Question Papers" in p):      # scans to read come last
        ext = os.path.splitext(path)[1].lower()
        if ext not in TEXT_EXT and ext != ".pdf":
            continue
        try:
            m = os.path.getmtime(path)
        except OSError:
            continue
        live.add(path)
        # unchanged — unless it's a question paper that had no text (a scan, OCR it now)
        if path in had and had[path][0] == m and (had[path][1] or "Exams & Question Papers" not in path):
            continue
        pages = file_pages(path)
        if path in had:
            db.execute("DELETE FROM pages WHERE path = ?", (path,))
        db.executemany("INSERT INTO pages(text, path, page, head) VALUES (?,?,?,?)", [(t, path, n, h) for n, h, t in pages])
        db.execute("INSERT OR REPLACE INTO files VALUES (?,?,?)", (path, m, len(pages)))
        db.commit()                      # a stop half-way keeps what's done
        fresh += 1
    for path in set(had) - live:
        db.execute("DELETE FROM pages WHERE path = ?", (path,))
        db.execute("DELETE FROM files WHERE path = ?", (path,))
    db.commit()
    db.close()
    old = os.path.join(CACHE, "index.json")      # the index before this one
    if os.path.exists(old):
        os.remove(old)
    if not quiet:
        out({"ok": True, "files": len(live), "updated": fresh})


def course_for_path(path):
    rel = os.path.relpath(path, ACAD).split(os.sep)
    return rel[1] if len(rel) > 2 else ""


def fts(terms, how):
    return how.join('"%s"*' % t if len(t) > 3 else '"%s"' % t for t in terms)


def cmd_search(q):
    q = q.strip()
    if len(q) < 2:
        return out({"ok": True, "results": []})
    terms = [t for t in q.lower().split() if t]
    res = []
    for path in walk_academics():
        name = os.path.basename(path).lower()
        if all(t in name for t in terms):
            res.append({"path": path, "name": os.path.basename(path), "course": course_for_path(path), "kind": "name", "snippet": "", "page": 0})
    named = {r["path"] for r in res}
    words = re.findall(r"\w+", q.lower())
    db, found = page_index(), {}
    if words:
        for path, page, snip in db.execute("SELECT path, page, snippet(pages, 0, '', '', '…', 24) FROM pages WHERE pages MATCH ? ORDER BY rank LIMIT 600", (fts(words, " "),)):
            if path in named or not os.path.exists(path):
                continue
            if path in found:
                found[path]["hits"] += 1
            else:                        # its best page
                found[path] = {"path": path, "name": os.path.basename(path), "course": course_for_path(path), "kind": "text",
                               "snippet": snip.strip("… "), "page": page, "hits": 1}
    n = db.execute("SELECT count(*) FROM files").fetchone()[0]
    out({"ok": True, "results": (res + list(found.values()))[:150], "indexed": n})      # (the app filters further)


# ── ask your notes ──────────────────────────────────────────────────────────

STOP = set("""a an and are as at be been but by can could did do does for from had has have how i if in into is it its me my of on or our
should so tell than that the their them then there these they this to us was we were what when where which who why will with would you your
about explain describe define give show find mean means meaning notes note book books textbook say says according example examples please difference
between using use used work works""".split())


def named_course(q):
    """the course folder a question names, this semester's or an older one: its code, title,
    short name "(DBMS)", initials or a nickname"""
    l = " %s " % re.sub(r"[^a-z0-9]+", " ", q.lower())
    folders = sorted((d.rstrip("/") for d in glob.glob(os.path.join(glob.escape(ACAD), "*", "*") + "/")), key=lambda d: not d.startswith(current_semester_dir() or "\0"))
    for d in folders:
        m = re.match(r"([A-Z]{3,}\d{3}[A-Z]?)\s*-\s*(.+)", os.path.basename(d))
        if not m:
            continue
        title = re.sub(r"\s*\(.*?\)", "", m.group(2)).strip()
        initials = "".join(w[0] for w in title.split() if w[0].isupper()).lower()
        names = [m.group(1).lower(), re.sub(r"[^a-z0-9]+", " ", title.lower()).strip()] + [x.replace("-", " ").lower() for x in re.findall(r"\(([A-Za-z-]{2,8})\)", d)] \
            + NICKNAMES.get(norm(title), []) + ([initials] if len(initials) > 1 and initials not in STOP else [])
        hit = next((n for n in names if " %s " % n in l), None)
        if hit:
            return d, hit
    return "", ""


def cmd_ask(q):
    """the pages that answer a question best, in the shape Halo's web look-up uses"""
    folder, said = named_course(q)
    words = [w for w in re.findall(r"\w+", q.lower()) if w not in STOP and (len(w) > 1 or w.isdigit())]
    extra = [w for w in words if w not in said.split()]
    words = list(dict.fromkeys(extra or words))[:12]
    if not words:
        return out({"error": "Ask about a topic, like: what is a deadlock?"})
    db = page_index()
    rows = db.execute("SELECT path, page, head, text, bm25(pages) FROM pages WHERE pages MATCH ? ORDER BY rank LIMIT 250", (" OR ".join('"%s"' % w for w in words),)).fetchall()
    sem = (current_semester_dir() or "\0") + os.sep
    stems = [w[:max(4, len(w) - 3)] for w in words]
    pairs = [a + r"\w*\W+" + b for a, b in zip(stems, stems[1:])]      # "slow start", not a slow thing that starts
    scored = []
    for path, page, head, text, rank in rows:
        if not os.path.exists(path):
            continue
        low, name = text.lower(), (os.path.basename(path) + " " + head).lower()
        cover = sum(s in low for s in stems) / len(stems)
        s = -rank * (0.3 + cover)
        s *= 1 + 0.5 * sum(x in name for x in stems) / len(stems)
        s *= 1 + 1.5 * sum(bool(re.search(x, low)) for x in pairs) / max(1, len(pairs))
        if folder:
            s *= 3 if path.startswith(folder + os.sep) else 0.5
        elif path.startswith(sem):
            s *= 1.3
        # questions don't answer questions; a contents page or index names a topic without explaining it
        if "Exams & Question Papers" in path or "What_to_Study" in path or "/Syllabus/" in path:
            s *= 0.35
        if re.search(r"/(Tidy|Archives?)\b|\(Duplicate\)", path):
            s *= 0.5
        if len(re.findall(r"\.{4,}|(?:\. ){4,}", text)) > 4 or len(re.findall(r"\b\d{1,4}\b", text)) > len(text.split()) * 0.22:
            s *= 0.25
        scored.append((s, cover, path, page, head, text, low))
    # half of the question's words on one page, or it isn't about that
    scored = sorted((r for r in scored if r[1] >= 0.5), key=lambda r: -r[0])
    # the same page in a second copy of the file, or a third page of one file, adds little
    picked, per, seen = [], {}, set()
    for s, cover, path, page, head, text, low in scored:
        key, file = norm(text[:400]), os.path.splitext(path)[0]      # (a cheat sheet's .md and .pdf are one)
        if key in seen or per.get(file, 0) >= 2 or (picked and s < scored[0][0] * 0.25):
            continue
        seen.add(key)
        per[file] = per.get(file, 0) + 1
        # the part of a long page with the most of your words, and the few lines to show on their own
        hits = [m.start() for x in stems for m in re.finditer(re.escape(x), low)]
        def part(size, before):
            if len(text) <= size:
                return text
            at = max((max(0, h - before) for h in hits), key=lambda a: (len({x for x in stems if x in low[a:a + size]}), sum(a <= h < a + size for h in hits), -a), default=0)
            stop = max(text.rfind(". ", max(0, at - 120), at + before), -2)
            return text[stop + 2 if stop >= 0 else text.rfind(" ", 0, at) + 1 if at else 0:][:size]
        name = re.sub(r"\s+", " ", os.path.splitext(os.path.basename(path))[0].replace("_", " ")).strip()
        book = re.search(r'"\s*([^":]{4,})', name)                   # Author, "Title: subtitle"
        name = book.group(1).strip() if book else name
        picked.append({"title": name + (", page %d" % page if page else ": " + head if head else ""), "path": path, "page": page, "course": course_for_path(path),
                       "site": (name if len(name) < 26 else name[:24].rstrip() + "…") + (" · p. %d" % page if page else ""),
                       "url": "https://notes.lumen/" + urllib.parse.quote(os.path.relpath(path, ACAD), safe="/") + ("#page=%d" % page if page else ""), "text": part(1700, 200), "quote": part(300, 40)})
        if len(picked) == 5:
            break
    if not picked:
        return out({"error": "Nothing in your notes, books or papers mentions that." if db.execute("SELECT 1 FROM files LIMIT 1").fetchone() else "Your notes aren't indexed yet. That happens by itself; try again in a few minutes."})
    out({"notes": True, "question": q, "sources": picked})      # (notes.lumen isn't a site: Ai.openLink opens the file)


# ── filing ──────────────────────────────────────────────────────────────────

KEYS = [("Exams & Question Papers", r"\b(cat|fat|qp|question ?paper|pyq|exam|midsem|endsem)(\d|\b)"),
        ("Assignments & Labs", r"\b(da|lab|assignment|record|experiment|exercise|worksheet|project|report)(\d|\b)"),
        ("Syllabus", r"\b(syllabus|curriculum|course ?plan)\b"),
        ("Revision & Cheat Sheets", r"\b(cheat|revision|summary|formula|notes ?short)\b"),
        ("Practice Problems", r"\b(practice|problems?|tutorial|questions?)\b"),
        ("Lecture Slides & Notes", r"\b(module|mod|unit|lecture|slides?|ppt|notes?|chapter|ch)(\d|\b)")]


# a standard subfolder → the one this course actually has ("Projects & Labs" for labs…)
SUB_WORDS = {"Lecture Slides & Notes": ("lecture", "notes", "study guide", "materials", "slides"),
             "Exams & Question Papers": ("exam", "question"),
             "Assignments & Labs": ("assignment", "lab", "project"),
             "Revision & Cheat Sheets": ("revision", "cheat"),
             "Syllabus": ("syllabus",), "Practice Problems": ("practice",)}


def existing_sub(folder, sub):
    try:
        have = [d for d in os.listdir(folder) if os.path.isdir(os.path.join(folder, d))]
    except OSError:
        return sub
    if sub in have:
        return sub
    return next((d for d in have if any(w in d.lower() for w in SUB_WORDS.get(sub, ()))), sub)


def cmd_classify(path):
    name = os.path.basename(path)
    low = name.lower().replace("_", " ").replace("-", " ")
    best, score = None, 0
    for c in courses():
        s = 0
        if c["code"].lower() in low.replace(" ", ""):
            s += 10
        # distinctive title words ("java", "database"), not the generic ones
        generic = {"systems", "system", "using", "fundamentals", "introduction", "skills", "practice", "problem", "solving", "models"}
        # (your folder's own name counts too: VTOP's "Qualitative and Quantitative…" is your "Soft Skills")
        fname = re.sub(r"^[A-Z0-9]+\s*-\s*", "", os.path.basename(c["folder"] or ""))
        tw = sorted({w for w in words(c["title"] + " " + fname) if len(w) > 3 and w not in generic})
        s += sum(3 for w in tw if re.search(r"\b%s" % re.escape(w), low))
        # abbreviations: the title's initials (OS) and the one in your folder name ("(MOC)", "(DBMS)")
        abbrs = {"".join(w[0] for w in re.findall(r"[A-Za-z]+", c["title"]) if w[0].isupper()).lower()}
        # ("AR-VR" in the folder; the file name may say "AR-VR", "AR VR" or "ARVR")
        abbrs |= {v for a in re.findall(r"\(([A-Za-z-]{2,8})\)", os.path.basename(c["folder"] or "")) for v in (a.lower().replace("-", ""), a.lower().replace("-", " "))}
        if any(len(a) >= 2 and re.search(r"\b%s(?=\b|\d)" % re.escape(a), low) for a in abbrs):
            s += 6
        if s > score:
            best, score = c, s
    sub = next((s for s, rx in KEYS if re.search(rx, low)), "Lecture Slides & Notes")
    ok = best and score >= 3
    if ok:
        sub = existing_sub(best["folder"], sub)
    out({"ok": True, "file": path, "code": best["code"] if ok else None,
         "course": best["title"] if ok else None, "folder": best["folder"] if ok else None,
         "sub": sub, "confidence": min(1, score / 10)})


def cmd_file(path, code, sub):
    c = course_of(code)
    if not c or not c["folder"]:
        return out({"ok": False, "error": "No folder for " + code})
    # a standard subfolder, or one this course already has — never a path elsewhere
    if "/" in sub or sub.startswith(".") or (sub not in SUBS and not os.path.isdir(os.path.join(c["folder"], sub))):
        return out({"ok": False, "error": "Unknown subfolder"})
    if not os.path.isfile(path):
        return out({"ok": False, "error": "No such file"})
    dest = unique_path(os.path.join(c["folder"], sub, os.path.basename(path)))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.move(path, dest)
    out({"ok": True, "path": dest})


def cmd_recent(n=12):
    seen = {}
    try:
        x = open(HOME + "/.local/share/recently-used.xbel", errors="replace").read()
        for href, mod in re.findall(r'href="file://([^"]+)"[^>]*modified="([^"]+)"', x):
            p = urllib.parse.unquote(href)
            if p.startswith(ACAD + "/") and os.path.isfile(p):
                t = dt.datetime.fromisoformat(mod.replace("Z", "+00:00")).timestamp()
                seen[p] = max(seen.get(p, 0), t)
    except (OSError, ValueError):
        pass
    cutoff = time.time() - 21 * 86400
    for p in walk_academics():
        try:
            m = os.path.getmtime(p)
        except OSError:
            continue
        if m > cutoff and os.path.splitext(p)[1].lower() in (TEXT_EXT | {".pdf", ".pptx", ".docx", ".png", ".jpg"}):
            seen[p] = max(seen.get(p, 0), m)
    items = sorted(seen.items(), key=lambda kv: -kv[1])[:n]
    out({"ok": True, "files": [{"path": p, "name": os.path.basename(p), "course": course_for_path(p), "at": int(t * 1000)} for p, t in items]})


def cmd_newsem(name, apply=False):
    cs = courses()
    if not re.fullmatch(r"[A-Za-z0-9 ()&,.-]{3,60}", name or ""):
        return out({"ok": False, "error": "A plain name, e.g. \"Semester 4 - Winter 2026-27\""})
    root = os.path.join(ACAD, name + " (Current)")
    plan = [os.path.join(root, "%s - %s" % (c["code"], safe_name(c["title"])), s) for c in cs for s in SUBS]
    plan.append(os.path.join(root, "Semester Administration"))
    old = current_semester_dir()
    res = {"ok": True, "root": root, "folders": plan, "renameOld": old and old != root and old.endswith(" (Current)")}
    if apply:
        for p in plan:
            os.makedirs(p, exist_ok=True)
        if res["renameOld"]:
            os.rename(old, old[: -len(" (Current)")])
        res["applied"] = True
    out(res)


def cmd_backup():
    r = {"ok": True, "repo": os.path.isdir(os.path.join(ACAD, ".git"))}
    if not r["repo"]:
        return out(r)
    def git(*a):
        return subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-C", ACAD] + list(a), capture_output=True, text=True, timeout=60).stdout.strip()
    try:
        last = git("log", "-1", "--format=%ct%x09%s")
        ts, subj = (last.split("\t", 1) + [""])[:2] if last else ("0", "")
        r.update(lastCommit=int(ts or 0) * 1000, subject=subj)
        size = subprocess.run(["du", "-sb", os.path.join(ACAD, ".git")], capture_output=True, text=True, timeout=60).stdout.split()
        r["gitBytes"] = int(size[0]) if size else 0
        r["pending"] = len([l for l in git("status", "--porcelain").splitlines() if l.strip()])
    except (OSError, subprocess.TimeoutExpired, ValueError):
        r["ok"] = False
    log = os.path.join(ACAD, ".backup.log")
    if os.path.exists(log):
        r["logAt"] = int(os.path.getmtime(log) * 1000)
        r["logTail"] = open(log, errors="replace").read()[-400:]
        r["logFailed"] = bool(re.search(r"(?i)\b(error|fatal|failed|rejected)\b", r["logTail"]))
    # (nothing changed since the last one: nothing to back up, so not late)
    r["stale"] = r.get("pending", 0) > 0 and r.get("lastCommit", 0) < (time.time() - 30 * 3600) * 1000
    out(r)


def cmd_ocr(folder):
    folder = os.path.abspath(folder)
    if not folder.startswith(ACAD + "/"):
        return out({"ok": False, "error": "Only folders inside Academics"})
    done = 0
    for root, _, files in os.walk(folder):
        for f in files:
            if not f.lower().endswith((".png", ".jpg", ".jpeg")):
                continue
            img = os.path.join(root, f)
            txt = img + ".ocr.txt"
            if os.path.exists(txt) and os.path.getmtime(txt) >= os.path.getmtime(img):
                continue
            try:
                r = subprocess.run(["tesseract", img, "-", "-l", "eng"], capture_output=True, text=True, timeout=120)
            except (OSError, subprocess.TimeoutExpired):
                continue
            with open(txt, "w") as fh:
                fh.write(r.stdout)
            done += 1
    out({"ok": True, "done": done})


# ── flashcards (spaced repetition) ──────────────────────────────────────────

def clean_md(t):
    t = re.sub(r"[\U0001F300-\U0001FAFF\u2600-\u27BF]", "", t)        # emoji in headings
    t = re.sub(r"^\s*\d+[.)]\s*", "", t)                                # "1. " numbering
    return re.sub(r"\s+", " ", t).strip().strip(":").strip()


def card_question(term):
    """"What is X?", but not "What is Why GBN…?" """
    if re.match(r"(?i)(why|how|when|where|what|which|who)\b", term):
        return term.rstrip("?") + "?"
    return "What is " + term + "?"


def parse_cards(text, src):
    if "<!-- no flashcards -->" in text:                 # worked answers and lists read badly as cards
        return []
    cards = []
    for q, a in re.findall(r"(?mi)^\s*Q[:.]\s*(.+)\n\s*A[:.]\s*(.+)$", text):
        cards.append((q, a))
    # definitions: "- **Term:** text", "**Term**: text", "- **Term** — text"
    # (line by line, so a generic term — "Input", "Requirement" — takes its section's name)
    section = ""
    plain = {"input", "output", "requirement", "requirements", "steps", "step", "time", "space", "complexity", "result",
             "idea", "method", "algorithm", "condition", "conditions", "rule", "rules", "use", "purpose", "goal", "key idea"}
    for line in text.splitlines():
        h = re.match(r"^#{1,4}\s+(.+)", line)
        if h:
            section = clean_md(h.group(1))
            continue
        m = re.match(r"^\s*(?:[-*]\s+)?\*\*([^*\n]{2,80}?)[:：]?\*\*\s*[:—–-]?\s*(\S.{8,400})$", line)
        if not m:
            continue
        term = clean_md(m.group(1))
        if not term or term.lower().startswith(("note", "example", "tip", "warning", "answer")):
            continue
        q = ("%s — %s?" % (section, term)) if term.lower() in plain and section else card_question(term)
        cards.append((q, m.group(2).strip()))
    # sections: "## Heading" + its first lines; a generic heading takes its parent's
    # name ("Theorem" under "Pumping Lemma" → "Pumping Lemma: Theorem")
    parent = ""
    for line_h, body in re.findall(r"(?m)^(#{1,4}\s+.{3,90})\n+((?:(?!#).*\n?){1,8})", text):
        level, h = len(line_h) - len(line_h.lstrip("#")), clean_md(line_h.lstrip("#"))
        if level <= 2:
            parent = h
        b = re.sub(r"\s+", " ", body).strip()
        if level < 2 or not (20 < len(b) < 700) or b.count("|") > 6:      # (not tables: they read badly on a card)
            continue
        if b.lstrip().startswith(("* **", "- **")) and b.count("**") >= 4:
            continue                                                       # a list of definitions: carded one by one above
        generic = len(h.split()) <= 2 and h.lower() in {"theorem", "definition", "definitions", "proof", "example", "examples", "key points", "summary", "formula", "formulas", "notes", "overview"}
        q = (parent + ": " + h) if generic and parent and parent != h else h
        cards.append((q + " — explain.", b))
    seen, res = set(), []
    for q, a in cards:
        k = norm(q)
        if k and k not in seen:
            seen.add(k)
            cid = "%s#%s" % (os.path.basename(src), k[:40])
            res.append({"id": cid, "q": q.strip(), "a": a.strip(), "src": src})
    return res


def cmd_cards(code):
    c = course_of(code)
    if not c or not c["folder"]:
        return out({"ok": False, "error": "No folder for " + code})
    deck = []
    base = os.path.join(c["folder"], "Revision & Cheat Sheets")
    for path in glob.glob(os.path.join(base, "**", "*.md"), recursive=True) + glob.glob(os.path.join(c["folder"], "Exams & Question Papers", "**", "*.md"), recursive=True):
        try:
            deck += parse_cards(open(path, errors="replace").read(), path)
        except OSError:
            pass
    fj = os.path.join(base, "flashcards.json")              # Halo-made cards: [{q, a}]
    for i, x in enumerate(read_json(fj, []) or []):
        if isinstance(x, dict) and x.get("q") and x.get("a"):
            deck.append({"id": "halo#%d#%s" % (i, norm(x["q"])[:30]), "q": x["q"], "a": x["a"], "src": fj})
    rev = progress().get("cards", {})
    today = now_ms()
    for card in deck:
        s = rev.get(card["id"], {})
        card["due"] = s.get("due", 0)
        card["reps"] = s.get("reps", 0)
    due = [x for x in deck if x["due"] <= today]
    due.sort(key=lambda x: (x["reps"] > 0, x["due"]))
    out({"ok": True, "code": code, "total": len(deck), "due": len(due), "cards": due[:40], "flashFile": fj})


def cmd_review(code, cid, grade):
    grade = max(0, min(3, int(grade)))
    prog = progress()
    cards = prog.setdefault("cards", {})
    s = cards.get(cid, {"ease": 2.5, "interval": 0, "reps": 0})
    if grade == 0:
        s["interval"], s["reps"] = 0, 0
        s["due"] = now_ms() + 10 * 60000                  # again in 10 minutes
    else:
        s["ease"] = max(1.3, s["ease"] + (-0.15, 0, 0.1)[grade - 1])
        s["interval"] = 1 if s["reps"] == 0 else 3 if s["reps"] == 1 else round(s["interval"] * s["ease"] * (0.8, 1, 1.3)[grade - 1])
        s["reps"] += 1
        s["due"] = now_ms() + s["interval"] * 86400000
    cards[cid] = s
    save_progress(prog)
    out({"ok": True, "next": s["due"]})


# ── mock tests ──────────────────────────────────────────────────────────────
# mock.json next to a course's revision notes: {"questions": [{id, module, topic, source, marks, q, a}]},
# real past questions with answers. A course without one sits a whole past paper instead.
MOCK = {"CAT 1": (50, 90, (1, 2)), "CAT 2": (50, 90, (3, 4)), "FAT": (100, 180, None)}      # marks, minutes, modules


def mock_bank(c):
    for p in sorted(glob.glob(os.path.join(glob.escape((c or {}).get("folder") or "/nowhere"), "*", "mock.json"))):
        d = read_json(p, None)
        if isinstance(d, dict) and isinstance(d.get("questions"), list):
            return [q for q in d["questions"] if q.get("q") and q.get("a") and q.get("marks")]
    return []


def pick_questions(bank, exam, asked, weight, rng):
    """a paper: one question a topic, every module it covers, often-asked topics more often,
    and what you haven't had lately first"""
    marks, _, mods = MOCK[exam]
    pool = [q for q in bank if not mods or q.get("module") in mods]
    # how lately a question was in a test: 0 never, 1 long ago … 3 last time
    stale = lambda q: 1 / (1 + 6 * asked.get(q["id"], 0))
    order = sorted(pool, key=lambda q: rng.random() ** (1 / (stale(q) * (1 + weight.get(q["topic"], 1)))), reverse=True)
    chosen, total = [], 0
    def take(q):
        nonlocal total
        if q in chosen or total + q["marks"] > marks or any(q["topic"] == x["topic"] for x in chosen):
            return False
        chosen.append(q)
        total += q["marks"]
        return True
    for m in sorted({q.get("module") for q in pool}, key=str):
        any(take(q) for q in order if q.get("module") == m)
    for q in order:
        take(q)
    return sorted(chosen, key=lambda q: (q.get("module") or 0))


def cmd_mock(code, exam, resume=False):
    c, prog = course_of(code), progress()
    past = [m for m in prog.get("mocks", []) if m["code"] == code]
    bank = mock_bank(c)
    have = {e: sum(q["marks"] for q in bank if not v[2] or q.get("module") in v[2]) >= v[0] for e, v in MOCK.items()}
    weak = {}
    for m in past:                      # the latest mark for each topic
        for r in m.get("scores", []):
            weak[r["topic"]] = r["got"] / max(1, r["marks"])
    res = {"ok": True, "code": code, "bank": len(bank), "exams": have, "history": past[-20:], "weak": sorted(t for t, v in weak.items() if v < 0.6)}
    now = prog.get("mockNow")
    if resume:
        if now and now["code"] == code and now_ms() - now["started"] < (now["minutes"] + 60) * 60000:
            by = {q["id"]: q for q in bank}
            if now.get("paper") or all(i in by for i in now["ids"]):
                res["test"] = dict(now, questions=[by[i] for i in now["ids"]])
        return out(res)
    marks, minutes, _ = MOCK[exam]
    test = {"code": code, "exam": exam, "started": now_ms(), "minutes": minutes, "marks": marks, "ids": []}
    if have[exam]:
        import random
        asked = {}
        for ago, m in enumerate(past[:-4:-1]):
            for r in m.get("scores", []):
                asked.setdefault(r.get("id"), 3 - ago)
        weight = {}
        for t in (exam_pack(c) or {}).get("topics", []):
            n = {"FAT": t.get("fat"), "CAT 1": t.get("cat1"), "CAT 2": t.get("cat2")}[exam] or 0
            weight[t["topic"].lstrip("★ ")] = len(n) if isinstance(n, list) else n
        qs = pick_questions(bank, exam, asked, weight, random.Random())
        test.update(ids=[q["id"] for q in qs], marks=sum(q["marks"] for q in qs))
    else:
        papers = [p for p in all_papers() if p["code"] == code and p["exam"] == exam and p.get("exists")]
        papers.sort(key=lambda p: (bool(p.get("done")), -int(re.sub(r"\D", "", str(p.get("year") or 0)) or 0)))
        if not papers:
            return out(dict(res, ok=False, error="There's no %s paper for this course yet." % exam))
        test.update(paper=papers[0]["path"], paperId=papers[0]["id"])
        qs = []
    prog["mockNow"] = test
    save_progress(prog)
    out(dict(res, test=dict(test, questions=qs)))


def cmd_mock_done(scores):
    """scores: [{id, topic, marks, got}], kept with the test that was running"""
    prog = progress()
    t = prog.pop("mockNow", None)
    if t and scores:
        mins = min(t["minutes"], max(1, round((now_ms() - t["started"]) / 60000)))
        rows = [{"id": str(r.get("id", "")), "topic": str(r.get("topic", "")), "marks": float(r["marks"]), "got": min(float(r["marks"]), max(0.0, float(r["got"])))} for r in scores]
        prog["mocks"] = (prog.get("mocks", []) + [{"code": t["code"], "exam": t["exam"], "at": now_ms(), "minutes": mins, "scores": rows,
                                                   "got": sum(r["got"] for r in rows), "marks": sum(r["marks"] for r in rows)}])[-200:]
        prog.setdefault("sessions", []).append({"code": t["code"], "at": now_ms(), "minutes": mins})
        prog["sessions"] = prog["sessions"][-1000:]
    save_progress(prog)
    out({"ok": True})


def cmd_log(code, minutes):
    prog = progress()
    prog.setdefault("sessions", []).append({"code": code, "at": now_ms(), "minutes": int(minutes)})
    prog["sessions"] = prog["sessions"][-1000:]
    save_progress(prog)
    out({"ok": True})


def cmd_stats():
    s = progress().get("sessions", [])
    week = now_ms() - 7 * 86400000
    per, total = {}, {}
    for x in s:
        total[x["code"]] = total.get(x["code"], 0) + x["minutes"]
        if x["at"] >= week:
            per[x["code"]] = per.get(x["code"], 0) + x["minutes"]
    out({"ok": True, "week": per, "total": total})


def cmd_module(code, n, undo=False):
    prog = progress()
    m = prog.setdefault("modules", {}).setdefault(code, {})
    if undo:
        m.pop(str(n), None)
    else:
        m[str(n)] = now_ms()
    save_progress(prog)
    out({"ok": True, "modules": m})


# ── campus (public pages of your AmazeCC API) ───────────────────────────────

def cmd_events():
    try:
        body, _ = fetch(API + "/api/events", timeout=60)
        evs = json.loads(body)
    except Exception as e:
        return out({"ok": False, "error": "events: %s" % e})
    today = dt.date.today().isoformat()
    seen, res = set(), []
    for e in evs if isinstance(evs, list) else []:
        if (e.get("date") or "") < today or e.get("eid") in seen:
            continue
        seen.add(e.get("eid"))
        res.append({"id": e.get("eid"), "title": html.unescape(e.get("title") or ""), "date": e.get("date"),
                    "where": e.get("location") or "", "type": e.get("type") or "", "price": e.get("price") or ""})
    res.sort(key=lambda e: e["date"])
    write_json(os.path.join(STATE, "events.json"), {"at": now_ms(), "events": res})
    out({"ok": True, "events": res[:40]})


def cmd_buses(stop=""):
    try:
        body, _ = fetch(API + "/api/buses", timeout=60)
        bs = json.loads(body).get("buses", [])
    except Exception as e:
        return out({"ok": False, "error": "buses: %s" % e})
    s = norm(stop)
    res = [{"route": b.get("route"), "type": b.get("type"), "stops": b.get("boardingPoints") or []} for b in bs
           if not s or s in norm(b.get("route")) or any(s in norm(p) for p in b.get("boardingPoints") or [])]
    out({"ok": True, "buses": res})


# ── overview: one call for the app ─────────────────────────────────────────

def capture(fn, *a):
    import io
    old, buf = sys.stdout, io.StringIO()
    sys.stdout = buf
    try:
        fn(*a)
    finally:
        sys.stdout = old
    try:
        return json.loads(buf.getvalue() or "{}")
    except ValueError:
        return {}


def cmd_overview():
    cs = courses()
    papers = capture(cmd_pyq_list).get("papers", [])
    lec = lectures()
    prog = progress()
    today = dt.date.today().isoformat()
    for c in cs:
        mine = [p for p in papers if p["code"] == c["code"]]
        c["papers"] = len(mine)
        c["papersDone"] = sum(1 for p in mine if p["done"])
        rows = [r for r in lec.get(c["code"], {}).get("rows", []) if r.get("kind") != "lab"]
        c["lectures"] = len(rows)
        c["lecturesDone"] = sum(1 for r in rows if r["date"] <= today)
        c["lastTopic"] = next((r["topic"] for r in reversed(rows) if r["date"] <= today), "")
        c["pack"] = exam_pack(c) is not None
        c["modules"] = prog.get("modules", {}).get(c["code"], {})
        c["subs"] = sorted(d for d in os.listdir(c["folder"]) if os.path.isdir(os.path.join(c["folder"], d))) if c["folder"] else []
    st = prog.get("sessions", [])
    week = now_ms() - 7 * 86400000
    for c in cs:
        c["weekMinutes"] = sum(x["minutes"] for x in st if x["code"] == c["code"] and x["at"] >= week)
    out({"ok": True, "courses": cs, "academics": ACAD, "semesterDir": current_semester_dir(),
         "pyqFetchedAt": pyq_state().get("fetchedAt", 0), "lecturesAt": max([v.get("fetchedAt", 0) for v in lec.values()] or [0])})


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__)
        sys.exit(2)
    cmd, rest = a[0], a[1:]
    flag = lambda f: f in rest and (rest.remove(f) or True)
    try:
        if cmd == "courses":
            out({"ok": True, "courses": courses()})
        elif cmd == "pyq" and rest[:1] == ["sync"]:
            cmd_pyq_sync(force="--force" in rest)
        elif cmd == "pyq" and rest[:1] == ["list"]:
            cmd_pyq_list()
        elif cmd == "done" and rest:
            undo = flag("--undo")
            cmd_done(rest[0], undo)
        elif cmd == "lectures" and rest[:1] == ["sync"]:
            cmd_lectures_sync(force="--force" in rest)
        elif cmd == "addpaper" and len(rest) >= 2:
            # study.py addpaper <code> <file>… [--exam E] [--year Y] [--slot S]
            opts = {}
            for k in ("--exam", "--year", "--slot"):
                if k in rest:
                    i = rest.index(k); opts[k[2:]] = rest[i + 1] if i + 1 < len(rest) else ""; del rest[i:i + 2]
            cmd_add_paper(rest[1:], rest[0], opts.get("exam", ""), opts.get("year", ""), opts.get("slot", ""))
        elif cmd == "addcard" and len(rest) == 3:
            cmd_add_card(rest[0], rest[1], rest[2])
        elif cmd == "pick":
            folders = flag("--folder")
            cmd_pick(" ".join(rest) or "Choose files", folders)
        elif cmd == "missed":
            cmd_missed()
        elif cmd == "attendance":
            cmd_attendance(float(rest[0]) if rest else 75)
        elif cmd == "topics" and rest:
            cmd_topics(rest[0].upper())
        elif cmd == "materials" and rest:
            # study.py materials <code> [--get <id>|all]
            i = rest.index("--get") if "--get" in rest else -1
            cmd_materials(rest[0], rest[i + 1] if 0 <= i < len(rest) - 1 else None)
        elif cmd == "mock" and len(rest) >= 2:
            cmd_mock(rest[0].upper(), rest[1], resume="--resume" in rest)
        elif cmd == "mockdone":
            cmd_mock_done(json.loads(rest[0]) if rest else [])
        elif cmd == "index":
            cmd_index()
        elif cmd == "search":
            cmd_search(" ".join(rest))
        elif cmd == "ask":
            cmd_ask(" ".join(rest) or sys.stdin.readline())
        elif cmd == "classify" and rest:
            cmd_classify(rest[0])
        elif cmd == "file" and len(rest) == 3:
            cmd_file(rest[0], rest[1], rest[2])
        elif cmd == "recent":
            cmd_recent(int(rest[0]) if rest else 12)
        elif cmd == "newsem" and rest:
            apply = flag("--apply")
            cmd_newsem(" ".join(rest), apply)
        elif cmd == "backup":
            cmd_backup()
        elif cmd == "ocr" and rest:
            cmd_ocr(rest[0])
        elif cmd == "cards" and rest:
            cmd_cards(rest[0].upper())
        elif cmd == "review" and len(rest) == 3:
            cmd_review(rest[0], rest[1], rest[2])
        elif cmd == "log" and len(rest) == 2:
            cmd_log(rest[0].upper(), rest[1])
        elif cmd == "stats":
            cmd_stats()
        elif cmd == "module" and len(rest) >= 2:
            undo = flag("--undo")
            cmd_module(rest[0].upper(), rest[1], undo)
        elif cmd == "events":
            cmd_events()
        elif cmd == "buses":
            cmd_buses(" ".join(rest))
        elif cmd == "overview":
            cmd_overview()
        else:
            print(__doc__)
            sys.exit(2)
    except KeyboardInterrupt:
        sys.exit(130)


if __name__ == "__main__":
    main()
