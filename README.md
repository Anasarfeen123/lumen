<div align="center">

<img src="assets/lumen.svg" width="96" alt="Lumen logo: a glowing white pill on a dark squircle">

# Lumen

**A calm, capable desktop for Hyprland.**
Extremely capable underneath. Extremely simple on the surface.

[![Hyprland 0.56+](https://img.shields.io/badge/Hyprland-0.56%2B-58E1FF?style=flat-square)](https://hyprland.org)
[![Quickshell](https://img.shields.io/badge/shell-Quickshell-f9a779?style=flat-square)](https://quickshell.org)
[![Fedora · Arch · Debian/Ubuntu · openSUSE](https://img.shields.io/badge/distros-Fedora%20·%20Arch%20·%20Debian%2FUbuntu%20·%20openSUSE-9aa1a9?style=flat-square)](docs/INSTALL.md)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-eef1f4?style=flat-square)](LICENSE)

[Install](#install) · [Tour](#a-quick-tour) · [Shortcuts](docs/SHORTCUTS.md) · [Documentation](#documentation) · [Showcase page](https://anasarfeen123.github.io/lumen/showcase/)

<br>

<img src="docs/showcase/img/01-desktop.jpg" alt="The Lumen desktop: a floating glass bar with the Dynamic Island in the middle, over Neovim and a terminal">

</div>

<br>

Lumen turns Hyprland into one coherent desktop: a floating glass bar with a **Dynamic Island** at its heart, a control centre and a planner, an Alt+Tab switcher, a lock screen with Face ID, a settings app, and Lumen Halo, an assistant that can run entirely on your machine. It all comes from one design system, so it looks and moves like a single product.

## Highlights

<table>
<tr>
<td width="50%" valign="top">

### The island
One pill at the top of the screen tells you what just happened: music, notifications, volume, timers, downloads, recording, a drive or keyboard you just plugged in. It grows only as much as the moment needs, then settles back into a clock.

</td>
<td width="50%"><img src="docs/showcase/img/10-island-states.jpg" alt="Six island states"></td>
</tr>
<tr>
<td><img src="docs/showcase/img/04-control-centre.jpg" alt="Control centre"></td>
<td valign="top">

### Two sidebars
**Controls** (<kbd>Super</kbd>+<kbd>A</kbd>): Wi-Fi and Bluetooth (pair nearby devices in one click), four toggles you choose, per-app volume and media.
**Notifications** (<kbd>Super</kbd>+<kbd>N</kbd>): grouped by app, swipe to dismiss.
**Planner** (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>A</kbd>): your day: classes, agenda (“fri 7pm Concert”) and to-dos, with the weather in one line.

</td>
</tr>
<tr>
<td valign="top">

### Everything is one keystroke away
Tap <kbd>Super</kbd> to search apps and windows, do maths, run commands or start a timer. <kbd>Alt</kbd>+<kbd>Tab</kbd> shows live previews in the order you used them. The clipboard (<kbd>Super</kbd>+<kbd>V</kbd>) keeps images, pins favourites and pastes straight into the app you were in.

</td>
<td><img src="docs/showcase/img/03-overview.jpg" alt="Overview and search"></td>
</tr>
<tr>
<td><img src="docs/showcase/img/19-halo.jpg" alt="Lumen Halo, ready for a question"></td>
<td valign="top">

### Lumen Halo
An optional assistant built into the desktop (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd>). Select an error and ask, or type `/` for skills: `/diagnose` reads a system snapshot, `/cmd` writes a command you can run after confirming, `/commit` drafts a commit message from your diff. Halo is off until you pick a provider. The supported, tested setup is a **local model through Ollama**, so nothing leaves your machine. Nothing is sent until you press Enter, and conversations are never saved. Ask it to look something up and it reads the web and shows its sources.

Everything else Halo can do is **experimental**: cloud providers and Smart routing, screen and vision, voice and memory. [What's tested and what isn't](docs/FEATURES.md#lumen-halo-supershiftspace--optional-needs-setup).

</td>
</tr>
<tr>
<td valign="top">

### Calm and secure by default
Focus modes (Work, Game, Sleep) on a schedule. Night light that follows the sunset. A lock screen with widgets and **Face ID** for the lock screen, your passwords and the apps you lock (for admin prompts and `sudo` only if you say so). Admin password prompts drawn by the desktop itself.

</td>
<td><img src="docs/showcase/img/09-lock-screen.jpg" alt="Lock screen"></td>
</tr>
</table>

### And lately
- **For developers:** see in the bar which Claude or Codex is working and which wants you, open a project with editor, agent and dev server in one go, open any project in Claude, Codex, Neovim or Zed from search, see what's listening on which port, and manage containers and SSH hosts. [More](docs/FEATURES.md#terminal-and-editor)
- **Terminal and editor:** a Neovim with Zed's keys, colours and panels, with Claude Code and Codex beside the code. Only inside Lumen; your own config stays as it is. [How it works](docs/EDITOR.md)
- **Desktop tools:** every screenshot and recording in one place (trim, GIF, mark up), a temporary file shelf, a cancellable file queue, a storage explorer, named colour swatches and a meeting tray. [How to use them](docs/TOOLS.md).
- **The Ribbon:** with windows open the island stretches into one bar: your windows, now playing, your next event, a call on air, battery time left, and **Peek** (hover for live previews with CPU and memory).
- **WhatsApp** (experimental, needs setup), through your own WhatsApp Web session: messages in the island and Ribbon, quick reply (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>W</kbd>), "Send to WhatsApp", and Halo drafts ("tell Arya I'll send the build tonight"). Lumen never sends; you press Enter.
- **Drop Zone:** drag files to the right edge to send, compress, open with, move or ask Halo.
- **Lumen Link** (needs KDE Connect on your phone): your phone over KDE Connect even on hostel/campus Wi-Fi (Bluetooth network set up automatically, internet stays on Wi-Fi), clipboard from your phone. Send files, browse the phone's, control its music, or let it lock this computer.
- **Passwords and sign-in codes** in one KeePass file on your computer, with your face or a master password (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>K</kbd>).
- **Calendars and mail:** your calendars in the planner with Join buttons, and new mail in the island with sign-in codes ready to copy.
- **Draw on the screen** (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>D</kbd>): shapes that straighten themselves, a board, and ink that can stay while you work.
- **Meeting notes:** a summary, decisions and to-dos of any online call, written on your computer; mark a moment, or catch up on what you missed. [How it works](docs/TOOLS.md#meeting-notes)
- **The island, deeper:** synced lyrics, a scrubbable Now timeline of the last hour, Meeting mode, battery forecast.
- **Your server:** its health, a terminal and its files, daily backups to it, and one folder shared by laptop, server and phone (over Tailscale and Syncthing).
- **Backups & recovery:** hard-link snapshots to a USB drive; `lumen recovery` from a TTY.
- **Everyday:** every laptop key with feedback, money in ₹ (`$100`, `2 lakh / 12`), screen time and focus in the planner, Halo summarising PDFs and renaming files (you apply).

## A quick tour

| | | |
|:-:|:-:|:-:|
| <img src="docs/showcase/img/05-notifications.jpg" alt="Notifications grouped by app"><br>Notifications | <img src="docs/showcase/img/06-planner.jpg" alt="Planner with agenda and to-dos"><br>Planner | <img src="docs/showcase/img/08-switcher.jpg" alt="Alt+Tab with live previews"><br>Alt+Tab |
| <img src="docs/showcase/img/18-settings-appearance.jpg" alt="Settings, Appearance page"><br>Settings | <img src="docs/showcase/img/14-wallpapers.jpg" alt="Wallpaper picker"><br>Wallpapers | <img src="docs/showcase/img/11-cheatsheet.jpg" alt="Searchable list of shortcuts"><br>Every shortcut (<kbd>Super</kbd>+<kbd>/</kbd>) |
| <img src="docs/showcase/img/36-snap-layouts.jpg" alt="Six window layouts to choose from"><br>Snap layouts (<kbd>Super</kbd>+<kbd>K</kbd>) | <img src="docs/showcase/img/12-power-menu.jpg" alt="Power menu"><br>Power menu | <img src="docs/showcase/img/15-password-prompt.jpg" alt="Administrator password prompt"><br>Admin prompt |
| <img src="docs/showcase/img/07-halo-plan.jpg" alt="Halo listing three things to do with one Do it button"><br>Halo: several steps, one yes | <img src="docs/showcase/img/22-halo-web.jpg" alt="Halo answering from the web with its sources"><br>Halo looks things up | <img src="docs/showcase/img/13-passwords.jpg" alt="Passwords with sign-in codes"><br>Passwords and codes |
| <img src="docs/showcase/img/16-calendar.jpg" alt="The planner's calendar with linked calendars"><br>Your calendars | <img src="docs/showcase/img/17-phone.jpg" alt="The phone in the control centre"><br>Your phone | <img src="docs/showcase/img/21-ink.jpg" alt="Drawing on the screen"><br>Draw on the screen |
| <img src="docs/showcase/img/20-device-card.jpg" alt="A display announced by the island"><br>Device alerts | <img src="docs/showcase/img/32-whatsapp-island.jpg" alt="A WhatsApp message in the island"><br>WhatsApp | <img src="docs/showcase/img/26-drop-zone.jpg" alt="Drop Zone at the right edge"><br>Drop Zone |

More in the [feature guide](docs/FEATURES.md) and the [showcase page](https://anasarfeen123.github.io/lumen/showcase/).

## Install

```sh
git clone https://github.com/Anasarfeen123/lumen.git ~/Projects/lumen
cd ~/Projects/lumen
./install.sh --dry-run   # see every step and command first; changes nothing
./install.sh             # guided: explains each step and asks before doing it
```

- **Distributions:** Fedora 44+ (primary), Arch and derivatives, Debian / Ubuntu and derivatives, openSUSE Tumbleweed.
- **Needs:** Hyprland **0.56 or newer** (Lumen's config is Lua) and Quickshell.
- **How it installs:** packages come from your distribution's repositories. Fonts and the cursor are optional downloads from their official projects. Nothing is ever piped into a shell.
- **Undo:** `./uninstall.sh` removes it and leaves your packages alone.

Details and troubleshooting: **[docs/INSTALL.md](docs/INSTALL.md)**.

### Try it without installing
Inside any Wayland desktop, `bin/lumen-session` runs Lumen in a window, so nothing about your current setup changes.

## Essential shortcuts

| | |
|---|---|
| Tap <kbd>Super</kbd> | Search apps, windows, maths, commands |
| <kbd>Super</kbd>+<kbd>A</kbd> · <kbd>Super</kbd>+<kbd>N</kbd> | Control centre · Notifications |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>A</kbd> | Planner: agenda, to-dos, calendar, weather |
| <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>←</kbd>/<kbd>→</kbd> | Previous / next workspace that has windows |
| <kbd>Alt</kbd>+<kbd>Tab</kbd> | Switch windows |
| <kbd>Super</kbd>+<kbd>V</kbd> | Clipboard history |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd> | Lumen Halo (assistant) |
| <kbd>Super</kbd>+<kbd>Z</kbd> · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>H</kbd> | Circle to search · Talk to Halo (tap, or hold to talk) |
| <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>R</kbd> · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>.</kbd> | Read the selection aloud · Stop Halo talking |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>S</kbd> · <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd> | Screenshot a region · Copy text from the screen |
| <kbd>Super</kbd>+<kbd>`</kbd> · <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>M</kbd> | Drop-down terminal · Music |
| <kbd>Super</kbd>+<kbd>L</kbd> · <kbd>Super</kbd>+<kbd>I</kbd> | Lock · Settings |
| <kbd>Super</kbd>+<kbd>/</kbd> | Every shortcut |

All 126 shortcuts and the gestures: **[docs/SHORTCUTS.md](docs/SHORTCUTS.md)**.

## Documentation

| | |
|---|---|
| [Install](docs/INSTALL.md) | Supported distributions, what the installer does, starting Lumen, uninstalling |
| [Features](docs/FEATURES.md) | Everything Lumen does, area by area |
| [Desktop checklist](docs/DESKTOP-CHECKLIST.md) | A manual end-to-end pass over the core desktop in a real session |
| [Feature audit](docs/FEATURE-AUDIT.md) | First-pass status, test evidence, gaps, and Halo reliability review |
| [Shortcuts](docs/SHORTCUTS.md) | Every key and gesture (generated from the config) |
| [Configuration](docs/CONFIGURATION.md) | Settings app, the `lumen` command, local overrides, themes |
| [Architecture](docs/ARCHITECTURE.md) | How the pieces fit: tokens, Hyprland Lua, the Quickshell shell |
| [Security & privacy](docs/SECURITY.md) | What runs as root, Face ID's limits, AI keys, what goes online |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Common problems and fixes |
| [Development](docs/DEVELOPMENT.md) | Test sessions, live reload, dev hooks, contributing |
| [Design](DESIGN.md) | The design system and every decision behind it |

## Credits

Built on [Hyprland](https://hyprland.org) and [Quickshell](https://quickshell.org). Inspired by the depth of [end-4's illogical-impulse](https://github.com/end-4/dots-hyprland). Icons are [Material Symbols](https://fonts.google.com/icons), the pointer is [Bibata](https://github.com/ful1e5/Bibata_Cursor), weather comes from [Open-Meteo](https://open-meteo.com), and Face ID uses [Gaze](https://gaze.gundulabs.com).

## License

Lumen is free software under the [GNU General Public License v3.0](LICENSE): you may use, study, share and modify it; shared modifications stay under the same license.
