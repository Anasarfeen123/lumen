# Developing Lumen

## Run it in a window

```sh
~/.config/lumen/bin/lumen-session
```

Run this inside any Wayland desktop and Lumen opens nested in a window. Nested sessions:

- live-reload the shell when you save a file (`LUMEN_DEV=1`);
- never start session-wide services (portals, idle, the polkit agent);
- never run automations that change shared settings.

For screenshots from a script, create a headless output:

```sh
export HYPRLAND_INSTANCE_SIGNATURE=<the nested instance>
hyprctl output create headless LUMENTEST
grim -o LUMENTEST shot.png
```

## Useful hooks (only with `LUMEN_DEV=1`)

```sh
qs ipc --pid <pid> call notifyTest add "App" "Title" "Body"   # a local notification; never touches D-Bus
qs ipc --pid <pid> call polkit mock                           # preview the admin prompt
qs ipc --pid <pid> call aiTest mock                           # a streamed demo answer, no network
qs ipc --pid <pid> call plannerTest event "fri 7pm Concert"
qs ipc --pid <pid> call clipTest pins
LUMEN_SETTINGS_APP=1 qs -p ~/.config/lumen/shell/lock-preview.qml   # the lock screen in a window
```

## Conventions

- **Tokens only.** Take colours, sizes and durations from `Theme`, never literals.
- **Icons** are Material Symbols ligature names. Check a new one renders as a single glyph (for example with `hb-shape`).
- **Don't name a property `top`, `left`, `right` or `bottom`**: they clash with anchor lines.
- **Services never draw; modules never run commands.**
- **Root actions** go in a `scripts/*-admin.sh` helper with validated arguments, run through `pkexec`.
- **Keybinds** carry a `"Section: Label"` description. Run `scripts/gen-shortcuts.py` to refresh `docs/SHORTCUTS.md`.
- **Hyprland config:** check it with `Hyprland --verify-config -c hypr/hyprland.lua`.
- **Shell scripts:** check them with `shellcheck -S warning`.

See [CONTRIBUTING.md](../CONTRIBUTING.md) for pull requests.

## Update and interaction checks

Run `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v`.
Updater integration tests create local Git repositories and isolated state;
they never fetch the real remote or update your installed checkout. They cover
validation, partial build recovery, rollback, concurrent callers and edits,
and retaining stashed work. Updates validate Python/shell syntax, Lua syntax
when `luac` is installed, theme contrast and a complete theme build in a staged
revision before changing the installed files. Only the validated commit is
applied. Failed live builds restore the previous code and generated theme;
if recovery is blocked by local changes, the saved recovery point remains.

With PySide6 installed, the suite also exercises keyboard/pointer input and
the real Qt accessibility interfaces of the shared controls. With Quickshell
installed, it checks native popup state, rapid reopen, focus ownership,
outside-dismissal state and reduced-motion lifetime offscreen. Halo's content
is compiled using a floating window in that check because the offscreen
platform has no layer-shell backend. Neither test starts the desktop shell.
Both offscreen shells run under a private `dbus-run-session`, so they never
touch your desktop's polkit agent or notifications. A failure or hang names the
step it reached and flags known environment problems, such as Quickshell or
PySide6 built against a different Qt than the one installed (rebuild or update
them; PySide6 then fails to import and its tests skip with the real error).
`LUMEN_QA_TIMEOUT` raises the limit on a slow machine.

Halo's baseline, text chat with a local model through Ollama, has its own
checks (`tests/test_halo_baseline.py`) against a mock Ollama
(`tests/mock_ollama.py`): streaming, loading states, errors, Ollama stopped,
an answer cut off mid-stream, Stop closing the model's connection, and context
sent only with its chip. They run the real `Ai` service and `scripts/ai.sh`.
`LUMEN_LIVE_OLLAMA=1` also asks your real local Ollama one question. Other
providers, voice, vision, the agent and memory are experimental and not covered.

In a nested Wayland session, also check:

- Open Halo, Controls, Planner and a bar menu in turn: the previous transient
  surface closes, including when switching during its exit animation.
- Escape closes the model menu first. In Halo, it stops active speech or a
  request before closing the panel; closing keeps an unsent draft.
- Navigate Halo's model menu with arrows, Tab, Shift+Tab, Home/End and Enter;
  long lists scroll and remain within the screen.
- Escape dismisses bar popups and returns focus to their trigger. Clicking
  outside dismisses them without moving focus back from the clicked app.
- Repeat with reduced motion and on each attached monitor. Offscreen tests
  cannot verify compositor grabs, window masks or physical monitor placement.
