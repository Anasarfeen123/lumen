#!/bin/sh
# files-menu.sh — what Dolphin's right-click → Lumen does with the files you chose.
#   files-menu.sh halo|whatsapp|shelf|wallpaper|text|work FILE…
# Nothing is sent by itself: WhatsApp opens Lumen's chat picker, and you press send.
set -u
LUMEN_ROOT=${LUMEN_ROOT:-$HOME/.config/lumen}
ipc=$LUMEN_ROOT/bin/lumen-shell-ipc
what=${1:-}; [ $# -gt 1 ] || { echo "usage: files-menu.sh halo|whatsapp|shelf|wallpaper|text|work FILE…" >&2; exit 2; }
shift
list=$(for f; do realpath -- "$f"; done)
case $what in
    halo)      exec "$ipc" ai files "$list" ;;
    whatsapp)  exec "$ipc" inbox shareFile "$list" ;;
    shelf)     exec "$ipc" dropzone shelve "$list" ;;
    wallpaper) exec "$LUMEN_ROOT/scripts/wallpaper.sh" set "$(realpath -- "$1")" ;;
    text)      exec "$LUMEN_ROOT/scripts/screen-text.sh" --image "$(realpath -- "$1")" ;;
    work)      exec "$LUMEN_ROOT/scripts/work.sh" open "$(realpath -- "$1")" ;;
    *) echo "files-menu.sh: unknown '$what'" >&2; exit 2 ;;
esac
