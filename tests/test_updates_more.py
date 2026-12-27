"""scripts/updates-more.py: tools outside the system's packages, each asked and updated by its own updater."""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("updates_more", ROOT / "scripts/updates-more.py")
um = importlib.util.module_from_spec(spec)
spec.loader.exec_module(um)


class UpdatesMore(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.dir = Path(t.name)

    def test_versions_compare_as_numbers(self):
        self.assertTrue(um.newer("0.10.0", "0.9.9"))
        self.assertFalse(um.newer("1.2.0", "1.2.0"))
        self.assertFalse(um.newer("1.1", "1.2"))
        self.assertFalse(um.newer("", "1.2"))

    def test_one_source_failing_leaves_the_others(self):
        def broken():
            raise OSError("offline")
        with mock.patch.object(um, "SOURCES", [broken, lambda: um.item("codex", "Codex", "1.0", "1.1")]), mock.patch("sys.stderr", io.StringIO()):
            self.assertEqual([i["id"] for i in um.check()], ["codex"])

    def test_npm_reads_what_is_behind(self):
        out = json.dumps({"pnpm": {"current": "12.1.0", "latest": "12.2.0"}, "@openai/codex": {"current": "1", "latest": "2"}})
        with mock.patch.object(um.shutil, "which", return_value="/bin/npm"), \
             mock.patch.object(um, "run", side_effect=lambda *c, **k: str(self.dir) if "prefix" in c else "npm warn\n" + out):
            self.assertEqual([i["id"] for i in um.npm()], ["npm:pnpm"])         # Codex has its own updater

    def test_what_needs_root_is_only_shown(self):
        found = [dict(id="ollama", name="Ollama", to="2", how="sh", **{"from": "1"}), dict(id="codex", name="Codex", to="2", how="", **{"from": "1"})]
        ran = []
        with mock.patch.object(um, "check", return_value=found), mock.patch("builtins.print"), \
             mock.patch.object(um.subprocess, "run", side_effect=lambda c, **k: ran.append(c) or mock.Mock(returncode=0)):
            self.assertEqual(um.install([]), 0)
        self.assertEqual(ran, [["codex", "update"]])

    def test_a_failure_is_named_and_the_rest_go_on(self):
        found = [dict(id="codex", name="Codex", to="2", how="", **{"from": "1"}), dict(id="uv:x", name="x", to="2", how="", **{"from": "1"})]
        said = []
        with mock.patch.object(um, "check", return_value=found), mock.patch("builtins.print", side_effect=lambda *a, **k: said.append(a[0])), \
             mock.patch.object(um.subprocess, "run", side_effect=lambda c, **k: mock.Mock(returncode=1 if c[0] == "codex" else 0)):
            self.assertEqual(um.install([]), 1)
        self.assertEqual(said, ["Codex 2", "x 2", "Not updated: Codex"])

    def aeri(self, digest=None):
        ups = self.dir / "ytm-rs/updates"
        inside = ups / "ytm-rs-9.9.9/aeri-9.9.9-linux-x86_64"
        inside.mkdir(parents=True)
        (inside / "ytm-rs").write_text("new")
        (inside / "install.sh").write_text(f'touch "{self.dir}/ran"\n')
        tar = ups / "ytm-rs-9.9.9-linux-x86_64.tar.gz"
        with tarfile.open(tar, "w:gz") as f:
            f.add(inside, inside.name)
        have = self.dir / "have"
        have.mkdir()
        (have / "ytm-rs").write_text("old")
        digest = digest or "sha256:" + hashlib.sha256(tar.read_bytes()).hexdigest()
        return mock.patch.multiple(um, DATA=self.dir, AERI=have, web=lambda url: json.dumps({"assets": [{"digest": digest}]}))

    def test_aeris_own_download_is_put_in_place(self):
        with self.aeri():
            self.assertEqual(um.aeri()[0]["to"], "9.9.9")
            self.assertTrue(um.put_aeri())
        self.assertTrue((self.dir / "ran").exists())

    def test_a_download_github_does_not_know_is_left_alone(self):
        with self.aeri("sha256:0"), mock.patch("builtins.print"):
            self.assertFalse(um.put_aeri())
        self.assertFalse((self.dir / "ran").exists())


if __name__ == "__main__":
    unittest.main()
