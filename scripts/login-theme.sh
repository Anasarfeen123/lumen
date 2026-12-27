#!/bin/sh
# login-theme.sh — the login screen in Lumen's look (Settings → Lock & security).
#   login-theme.sh prepare           theme/login with your wallpaper, colours and clock → ~/.cache/lumen/login
#                                    (prints the path; checks that it loads)
#   login-theme.sh apply             prepare, then install it for SDDM and make SDDM the login screen
#                                    (asks for the admin password). Without SDDM: only the wallpaper, for
#                                    Plasma's own login screen
#   login-theme.sh remove            back to what it was (asks for the admin password)
#   login-theme.sh try               see it in a window; nothing is installed, no password is checked
#   login-theme.sh status            JSON: {applied, kind: "lumen" | "wallpaper" | "", can}
set -eu
HERE=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
ROOT=${LUMEN_ROOT:-$(dirname "$HERE")}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/lumen
OUT=${XDG_CACHE_HOME:-$HOME/.cache}/lumen/login
GREETER=$(command -v sddm-greeter-qt6 || true)
token() { jq -r "$1 // empty" "$ROOT/generated/tokens.json" 2>/dev/null || true; }
prepare() {
    wp=$(cat "$STATE/wallpaper" 2>/dev/null || true)
    [ -f "$wp" ] || { echo "No wallpaper set" >&2; exit 1; }
    size=$(hyprctl -j monitors 2>/dev/null | jq -r '[.[] | select(.focused)][0] // .[0] | "\(.width)x\(.height)"' 2>/dev/null || true)
    case $size in [0-9]*x[0-9]*) ;; *) size=1920x1080 ;; esac
    rm -rf "$OUT"; mkdir -p "$OUT/fonts"
    cp "$ROOT/theme/login/Main.qml" "$ROOT/theme/login/metadata.desktop" "$ROOT/theme/login/theme.conf" "$OUT/"
    # the lock screen's dimming and glass, worked out once here
    magick "${wp}[0]" -resize "${size}^" -gravity center -extent "$size" -blur 0x1.5 -brightness-contrast -12x0 -strip -quality 92 "$OUT/background.jpg"
    magick "${wp}[0]" -resize "${size}^" -gravity center -extent "$size" -resize 12.5% -blur 0x5 -resize "$size!" -modulate 90,115 -attenuate 0.04 +noise Gaussian -strip -quality 94 "$OUT/blurred.jpg"
    face=
    if [ -f "$HOME/.face" ] && magick "$HOME/.face[0]" -resize '256x256^' -gravity center -extent 256x256 -strip "$OUT/face.jpg" 2>/dev/null; then face=face.jpg; fi
    clock=$(token .locale.clock); accent=$(token .colors.accent); err=$(token .colors.error); ok=$(token .colors.success)
    still=$(token .motion.reduced)
    printf '%s\n' '[General]' "reducedMotion=${still:-false}" 'background=background.jpg' 'blurred=blurred.jpg' "face=$face" "clock=${clock:-12h}" "accent=#${accent:-8ab4f8}" "error=#${err:-f66d67}" "success=#${ok:-71d790}" > "$OUT/theme.conf.user"
    # the greeter can't read fonts in your home
    for f in "Google Sans Flex" "Material Symbols Rounded"; do
        p=$(fc-match -f '%{file}' "$f"); case $p in "$HOME"/*) cp "$p" "$OUT/fonts/" ;; esac
    done
    rmdir "$OUT/fonts" 2>/dev/null || true
}
check() {   # does it load? What SDDM would say about it, in a greeter nobody sees
    log=$(QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 5 "$GREETER" --test-mode --theme "$OUT" 2>&1 || true)
    if printf '%s' "$log" | grep -E "Main\.qml:[0-9]+(:[0-9]+)?: |Fallback to embedded|is not a type|Cannot assign" >&2; then echo "The login screen didn't load, so nothing was changed" >&2; exit 1; fi
}
case ${1:-} in
    prepare) prepare; [ -z "$GREETER" ] || check; echo "$OUT" ;;
    try)     [ -n "$GREETER" ] || { echo "Needs SDDM" >&2; exit 1; }
             prepare; check; exec "$GREETER" --test-mode --theme "$OUT" ;;
    apply)
        prepare
        if [ -n "$GREETER" ]; then check; pkexec "$ROOT/scripts/login-admin.sh" theme "$OUT"
        else pkexec "$ROOT/scripts/login-admin.sh" wallpaper "$OUT/background.jpg"; fi ;;
    remove)  pkexec "$ROOT/scripts/login-admin.sh" remove ;;
    status)
        k=""; if [ -f /etc/sddm.conf.d/90-lumen.conf ]; then k=lumen; elif [ -f /etc/plasmalogin.conf.d/50-lumen.conf ]; then k=wallpaper; fi
        jq -cn --arg k "$k" --argjson c "$([ -n "$GREETER" ] && echo true || echo false)" '{applied: ($k != ""), kind: $k, can: $c}' ;;
    *) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
