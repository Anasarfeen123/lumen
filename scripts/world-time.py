#!/usr/bin/env python3
"""world-time.py <place> — the time there now, as JSON (launcher: "time in tokyo").

Cities come from the system's time zones, countries from zone.tab + iso3166.tab.
Nothing is looked up online.  → [{"place", "time" (ISO, local there), "zone", "hours" (from here)}]
"""
import json, sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo, available_timezones

ZI = Path("/usr/share/zoneinfo")
# places people type that aren't a zone's own name
ALSO = {"san francisco": "America/Los_Angeles", "seattle": "America/Los_Angeles", "california": "America/Los_Angeles", "boston": "America/New_York",
        "washington": "America/New_York", "miami": "America/New_York", "texas": "America/Chicago", "delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata",
        "chennai": "Asia/Kolkata", "bangalore": "Asia/Kolkata", "beijing": "Asia/Shanghai", "osaka": "Asia/Tokyo", "munich": "Europe/Berlin",
        "frankfurt": "Europe/Berlin", "milan": "Europe/Rome", "barcelona": "Europe/Madrid", "geneva": "Europe/Zurich", "abu dhabi": "Asia/Dubai",
        "uk": "Europe/London", "england": "Europe/London", "usa": "America/New_York", "us": "America/New_York", "uae": "Asia/Dubai", "australia": "Australia/Sydney", "canada": "America/Toronto",
        "brazil": "America/Sao_Paulo", "russia": "Europe/Moscow", "utc": "UTC", "gmt": "UTC"}


def rows(name):
    try:
        return [l.split("\t") for l in (ZI / name).read_text().splitlines() if l and not l.startswith("#")]
    except OSError:
        return []


def find(q):
    """[(place, zone)], best first, one per zone"""
    q = " ".join(q.lower().split())
    if len(q) < 2:
        return []
    hits = [(0, q.upper() if len(q) <= 3 else q.title(), ALSO[q])] if q in ALSO else []
    for z in available_timezones():
        city = z.split("/")[-1].replace("_", " ")
        if "/" in z and not z.startswith(("Etc/", "posix/", "right/")) and city.lower().startswith(q):
            hits.append((0 if city.lower() == q else 2, city, z))
    zones = {}
    for r in rows("zone.tab"):
        zones.setdefault(r[0], []).append(r[2])
    for code, country in (r[:2] for r in rows("iso3166.tab")):
        if len(q) >= 4 and country.lower().startswith(q):
            hits += [(1 if country.lower() == q else 3, country if len(zones.get(code, [])) == 1 else f"{country}, {z.split('/')[-1].replace('_', ' ')}", z) for z in zones.get(code, [])[:3]]
    if any(h[0] == 0 for h in hits):          # the place itself, not everything that starts like it
        hits = [h for h in hits if h[0] == 0]
    seen, out = set(), []
    for _, place, z in sorted(hits):
        if z not in seen:
            seen.add(z); out.append((place, z))
    return out[:4]


def main():
    here = datetime.now().astimezone()
    out = []
    for place, z in find(" ".join(sys.argv[1:])):
        there = here.astimezone(ZoneInfo(z))
        out.append({"place": place, "zone": z, "time": there.strftime("%Y-%m-%dT%H:%M:%S"),
                    "hours": (there.utcoffset() - here.utcoffset()).total_seconds() / 3600})
    print(json.dumps(out))


if __name__ == "__main__":
    main()
