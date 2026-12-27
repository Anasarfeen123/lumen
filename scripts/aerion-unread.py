#!/usr/bin/env python3
"""How many mails wait in Aerion's inboxes: the number Aerion keeps beside each folder.

Opens its database read-only and asks for that number alone; no mail is read.
Prints JSON: {"unread": n}, or {} when there's nothing to ask.
"""
import json
import sqlite3
import sys
from pathlib import Path

DB = Path.home() / ".var/app/io.github.hkdb.Aerion/data/aerion/aerion.db"


def unread(db=DB):
    if not Path(db).is_file():
        return {}
    try:
        con = sqlite3.connect(f"{Path(db).absolute().as_uri()}?mode=ro", uri=True, timeout=2)
        try:
            n = con.execute("select sum(f.unread_count) from folders f join accounts a on a.id = f.account_id"
                            " where f.folder_type = 'inbox' and a.enabled = 1").fetchone()[0]
        finally:
            con.close()
    except sqlite3.Error:
        return {}
    return {} if n is None else {"unread": int(n)}


if __name__ == "__main__":
    print(json.dumps(unread(*sys.argv[1:2])))
