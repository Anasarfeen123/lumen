#!/bin/sh
# share-picker.sh — what an app gets when it asks to see your screen: Lumen's picker.
#   on     this login only: Hyprland's portal finds share/portal/hyprland-share-picker first
#   off    the portal's own again (lumen-session does this at logout)
# Like picker-look.sh it's a file in $XDG_RUNTIME_DIR: nothing in your home changes.
set -u
LUMEN_ROOT=${LUMEN_ROOT:-$HOME/.config/lumen}
unit=xdg-desktop-portal-hyprland.service
[ -n "${XDG_RUNTIME_DIR:-}" ] || exit 0
drop=$XDG_RUNTIME_DIR/systemd/user/$unit.d/lumen.conf
dir=$(readlink -f "$LUMEN_ROOT")/share/portal
case ${1:-} in
on)
    [ -x "$dir/hyprland-share-picker" ] || exit 0
    mkdir -p "${drop%/*}"
    printf '[Service]\nEnvironment="PATH=%s:%s"\n' "$dir" "$PATH" > "$drop"
    systemctl --user daemon-reload ;;           # the portal starts by itself when an app asks
off)
    [ -e "$drop" ] || exit 0
    rm -f "$drop"; rmdir "${drop%/*}" 2>/dev/null || true
    systemctl --user daemon-reload; systemctl --user stop "$unit" 2>/dev/null || true ;;
*) sed -n '2,5p' "$0" >&2; exit 2 ;;
esac
