#!/bin/sh
# login-admin.sh — installs the login screen, as root (through pkexec: it asks every time).
#
#   login-admin.sh theme <folder>      copy it to /usr/share/sddm/themes/lumen, write
#                                      /etc/sddm.conf.d/90-lumen.conf, and make SDDM the login
#                                      screen from the next start. An /etc/sddm.conf (it would win
#                                      over ours) and the login screen you had are remembered in
#                                      /var/lib/lumen-login
#   login-admin.sh wallpaper <image>   only a picture, for Plasma Login Manager
#   login-admin.sh remove              all of it away again, back to the one you had
# From a console, if the login screen ever fails: Ctrl+Alt+F3, log in,
# sudo …/scripts/login-admin.sh remove, sudo reboot
set -eu
THEME=/usr/share/sddm/themes/lumen
CONF=/etc/sddm.conf.d/90-lumen.conf
KEEP=/var/lib/lumen-login
PICS=/usr/share/wallpapers/Lumen/contents/images
PLASMA=/etc/plasmalogin.conf.d/50-lumen.conf
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
case ${1:-} in theme|wallpaper|remove) ;; *) usage ;; esac
[ "$(id -u)" = 0 ] || { echo "login-admin.sh: must run as root (via pkexec)" >&2; exit 1; }
die() { echo "login-admin.sh: $*" >&2; exit 1; }
plain() { [ -f "$1" ] && [ ! -L "$1" ] || die "not a plain file: $1"; [ "$(stat -c %s -- "$1")" -le 41943040 ] || die "over 40 MB: $1"; }
picture() { plain "$1"; case $(file -b --mime-type -- "$1") in image/jpeg|image/png) ;; *) die "only JPEG or PNG: $1" ;; esac; }
label() { ! command -v restorecon >/dev/null || restorecon -RF "$@" >/dev/null 2>&1 || true; }
current() { basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)" .service; }

case $1 in
theme)
    src=${2:-}; [ -d "$src" ] || usage
    [ -x /usr/bin/sddm ] && command -v sddm-greeter-qt6 >/dev/null || die "SDDM (for Qt 6) isn't installed"
    for f in Main.qml metadata.desktop theme.conf theme.conf.user; do plain "$src/$f"; done
    for f in background.jpg blurred.jpg; do picture "$src/$f"; done
    # beside the old one first, so there is never half a theme
    rm -rf "$THEME.new"; mkdir -p "$THEME.new"
    for f in Main.qml metadata.desktop theme.conf theme.conf.user background.jpg blurred.jpg; do install -m 644 -o root -g root -- "$src/$f" "$THEME.new/$f"; done
    if [ -f "$src/face.jpg" ]; then picture "$src/face.jpg"; install -m 644 -o root -g root -- "$src/face.jpg" "$THEME.new/face.jpg"; fi
    if [ -d "$src/fonts" ]; then
        mkdir -p /usr/share/fonts/lumen-login
        for f in "$src"/fonts/*.ttf "$src"/fonts/*.otf; do [ -e "$f" ] || continue; plain "$f"; install -m 644 -o root -g root -- "$f" /usr/share/fonts/lumen-login/; done
        fc-cache -s /usr/share/fonts/lumen-login >/dev/null 2>&1 || true
    fi
    rm -rf "$THEME"; mv "$THEME.new" "$THEME"
    was=$(current)
    mkdir -p "$KEEP" /etc/sddm.conf.d
    [ -e "$KEEP/was" ] || [ "$was" = display-manager ] || printf '%s\n' "$was" > "$KEEP/was"
    # the switch first: if it fails, no setting has changed
    [ "$was" = sddm ] || err=$(systemctl enable --force sddm.service 2>&1) || die "couldn't make SDDM the login screen; the old one stays: $err"
    [ "$(current)" = sddm ] || die "SDDM isn't the login screen; the old one stays"
    if [ -e /etc/sddm.conf ]; then [ -e "$KEEP/sddm.conf" ] || cp -a /etc/sddm.conf "$KEEP/sddm.conf"; rm -f /etc/sddm.conf; fi
    printf '%s\n' "# Lumen's login screen (scripts/login-admin.sh remove takes it away)" '[Theme]' 'Current=lumen' > "$CONF"
    chmod 644 "$CONF"
    # the first time it should offer you, and Lumen
    who=$(getent passwd "${PKEXEC_UID:-${SUDO_UID:-0}}" | awk -F: '$3 >= 1000 {print $1}')
    if [ -n "$who" ] && [ -f /usr/share/wayland-sessions/lumen.desktop ] && [ -d /var/lib/sddm ] && [ ! -s /var/lib/sddm/state.conf ]; then
        printf '%s\n' '[Last]' 'Session=/usr/share/wayland-sessions/lumen.desktop' "User=$who" > /var/lib/sddm/state.conf
        chown sddm:sddm /var/lib/sddm/state.conf; chmod 644 /var/lib/sddm/state.conf; label /var/lib/sddm
    fi
    label "$THEME" /etc/sddm.conf.d
    echo ok ;;
wallpaper)
    src=${2:-}; [ -n "$src" ] || usage
    picture "$src"
    mkdir -p "$PICS" "$(dirname "$PLASMA")"
    rm -f "$PICS"/login.*
    install -m 644 -o root -g root -- "$src" "$PICS/login.jpg"
    printf '%s\n' "# Lumen: the login screen's wallpaper (scripts/login-admin.sh remove → KDE's default)" \
        "[Greeter][Wallpaper][org.kde.image][General]" "Image=file://$PICS/login.jpg" "PreviewImage=file://$PICS/login.jpg" > "$PLASMA"
    chmod 644 "$PLASMA"
    echo ok ;;
remove)
    if [ -f "$CONF" ]; then
        was=$(cat "$KEEP/was" 2>/dev/null || true)
        if [ -n "$was" ] && [ "$was" != sddm ] && [ -f "/usr/lib/systemd/system/$was.service" ]; then systemctl enable --force "$was.service" >/dev/null 2>&1 || die "couldn't bring $was back; nothing was changed"; fi
        if [ -f "$KEEP/sddm.conf" ] && [ ! -e /etc/sddm.conf ]; then cp -a "$KEEP/sddm.conf" /etc/sddm.conf; fi
        rm -f "$CONF"; rm -rf "$THEME" /usr/share/fonts/lumen-login "$KEEP"
    else
        rm -f "$PLASMA"; rm -rf /usr/share/wallpapers/Lumen
    fi
    echo ok ;;
esac
