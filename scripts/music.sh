#!/bin/sh
# music.sh — start your music app for the music scratchpad (Super+Shift+M)
# when it opens empty. Choice: Settings → Sound → Music app
#   ytmrs     Aeri, a native YouTube Music app (github.com/grapedjuice/aeri; it was called
#             ytm-rs, and its command still is)
#   ytmusic   YouTube Music as a web-app window of your browser (your profile,
#             so you're signed in) — Brave Origin, Brave, Chrome or Chromium
#   spotify   Spotify (Flatpak or native)
#   auto      Aeri if installed, else Spotify, else YouTube Music, else a local player
#   music.sh play <words>   find a song on YouTube Music by name and play it in that app;
#             prints its title. Only the words you gave are looked up.
pref=$(jq -r '.musicApp // "auto"' "${XDG_STATE_HOME:-$HOME/.local/state}/lumen/shell.json" 2>/dev/null || echo auto)

ytmrs() {
    for b in aeri ytm-rs "$HOME/.local/bin/ytm-rs" "$HOME/.local/lib/ytm-rs/ytm-rs"; do
        command -v "$b" >/dev/null && exec "$b"
    done
    return 1
}
ytmusic() {
    for b in brave-origin brave-browser brave google-chrome-stable google-chrome chromium-browser chromium; do
        command -v "$b" >/dev/null && exec "$b" --app=https://music.youtube.com
    done
    return 1
}
spotify() {
    if command -v flatpak >/dev/null && flatpak info com.spotify.Client >/dev/null 2>&1; then exec flatpak run com.spotify.Client; fi
    command -v spotify >/dev/null && exec spotify
    return 1
}
if [ "${1:-}" = play ]; then
    shift; words=$*
    [ -n "$words" ] || exit 2
    enc=$(printf '%s' "$words" | jq -sRr @uri)
    app=$pref
    have_ytmrs() { command -v aeri >/dev/null || command -v ytm-rs >/dev/null || [ -x "$HOME/.local/bin/ytm-rs" ] || [ -x "$HOME/.local/lib/ytm-rs/ytm-rs" ]; }
    have_spotify() { command -v spotify >/dev/null || flatpak info com.spotify.Client >/dev/null 2>&1; }
    [ "$app" = auto ] && { if have_ytmrs; then app=ytmrs; elif have_spotify; then app=spotify; else app=ytmusic; fi; }
    if [ "$app" = spotify ]; then xdg-open "spotify:search:$enc" >/dev/null 2>&1 && echo "Search opened in Spotify"; exit; fi
    command -v yt-dlp >/dev/null || { echo "This needs yt-dlp (sudo dnf install yt-dlp)"; exit 1; }
    hit=$(timeout 20 yt-dlp --no-update --no-warnings --flat-playlist -I 1 --print '%(id)s	%(title)s' "https://music.youtube.com/search?q=$enc#songs" 2>/dev/null | head -1)
    id=${hit%%	*}; title=${hit#*	}
    printf '%s' "$id" | grep -Eq '^[A-Za-z0-9_-]{11}$' || exit 1
    url="https://music.youtube.com/watch?v=$id"
    if [ "$app" = ytmrs ]; then
        # a running copy takes the link, else it starts with it (its MPRIS OpenUri does nothing)
        for b in "$HOME/.local/lib/ytm-rs/ytm-rs" "$HOME/.local/bin/ytm-rs" "$(command -v aeri || command -v ytm-rs || true)"; do
            [ -x "$b" ] && { setsid "$b" "$url" >/dev/null 2>&1 & break; }
        done
    else
        for b in brave-origin brave-browser brave google-chrome-stable google-chrome chromium-browser chromium; do
            command -v "$b" >/dev/null && { setsid "$b" --app="$url" >/dev/null 2>&1 & break; }
        done
    fi
    printf '%s\n' "$title"; exit 0
fi
case $pref in
    ytmrs)   ytmrs; ytmusic ;;
    ytmusic) ytmusic ;;
    spotify) spotify ;;
    *)       ytmrs; spotify; ytmusic ;;
esac
for app in elisa rhythmbox lollypop amberol g4music strawberry audacious; do
    command -v "$app" >/dev/null && exec "$app"
done
exec notify-send -a Lumen "No music app found" "Choose one in Settings → Sound, or install a browser for YouTube Music."
