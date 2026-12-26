#!/bin/sh
# Your project folders, the one you worked in last first. Used by search and by the terminal.
#   projects.sh         one path a line
#   projects.sh pick    choose one here, then a shell, Neovim, Claude or Codex starts in it
here=$(dirname "$(readlink -f "$0")")
list() {
    for d in "$HOME"/Projects/*/ "$HOME"/projects/*/ "$HOME"/src/*/ "$HOME"/code/*/; do
        [ -d "$d" ] || continue
        t=$(stat -c %Y "$d.git/index" 2>/dev/null || stat -c %Y "$d") || continue
        printf '%s %s\n' "$t" "${d%/}"
    done 2>/dev/null | sort -rn | cut -d' ' -f2-
}
[ "$1" = pick ] || { list; exit; }

command -v fzf >/dev/null 2>&1 || { echo "Choosing a project needs fzf."; exec "${SHELL:-/bin/bash}"; }
printf '\033]2;Projects\007'
# "name<tab>path": the name is shown and searched, the path stays behind it
if [ "$(tput cols)" -gt 110 ]; then set -- 12%,14% right,50%; else set -- 1,2 hidden; fi
out=$(list | awk -F/ '{ print $NF "\t" $0 }' | fzf --delimiter='\t' --with-nth=1 --no-multi --cycle \
    --layout=reverse --height=100% --margin="$1" --info=hidden --no-separator --no-scrollbar --prompt='' --ghost='Project' \
    --pointer='❯' --gutter=' ' --color='16,fg:7,fg+:15:bold,bg+:-1,gutter:-1,hl:4,hl+:4:bold,pointer:4,prompt:4,footer:8' \
    --preview='git -C {2} log -12 --color=always --format="%C(white)%<(44,trunc)%s  %C(brightblack)%cr" 2>/dev/null || command ls {2}' \
    --preview-window="$2,border-none,nowrap" \
    --footer='↵ shell  alt-w everything  alt-n neovim  alt-c claude  alt-x codex' --footer-border=none \
    --expect=alt-w,alt-n,alt-c,alt-x) || exit 0
key=$(printf '%s\n' "$out" | sed -n 1p)
dir=$(printf '%s\n' "$out" | sed -n 2p | cut -f2)
cd "$dir" || exit 1
case $key in
    alt-w) setsid -f "$here/work.sh" open "$dir" >/dev/null 2>&1; exit ;;
    alt-n) exec "$here/term-run.sh" nvim . ;;
    alt-c) exec "$here/term-run.sh" claude ;;
    alt-x) exec "$here/term-run.sh" codex ;;
esac
exec "${SHELL:-/bin/bash}"
