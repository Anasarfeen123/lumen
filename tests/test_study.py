import importlib.util
import os
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


def load():
    spec = importlib.util.spec_from_file_location("study", ROOT / "scripts" / "study.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class StudyTests(unittest.TestCase):
    def setUp(self):
        self.S = load()
        self.dbms = {"code": "BACSE202", "title": "Database Systems", "folder": "/x/BACSE202 - Database Systems (DBMS)"}
        self.moc = {"code": "BACSE201", "title": "Models of Computation", "folder": "/x/BACSE201 - Models of Computation (MOC)"}

    def test_papers_follow_a_renamed_semester(self):
        S = self.S
        with tempfile.TemporaryDirectory() as d:
            S.ACAD = d
            new = os.path.join(d, "Semester 3", "BACSE202 - Database Systems", "Exams & Question Papers")
            os.makedirs(new + "/PYQs")
            for name, text in (("PYQs/CAT 1.pdf", "a"), ("PYQs/FAT 2023.pdf", "b"), ("CAT 2.pdf", "changed")):
                with open(os.path.join(new, name), "w") as f:
                    f.write(text)
            old = d + "/Semester 3 (Current)/BACSE202 - Database Systems/Exams & Question Papers/PYQs/"
            sha = lambda t: __import__("hashlib").sha1(t.encode()).hexdigest()
            ps = [{"code": "BACSE202", "path": old + "CAT 1.pdf", "sha1": sha("a")}, {"code": "BACSE202", "path": old + "FAT year 2023.pdf", "sha1": sha("b")},
                  {"code": "BACSE202", "path": old + "CAT 2.pdf", "sha1": sha("c")}]
            self.assertTrue(S.follow_moved(ps))
            self.assertEqual([os.path.relpath(p["path"], new) for p in ps[:2]], ["PYQs/CAT 1.pdf", "PYQs/FAT 2023.pdf"])
            self.assertTrue(ps[2]["gone"])
            self.assertFalse(S.follow_moved(ps))

    def test_finds_your_class_without_a_slot(self):
        """no slot in the timetable yet: every slot is tried, and your class id decides, not how a name is spelt"""
        S = self.S
        asked = []

        def page(A, base, fd):
            asked.append(fd)
            if "faculty" in fd:
                return {"classOptions": [{"classId": "C%s-%s" % (fd["slotId"], fd["faculty"])}]}
            if "slotId" in fd:
                return {"selectOptions": {"faculty": [{"value": "", "text": "Choose"}, {"value": "11111", "text": "11111 - Dr. Ada Byron - SCOPE"},
                                                      {"value": "22222", "text": "22222 - SOMEONE ELSE - SCOPE"}]}}
            if "courseCode" in fd:
                return {"selectOptions": {"slotId": [{"value": "", "text": "Choose"}, {"value": "1", "text": "A1+TA1"}, {"value": "2", "text": "B1+TB1"}]}}
            return {"selectOptions": {"courseCode": [{"value": "x", "text": "BACSE203 - Computer Networks - ETH"}, {"value": "y", "text": "BACSE205 - AI - ETH"}]}}
        S.course_page = page
        c = {"code": "BACSE203", "ids": ["C2-11111"], "faculty": "ADDA BYRON", "slots": ["NILL"]}
        self.assertEqual(S.find_classes(None, {}, "S", c), {"C2-11111": {"course": "x", "slot": "2", "faculty": "11111", "lab": False}})
        self.assertFalse(any(fd.get("faculty") == "22222" or fd.get("courseCode") == "y" for fd in asked))

    def test_plan_rows_and_files(self):
        S, k = self.S, {"lab": False}
        page = {"materials": {"rows": [{"date": "05-01-2027", "slot": "MON / B1", "topic": " Layers  and\nprotocols ",
                                        "materials": [{"label": "Reference", "materialId": "M9", "materialDate": "x", "classId": "C1", "semSubId": "S"}]},
                                       {"date": "", "topic": "nothing", "materials": []}]}}
        rows, files = S.plan_rows("C1", k, page)
        self.assertEqual([(r["date"], r["slot"], r["topic"]) for r in rows], [("2027-01-05", "B1", "Layers and protocols")])
        self.assertEqual([(f["id"], f["topic"]) for f in files], [("C1:x:M9", "Layers and protocols")])
        old = {"tables": [{"headers": ["Date", "Topic"], "rows": [{"Date": "05-01-2027", "Topic": "Layers"}]}]}
        self.assertEqual(len(S.plan_rows("C1", k, old)[0]), 1)

    def test_teacher_files_are_what_they_are(self):
        S = self.S
        self.assertEqual(S.material_ext(b"%PDF-1.7", "x.exe"), ".pdf")
        self.assertIsNone(S.material_ext(b"<html>login</html>", "notes.pdf"))
        m = {"id": "9", "date": "2027-01-05", "topic": "../a/b", "kind": "theory", "label": "Reference Material II"}
        with tempfile.TemporaryDirectory() as d:
            p = S.material_path({"folder": d}, m, ".pdf")
            self.assertEqual(os.path.dirname(os.path.realpath(p)), os.path.join(os.path.realpath(d), "Lecture Slides & Notes", "From your teacher"))
            self.assertTrue(p.endswith(" II.pdf"))

    def test_syllabus_topics(self):
        got = self.S.parse_syllabus("Module:1   Networking   8 hours\nLayering and Protocols - OSI Model, TCP/IP model; Metrics\n(Delay, Loss).\n"
                                    "Module:2   Links   9 hours\nError Detection: Hamming Code\nTotal Lecture hours: 45\nReference Books - A Book\n")
        self.assertEqual([(t["module"], t["topic"]) for t in got], [(1, "Layering and Protocols"), (1, "OSI Model"), (1, "TCP/IP model"),
                                                                    (1, "Metrics (Delay, Loss)"), (2, "Error Detection"), (2, "Hamming Code")])

    def test_exam_pack(self):
        S = self.S
        with tempfile.TemporaryDirectory() as d:
            self.assertIsNone(S.exam_pack({"folder": d}))
            os.makedirs(d + "/Revision")
            with open(d + "/Revision/topics.json", "w") as f:
                f.write('{"papers": {"FAT": 2, "CAT-1": 1}, "topics": [{"topic": "ARQ", "fat": 1}, {"topic": "DNS", "fat": 2}], "new": ["RPC"]}')
            S.course_of = lambda code: {"code": code, "folder": d}
            r = S.capture(S.cmd_topics, "X")
        self.assertEqual((r["source"], [t["topic"] for t in r["topics"]], r["of"]["FAT"], r["new"]), ("pack", ["DNS", "ARQ"], 2, [{"topic": "RPC"}]))

    def test_card_question(self):
        self.assertEqual(self.S.card_question("Why GBN can't use 2ᵐ"), "Why GBN can't use 2ᵐ?")
        self.assertEqual(self.S.card_question("Shannon"), "What is Shannon?")
        text = "- **Shannon:** capacity = B log2(1 + SNR)\n"
        self.assertEqual(len(self.S.parse_cards(text, "a.md")), 1)
        self.assertEqual(self.S.parse_cards("<!-- no flashcards -->\n" + text, "a.md"), [])

    def test_attendance_plan(self):
        S = self.S
        days = ["2027-01-%02d" % d for d in range(4, 24)]
        p = S.plan_attendance({"attended": 2, "total": 5}, [(d, 1) for d in days], 75)
        self.assertEqual((p["back"], p["canMiss"], p["left"], p["below"]), ("2027-01-10", 3, 20, True))      # 9/12; 22 - 0.75 * 25 = 3.25
        lab = S.plan_attendance({"attended": 0, "total": 2}, [(d, 2) for d in days[:10]], 75)
        self.assertEqual((lab["canMiss"], lab["left"], lab["back"]), (1, 10, "2027-01-06"))                  # 20 - 0.75 * 22 = 3.5 → one lab
        gone = S.plan_attendance({"attended": 0, "total": 9}, [(days[0], 1)], 75)
        self.assertEqual((gone["canMiss"], gone["needAll"], gone["back"]), (-1, True, None))
        fine = S.plan_attendance({"attended": 9, "total": 10}, [(days[0], 1)], 75)
        self.assertEqual((fine["below"], fine["back"], fine["canMiss"]), (False, None, 1))

    def test_upcoming_follows_the_calendar(self):
        S = self.S
        import datetime as dt
        snap = {"week": {"MON": [{"id": "M", "start": 480, "end": 580, "kind": "lab"}], "SAT": []},
                "days": [{"date": "2027-01-04", "kind": "instructional"}, {"date": "2027-01-09", "kind": "instructional", "order": "MON"},
                         {"date": "2027-01-11", "kind": "holiday"}, {"date": "2026-12-07", "kind": "instructional"}]}
        got = S.upcoming_classes(snap, dt.date(2027, 1, 1))
        self.assertEqual([d for d, _ in got], ["2027-01-04", "2027-01-09"])
        self.assertEqual(S.class_units(got[0][1]), 2)

    def test_exam_type(self):
        S = self.S
        self.assertEqual(S.exam_type("CAT1"), "CAT 1")
        self.assertEqual(S.exam_type("CAT - II"), "CAT 2")
        self.assertEqual(S.exam_type("fat"), "FAT")

    def test_paper_fields(self):
        ex, yr, slot = self.S.paper_fields("Past Papers/CAT 1/BCSE302L - Database Systems - CAT-1 - Slot B2 - 2025 - Question Paper.pdf")
        self.assertEqual((ex, yr, slot), ("CAT 1", "2025", "B2"))
        self.assertEqual(self.S.paper_fields("dbms/FAT/2024 paper.pdf")[0], "FAT")

    def test_matching_by_title_and_alias(self):
        S = self.S
        self.assertTrue(S.paper_matches(self.moc, {"courseCode": "BCSE304L", "courseTitle": "Theory of Computation"}))
        self.assertTrue(S.paper_matches(self.dbms, {"courseCode": "BCSE302L", "courseTitle": "Database Systems"}))
        aiml = {"code": "BACSE205", "title": "Fundamentals of Artificial Intelligence and Machine Learning", "folder": "/x/BACSE205 - AIML"}
        self.assertTrue(S.paper_matches(aiml, {"courseCode": "BCSE209L", "courseTitle": "Machine Learning"}))
        self.assertFalse(S.paper_matches(aiml, {"courseCode": "BCSE418L", "courseTitle": "Explainable Artificial Intelligence"}))
        self.assertFalse(S.paper_matches(self.dbms, {"courseCode": "BCSE303L", "courseTitle": "Operating Systems"}))

    def test_folder_matching(self):
        S = self.S
        self.assertTrue(S.folder_matches(self.dbms, "all papers/DBMS ( Database management systems)/CAT1/a.pdf"))
        self.assertTrue(S.folder_matches(self.moc, "toc/TOC FAT.pdf"))
        self.assertFalse(S.folder_matches(self.dbms, "[PMCA503L] Database Systems/24FALL/a.pdf"))   # MCA: another syllabus
        self.assertFalse(S.folder_matches(self.moc, "micro/x.pdf"))

    def test_cards(self):
        cards = self.S.parse_cards("## CYK Algorithm\n- **Input:** a string w\n- **Candidate Key:** a minimal superkey\n", "c.md")
        qs = [c["q"] for c in cards]
        self.assertIn("CYK Algorithm — Input?", qs)
        self.assertIn("What is Candidate Key?", qs)

    def test_review_schedule(self):
        with tempfile.TemporaryDirectory() as d:
            self.S.STATE = d
            self.S.out = lambda o: None
            self.S.cmd_review("X", "card", 2)
            p1 = self.S.progress()["cards"]["card"]
            self.assertEqual(p1["interval"], 1)
            self.S.cmd_review("X", "card", 0)
            self.assertEqual(self.S.progress()["cards"]["card"]["reps"], 0)

    def test_safe_names(self):
        self.assertEqual(self.S.safe_name("CAT 1 2025 Slot B2"), "CAT 1 2025 Slot B2")
        self.assertNotIn("/", self.S.safe_name("../../etc/passwd"))

    def run_cmd(self, f, *a):
        import contextlib, io, json
        b = io.StringIO()
        with contextlib.redirect_stdout(b):
            f(*a)
        return json.loads(b.getvalue())

    def test_ask_finds_the_page(self):
        S = self.S
        with tempfile.TemporaryDirectory() as d:
            S.ACAD, S.CACHE, S.LSTATE, S.STATE = d + "/A", d + "/c", d + "/s", d + "/s/study"
            net = S.ACAD + "/Semester 4 (Current)/BACSE203 - Computer Networks/Revision & Cheat Sheets"
            old = S.ACAD + "/Semester 3/BACSE106 - Operating Systems (OS)/Lecture Slides & Notes"
            os.makedirs(net); os.makedirs(old)
            pathlib.Path(net, "CN.md").write_text("# CN\n\n## Slow start\n\n" + "The congestion window doubles every round trip until it reaches the threshold. " * 3
                                                  + "\n\n## Routing\n\n" + "Dijkstra finds the cheapest path from one router to all the others. " * 4)
            pathlib.Path(old, "deadlock.txt").write_text("A deadlock needs mutual exclusion, hold and wait, no preemption and circular wait.")
            self.assertEqual(self.run_cmd(S.cmd_index)["updated"], 2)
            self.assertEqual(self.run_cmd(S.cmd_index)["updated"], 0)
            r = self.run_cmd(S.cmd_ask, "how does slow start work in cn?")
            self.assertEqual(r["sources"][0]["title"], "CN: Slow start")
            self.assertTrue(r["sources"][0]["url"].startswith("https://notes.lumen/Semester%204"))
            self.assertIn("circular wait", self.run_cmd(S.cmd_ask, "what is a deadlock in os")["sources"][0]["text"])
            self.assertIn("error", self.run_cmd(S.cmd_ask, "who won the cricket world cup"))
            self.assertEqual([x["name"] for x in self.run_cmd(S.cmd_search, "circular wait")["results"]], ["deadlock.txt"])
            os.remove(old + "/deadlock.txt")
            self.run_cmd(S.cmd_index)
            self.assertIn("error", self.run_cmd(S.cmd_ask, "what is a deadlock"))

    def test_mock_paper(self):
        import random
        S = self.S
        bank = [{"id": "q%d" % i, "module": i % 5 + 1, "topic": "T%d" % (i // 2 if i > 15 else i), "marks": 10, "q": "?", "a": "!"} for i in range(20)]
        for seed in range(30):
            p = S.pick_questions(bank, "FAT", {}, {}, random.Random(seed))
            self.assertEqual(sum(q["marks"] for q in p), 100)
            self.assertEqual({q["module"] for q in p}, {1, 2, 3, 4, 5})
            self.assertEqual(len({q["topic"] for q in p}), 10)
            self.assertTrue(all(q["module"] in (1, 2) for q in S.pick_questions(bank, "CAT 1", {}, {}, random.Random(seed))))
        # what you just had comes back less
        had = {"q%d" % i: 3 for i in range(8)}
        n = sum(q["id"] in had for seed in range(200) for q in S.pick_questions(bank, "FAT", had, {}, random.Random(seed)))
        self.assertLess(n / 200, 3)


if __name__ == "__main__":
    unittest.main()
