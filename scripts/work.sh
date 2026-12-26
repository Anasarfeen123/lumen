#!/bin/bash
# A project, ready to work on: one kitty window with Neovim, Claude beside the code, and its dev
# server in a second tab.
#   work.sh open <dir>             go to it if it's open, else open it
#   work.sh again <dir>            the same after a restart: Claude goes on with its last conversation there
#   work.sh copy <dir> [claude|codex]   an agent in a copy of the project (a git worktree) on a branch of
#                                  its own, so two agents can't write over each other
#   work.sh serve <dir>            (used by `open`) the dev server
set -u
here=$(dirname "$(readlink -f "$0")")
state=${XDG_STATE_HOME:-$HOME/.local/state}/lumen/work
say() { notify-send -a Lumen "$1" "${2:-}" 2>/dev/null || printf '%s %s\n' "$1" "${2:-}"; }
key() { printf '%s-%s' "$(basename "$1" | tr -cd 'A-Za-z0-9._-')" "$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; }
quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# The command that starts it, from what the project says about itself
dev_command() {
    if [ -f "$1/package.json" ] && command -v jq >/dev/null; then
        script=$(jq -r '.scripts // {} | if .dev then "dev" elif .start then "start" else empty end' "$1/package.json" 2>/dev/null)
        [ -n "$script" ] || return
        if [ -f "$1/pnpm-lock.yaml" ]; then echo "pnpm $script"
        elif [ -f "$1/yarn.lock" ]; then echo "yarn $script"
        elif [ -f "$1/bun.lock" ] || [ -f "$1/bun.lockb" ]; then echo "bun run $script"
        else echo "npm run $script"; fi
    elif [ -f "$1/manage.py" ]; then echo "python3 manage.py runserver"
    fi
}
# What that command would really run: when it changes, you're asked again
fingerprint() { { printf '%s\n' "$2"; jq -c '.scripts // {}' "$1/package.json" 2>/dev/null; } | cksum | cut -d' ' -f1; }

case ${1:-} in
open|again)
    dir=$(readlink -f "${2:?usage: work.sh open <dir>}"); [ -d "$dir" ] || { say "No such folder" "$dir"; exit 1; }
    mkdir -p "$state"; session=$state/$(key "$dir").kitty-session
    # already open? its kitty was started with this session file
    for pid in $(pgrep -u "$(id -u)" -x kitty); do
        tr '\0' '\n' < "/proc/$pid/cmdline" 2>/dev/null | grep -qxF "$session" || continue
        address=$(hyprctl -j clients 2>/dev/null | jq -r --argjson p "$pid" '.[] | select(.pid == $p) | .address' | head -1)
        [ -n "$address" ] && hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })" >/dev/null && exit 0
    done
    {
        printf '# %s\n' "$dir"
        printf 'cd %s\nlaunch --env LUMEN_WORK=%s %s nvim .\n' "$dir" "$1" "$here/term-run.sh"
        if [ -n "$(dev_command "$dir")" ]; then
            printf 'new_tab server\ncd %s\nlaunch %s serve %s\nfocus_tab 0\n' "$dir" "$here/work.sh" "$(quote "$dir")"
        fi
    } > "$session"
    exec kitty --directory "$dir" --session "$session" ;;
serve)
    dir=${2:?}; cd "$dir" || exit 1
    found=$(dev_command "$dir"); mark=$(fingerprint "$dir" "$found")
    printf '\033]2;%s\007' "${found:-server}"
    file=$state/$(key "$dir").dev; mkdir -p "$state"
    if [ "$(sed -n 1p "$file" 2>/dev/null)" = "$mark" ]; then
        run=$(sed -n 2p "$file")
    else
        # It runs the project's own code, so the first time (and when its scripts change) you say yes
        printf 'Enter starts this, now and whenever you open the project. Change it if you like, or Ctrl+C.\n\n'
        trap 'echo; exec "${SHELL:-/bin/bash}"' INT
        read -r -e -i "$found" -p '❯ ' run || run=""
        [ -n "$run" ] && printf '%s\n%s\n' "$mark" "$run" > "$file"
    fi
    trap : INT          # Ctrl+C stops the server, not this
    # shellcheck disable=SC2294
    [ -n "$run" ] && eval "$run"
    exec "${SHELL:-/bin/bash}" ;;
copy)
    dir=$(readlink -f "${2:?usage: work.sh copy <dir> [claude|codex]}"); agent=${3:-claude}
    top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || { echo "A copy needs a git project, and $dir isn't one."; exec "${SHELL:-/bin/bash}"; }
    git -C "$top" rev-parse -q --verify HEAD >/dev/null || { echo "Commit something first: a copy starts from the last commit."; exec "${SHELL:-/bin/bash}"; }
    cd "$top" || exit 1
    changed=$(git status --porcelain | wc -l)
    [ "$changed" -gt 0 ] && printf 'The copy starts from your last commit: %s uncommitted changes stay here.\n' "$changed"
    if [ "$agent" = claude ]; then exec "$here/term-run.sh" claude --worktree; fi      # Claude has this built in, and tidies up itself
    name=$agent-$(date +%m%d-%H%M%S); path=$(dirname "$top")/.copies/$(basename "$top")/$name
    git worktree add -q -b "$name" "$path" || exec "${SHELL:-/bin/bash}"
    from=$(git rev-parse HEAD); cd "$path" || exit 1
    trap : INT
    "$here/term-run.sh" --once "$agent"
    if [ -z "$(git status --porcelain)" ] && [ "$(git rev-parse HEAD)" = "$from" ]; then
        cd "$top" && git worktree remove "$path" && git branch -q -d "$name" && echo "Nothing was changed, so the copy is gone."
    else
        printf '\nThe work is on the branch %s, in %s\n  bring it in:  git merge %s    (commit it there first)\n  drop it:      git worktree remove --force %s && git branch -D %s\n' "$name" "$path" "$name" "$path" "$name"
    fi
    exec "${SHELL:-/bin/bash}" ;;
*) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
