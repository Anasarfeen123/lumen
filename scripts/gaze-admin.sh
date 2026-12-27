#!/bin/sh
# gaze-admin.sh — the ONLY things Lumen Settings changes as root, each behind
# your admin password (Settings runs it through pkexec; polkit asks every time).
#
#   gaze-admin.sh liveness on|off          anti-photo check  ([liveness] enabled)
#   gaze-admin.sh threshold 0.05–0.95      its strictness     ([liveness] threshold)
#   gaze-admin.sh debug on|off             per-frame scores in the gazed log
#   gaze-admin.sh sudo on|off              your face for sudo in a terminal
#   gaze-admin.sh prompts on|off           your face for admin prompts (polkit)
#
# Every argument is validated. It touches /etc/gaze/config.toml ([liveness], and
# [auth] require_confirmation_elevation), one systemd drop-in, and for sudo and
# prompts a marked block at the top of /etc/pam.d/sudo or /etc/pam.d/polkit-1.
# Your password still works after a miss: the block never fails, it only passes.
# With either on, a match still waits for your Enter, so a program can't use
# your face while you happen to look at the screen. Originals are kept once as
# *.lumen.bak. Then gazed restarts.
set -eu

CONF=${LUMEN_TEST_ROOT:-}/etc/gaze/config.toml
PAM=${LUMEN_TEST_ROOT:-}/etc/pam.d
VENDOR=${LUMEN_TEST_ROOT:-}/usr/lib/pam.d
DROPIN=/etc/systemd/system/gazed.service.d/lumen-debug.conf

[ "$(id -u)" = 0 ] || [ -n "${LUMEN_TEST_ROOT:-}" ] || { echo "gaze-admin.sh: must run as root (via pkexec)" >&2; exit 1; }
[ -w "$CONF" ] || { echo "gaze-admin.sh: $CONF not found" >&2; exit 1; }

usage() { sed -n '4,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

set_liveness() {   # set_liveness <key> <value>   (only inside [liveness])
    [ -e "$CONF.lumen.bak" ] || cp -p "$CONF" "$CONF.lumen.bak"
    sed -i "/^\[liveness\]/,/^\[/{s/^$1 = .*/$1 = $2/}" "$CONF"
    grep -q "^$1 = $2\$" "$CONF" || { echo "gaze-admin.sh: could not set $1" >&2; exit 1; }
}

BEGIN="# lumen face: begin (Settings, Face ID)"
END="# lumen face: end"
without() { sed "/^# lumen face: begin/,/^# lumen face: end/d" "$1"; }
replace() {        # replace <file>: with stdin, whole or not at all
    t=$(mktemp "$1.XXXXXX"); cat > "$t"
    grep -q '^auth' "$t" || { rm -f "$t"; echo "gaze-admin.sh: $1 would have no auth line, left alone" >&2; exit 1; }
    chmod 644 "$t"; mv "$t" "$1"
    command -v restorecon >/dev/null && restorecon "$1" 2>/dev/null || :
}
face_for() {       # face_for <service> on|off
    f=$PAM/$1
    case $2 in
        on)
            [ -e /usr/lib64/security/pam_gaze.so ] || [ -e /usr/lib/security/pam_gaze.so ] || { echo "gaze-admin.sh: pam_gaze isn't installed" >&2; exit 1; }
            from=$f; [ -e "$f" ] || from=$VENDOR/$1
            [ -r "$from" ] || { echo "gaze-admin.sh: no $1 rules found" >&2; exit 1; }
            grep -q '^require_confirmation_elevation' "$CONF" || { echo "gaze-admin.sh: this Gaze can't ask for confirmation" >&2; exit 1; }
            [ -e "$CONF.lumen.bak" ] || cp -p "$CONF" "$CONF.lumen.bak"
            sed -i '/^\[auth\]/,/^\[/{s/^require_confirmation_elevation = .*/require_confirmation_elevation = true/}' "$CONF"
            grep -q '^require_confirmation_elevation = true$' "$CONF" || { echo "gaze-admin.sh: could not turn confirmation on" >&2; exit 1; }
            [ ! -e "$f" ] || [ -e "$f.lumen.bak" ] || cp -p "$f" "$f.lumen.bak"
            { echo '#%PAM-1.0'; echo "$BEGIN"
              [ -e "$f" ] || echo '# (this file is only here for Face ID; off removes it)'
              ! grep -qs 'only here for Face ID' "$f" || echo '# (this file is only here for Face ID; off removes it)'
              echo 'auth        requisite                       pam_nologin.so'
              echo 'auth        requisite                       pam_faillock.so preauth'
              echo 'auth        [success=done default=ignore]   pam_gaze.so'
              echo "$END"; without "$from" | sed '1{/^#%PAM/d}'; } | replace "$f" ;;
        off)
            [ -e "$f" ] || return 0
            if grep -q 'only here for Face ID' "$f"; then rm -f "$f"; else without "$f" | replace "$f"; fi ;;
        *) usage ;;
    esac
}

case ${1:-} in
    sudo) face_for sudo "${2:-}" ;;
    prompts) face_for polkit-1 "${2:-}" ;;
    liveness)
        case ${2:-} in on) set_liveness enabled true ;; off) set_liveness enabled false ;; *) usage ;; esac ;;
    threshold)
        v=${2:-}
        printf '%s' "$v" | grep -Eq '^0\.[0-9]{1,2}$' || usage
        awk -v v="$v" 'BEGIN { exit !(v >= 0.05 && v <= 0.95) }' || usage
        set_liveness threshold "$v" ;;
    debug)
        case ${2:-} in
            on)  mkdir -p "${DROPIN%/*}"; printf '[Service]\nEnvironment=RUST_LOG=debug\n' > "$DROPIN" ;;
            off) rm -f "$DROPIN" /etc/systemd/system/gazed.service.d/debug.conf ;;
            *)   usage ;;
        esac
        systemctl daemon-reload ;;
    *)
        usage ;;
esac

[ -n "${LUMEN_TEST_ROOT:-}" ] || systemctl restart gazed
