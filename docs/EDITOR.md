# Terminal and editor

Inside Lumen, `nvim` is Lumen's own Neovim: Zed with Vim mode on, in a terminal, with Claude Code
and Codex in the side panel. Your `~/.config/nvim` isn't touched. `NVIM_APPNAME=nvim nvim` runs it,
and removing the `env NVIM_APPNAME` line from `kitty/kitty.conf` makes it the default again.

It needs Neovim 0.12 or newer. The first start downloads its plugins. Opening a file in a new
language downloads that language's server, as Zed does; ones you already have are used as they are.

## A project in one window

`lumen work shop` (or `work shop` in search, or Ctrl+Alt+O then Alt+W in the terminal) opens the
project with Neovim, Claude beside the code, and its dev server in a second tab. If it's already
open, you go to it.

- The server's command comes from the project (`dev` or `start` in package.json, or Django's
  manage.py). It runs the project's own code, so the first time you're asked, and can change it;
  after that it starts by itself, until the project's scripts change.
- After a restart, *Reopen what you had open?* brings the whole window back: your files, the server,
  and Claude in the conversation it was in.

## Agents that don't get in each other's way

Ctrl+Alt+W starts Claude on a copy of the project, on its own branch (a git worktree); with Shift,
Codex. In search: `copy shop`. The copy starts from your last commit, without uncommitted changes or
ignored files such as `node_modules` and `.env`. Claude asks what to do with the copy when you leave.
Codex's is in `.copies` beside your projects: it's removed if nothing changed, otherwise you're
shown how to merge or drop it.

## Neovim

`nvim .`, or `nvim` in a project, brings back the files you had open, with the project panel on the
left and a terminal below. `nvim file` opens just the file.

| Keys | |
|---|---|
| Ctrl+P · Ctrl+Shift+P | Files · every command, with its key |
| Ctrl+Shift+F · Ctrl+Shift+O | Search the project · symbols in this file |
| Ctrl+Shift+E · Ctrl+Shift+G · Ctrl+Shift+B | Project panel · git panel · outline |
| Ctrl+\` · Ctrl+? | Terminal · agent (again: back to the code) |
| Ctrl+Alt+B · Ctrl+Alt+Y | Hide the agent · hide every panel |
| Ctrl+Tab · Ctrl+PageUp/PageDown · Alt+1–9 | Open files · tabs |
| gd · gy · gI · gA · gh | Definition · type · implementation · references · what is this |
| g. · cd · Ctrl+Shift+I | Fixes · rename · format |
| ]d [d · ]c [c | Next and previous problem · change |
| gl · gL · ga | A cursor on the next match · previous · every match |
| Ctrl+/ · Alt+↑/↓ | Comment · move the line |
| Space | A short menu of the rest |

These are Zed 1.33's own keys. As in Zed's Vim mode, Ctrl+B, F, D, U, E, O, R and W stay Vim's.

Also from Zed: files save a second after you stop typing, formatting is on request (on save for Rust,
Go and a few others), who-wrote-this shows beside the line, and the colours are One Dark and New
Darcula Light, following the desktop's light or dark mode. Ctrl+K Ctrl+T switches to Lumen's colours.

### Claude and Codex

| Keys | |
|---|---|
| Ctrl+? | Open the panel, or move between it and the code |
| Space a c · Space a x | Claude · Codex (or click the names) |
| Ctrl+> | Add this file, or the selected lines, to the prompt |
| Ctrl+Enter | Ask about them |
| Space a f | Send this file's errors to be fixed |
| Space a y · Space a n | Accept · refuse the change Claude is showing |

Claude Code connects to the editor by itself: it sees the open file, the selection and the errors,
and its edits open as a side-by-side diff. Files either agent changes reload within a second. If you
have unsaved typing in the same file, autosave stops and says so rather than overwrite.

Your own changes go in `nvim/lua/local.lua` (git-ignored), read last.

From search (Super): `claude <project>`, `codex <project>` or `nvim <project>` opens it there directly.

## kitty

Lumen's `kitty/kitty.conf` adds to your `~/.config/kitty/kitty.conf`.

| Keys | |
|---|---|
| Ctrl+Alt+C · Ctrl+Alt+X | Claude · Codex beside you, in this folder (with Shift: in a tab) |
| Ctrl+Alt+W | Claude on its own copy of the project (with Shift: Codex) |
| Ctrl+Alt+E | This folder in Neovim |
| Ctrl+Alt+O | Choose a project: Enter for a shell, Alt+W everything, Alt+N Neovim, Alt+C Claude, Alt+X Codex |
| Ctrl+Shift+P · Ctrl+Shift+F | Every command, with its key · find in the output |
| Ctrl+C | Copies if text is selected, otherwise interrupts |
| Ctrl+Shift+Enter · \\ · - | Split · to the right · below |
| Ctrl+Shift+arrows · Ctrl+Shift+Z · Ctrl+Shift+W | Move between splits · zoom one · close it |
| Ctrl+Shift+T · Ctrl+Tab | New tab in this folder · next tab |
| Ctrl+Shift+H · Ctrl+Shift+G | Read the scrollback in Neovim · the last command's output |
| Ctrl+Shift+PageUp/PageDown | Previous and next prompt |
| Ctrl+Shift+O | Open a `file:line` from the output in Neovim |

On a tab, a ring means Claude or Codex is working there and a dot that it's finished or something wants
you. Closing a window asks first while a program is running in it. A file link in the output opens in
Neovim when you click it. Only the first shell of a window shows the fastfetch greeting.

A command that ran over
20 seconds sends a notification if you're looking elsewhere. While Neovim is in a window, Zed's
shortcuts go to it instead of kitty.

Programs in the terminal can ask kitty for two things only: changing the margin round their own text,
and bringing a tab or split to the front (how the bar takes you to an agent).
