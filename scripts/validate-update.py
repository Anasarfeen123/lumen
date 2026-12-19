#!/usr/bin/env python3
"""Check a staged revision without starting the desktop or touching live outputs."""
from pathlib import Path
import shutil
import subprocess
import sys


def validate(root):
    root = Path(root).resolve()
    for required in ("theme/build.py", "shell/shell.qml"):
        if not (root / required).is_file():
            raise ValueError(f"Missing required file: {required}")
    for folder in ("scripts", "theme", "tests"):
        for path in sorted((root / folder).rglob("*.py")):
            compile(path.read_bytes(), str(path), "exec")
    for folder in ("bin", "scripts"):
        for path in sorted((root / folder).rglob("*")):
            if not path.is_file():
                continue
            with path.open("rb") as stream:
                shebang = stream.readline().strip()
            if shebang in (b"#!/bin/sh", b"#!/usr/bin/env sh"):
                subprocess.run(["sh", "-n", str(path)], check=True)
            elif shebang in (b"#!/bin/bash", b"#!/usr/bin/env bash"):
                subprocess.run(["bash", "-n", str(path)], check=True)
    lua = shutil.which("luac") or shutil.which("luac5.4")
    if lua:
        for path in sorted((root / "hypr").glob("*.lua")):
            subprocess.run([lua, "-p", str(path)], check=True)
    else:
        print("Lua syntax check skipped: luac is not installed.")
    for args in (["--check"], []):
        subprocess.run([sys.executable, str(root / "theme/build.py"), *args], check=True)
    print("Python, shell and theme validation passed. Desktop runtime checks require a test session.")


if __name__ == "__main__":
    try:
        validate(sys.argv[1])
    except (OSError, ValueError, SyntaxError, subprocess.CalledProcessError) as error:
        print(f"Update validation failed: {error}", file=sys.stderr)
        sys.exit(1)
