#!/bin/sh
# updates.sh — what can be updated, as JSON for Lumen (no root needed).
#   updates.sh check     {"dnf":[{name,arch,version,repo,security}], "flatpak":[…], "reboot":bool, "unread":[…]}
#                        (unread = package sources that couldn't be read this time)
#                        ("dnf" = system packages from dnf, pacman, apt or zypper)
#   updates.sh flatpak   update Flatpak apps (system installs ask via polkit)
# System packages are installed by scripts/update-admin.sh through pkexec.
set -eu
case ${1:-} in
check)
    # System packages → "name<TAB>arch<TAB>version<TAB>repo" lines, per package manager
    if command -v dnf >/dev/null; then
        # dnf waits, without limit, for another dnf's lock (an install open in a
        # terminal at its y/N prompt): say so instead of checking forever
        if pgrep -x dnf >/dev/null || pgrep -x dnf5 >/dev/null || pgrep -x rpm >/dev/null; then
            echo '{"error":"Another package install or update is running. Check again when it finishes."}'; exit 0
        fi
        # It asks here about a source's new signing key, and nobody would see the question: no
        # input means no, that source is left out, and its name goes in "unread"
        said=$(mktemp); trap 'rm -f "$said"' EXIT
        out=$(LC_ALL=C timeout 300 dnf check-upgrade </dev/null 2>"$said") && rc=0 || rc=$?
        unread=$(awk '/^ .*[0-9]+% \|/ && !/https?:/ { n=$0; sub(/ +[0-9]+% \|.*/, "", n); sub(/^Is this ok \[y\/N\]: +/, "", n); sub(/^ +/, "", n) }
                      /^>>> (Usable URL not found|repomd.xml GPG signature)/ && n != "" { print n }' "$said" | sort -u)
        [ "$rc" = 124 ] && { echo '{"error":"Checking for updates took too long (a slow mirror, or another package manager). Try again later."}'; exit 0; }
        [ "$rc" = 0 ] || [ "$rc" = 100 ] || { echo '{"error":"dnf check failed"}'; exit 0; }
        rows=$(printf '%s\n' "$out" | awk '/^Obsoleting/ { exit } NF==3 && $1 ~ /\./ { n=$1; sub(/\.[^.]*$/, "", n); a=$1; sub(/^.*\./, "", a); printf "%s\t%s\t%s\t%s\n", n, a, $2, $3 }')
        sec=$(timeout 120 dnf advisory list --updates --json </dev/null 2>/dev/null || echo '[]')
    elif command -v pacman >/dev/null; then
        # checkupdates (pacman-contrib) uses a private copy of the database: no root, no partial upgrade
        command -v checkupdates >/dev/null || { echo '{"error":"Install pacman-contrib for update checks"}'; exit 0; }
        rows=$(checkupdates 2>/dev/null | awk '{ printf "%s\t\t%s\t%s\n", $1, $4, "arch" }')
        sec='[]'
    elif command -v apt >/dev/null; then
        rows=$(apt list --upgradable 2>/dev/null | awk -F'[/ ]' 'NR>1 && NF>3 { printf "%s\t%s\t%s\t%s\n", $1, $4, $3, $2 }')
        sec='[]'
    elif command -v zypper >/dev/null; then
        rows=$(zypper -q lu 2>/dev/null | awk -F'|' 'NF>=6 && $1 ~ /v/ { gsub(/ /, ""); printf "%s\t%s\t%s\t%s\n", $3, $6, $5, $2 }')
        sec='[]'
    else
        rows=''; sec='[]'
    fi
    # (through a file: months of advisories are too long for an argument)
    secfile=${XDG_RUNTIME_DIR:-/tmp}/lumen-advisories.json; printf '%s' "$sec" > "$secfile"
    printf '%s\n' "$rows" | jq -R -s --slurpfile secs "$secfile" '
        ($secs[0] // []) as $sec |
        [ split("\n")[] | select(length > 0) | split("\t") | {name: .[0], arch: .[1], version: .[2], repo: .[3]} ] as $pk
        # the names security advisories are about: "<name>-<version>-<release>.<arch>" without the rest
        | (reduce ($sec[] | select((.type // "") == "security") | (.nevra // .package // "") | sub("-[^-]*-[^-]*$"; "")) as $n ({}; .[$n] = true)) as $names
        | [ $pk[] | . + {security: ($names[.name] // false)} ]' > "${XDG_RUNTIME_DIR:-/tmp}/lumen-dnf.json"
    fp='[]'
    command -v flatpak >/dev/null && fp=$(timeout 120 flatpak remote-ls --updates --columns=application,name,version 2>/dev/null |
         jq -R -s '[ split("\n")[] | select(length > 0) | split("\t") | {id: .[0], name: (.[1] // .[0]), version: (.[2] // "")} ]' || echo '[]')
    jq -c --argjson fp "$fp" --arg unread "${unread:-}" '{dnf: ., flatpak: $fp, unread: ($unread | split("\n") | map(select(. != ""))), reboot: ([.[].name] | any(test("^(kernel|kernel-core|linux|linux-lts|linux-zen|linux-image-.*|glibc|libc6|systemd|mesa.*|nvidia.*|akmod-nvidia)$")))}' \
        "${XDG_RUNTIME_DIR:-/tmp}/lumen-dnf.json" ;;
flatpak)
    exec flatpak update -y --noninteractive ;;
*)
    sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
