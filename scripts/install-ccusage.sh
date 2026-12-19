#!/usr/bin/env bash
set -euo pipefail
# Explicit install only. The monitor never downloads packages or pricing.
ccusage_prefix="${XDG_DATA_HOME:-$HOME/.local/share}/lumen/ccusage"
npm install --prefix "$ccusage_prefix" --ignore-scripts --no-audit --no-fund ccusage@20.0.47
