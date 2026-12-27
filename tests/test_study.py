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


if __name__ == "__main__":
    unittest.main()
