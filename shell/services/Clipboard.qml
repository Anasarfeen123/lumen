pragma Singleton

// Clipboard history (cliphist) plus pins, for the overview's clipboard mode
// (Super+V).
//
//   history   newest first; image entries get real thumbnails (decoded into
//             $XDG_RUNTIME_DIR/lumen-clip, which is RAM and private to you)
//   pins      Alt+P pins / unpins; pinned items live in Lumen's state (text,
//             or a PNG copy), so they survive cliphist's own limits
//   use       Enter pastes into the app you were in · Ctrl+Enter pastes as
//             plain text · Alt+Enter only copies · Shift+Del removes
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root
    property var entries: []     // { id, text, isImage, thumb }
    readonly property var pins: Persist.data.clipPins ?? []
    readonly property string thumbDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-clip"
    readonly property string pinDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/clip-pins"
    property int thumbVersion: 0

    function refresh() { proc.running = false; proc.running = true; }

    // ── What kind of thing is it? (for icons, filters and masking) ──
    property string filter: "all"                 // all | link | code | image | text
    readonly property var filters: ["all", "link", "code", "image", "text"]
    function cycleFilter(d) { filter = filters[(filters.indexOf(filter) + d + filters.length) % filters.length]; }
    function kindOf(e) {
        if (e.isImage) return "image";
        const t = (e.text ?? "").trim();
        if (/^(https?:\/\/|www\.)\S+$/i.test(t)) return "link";
        if (/^[\w.+-]+@[\w-]+\.[\w.-]+$/.test(t)) return "email";
        if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(t) || /^(rgb|hsl|oklch)a?\(/i.test(t)) return "color";
        if (/^[~\/][^\s]*$/.test(t) && t.length > 1) return "path";
        if (/^-?[\d.,]+$/.test(t)) return "number";
        if (/^(sudo |\$ |git |dnf |pacman |apt |npm |cd |ls |systemctl |journalctl |flatpak |cargo |python3? |curl |wget |bash |sh |ssh |docker |kubectl |make |cmake )/.test(t)) return "command";
        // A long, spaceless token mixing 3+ character classes: probably a password or API key
        if (t.length >= 16 && !/\s/.test(t)) {
            const classes = [/[a-z]/, /[A-Z]/, /[0-9]/, /[^A-Za-z0-9]/].filter(r => r.test(t)).length;
            if (classes >= 3) return "secret";
        }
        if (/[{};]\s*$|^\s*(def|function|class|import|const|let|var|fn|pub|#include|return)\b|=>|\)\s*\{/m.test(t)) return "code";
        return "text";
    }
    function inFilter(kind) {
        if (filter === "all") return true;
        if (filter === "link") return kind === "link" || kind === "email";
        if (filter === "code") return kind === "code" || kind === "command" || kind === "path";
        if (filter === "text") return !["image", "link", "code", "command"].includes(kind);
        return kind === filter;
    }
    readonly property var glyphs: ({ image: "image", link: "link", email: "alternate_email", color: "palette", path: "folder",
                                     number: "tag", command: "terminal", secret: "key", code: "code", text: "notes" })
    readonly property var labels: ({ image: "Image", link: "Link", email: "Email", color: "Colour", path: "Path",
                                     number: "Number", command: "Command", secret: "Hidden — looks like a password", code: "Code", text: "" })

    // ── use ──
    // mode: "paste" (default) | "plain" | "copy"
    function use(id, mode) {
        const n = parseInt(id);
        if (mode === "plain")
            Quickshell.execDetached(["sh", "-c", 'cliphist decode "$1" | sed -e "s/<[^>]*>//g" | wl-copy --type text/plain', "sh", String(n)]);
        else
            Quickshell.execDetached(["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", String(n)]);
        if (mode !== "copy") pasteSoon();
    }
    function usePin(pin, mode) {
        if (pin.kind === "image") Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", pin.file]);
        else if (mode === "plain") Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | sed -e "s/<[^>]*>//g" | wl-copy --type text/plain', "sh", pin.text]);
        else Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", pin.text]);
        if (mode !== "copy") pasteSoon();
    }

    // Paste = send the app its paste shortcut once the overview has closed
    // and focus is back on it (terminals use Ctrl+Shift+V).
    readonly property var terminals: ["kitty", "org.neovim.nvim", "foot", "alacritty", "org.wezfurlong.wezterm", "com.mitchellh.ghostty", "konsole", "org.kde.konsole", "xterm", "lumen-dropterm"]
    function pasteSoon() { pasteTimer.restart(); }
    Timer {
        id: pasteTimer
        interval: 260
        onTriggered: {
            const cls = (Hyprland.activeToplevel?.lastIpcObject?.class ?? "").toLowerCase();
            const mods = root.terminals.includes(cls) ? "CTRL SHIFT" : "CTRL";
            Hyprland.dispatch(`hl.dsp.send_shortcut({ mods = "${mods}", key = "V" })`);
        }
    }

    // Deleting keeps a copy for a moment (in RAM, $XDG_RUNTIME_DIR) so Undo can
    // put it back; the next delete replaces it
    readonly property string undoFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-clip-undo"
    function remove(id) {
        Quickshell.execDetached(["sh", "-c", 'umask 077; cliphist decode "$1" > "$2" && cliphist list | grep -m1 "^$1	" | cliphist delete',
                                 "sh", String(parseInt(id)), undoFile]);
        entries = entries.filter(e => e.id !== id);
        Island.push({ kind: "halo", key: "halo:undo", priority: Island.priority.system, duration: 5000, force: true,
                      data: { key: "undo", icon: "undo", title: "Removed from the clipboard history", text: "", level: "asked", duration: 5000,
                              actions: [{ label: "Undo", icon: "undo", run: () => root.restoreRemoved() }] } });
    }
    function restoreRemoved() {
        Quickshell.execDetached(["sh", "-c", '[ -s "$1" ] && cliphist store < "$1"; rm -f "$1"', "sh", undoFile]);
        refreshSoon.restart();
    }
    Timer { id: refreshSoon; interval: 400; onTriggered: root.refresh() }

    // ── pins ──
    function isPinnedText(text) { return pins.some(p => p.kind === "text" && p.text === text); }
    function pin(entry) {
        if (entry.isImage) {
            const file = pinDir + "/" + Date.now() + ".png";
            pinProc.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && cliphist decode "$1" > "$2" && echo ok', "sh", String(parseInt(entry.id)), file];
            pinProc.pending = { kind: "image", text: "", file };
        } else {
            pinProc.command = ["cliphist", "decode", String(parseInt(entry.id))];
            pinProc.pending = { kind: "text" };
        }
        pinProc.running = true;
    }
    function unpin(index) {
        const p = pins[index];
        if (p?.kind === "image") Quickshell.execDetached(["rm", "-f", "--", p.file]);
        Persist.data.clipPins = pins.filter((_, i) => i !== index);
    }
    Process {
        id: pinProc
        property var pending: null
        stdout: StdioCollector {
            onStreamFinished: {
                const p = pinProc.pending;
                if (!p) return;
                if (p.kind === "text") { if (text !== "" && !root.isPinnedText(text)) Persist.data.clipPins = [{ kind: "text", text, file: "" }].concat(root.pins); }
                else if (text.trim() === "ok") Persist.data.clipPins = [p].concat(root.pins);
                pinProc.pending = null;
            }
        }
    }

    // ── history + thumbnails ──
    Process {
        id: proc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.entries = text.split("\n").filter(l => l.includes("\t")).slice(0, 200).map(l => {
                    const i = l.indexOf("\t");
                    const body = l.slice(i + 1);
                    const id = l.slice(0, i);
                    const isImage = /^\[\[ binary data/.test(body);
                    return { id, text: body, isImage, thumb: isImage ? root.thumbDir + "/" + id + ".png" : "" };
                });
                // Decode the newest images once (skips ones already there)
                const ids = root.entries.filter(e => e.isImage).slice(0, 30).map(e => e.id);
                if (ids.length) {
                    thumbs.command = ["sh", "-c", 'd=$1; shift; mkdir -p "$d" && chmod 700 "$d"; for id; do [ -s "$d/$id.png" ] || cliphist decode "$id" > "$d/$id.png"; done', "sh", root.thumbDir].concat(ids);
                    thumbs.running = true;
                }
            }
        }
    }
    Process { id: thumbs; onExited: root.thumbVersion++ }

    // ── "Copied" in the island ──
    // Only the size or kind is shown, never the content; nothing at all when a
    // password manager marks the copy secret (x-kde-passwordManagerHint).
    // One watcher for the whole shell: others (Lumen Link) listen to `changed`
    signal changed()
    Process {
        running: Persist.automates
        command: ["wl-paste", "--watch", "echo", "changed"]
        stdout: SplitParser { onRead: { copiedCheck.restart(); root.changed(); } }
    }
    Timer { id: copiedCheck; interval: 120; onTriggered: { copiedInfo.running = false; copiedInfo.running = true; } }
    Process {
        id: copiedInfo
        command: ["sh", "-c", 'types=$(wl-paste -l 2>/dev/null); printf "%s\n" "$types" | grep -qx "x-kde-passwordManagerHint" && { echo secret; exit; }; if printf "%s\n" "$types" | grep -q "^image/"; then echo image; else printf "text %s\n" "$(wl-paste -n 2>/dev/null | wc -m)"; fi']
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (!t || t === "secret" || Overview.open) return;          // the clipboard picker gives its own feedback
                if (t === "image") Island.push({ kind: "system", key: "copied", priority: Island.priority.system, duration: 1400, force: true,
                                                 data: { icon: "content_copy", title: "Copied", detail: "Image", tone: "normal" } });
                else {
                    const n = parseInt(t.split(" ")[1]) || 0;
                    if (n === 0) return;
                    Island.push({ kind: "system", key: "copied", priority: Island.priority.system, duration: 1400, force: true,
                                  data: { icon: "content_copy", title: "Copied", detail: n === 1 ? "1 character" : n + " characters", tone: "normal" } });
                }
            }
        }
    }
}
