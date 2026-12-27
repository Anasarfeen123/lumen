#!/bin/sh
# update-admin.sh — the one root action of Lumen's update centre, behind your
# password (Settings runs it with pkexec; polkit asks every time).
#   update-admin.sh upgrade     full system upgrade with your package manager:
#                               dnf upgrade --refresh -y · pacman -Syu · apt-get update && upgrade · zypper up/dup
#   update-admin.sh hold        the same, but Hyprland and Quickshell stay as they are (dnf only):
#                               a new Hyprland can change what Lumen's settings mean
#   (nothing else is accepted)
# On Btrfs, a read-only copy of the system is kept first in /.lumen-restore (the last two;
# they take no room until files change). Going back: docs/TROUBLESHOOTING.md
set -eu
[ "$(id -u)" = 0 ] || { echo "update-admin.sh: must run as root (via pkexec)" >&2; exit 1; }
case ${1:-} in upgrade|hold) [ $# -eq 1 ] ;; *) false ;; esac || { echo "usage: update-admin.sh upgrade|hold" >&2; exit 2; }

if [ "$(stat -f -c %T /)" = btrfs ] && command -v btrfs >/dev/null; then
    dir=/.lumen-restore
    mkdir -p "$dir"; chmod 700 "$dir"
    if btrfs subvolume snapshot -r / "$dir/$(date +%Y-%m-%d_%H%M%S)" >/dev/null 2>&1; then
        echo "Kept a copy of the system in $dir"
        # shellcheck disable=SC2012  # the names are dates
        ls -1d "$dir"/20* | sort | head -n -2 | while IFS= read -r old; do btrfs subvolume delete "$old" >/dev/null 2>&1 || true; done
    else
        echo "Couldn't keep a copy of the system; updating without one"
    fi
fi

if command -v dnf >/dev/null; then
    # dnf can stop at a package's signature and still not say it failed: look at what is installed
    installed() { rpm -qa --qf '%{NAME} %{EVR} %{ARCH}\n' | grep -v '^gpg-pubkey ' | sort | sha256sum; }
    before=$(installed)
    if [ "$1" = hold ]; then dnf upgrade --refresh -y --exclude='hypr*,aquamarine*,xdg-desktop-portal-hyprland*,quickshell*'
    else dnf upgrade --refresh -y; fi
    [ "$(installed)" != "$before" ] || { echo "Nothing was installed. The lines above say which package stopped it." >&2; exit 1; }
elif command -v pacman >/dev/null; then exec pacman -Syu --noconfirm        # (holding packages back breaks Arch)
elif command -v apt-get >/dev/null; then apt-get update && exec env DEBIAN_FRONTEND=noninteractive apt-get -y upgrade
elif command -v zypper >/dev/null; then
    # shellcheck disable=SC1091
    . /etc/os-release
    case ${ID:-} in opensuse-tumbleweed|opensuse-slowroll) exec zypper --non-interactive dup ;; *) exec zypper --non-interactive update ;; esac
else echo "update-admin.sh: no supported package manager" >&2; exit 1; fi
