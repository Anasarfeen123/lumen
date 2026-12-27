"""scripts/aerion-unread.py: only the inboxes' own counts, and nothing at all when it can't."""
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest

RUN = [sys.executable, str(Path(__file__).resolve().parents[1] / "scripts/aerion-unread.py")]


class AerionUnread(unittest.TestCase):
    def ask(self, db):
        return json.loads(subprocess.run(RUN + [str(db)], capture_output=True, text=True, check=True).stdout)

    def test_inboxes_of_accounts_in_use(self):
        with tempfile.TemporaryDirectory() as t:
            db = Path(t, "a b.db")
            con = sqlite3.connect(db)
            con.executescript("""create table accounts(id, enabled); create table folders(account_id, folder_type, unread_count);
                insert into accounts values('a', 1), ('b', 1), ('off', 0);
                insert into folders values('a', 'inbox', 3), ('b', 'inbox', 4), ('a', 'spam', 50), ('off', 'inbox', 9);""")
            con.commit(); con.close()
            self.assertEqual(self.ask(db), {"unread": 7})

    def test_nothing_there_or_another_shape(self):
        with tempfile.TemporaryDirectory() as t:
            self.assertEqual(self.ask(Path(t, "none.db")), {})
            sqlite3.connect(Path(t, "x.db")).close()
            self.assertEqual(self.ask(Path(t, "x.db")), {})


if __name__ == "__main__":
    unittest.main()
