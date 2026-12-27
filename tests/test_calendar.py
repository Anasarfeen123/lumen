"""Calendars by link: repeats, one moved time, Outlook's zones, calls. And what you type into the planner."""
import datetime as dt
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("ics", ROOT / "scripts/halo-ics.py")
I = importlib.util.module_from_spec(spec)
spec.loader.exec_module(I)


def ics(*events):
    return "BEGIN:VCALENDAR\r\n" + "".join("BEGIN:VEVENT\r\n" + e.strip().replace("\n", "\r\n") + "\r\nEND:VEVENT\r\n" for e in events) + "END:VCALENDAR\r\n"


class Calendar(unittest.TestCase):
    def setUp(self):
        old = os.environ.get("TZ")
        os.environ["TZ"] = "Asia/Kolkata"
        time.tzset()
        self.addCleanup(lambda: (os.environ.pop("TZ") if old is None else os.environ.update(TZ=old), time.tzset()))

    def days(self, *events, begin=dt.datetime(2027, 1, 1), end=dt.datetime(2027, 6, 30)):
        return [(dt.datetime.fromtimestamp(e["when"] / 1000).strftime("%m-%d %H:%M"), e["title"]) for e in sorted(I.read(ics(*events), "c", begin, end), key=lambda e: e["when"])]

    def test_months(self):
        self.assertEqual([d for d, _ in self.days("SUMMARY:x\nDTSTART:20270112T100000\nRRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=3")], ["01-12 10:00", "02-09 10:00", "03-09 10:00"])
        self.assertEqual([d for d, _ in self.days("SUMMARY:x\nDTSTART:20270131T100000\nRRULE:FREQ=MONTHLY")], ["01-31 10:00", "03-31 10:00", "05-31 10:00"])
        self.assertEqual([d for d, _ in self.days("SUMMARY:x\nDTSTART:20270129T100000\nRRULE:FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20270401")], ["01-29 10:00", "02-26 10:00", "03-26 10:00"])

    def test_one_time_moved_and_one_cancelled(self):
        base = "UID:a\nSUMMARY:Weekly\nDTSTART:20270104T090000\nRRULE:FREQ=WEEKLY;COUNT=4"
        moved = "UID:a\nSUMMARY:Weekly, later\nRECURRENCE-ID:20270111T090000\nDTSTART:20270112T150000"
        gone = "UID:a\nSUMMARY:Weekly\nSTATUS:CANCELLED\nRECURRENCE-ID:20270118T090000\nDTSTART:20270118T090000"
        self.assertEqual(self.days(base, moved, gone), [("01-04 09:00", "Weekly"), ("01-12 15:00", "Weekly, later"), ("01-25 09:00", "Weekly")])

    def test_zones_and_text(self):
        self.assertEqual(self.days("SUMMARY:a\\, b\\\\n\nDTSTART;TZID=\"W. Europe Standard Time\":20270105T100000"), [("01-05 14:30", "a, b\\n")])
        e = I.read(ics("SUMMARY:Call\nDTSTART:20270105T043000Z\nDURATION:PT45M\nDESCRIPTION:Join https://meet.google.com/abc-defg-hij\\nThanks"), "c", dt.datetime(2027, 1, 1), dt.datetime(2027, 2, 1))[0]
        self.assertEqual((e["call"], e["end"] - e["when"]), ("https://meet.google.com/abc-defg-hij", 45 * 60000))
        e = I.read(ics("SUMMARY:Trip\nDTSTART;VALUE=DATE:20270105\nDTEND;VALUE=DATE:20270108"), "c", dt.datetime(2027, 1, 1), dt.datetime(2027, 2, 1))[0]
        self.assertEqual(dt.datetime.fromtimestamp(e["until"] / 1000).day, 7)


@unittest.skipUnless(shutil.which("node"), "needs node")
class Typed(unittest.TestCase):
    def ask(self, expr):
        src = (ROOT / "shell/services/plan.js").read_text().replace(".pragma library", "")
        out = subprocess.run(["node", "-e", src + "\nconst now = new Date(2027, 0, 6, 10, 0);\nconst t = ms => { const d = new Date(ms); return `${d.getMonth() + 1}-${d.getDate()} ${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; };\nconsole.log(JSON.stringify(" + expr + "))"],
                             capture_output=True, text=True, check=True, env={**os.environ, "TZ": "Asia/Kolkata"}).stdout
        return json.loads(out)

    def test_what_you_type(self):
        for text, want in {
            "tomorrow 9:30 Standup": ["1-7 9:30", None, "Standup", "", "", False],
            "fri 6-7:30pm Gym @ Hall 2": ["1-8 18:00", "1-8 19:30", "Gym", "Hall 2", "", False],
            "fri 18:00-19:30 Gym every week": ["1-8 18:00", "1-8 19:30", "Gym", "", "week", False],
            "every monday 9am Lab for 2h": ["1-11 9:00", "1-11 11:00", "Lab", "", "week", False],
            "Mum's birthday 14/3 every year": ["3-14 0:00", None, "Mum's birthday", "", "year", True],
            "9:30 Late": ["1-7 9:30", None, "Late", "", "", False],
            "2 books to return": ["1-6 0:00", None, "2 books to return", "", "", True],
            "Dentist fri 4pm": ["1-8 16:00", None, "Dentist", "", "", False],
        }.items():
            got = self.ask(f"(e => [t(e.when), e.end ? t(e.end) : null, e.title, e.place, e.repeat, e.allDay])(parse({json.dumps(text)}, now))")
            self.assertEqual(got, want, text)

    def test_repeats(self):
        self.assertEqual(self.ask("t(next({when: +new Date(2027,0,4,9), repeat:'week'}, +now))"), "1-11 9:00")
        self.assertEqual(self.ask("t(next({when: +new Date(2027,0,31,9), repeat:'month'}, +new Date(2027,1,1)))"), "3-31 9:00")
        self.assertEqual(self.ask("t(next({when: +new Date(2027,0,1,9), repeat:'weekday'}, +new Date(2027,0,9)))"), "1-11 9:00")
        self.assertEqual(self.ask("[4,5,11].map(d => on([{when:+new Date(2027,0,4,9),repeat:'week'},{when:+new Date(2027,0,5),until:+new Date(2027,0,6),allDay:true}], new Date(2027,0,d)).length)"), [1, 1, 1])

    def test_free_time(self):
        # now is Wednesday 6 January, 10:00
        for text, want in {
            "find a free hour tomorrow": [60, "1-7 0:00", 8, 21, False],
            "find 2 free hours on friday afternoon": [120, "1-8 0:00", 12, 17, False],
            "find a free half hour this evening": [30, "1-6 0:00", 17, 22, False],
            "find a free slot tomorrow after 5pm": [60, "1-7 0:00", 17, 21, False],
            "find free time between 2 and 6 pm tomorrow": [60, "1-7 0:00", 14, 18, False],
            "schedule gym for 45 min when i'm free": [45, "1-6 0:00", 8, 21, True],
            "add gym tomorrow": None,
        }.items():
            got = self.ask(f"(w => w && [w.need / 60000, t(w.day), w.from, w.to, w.any])(asksFree({json.dumps(text)}, now))")
            self.assertEqual(got, want, text)
        at = "[[9,10],[10.5,12],[11,13]].map(([a,b]) => ({ when: +new Date(2027,0,7,0,a*60), end: +new Date(2027,0,7,0,b*60) }))"
        self.assertEqual(self.ask(f"free({at}, +new Date(2027,0,7,8), +new Date(2027,0,7,15), 3600000).map(g => g.map(t))"), [["1-7 8:00", "1-7 9:00"], ["1-7 13:00", "1-7 15:00"]])
        self.assertEqual(self.ask(f"free({at}, +new Date(2027,0,7,9), +new Date(2027,0,7,13), 3600000)"), [])

    def test_cut_only_where_something_starts(self):
        self.assertEqual(self.ask("cut('add event fri 7pm dinner with Sam and Rin, and remind me an hour before then open spotify')"),
                         ["add event fri 7pm dinner with Sam and Rin", "remind me an hour before", "open spotify"])
        self.assertEqual(self.ask("cut('add milk and eggs to my to-dos')"), ["add milk and eggs to my to-dos"])


if __name__ == "__main__":
    unittest.main()
