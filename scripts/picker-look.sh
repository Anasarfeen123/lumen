#!/bin/sh
# picker-look.sh — the window apps open to choose files to upload or save
# (KDE's file picker) in Lumen's colours.
#   on        this login only: point the picker at generated/picker for its settings
#   off       give it back (lumen-session does this at logout)
#   refresh   colours changed: the next picker has them (never closes an open one)
# The picker is a system service that reads kdeglobals and nothing else, so it gets
# a settings folder of its own (written by theme/build.py). It's switched on by a
# file in $XDG_RUNTIME_DIR, which is gone after a restart: Plasma never sees it.
set -u
LUMEN_ROOT=${LUMEN_ROOT:-$HOME/.config/lumen}
unit=plasma-xdg-desktop-portal-kde.service
[ -n "${XDG_RUNTIME_DIR:-}" ] || exit 0
drop=$XDG_RUNTIME_DIR/systemd/user/$unit.d/lumen.conf
dir=$(readlink -f "$LUMEN_ROOT")/generated/picker

again() {      # it starts by itself the next time an app asks
    if command -v hyprctl >/dev/null && hyprctl clients -j 2>/dev/null | grep -q 'impl\.portal\.desktop\.kde'; then return; fi
    systemctl --user stop "$unit" 2>/dev/null || true
}
case ${1:-} in
on)
    [ -f "$dir/kdeglobals" ] || exit 0
    # your folder names (Documents, Pictures…) stay the same in there
    ln -sfn "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" "$dir/user-dirs.dirs"
    mkdir -p "${drop%/*}"
    printf '[Service]\nEnvironment="XDG_CONFIG_HOME=%s"\n' "$dir" > "$drop"
    systemctl --user daemon-reload && again ;;
off)
    [ -e "$drop" ] || exit 0
    rm -f "$drop"; rmdir "${drop%/*}" 2>/dev/null || true
    systemctl --user daemon-reload; systemctl --user stop "$unit" 2>/dev/null || true ;;
refresh) if [ -e "$drop" ]; then again; fi ;;
*) sed -n '2,10p' "$0" >&2; exit 2 ;;
esac
