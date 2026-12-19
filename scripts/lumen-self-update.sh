#!/bin/sh
# lumen-self-update.sh — Lumen updates itself from its own git remote.
#   lumen-self-update.sh check          fetch origin/<branch> (never touches your files) and report:
#                                       {branch, current, date, remote, behind, ahead, dirty, dirtyFiles,
#                                        diverged, changes:[{sha, date, subject, body}], checkedAt}
#   lumen-self-update.sh apply          fast-forward to origin/<branch>, rebuild the theme. Refuses when
#                                       you have uncommitted changes or your branch has diverged.
#   lumen-self-update.sh stash-apply    stash your changes first (git stash push -u), then apply;
#                                       get them back afterwards with: git -C <repo> stash pop
#   lumen-self-update.sh rollback       back to where the last update started (only with no uncommitted
#                                       changes, only backwards: git reset --keep, which refuses rather
#                                       than overwrite); the next update brings it forward again
#   lumen-self-update.sh set daily on|off   the shell's once-a-day check
#   lumen-self-update.sh settings       {daily, announced}
# Every mode also writes its result to $XDG_RUNTIME_DIR/lumen-self-update.json
# (Settings → Updates watches it) and logs to $XDG_RUNTIME_DIR/lumen-update.log.
# The repository is $LUMEN_ROOT (default ~/.config/lumen). Network: only
# `git fetch` from the repository's own origin. Never reset --hard, never force.
set -u
umask 077
ROOT=${LUMEN_ROOT:-$HOME/.config/lumen}
RUN=${XDG_RUNTIME_DIR:-/tmp}
STATE=$RUN/lumen-self-update.json
LOG=$RUN/lumen-update.log
PREFS=${XDG_STATE_HOME:-$HOME/.local/state}/lumen/self-update.json
ROLLBACK=${XDG_STATE_HOME:-$HOME/.local/state}/lumen/update-rollback     # "<sha> <time>" before the last update
stage=""
trap '[ -z "$stage" ] || rm -rf -- "$stage"' EXIT

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
g() { git -C "$ROOT" "$@"; }
# publish <json>: print it and save it for the Settings page
publish() { printf '%s\n' "$1"; printf '%s\n' "$1" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"; }
fail() {   # fail <state> <message> [extra-json-object]
    x=${3:-}; [ -n "$x" ] || x='{}'
    publish "$(jq -cn --arg s "$1" --arg m "$2" --argjson x "$x" --argjson t "$(date +%s)" \
        '$x + {state: $s, error: $m, checkedAt: ($t * 1000)}')"
    log "$1: $2"
    exit 1
}

branch=""; remote=""
repo() {
    g rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail error "$ROOT isn't a git checkout, so Lumen can't update itself here."
    branch=$(g symbolic-ref --quiet --short HEAD 2>/dev/null) || fail error "Lumen isn't on a branch (detached HEAD)."
    remote=$(g remote get-url origin 2>/dev/null) || fail error "This checkout has no 'origin' remote."
}

dirty_files() { g status --porcelain --untracked-files=normal 2>/dev/null | cut -c4- | head -n 20; }

# report <state>: the full picture as JSON
report() {
    behind=$(g rev-list --count "HEAD..origin/$branch" 2>/dev/null || echo 0)
    ahead=$(g rev-list --count "origin/$branch..HEAD" 2>/dev/null || echo 0)
    files=$(dirty_files | jq -R . | jq -sc .)
    changes=$(g log --format='%h%x1f%cI%x1f%s%x1f%b%x1e' -n 30 "HEAD..origin/$branch" 2>/dev/null |
        jq -Rsc 'split("\u001e") | map(select(test("\\S")) | ltrimstr("\n") | split("\u001f")
                 | {sha: .[0], date: .[1], subject: .[2],
                    body: ((.[3] // "") | split("\n") | map(select(test("\\S") and (test("^(Co-Authored-By|Claude-Session|Signed-off-by):") | not))) | .[0:2] | join(" "))})')
    jq -cn --arg s "$1" --arg b "$branch" --arg r "$remote" \
        --arg cur "$(g rev-parse --short HEAD)" --arg date "$(g log -1 --format=%cI HEAD)" \
        --arg rsha "$(g rev-parse --short "origin/$branch" 2>/dev/null)" \
        --argjson behind "${behind:-0}" --argjson ahead "${ahead:-0}" --argjson files "${files:-[]}" \
        --argjson changes "${changes:-[]}" --argjson t "$(date +%s)" '
        {state: $s, branch: $b, remote: $r, remoteSha: $rsha, current: $cur, date: $date, behind: $behind, ahead: $ahead,
         dirty: ($files | length > 0), dirtyFiles: $files, diverged: ($ahead > 0 and $behind > 0),
         changes: $changes, checkedAt: ($t * 1000)}'
}

fetch() {
    log "fetch origin $branch ($remote)"
    timeout 30 git -C "$ROOT" fetch --quiet origin "$branch" >> "$LOG" 2>&1 \
        || fail offline "Couldn't reach $remote — check your connection and try again."
}

prefs() { [ -s "$PREFS" ] && jq -e type "$PREFS" >/dev/null 2>&1 && cat "$PREFS" || echo '{"daily":true,"announced":""}'; }

lock() {
    command -v flock >/dev/null 2>&1 || fail error "Install util-linux (flock) before updating Lumen."
    exec 9>"$RUN/lumen-self-update.lock"
    # Do not overwrite the active operation's progress when another caller arrives.
    flock -n 9 || { jq -cn '{state:"busy", error:"Another Lumen update operation is running. Try again when it finishes."}'; exit 1; }
}

prepare() {
    stage=$(mktemp -d "$RUN/lumen-update.XXXXXX") || fail failed "Couldn't create the update's validation folder."
    mkdir -p "$stage/candidate"
    publish "$(report validating)" >/dev/null
    log "validate $1 in an isolated folder"
    g archive --format=tar --output="$stage/candidate.tar" "$1" >> "$LOG" 2>&1 \
        && tar -xf "$stage/candidate.tar" -C "$stage/candidate" >> "$LOG" 2>&1 \
        && python3 "$ROOT/scripts/validate-update.py" "$stage/candidate" >> "$LOG" 2>&1 \
        || fail failed "The candidate update failed validation. Your installed files were not changed. See $LOG." "$(report failed)"
    # Keep generated files too: a build can fail after replacing some of them.
    if [ -e "$ROOT/generated" ] || [ -L "$ROOT/generated" ]; then
        cp -a "$ROOT/generated" "$stage/generated" || fail failed "Couldn't back up the generated theme. Your installed files were not changed."
    fi
    [ ! -f "$ROLLBACK" ] || cp "$ROLLBACK" "$stage/previous-rollback"
}

restore_generated() {
    rm -rf -- "$ROOT/generated" || return 1
    if [ -e "$stage/generated" ] || [ -L "$stage/generated" ]; then
        cp -a "$stage/generated" "$ROOT/generated" || return 1
    fi
}

restore_marker() {
    if [ -f "$stage/previous-rollback" ]; then cp "$stage/previous-rollback" "$ROLLBACK"; else rm -f "$ROLLBACK"; fi
}

rebuild() {
    log "rebuild theme"
    if python3 "$ROOT/theme/build.py" >> "$LOG" 2>&1; then return; fi
    log "theme rebuild failed; recovering $before"
    # reset --keep refuses to discard edits made while the update was running.
    if [ "$(g rev-parse HEAD)" = "$target" ] && g reset --keep --quiet "$before" >> "$LOG" 2>&1 && restore_generated; then
        restore_marker
        fail failed "The theme rebuild failed. Lumen restored the previous version and generated theme. See $LOG." \
            "$(report failed | jq -c '.recovered = true')"
    fi
    fail failed "The theme rebuild failed and automatic recovery could not finish. Your recovery point is saved; use lumen update rollback after saving any local edits. See $LOG." \
        "$(report failed | jq -c '.recoveryNeeded = true')"
}

apply() {
    fetch
    r=$(report checked)
    [ "$(printf '%s' "$r" | jq -r .dirty)" = true ] && fail dirty "You have changes that aren't committed. Commit or stash them first — or use Stash & update." "$r"
    [ "$(printf '%s' "$r" | jq -r .diverged)" = true ] && fail diverged "Your copy and GitHub have both moved on. Lumen won't merge or overwrite — update it by hand with git." "$r"
    [ "$(printf '%s' "$r" | jq -r .behind)" = 0 ] && { publish "$(report current)"; exit 0; }
    before=$(g rev-parse HEAD)
    target=$(g rev-parse "origin/$branch")
    prepare "$target"
    [ "$(g rev-parse HEAD)" = "$before" ] && [ -z "$(dirty_files)" ] \
        || fail dirty "Your checkout changed during validation. Save your changes and try again." "$(report dirty)"
    # remember where this update started, for `rollback` (survives a reboot)
    mkdir -p "$(dirname "$ROLLBACK")"
    printf '%s %s\n' "$before" "$(date +%s)" > "$ROLLBACK.tmp" && mv "$ROLLBACK.tmp" "$ROLLBACK" \
        || fail failed "Couldn't save the recovery point. Your installed files were not changed."
    publish "$(printf '%s' "$r" | jq -c '.state = "updating"')"
    log "merge --ff-only ($before → $target)"
    # Apply exactly the revision we validated, without a second network fetch.
    if ! g merge --ff-only --quiet "$target" >> "$LOG" 2>&1; then
        restore_marker
        fail failed "The update couldn't be applied. See $LOG." "$(report failed)"
    fi
    rebuild
    after=$(g rev-parse --short HEAD)
    log "updated $before → $after"
    publish "$(report updated | jq -c --arg b "$(g rev-parse --short "$before")" '.from = $b')"
}

case ${1:-} in
check)
    repo; lock
    publish "$(report checking)" >/dev/null
    fetch
    publish "$(report checked)" ;;
apply)
    repo; lock; apply ;;
stash-apply)
    repo; lock
    if [ -n "$(dirty_files)" ]; then
        msg="lumen-update $(date '+%F %H:%M')"
        log "stash push -u -m \"$msg\""
        g stash push --include-untracked --quiet -m "$msg" >> "$LOG" 2>&1 || fail failed "Couldn't stash your changes (see $LOG). Nothing was changed."
    fi
    apply ;;
rollback)
    repo; lock
    [ -s "$ROLLBACK" ] || fail none "No update to roll back."
    to=$(cut -d' ' -f1 "$ROLLBACK")
    [ -z "$(dirty_files)" ] || fail dirty "You have changes that aren't committed. Commit or stash them first."
    g merge-base --is-ancestor "$to" HEAD || fail diverged "That point isn't behind where you are now — roll back by hand with git."
    before=$(g rev-parse HEAD)
    target=$to
    prepare "$target"
    [ "$(g rev-parse HEAD)" = "$before" ] && [ -z "$(dirty_files)" ] \
        || fail dirty "Your checkout changed during validation. Save your changes and try again." "$(report dirty)"
    now=$(g rev-parse --short HEAD)
    publish "$(report updating)" >/dev/null
    log "rollback $now → $(g rev-parse --short "$to")"
    g reset --keep --quiet "$to" >> "$LOG" 2>&1 || fail failed "Couldn't roll back (see $LOG). Nothing was changed."
    rebuild
    rm -f "$ROLLBACK"
    publish "$(report current | jq -c --arg b "$now" '.state = "rolledback" | .from = $b')" ;;
set)
    [ "${2:-}" = daily ] || { echo "usage: lumen-self-update.sh set daily on|off" >&2; exit 2; }
    case ${3:-} in on) v=true ;; off) v=false ;; *) echo "usage: lumen-self-update.sh set daily on|off" >&2; exit 2 ;; esac
    mkdir -p "$(dirname "$PREFS")"
    prefs | jq -c --argjson v "$v" '.daily = $v' > "$PREFS.tmp" && mv "$PREFS.tmp" "$PREFS" ;;
announced)   # (the shell) remember which remote commit was announced
    mkdir -p "$(dirname "$PREFS")"
    prefs | jq -c --arg s "${2:-}" '.announced = $s' > "$PREFS.tmp" && mv "$PREFS.tmp" "$PREFS" ;;
settings)
    prefs ;;
*)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
