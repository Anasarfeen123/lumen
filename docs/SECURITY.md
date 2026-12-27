# Security and privacy

Lumen runs with your user's permissions. The few things that need root are separate, readable scripts, and each one asks for your password every time.

## What runs as root

Only through `pkexec`, so polkit asks for your password each time. Each helper accepts a fixed set of validated arguments:

| Helper | Accepts | Does |
|---|---|---|
| `scripts/power-admin.sh` | `charge-limit 60…100` | Sets the battery charge limit and keeps it across reboots (one tmpfiles entry) |
| `scripts/gaze-admin.sh` | `liveness on/off`, `threshold 0.05…0.95`, `debug on/off`, `sudo on/off`, `prompts on/off` | Edits Gaze's `[liveness]` section and its "confirm" switch. For `sudo` and `prompts`, adds or removes one marked block in `/etc/pam.d/sudo` or `/etc/pam.d/polkit-1`. Keeps a one-time backup, then restarts `gazed` |
| `scripts/update-admin.sh` | `upgrade` | Runs your package manager's full upgrade (`dnf`, `pacman`, `apt-get` or `zypper`) |

The installer uses `sudo` only for your package manager and, if you ask, for one login-screen entry.

## Face ID

- **Where it works:** the lock screen, and Passwords and locked apps if you use them. Admin prompts and `sudo` are off until you turn them on in Settings → Face ID; a match there still waits for your Enter, so a program can't use your face while you happen to look at the screen. It is never used to log in.
- **Your password always works** alongside it.
- **The camera starts only on intent:** a key, the pointer, or opening the lid. On battery it doesn't start by itself unless you choose that; press <kbd>F2</kbd>.
- **The anti-photo check (liveness)** is Gaze's setting and your choice. Lumen never changes it for you.

## Passwords and codes

- **One KeePass file** (KDBX 4) that you can open with other KeePass apps. Lumen has no server and sends it nowhere. If it sits in a folder you sync, it goes where that folder goes, still encrypted.
- **Your master password can't be recovered.** Without it the file can't be opened.
- The open file is only in the memory of `scripts/vault.py`. It locks after a few minutes, with the screen, and on sleep.
- A copied password isn't kept in the clipboard history and is cleared after 30 seconds.
- **Unlocking with your face** keeps the master password in your login keyring, which is open while you're logged in. A program running as you could read it there. Leave it off if that matters to you.
- **Which site you're on** is read from the tab list that Firefox and LibreWolf save every 15 seconds, when you open Passwords over them. Only the address of the tab you're looking at is used, and it isn't stored. A page opened in the last few seconds, or a private window, isn't in that list, so then only the window's title is compared: look at the address yourself before typing a password.
- **Passkeys** (off until you turn them on) are kept in the same file. To the browser, Lumen is a USB security key; each use waits for your press in the panel, and a site that wants to know it's you gets your face, master password or login password checked first. The browser says which site is asking.
- Passkeys need `/dev/uhid`, opened for whoever is at the screen by `scripts/passkey-setup.sh on` (with sudo; `off` takes it back). Any program you run could then make a virtual input device too, a pretend keyboard for example. Leave it off if you don't use passkeys.
- **Phone as mouse and keyboard** (off until you turn it on in Settings → Phone): once you've allowed it, your paired phone can click and type anything you can.
- Keeping sign-in codes beside passwords is handy, but one unlocked file then holds both.

## Locked apps

A locked app is covered until it's you. This keeps people beside you out of a window. It is not encryption, and it doesn't stop programs running as you.

## Letting your phone control this computer

Off until you turn it on. A paired phone can then lock, sleep, play or pause, skip, and ask for a picture of the screen, and nothing else (`scripts/link.sh remote`). It works while this computer is locked too: a picture then shows the lock screen.

## Admin prompts

Lumen is the session's polkit agent. polkit itself checks the password (or your face, if you turned that on), and Lumen only draws the prompt and passes your typed text through. The prompt takes exclusive keyboard focus, so nothing you type there reaches another app. "Details" shows the exact action being authorised.

## What goes online

Nothing goes online until you set it up:

| Feature | When | What's sent |
|---|---|---|
| Weather | After you type a city | The city name, once, to Open-Meteo's geocoder; then its coordinates, every 30 minutes |
| Lumen Halo, Claude | Only when you press Enter | Your question, plus the selection or screenshot, but only if you turned those chips on |
| Lumen Halo, Ollama | Only when you press Enter | Nothing leaves your computer |
| Lumen Halo, looking things up | When you ask it to, or by itself if you chose "When it helps" | The question you typed (and the one before it, for "how tall is it?"), to [Tavily](https://tavily.com) or your own SearXNG; if neither answers, to Wikipedia, GitHub and Stack Exchange. Then the pages it found are opened, like a browser without cookies would. Never your selection, files, notes or screen |
| WhatsApp | Never by Lumen | Lumen only reads notifications WhatsApp Web already shows and opens chats with text filled in; you send. Message text stays in memory, never on disk |
| Calendars | After you add a link | A normal download of that link, from whoever hosts it |
| Mail | After you add an account | Your address and app password, over TLS, to your own mail server. Mail text stays in memory; the password is in a mode 600 file |
| Lyrics | Only while the expanded player is open (Settings → Sound) | The song's artist, title, album and length, to lrclib.net |
| Halo model downloads | Only when you press Download in Settings → Halo | The model name, to Ollama's registry (the same one `ollama pull` uses) |
| Updates | Every 6 hours in a real session | Your package manager's normal metadata check |

- Sunrise and sunset are calculated on your machine.
- OCR (copy text from the screen) runs locally with Tesseract.
- There is no telemetry.

## Your AI key

- Stored in `~/.local/state/lumen/ai/anthropic.key`, mode 600, outside the git repository.
- Written only when you paste it into Settings → Halo → Models. It's never shown again.
- Handed to `curl` on standard input, never as a command-line argument (which other processes could read).
- Conversations live in memory only.

## What Halo reads on the web

Web pages are written by strangers, and a page can try to give a model instructions. Halo tells the model to use pages only as reference, an answer that used the web never gets an action button, and commands in it run only if you press Run and confirm. Search results that point into your own network are not opened. Check the listed sources for anything that matters.

## Data on disk

Everything Lumen keeps is in `~/.local/state/lumen` (plain JSON and Markdown files) and `$XDG_RUNTIME_DIR`, which is RAM and cleared at logout. Clipboard image thumbnails live in `$XDG_RUNTIME_DIR/lumen-clip` (mode 700).

## Reporting a problem

Please open a private security advisory on the repository instead of a public issue.
