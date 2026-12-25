#!/bin/sh
# Runs a program in a new kitty split or tab, with the PATH your shell has. When it ends you're in a
# shell there, so the last screen isn't lost and the split stays useful.
command -v "$1" >/dev/null 2>&1 || { PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"; export PATH; }
if command -v "$1" >/dev/null 2>&1; then "$@"; else printf '%s is not installed.\n' "$1"; fi
exec "${SHELL:-/bin/bash}"
