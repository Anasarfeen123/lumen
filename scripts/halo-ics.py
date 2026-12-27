#!/usr/bin/env python3
"""halo-ics.py — calendars by iCal link (Google Calendar's "secret address in
iCal format", Outlook, a college calendar…), read-only. Standard library only.

  halo-ics.py list                 JSON: [{name, host}]   (links stay private)
  halo-ics.py add <name> <url>     remember a calendar (the link is kept 600 in
                                   ~/.local/state/lumen/calendars.json)
  halo-ics.py remove <name>
  halo-ics.py events [days] [month]  JSON: [{title, when, end, allDay, until?, location, calendar, call?}]
                                   from now (or the start of this month) for `days` (30),
                                   repeats worked out, moved and cancelled times too
  halo-ics.py read <file>          the same from a file you have (.ics), for the coming year
Nothing is written to the calendars; links are fetched with one GET each.
"""
import datetime as dt
import json
import os
import re
import sys
import urllib.request

try:
    from zoneinfo import ZoneInfo
except ImportError:                                   # pragma: no cover
    ZoneInfo = None

CONF = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "lumen", "calendars.json")


def load():
    try:
        with open(CONF) as f:
            return json.load(f).get("calendars", [])
    except (OSError, ValueError):
        return []


def save(cals):
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    old = os.umask(0o077)
    try:
        with open(CONF + ".tmp", "w") as f:
            json.dump({"calendars": cals}, f)
        os.replace(CONF + ".tmp", CONF)
    finally:
        os.umask(old)
    os.chmod(CONF, 0o600)


def unfold(text):
    return re.sub(r"\r?\n[ \t]", "", text).splitlines()


# Outlook's names for time zones
WINDOWS = {"India Standard Time": "Asia/Kolkata", "GMT Standard Time": "Europe/London", "W. Europe Standard Time": "Europe/Berlin",
           "Romance Standard Time": "Europe/Paris", "Central European Standard Time": "Europe/Warsaw", "Central Europe Standard Time": "Europe/Budapest",
           "E. Europe Standard Time": "Europe/Chisinau", "FLE Standard Time": "Europe/Kiev", "GTB Standard Time": "Europe/Bucharest",
           "Russian Standard Time": "Europe/Moscow", "Turkey Standard Time": "Europe/Istanbul", "Greenwich Standard Time": "Atlantic/Reykjavik",
           "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago", "Mountain Standard Time": "America/Denver",
           "US Mountain Standard Time": "America/Phoenix", "Pacific Standard Time": "America/Los_Angeles", "Atlantic Standard Time": "America/Halifax",
           "E. South America Standard Time": "America/Sao_Paulo", "Arabian Standard Time": "Asia/Dubai", "Arab Standard Time": "Asia/Riyadh",
           "Pakistan Standard Time": "Asia/Karachi", "Sri Lanka Standard Time": "Asia/Colombo", "Bangladesh Standard Time": "Asia/Dhaka",
           "Nepal Standard Time": "Asia/Kathmandu", "SE Asia Standard Time": "Asia/Bangkok", "Singapore Standard Time": "Asia/Singapore",
           "China Standard Time": "Asia/Shanghai", "Tokyo Standard Time": "Asia/Tokyo", "Korea Standard Time": "Asia/Seoul",
           "AUS Eastern Standard Time": "Australia/Sydney", "New Zealand Standard Time": "Pacific/Auckland", "South Africa Standard Time": "Africa/Johannesburg",
           "Egypt Standard Time": "Africa/Cairo", "E. Africa Standard Time": "Africa/Nairobi", "UTC": "UTC"}


def parse_dt(value, params):
    tz = None
    m = re.search(r"TZID=([^;:]+)", params)
    if m and ZoneInfo:
        name = m.group(1).strip('"')
        for z in (name, WINDOWS.get(name, ""), re.sub(r"^/[^/]+/(?:[^/]+/)?(?=[A-Z][a-z]+/)", "", name)):
            try:
                tz = ZoneInfo(z)
                break
            except Exception:
                continue
    if re.fullmatch(r"\d{8}", value):
        d = dt.datetime.strptime(value, "%Y%m%d")
        return d, True
    utc = value.endswith("Z")
    d = dt.datetime.strptime(value.rstrip("Z")[:15], "%Y%m%dT%H%M%S")
    if utc:
        d = d.replace(tzinfo=dt.timezone.utc).astimezone().replace(tzinfo=None)
    elif tz:
        d = d.replace(tzinfo=tz).astimezone().replace(tzinfo=None)
    return d, False


def unescape(s):
    return re.sub(r"\\(.)", lambda m: " " if m[1] in "nN" else m[1], s).strip()


DAYS = {"MO": 0, "TU": 1, "WE": 2, "TH": 3, "FR": 4, "SA": 5, "SU": 6}
CALL = re.compile(r"https://(?:[\w-]+\.)*(?:zoom\.us/(?:j|my|w)/|meet\.google\.com/|teams\.(?:microsoft|live)\.com/(?:l/meetup-join|meet)/|webex\.com/|meet\.jit\.si/|whereby\.com/)[^\s<>\"\\,;)]+")


def month_days(year, month, r):
    """The days of a month a MONTHLY or YEARLY rule means: BYMONTHDAY, or BYDAY with 2TU / -1FR."""
    last = (dt.date(year + month // 12, month % 12 + 1, 1) - dt.timedelta(days=1)).day
    if "BYMONTHDAY" in r:
        days = [int(x) for x in r["BYMONTHDAY"].split(",")]
        out = {d if d > 0 else last + 1 + d for d in days}
    else:
        out = set()
        for spec in r.get("BYDAY", "").split(","):
            m = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", spec)
            if not m:
                continue
            hits = [d for d in range(1, last + 1) if dt.date(year, month, d).weekday() == DAYS[m[2]]]
            n = int(m[1] or 0)
            if n == 0:
                out.update(hits)
            elif abs(n) <= len(hits):
                out.add(hits[n - 1] if n > 0 else hits[n])
    out = sorted(d for d in out if 1 <= d <= last)
    if "BYSETPOS" in r:
        pos = [int(x) for x in r["BYSETPOS"].split(",")]
        out = sorted({out[p - 1] if p > 0 else out[p] for p in pos if p and abs(p) <= len(out)})
    return out


def occurrences(start, r):
    """Every occurrence of a rule from start on, in order, without end (the caller stops)."""
    freq, step = r.get("FREQ", ""), max(1, int(r.get("INTERVAL", "1") or 1))
    plain = [DAYS[d[-2:]] for d in r.get("BYDAY", "").split(",") if d[-2:] in DAYS]
    months = [int(x) for x in r["BYMONTH"].split(",")] if "BYMONTH" in r else None
    if freq == "DAILY":
        cur = start
        while True:
            if (not plain or cur.weekday() in plain) and (not months or cur.month in months):
                yield cur
            cur += dt.timedelta(days=step)
    elif freq == "WEEKLY":
        first = DAYS.get(r.get("WKST", "MO"), 0)
        week = start - dt.timedelta(days=(start.weekday() - first) % 7)
        offsets = sorted((d - first) % 7 for d in (plain or [start.weekday()]))
        while True:
            for o in offsets:
                if week + dt.timedelta(days=o) >= start:
                    yield week + dt.timedelta(days=o)
            week += dt.timedelta(weeks=step)
    elif freq in ("MONTHLY", "YEARLY"):
        ruled = "BYDAY" in r or "BYMONTHDAY" in r
        y, m = start.year, start.month
        while y < 9000:
            for mm in ([m] if freq == "MONTHLY" else months or [start.month]):
                if freq == "MONTHLY" and months and mm not in months:
                    continue
                for d in month_days(y, mm, r) if ruled else [start.day]:
                    try:
                        o = start.replace(year=y, month=mm, day=d)
                    except ValueError:                  # no 31st, no 29 February: that one is skipped
                        continue
                    if o >= start:
                        yield o
            if freq == "MONTHLY":
                y, m = y + (m - 1 + step) // 12, (m - 1 + step) % 12 + 1
            else:
                y += step
    else:
        yield start


def expand(start, rule, until_window, exdates):
    """Occurrences of a repeating event up to until_window."""
    r = dict(p.split("=", 1) for p in rule.split(";") if "=" in p)
    count = int(r["COUNT"]) if "COUNT" in r else None
    limit = until_window
    if "UNTIL" in r:
        u, day = parse_dt(r["UNTIL"], "")
        limit = min(limit, u + dt.timedelta(days=1, seconds=-1) if day else u)
    out = []
    for n, o in enumerate(occurrences(start, r)):
        if o > limit or (count and n >= count) or n > 20000:
            break
        if o not in exdates:
            out.append(o)
    return out


def read(text, calendar, begin, end):
    """The events of one calendar file between two times."""
    found, ev, depth = [], None, 0
    for line in unfold(text):
        if line == "BEGIN:VEVENT":
            ev, depth = {"ex": set()}, 0
        elif ev is None:
            continue
        elif line == "END:VEVENT":
            if "start" in ev:
                found.append(ev)
            ev = None
        elif line.startswith("BEGIN:"):
            depth += 1                                   # an alarm has its own description
        elif line.startswith("END:"):
            depth -= 1
        elif depth == 0 and ":" in line:
            m = re.match(r'((?:[^":]|"[^"]*")*):(.*)$', line)   # a ":" inside a quoted parameter isn't the end
            if not m:
                continue
            name, _, params = m[1].partition(";")
            value, name = m[2], name.upper()
            try:
                if name == "DTSTART":
                    ev["start"] = parse_dt(value, params)
                elif name == "DTEND":
                    ev["end"] = parse_dt(value, params)
                elif name == "DURATION":
                    d = re.fullmatch(r"\+?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", value)
                    if d:
                        w, dd, h, mi, sec = (int(x or 0) for x in d.groups())
                        ev["dur"] = dt.timedelta(weeks=w, days=dd, hours=h, minutes=mi, seconds=sec)
                elif name in ("SUMMARY", "LOCATION", "DESCRIPTION"):
                    ev[name.lower()] = unescape(value)
                elif name == "RRULE":
                    ev["rrule"] = value.upper()
                elif name == "RDATE":
                    ev.setdefault("rdate", []).extend(parse_dt(v, params)[0] for v in value.split(",") if "/" not in v)
                elif name in ("STATUS", "UID"):
                    ev[name.lower()] = value
                elif name == "RECURRENCE-ID":
                    ev["instead"] = parse_dt(value, params)[0]
                elif name in ("X-GOOGLE-CONFERENCE", "URL"):
                    ev["links"] = ev.get("links", "") + " " + value
                elif name == "EXDATE":
                    ev["ex"].update(parse_dt(v, params)[0] for v in value.split(","))
            except ValueError:
                pass
    # one time of a repeating event moved or cancelled: the series leaves that time out
    moved = {}
    for e in found:
        if "instead" in e:
            moved.setdefault(e.get("uid"), set()).add(e["instead"])
    res = []
    for e in found:
        if e.get("status") == "CANCELLED":
            continue
        start, all_day = e["start"]
        dur = e["end"][0] - start if "end" in e else e.get("dur") or (dt.timedelta(days=1) if all_day else dt.timedelta(0))
        occs = [start]
        if "instead" not in e and ("rrule" in e or "rdate" in e):
            skip = e["ex"] | moved.get(e.get("uid"), set())
            occs = expand(start, e["rrule"], end, skip) if "rrule" in e else [start] if start not in skip else []
            occs += [o for o in e.get("rdate", []) if o not in occs and o not in skip]
        call = CALL.search(" ".join(e.get(k, "") for k in ("links", "location", "description")))
        for o in occs:
            if o + dur < begin or o > end:
                continue
            x = {"title": e.get("summary", "(no title)"), "when": int(o.timestamp() * 1000), "end": int((o + dur).timestamp() * 1000),
                 "allDay": all_day, "location": e.get("location", ""), "calendar": calendar}
            if all_day:
                x["until"] = int((o + max(dur, dt.timedelta(days=1)) - dt.timedelta(days=1)).timestamp() * 1000)     # its last day
            if call:
                x["call"] = call[0]
            res.append(x)
    return res


def events(days=30, whole_month=False):
    now = dt.datetime.now()
    begin = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0) if whole_month else now
    res = []
    for cal in load():
        try:
            req = urllib.request.Request(cal["url"].replace("webcal://", "https://"), headers={"User-Agent": "Lumen-Halo/1.0"})
            with urllib.request.urlopen(req, timeout=20) as r:
                text = r.read(8_000_000).decode("utf-8", "replace")
        except Exception as e:
            code = getattr(e, "code", 0)
            why = "this link doesn't work any more" if code in (401, 403, 404, 410) else "not reachable now"
            res.append({"error": "%s: %s" % (cal["name"], why)})
            continue
        if "BEGIN:VCALENDAR" not in text[:4000]:
            res.append({"error": cal["name"] + ": this link is a web page, not a calendar"})
            continue
        res += read(text, cal["name"], begin, now + dt.timedelta(days=days))
    res.sort(key=lambda e: e.get("when", 0))
    return res[:800]


def main():
    a = sys.argv[1:]
    if a and a[0] == "list":
        print(json.dumps([{"name": c["name"], "host": re.sub(r"^\w+://([^/]+).*", r"\1", c["url"])} for c in load()]))
    elif len(a) == 3 and a[0] == "add":
        if not re.match(r"^(https?|webcal)://", a[2]):
            print(json.dumps({"ok": False, "error": "That isn't a calendar link (it should start with https:// or webcal://)."}))
            return
        cals = [c for c in load() if c["name"] != a[1]] + [{"name": a[1], "url": a[2]}]
        save(cals)
        print(json.dumps({"ok": True}))
    elif len(a) == 2 and a[0] == "remove":
        save([c for c in load() if c["name"] != a[1]])
        print(json.dumps({"ok": True}))
    elif a and a[0] == "events":
        print(json.dumps(events(int(a[1]) if len(a) > 1 else 30, "month" in a[2:])))
    elif len(a) == 2 and a[0] == "read":
        with open(a[1], encoding="utf-8", errors="replace") as f:
            now = dt.datetime.now()
            print(json.dumps(read(f.read(8_000_000), "", now, now + dt.timedelta(days=366))[:300]))
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
