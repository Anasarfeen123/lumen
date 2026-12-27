#!/bin/sh
# passkey-setup.sh — let your login use passkeys from Passwords in a browser. Needs root, once.
#   passkey-setup.sh on     adds a udev rule: whoever is at the screen may open /dev/uhid
#   passkey-setup.sh off    takes it away again
# /dev/uhid makes virtual input devices. With the rule, any program you run could make one
# too (a pretend keyboard, say), so leave it off if you don't use passkeys.
set -eu
rule=/etc/udev/rules.d/70-lumen-passkeys.rules
case ${1:-} in on|off) ;; *) sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 2 ;; esac
[ "$(id -u)" = 0 ] || { echo "Run it with sudo: sudo $0 $1" >&2; exit 1; }
if [ "$1" = on ]; then
    printf '%s\n' '# Lumen: passkeys from Passwords (scripts/passkey-setup.sh off removes this)' \
        'KERNEL=="uhid", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uhid"' > "$rule"
    chmod 644 "$rule"
    command -v restorecon >/dev/null && restorecon "$rule" || true
    modprobe uhid 2>/dev/null || true
else
    rm -f "$rule"
fi
udevadm control --reload
udevadm trigger --action=change --sysname-match=uhid --settle
[ "$1" = on ] || setfacl -b /dev/uhid 2>/dev/null || true
echo "Passkeys: $1"
