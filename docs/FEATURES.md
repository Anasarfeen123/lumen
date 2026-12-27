# What Lumen does

Everything below is in the shipped desktop. Keys are the defaults; [SHORTCUTS.md](SHORTCUTS.md) has the full list.

**How to read the labels.** Most of this list has been built and used, but little of it has been checked end to end on a clean install; [FEATURE-AUDIT.md](FEATURE-AUDIT.md) has the evidence for each area.

- **Needs setup:** depends on an account, a phone, hardware or a service you add first. Without it the feature stays off or says what's missing.
- **Experimental:** works in the developer's setup but hasn't passed its own checks yet. Expect rough edges; don't rely on it.
- Unlabelled features are part of the core desktop.

## The Ribbon (the bar and the island)

- **One bar that adapts.** On an empty workspace it's three floating glass pills: workspaces, the island, and status. When windows are open the island stretches into one floating bar, the **Ribbon**, which carries more:
  - a **window strip**: this workspace's windows as icons after the app name (click to focus, middle-click to close);
  - **shoulders** either side of the island with only what's relevant now: now playing (with play/pause), your Focus mode or timer, your next event ("Standup · in 25 min"), and a warning when the computer has been struggling for a while;
  - **system stats**, if you want them always there (Settings → Bar & Island): a small CPU line and memory in use.
- **Peek:** hover a window icon or a workspace dot for live previews, each with its title, workspace, CPU and memory (the whole process tree) and what it's playing. Click to go there; middle-click closes.
- **The Dynamic Island** in the middle shows what's happening now:
  - a clock with a live equalizer while music plays;
  - now playing, which expands on hover: the cover out of focus behind it, a line that ripples while it plays (click or drag to seek), lyrics, shuffle, repeat, a sleep timer, where it plays, the mini player, and a click on the cover or the name opens the app. The mini player, the control centre, the lock screen and the desktop widget use the same buttons and line;
  - "play clair de lune" to Halo, or `/play`: finds the song on YouTube Music (with yt-dlp; only those words are looked up) and starts it in your music app;
  - notifications with actions, volume and brightness, Caps Lock and keyboard layout;
  - Wi-Fi, Bluetooth, chargers, screenshots and recording, timers, downloads, reminders and updates;
  - progress for long jobs: `lumen run -- make` shows a live bar, then ✓ or ✗ with the time taken.
- **Devices:** plug something in and the island knows what it is.
  - A device this computer has never seen (keyboard, mouse, headset, camera, phone, controller) gets a card with a **New** badge.
  - **Drives and SD cards** get a card with their name, size and format, plus **Open** and **Eject** (through udisks; "Safe to remove" when done).
  - **Displays** get a card with a clean name ("Dell U2723QE") and **Arrange**.
  - Everything else, and every disconnect, is a quiet one-line pill with the device's real name and icon.
- **Context:** hover the resting island while you work. In an editor or terminal it shows the project, its git branch and changes, and live CPU, GPU and memory; in a game, frame-relevant stats. During a presentation it holds notifications and keeps the screen awake.
- **Island gestures:** scroll to scrub the **Now timeline** (the last hour: notifications, devices, screenshots, and what's coming up; ←/→ step, Esc closes), or change the volume instead (Settings → Bar & Island → Scroll on the island); middle-click to play or pause, right-click for background apps.
- **App menu:** the focused app's name sits next to the workspaces. Click it (or press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Enter</kbd>) for window actions: float, maximise, fullscreen, pin, move to a workspace, screenshot, close, force quit.
- **Tray drawer:** apps running in the background (Discord, Steam, WARP…) collapse into one button. Their menus are drawn by Lumen inside the drawer. Right-click one of the icons in the bar for that app's own menu.
- **Workspace menu:** right-click a workspace for its windows: close one, send this window there, bring its windows here, swap the two, open an app here.

## Control centre and notifications (right sidebar)

- **Controls** (<kbd>Super</kbd>+<kbd>A</kbd>, or click the status pill):
  - **Wi-Fi and Bluetooth tiles:** the round icon switches the radio; the rest of the tile opens its list.
  - **Wi-Fi list**, grouped into Connected, Saved networks and Other networks, with "Connecting…", a password field in place (with show/hide), and **⋯** for Disconnect, Join or Forget. Ethernet is detected too.
  - **Bluetooth list:** your devices (with battery levels), then **Nearby** devices, searched for only while the list is open. Click one to pair it; it's trusted, so it reconnects by itself next time. **⋯** offers Disconnect and Forget.
  - **Up to four toggles**, chosen in Settings → Bar & Island: Focus, Caffeine, Night light, Power mode, Microphone, Airplane, Game mode, Dark, Glass, keyboard backlight, WARP or VPN. All of them, and the capture tools, are in the launcher.
  - Scroll on an app's icon or name in the bar for that app's volume; a sound preset per output (Settings → Sound).
  - Volume and brightness with live percentages, per-app volume, now playing, and the battery.
- **Notifications** (<kbd>Super</kbd>+<kbd>N</kbd>): one card per app. Busy apps collapse into a stack. Swipe to dismiss, or dismiss a whole app at once. There's a Do Not Disturb pill, and the panel is only as tall as what is in it.
- **Keyboard:** arrow keys move between toggles, Space toggles, Enter opens a tile's list, <kbd>Ctrl</kbd>+<kbd>Tab</kbd> switches tabs, Esc closes.

## Planner (left sidebar, <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>A</kbd>)

- **Weather** in one line under the date, from Open-Meteo, with no account; click it for the next days or to change the place. You type a city once; nothing is sent before that.
- **Agenda** in plain language: `fri 7pm Concert`, `tomorrow 9:30 Standup`, `6-7pm Gym @ Hall`, `every mon 10am Lab for 2h`. Click one to change it; deleting can be undone. The island reminds you first (when: Settings → Calendar & mail).
- **Your other calendars** (Google, Outlook, iCloud, any iCal link, or a file) show in the same list and in the month. Meetings have a **Join** button, in the agenda and in the reminder.
- **Mail** (*needs setup*: IMAP with an app password): new mail arrives in the island as it lands, with **Copy code** when it holds a sign-in code. The planner's Mail tab lists what's unread: open, reply, mark read, archive.
- **To-dos** under the agenda, as a list or a board. **Calendar** and **Week** (screen time) have their own tabs, and the scratchpad opens in Lumen Notes. Everything is stored in plain files under `~/.local/state/lumen`.

## Finding and switching

- **Overview** (tap <kbd>Super</kbd>): search apps, windows, settings and actions, ranked into groups as you type.
- **Tabs** (<kbd>Super</kbd>+<kbd>G</kbd>): put a window in tabs with the one you used last, or with the tabs already on that workspace; press it again to take that window out. <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>G</kbd> does every tiled window on the workspace. Windows opened from a tab join it. Click or scroll the tabs to switch, middle-click one to close it.
  - Maths (`=`), commands (`>`), the web (`?`) and timers (`timer 25m`, `stopwatch`).
  - Commands that take values: `volume 40`, `brightness 70`, `open project lumen` (editor and terminal in that folder), `close slack`, `kill <process>`.
  - Actions with their state: "Night light · On", "Do Not Disturb · Off"; every Settings page is searchable.
  - `ask …` sends a question straight to Lumen Halo.
  - Workspaces show live previews; drag a window onto one to move it.
- **Window layouts:** `save study` in search remembers the open apps, their places and each terminal's folder. Later just type `study`: windows already open move back into place, missing ones start, nothing is closed.
- **Games:** Steam, Heroic and Lutris games in search, or all of them with their covers and the time you played (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>G</kbd>). See Game mode below.
- **Dev** (Tools → Dev, or search "dev"): your dev servers and Docker or Podman projects with their ports, how long they've run and the memory they hold. Stop them in a click, start a stopped project again, or open one in the browser.
- **New mail:** with Aerion as your email app, the bar says how many mails came since you last looked. Lumen reads only Aerion's own count, never the mail.
- **Music between computer and phone:** the phone button in the player goes on with the song on the other one (*needs KDE Connect and yt-dlp*).
- **Straight to a site:** `yt`, `gh`, `wiki`, `maps`, `img`, `reddit`, `so`, `amazon` and your words. **Translate:** `tr good morning to tamil`.
- **Workspaces:** <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>←</kbd>/<kbd>→</kbd> moves between workspaces; add <kbd>Alt</kbd> to jump only between workspaces that have windows, wrapping from the last to the first.
- **Alt+Tab:** live previews in the order you last used windows. Release Alt to switch (a quick tap goes straight to the last window), press <kbd>Q</kbd> to close the selected window, or use <kbd>Alt</kbd>+<kbd>`</kbd> to cycle one app's windows. Minimised windows come last; picking one brings it back.
- **One key per app:** <kbd>Super</kbd>+<kbd>W</kbd>, <kbd>E</kbd> and <kbd>C</kbd> go to your browser, files and editor if they're open, and start them if not. Press again there for another window.
- **Resize mode** (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>S</kbd>): bare arrow keys resize the window until you press <kbd>Esc</kbd>.
- **Your own shortcuts:** in Settings → Mouse & keyboard → Keyboard & Gestures, click a shortcut and press other keys. It says so first if something else uses them. Arrows, 1…0, the mouse and laptop keys stay as they are.
- **Clipboard** (<kbd>Super</kbd>+<kbd>V</kbd>): text and image history with thumbnails.
  - Items are recognised: links, emails, colours (with a swatch), paths, numbers, commands, code. Filter chips (<kbd>Ctrl</kbd>+<kbd>←</kbd>/<kbd>→</kbd>) narrow the list.
  - Anything that looks like a password or token is masked, and password-manager copies are never stored.
  - <kbd>Enter</kbd> pastes into the app you were in, <kbd>Ctrl</kbd>+<kbd>Enter</kbd> pastes as plain text, <kbd>Shift</kbd>+<kbd>Enter</kbd> opens a link, <kbd>Alt</kbd>+<kbd>Enter</kbd> copies only, <kbd>Alt</kbd>+<kbd>P</kbd> pins.
- **Emoji** (<kbd>Super</kbd>+<kbd>.</kbd>).
- **What apps offer:** `private window` or `librewolf private` runs an app's own actions; right-click an app for all of them.
- **Time elsewhere:** `time in tokyo`, `nepal time` (worked out on this computer).
- **Money in rupees:** the calculator understands ₹, rs, lakh and crore, converts other currencies to ₹ (`50 USD`), and shows Indian grouping (₹1,23,456.78) with a lakh/crore reading.

## Drop Zone

Drag files to the right edge of the screen and a shelf slides out: **Send to phone**, **Copy** (as files), **Compress** (a .zip next to them), **Open with** (apps for that file type), **Move to** (Documents, Downloads, Desktop, Pictures, Projects; never overwrites), or **Keep on shelf** to park them at the edge and drag them out later.

## Notes (<kbd>Super</kbd>+<kbd>O</kbd>, new note <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>O</kbd>)

- **Plain Markdown files** in `~/Notes`, one per note — Obsidian, Markor or any editor opens them too. The planner's scratchpad line opens `Scratchpad.md` there.
- **The app:** notes newest first with pins on top, search inside every note, write in Markdown (Enter continues lists, <kbd>Ctrl</kbd>+<kbd>B</kbd>/<kbd>I</kbd>/<kbd>K</kbd>/<kbd>L</kbd> for bold, italic, link, checkbox) or read it formatted (<kbd>Ctrl</kbd>+<kbd>E</kbd>). Saves as you type; deleted notes wait in Recently deleted.
- **On your phone:** Settings → Notes sets up Syncthing — scan a code with Syncthing-Fork, accept the phone, and notes sync both ways, device to device, no cloud. A note changed on the phone updates in place; if you were editing it too, you choose which to keep.

## AmazeCC (your VIT timetable, attendance, marks and exams) · *needs setup*

- Through an AmazeCC API (your own on this computer by default); the VTOP login stays in the system keyring. Settings → AmazeCC: sign in, pick the semester, reminders and alerts.
- **The day:** the class you're in or the next one in the island (hover) and the Ribbon; today's classes in the planner, with holidays and "Monday Day Order" Saturdays from the academic calendar.
- **Reminders:** before each class (with the room), the evening before an exam and an hour before it — on your phone too, through Lumen Link.
- **Alerts:** a new mark, attendance slipping under (or near) the minimum with how many you can miss or need to attend, an exam scheduled or a seat allotted. Exams and holidays also appear in the Agenda.

## Lumen Link (your phone, via KDE Connect) · *needs setup*

- **Connects where Wi-Fi won't:** Settings → Phone notices networks that keep devices apart (hostels, campuses, cafés) and offers ways around it: connect by the phone's address, a USB cable with USB tethering, Bluetooth, or the phone's hotspot.
- **From anywhere:** with Tailscale on the phone and this computer (same account), Lumen gives KDE Connect the phone's address there by itself.
- The island announces your phone with its battery, warns when it's low, and tells you when a file arrives (Open / Show).
- **In the control centre:** your phone gets a tile. It opens to send files, the clipboard or part of the screen, look through the phone's files, ring it, and play, pause or skip what it's playing.
- **The other way round:** let the phone lock this computer, put it to sleep, play or pause, skip, or ask for a picture of the screen (off until you turn it on; KDE Connect → Run command). Music here can pause while the phone rings.
- **Phone as mouse and keyboard:** KDE Connect's Remote input, which Hyprland alone has no support for. Switch it on in Settings → Phone; this computer asks before the first use.
- Settings → Phone shows the battery and how it's linked. Ring, send a file, send the clipboard and send a screenshot are in the launcher. Phone notifications arrive in the notification centre.

## WhatsApp (through your WhatsApp Web session) · *needs setup, experimental*

Lumen is the interaction layer around WhatsApp; WhatsApp Web (Whatsie, or a web-app window) stays the account and does the sending.

- **Messages** are grouped per chat with the sender's photo or initial, a preview (if you allow it) and an unread count, with **Reply**, **Dismiss** and **Mute**. The island shows new messages and calls; the Ribbon shows "Arya · 2" or "3 in 2 chats".
- **Quick reply** (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>W</kbd>): pick a chat, type, confirm, and WhatsApp opens with your message filled in — **you press Enter there**. Lumen never sends anything itself.
- **Send to WhatsApp** from the Drop Zone, a screenshot card or search: text and links are filled in; files go on the clipboard to paste.
- **Search:** `wa arya`, `whatsapp unread` — chat names only, never message text.
- **Halo:** "tell Arya I'll send the build tonight" (or `/wa Arya: …`) shows a Send? card; "what did Arya say" and "catch me up on WhatsApp" use messages seen this session, only if you turn on Halo message context.
- **Settings → WhatsApp:** separate switches for the integration, notifications and the Ribbon; previews; which chats may interrupt each Focus mode; muted chats; a small name → number book.
- **What it can't do** (WhatsApp has no official API for personal accounts): mark chats read inside WhatsApp, answer calls (Answer brings WhatsApp forward), or see messages from before Lumen started watching. Messages are kept in memory only and never written to disk.

## Your server · *needs setup*

For a computer of your own that's always on, reached with an ssh key (best over [Tailscale](https://tailscale.com), which works from anywhere). Settings → Connections → Server.

- **How it's doing:** disk, memory, uptime and its Docker containers. The island speaks up only if something stays wrong for two checks: it's unreachable, a container stopped or is unhealthy, or the disk is nearly full.
- **Terminal and files** from the launcher: "server terminal", "server files" (in Dolphin).
- **Backups:** the folders from Backup & recovery and Lumen's own settings (never API keys), as browsable copies in `~/lumen-backups/`, readable only by you. Unchanged files take no extra room; the newest 14 copies stay. Every day if you like, while charging and not on a hotspot. `scripts/server.py restore <copy> <folder>` brings a folder back into `~/Restored`.
- **Shared folder:** `~/Shared` is the same on this computer, the server and your phone, and so are your notes, through Syncthing. On the server it runs in Docker without root, listens only on the Tailscale network, and keeps older versions of changed files.
- If your ssh key has a passphrase, Lumen asks for it once after each login.

## Backup & recovery

- **File backups:** pick a drive or folder in Settings → Backup & recovery; snapshots only copy what changed (hard links), progress shows in the island, and restores go to `~/Restored` so they never overwrite anything. Optional daily backups; plugging in your backup drive offers "Back up now" when one is due.
- **Cloud backups** (*needs setup*): to Google Drive, OneDrive, Dropbox, S3 or Nextcloud through rclone (from Fedora's repositories; you sign in in your browser). Only what changed is copied, nothing in the cloud is ever deleted, replaced files keep their previous version, and an encrypted (crypt) remote encrypts before anything leaves.
- **Lumen Recovery:** `lumen recovery` (works from a TTY) or the same page: back up and restore Lumen's settings (backed up daily at login), safe mode for the next login (no shell, a terminal with the recovery menu), a minimal Hyprland session, reset the generated theme, go back to an earlier version on a new git branch, logs and a health check. Nothing is deleted: old copies go to the trash.

## Lumen Halo (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd>) · *optional, needs setup*

The assistant built into the desktop. It's off until you choose where answers come from, and conversations are kept in memory only, never saved.

**The supported setup is text chat with a local model through [Ollama](https://ollama.com)**: nothing leaves your computer, and it's the path the automated checks cover ([tests/test_halo_baseline.py](../tests/test_halo_baseline.py)): streamed answers, the thinking / writing states, clear errors (Ollama not running, no models, a missing model, an answer cut off), Stop ending the model's work at once, and context sent only when its chip is on. Install Ollama, pull a model (Settings → Halo → Models can download one), then pick **This computer**.

- **Automatic model choice (local):** your smallest text model answers (it fits in video memory, so it's fast). The model loads in the background when you open Halo. Answers show their speed in tokens per second.
- **Think harder (local):** with Qwen 3.5 9B downloaded (Settings → Halo), a button under the last answer asks the same question again of that slower, more careful model. Expect up to a minute, longer on battery. It takes about 6 GB of memory while it works and gives it back a minute later. Not for questions with a picture.
- **Skills:** type `/` for the list: `/explain`, `/summarize`, `/eli5`, `/define`, `/fix`, `/rewrite formal`, `/translate spanish`, `/reply`, `/cmd …` (one shell command, explained), `/diagnose` (reads a system snapshot), `/commit` and `/review` (from your project's diff), `/clip`, `/error`, `/tests`, `/regex`, `/pr`, `/email`, `/shorter`, `/expand`, `/actions`, `/table`, `/ideas`, `/plan`, `/proscons`, `/compare`. They are prompt templates over the same chat; how good the answer is depends on your model.
- **At once, without a model:** `/remind 20 min stretch`, `/timer`, `/todo`, `/note`, `/event fri 7pm Concert`, `/calc`, `/find`, `/open`, `/play`, `/weather`, `/today`, `/missed`, `/battery`, `/tidy`, `/read`, `/remember`, `/clear`. The same works in words, typed or spoken: "add milk to my to-do list", "note that the key is under the mat", "google quickshell".
- **Context you choose:** Selection, Clipboard, Window, System and Project are chips. Nothing is read until its chip is on, and nothing is sent until you press Enter. One exception: a question about the computer itself ("will the battery last?") takes that figure along, and one about your to-dos, events or music takes those, only to a model on this computer.
- **With an answer:** Copy, **Insert** into the app you came from, **Save to notes**, **Retry**. Shell commands in an answer run in a terminal only after you confirm, and ones that delete or change things are flagged first.
- **Keyboard:** <kbd>Enter</kbd> sends, <kbd>Shift</kbd>+<kbd>Enter</kbd> adds a line, <kbd>↑</kbd> recalls earlier questions, <kbd>Ctrl</kbd>+<kbd>L</kbd> starts over, <kbd>Ctrl</kbd>+<kbd>R</kbd> retries, Esc closes.

**Experimental** (each needs its own checks before it can be relied on):

- **Other providers**, with your own key: Claude (Anthropic), OpenAI, Gemini, OpenRouter, Groq and Mistral; **your own server** (any OpenAI-compatible endpoint: LM Studio, llama.cpp, vLLM, LocalAI, Jan); and **Smart**, which picks a model per question from the free tiers you've added keys for and this computer. With a cloud provider, what you ask and any context you attach leave your computer; free tiers may use it for training.
- **Your notes:** "what is a deadlock from my notes", `/notes`, or the My notes chip: Halo answers from your own notes, slides and textbooks and names the page; press it to open the PDF there ([Study](STUDY.md#ask-your-notes)).
- **The internet:** say "look up …", type `/web`, turn on the Web chip, or press **Look it up** under an answer. Halo searches, reads the best pages, answers, and lists where it's from. Settings → Halo → Internet can let it do that by itself when an answer changes with time (news, prices, versions), or never. Works without an account; a free Tavily key or your own SearXNG allows more searches ([setting one up](CONFIGURATION.md#your-own-search)). Without a model, `/web` shows what it found.
- **Vision:** the Screen chip, `/screen`, `/window`, circle to search (<kbd>Super</kbd>+<kbd>Z</kbd>) and images in files need a model that reads images. Circle to search reads text, links and QR codes, translates and opens Google Lens without one.
- **Without a model** Halo still does settings, several at once (`dark theme, volume 40 and open files`), sums and conversions, the weather, translations, games, layouts, one app's volume (`mute spotify`) and `undo that`.
  - **Several things that change your day:** "find a free hour tomorrow evening, add gym and remind me 15 minutes before". Halo looks at your events, linked calendars and classes, shows the whole list, and does it once you press **Do it**. **Undo** takes it all back. "Find a free hour tomorrow" by itself lists when you're free.
  - **It takes what you mean:** "it's too bright", "my eyes hurt", "I can't hear anything" (it finds out why), "the internet is slow" (it finds where it stops), "I'm going to sleep", "study for 45 minutes", "stop notifications for an hour". Typing slips are put right ("trun on do not distrub").
  - **It follows on:** "a bit more", "too much", "again", "turn it back on", "never mind".
  - **Teach it:** "when I say study time, turn on do not disturb and volume 20". "My phrases" lists them; "forget the phrase study time".
  - **With a model:** an answer can end with a button for one harmless thing (brightness, volume, a theme, a timer, a song…). Nothing happens until you press it.
- **Files and PDFs:** `/pdf`, `/file`, `/rename` (you apply, with undo), `/quiz`.
- **Voice:** talk to Halo (<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>H</kbd>, needs an ear: Settings → Halo → Recognition gets Parakeet, 660 MB, on the processor; whisper.cpp works too). Your words show as you speak, and it waits when a sentence is plainly unfinished. It answers out loud while the answer is still being written, with one of four natural voices (Settings → Halo; about 200 MB, offline).
- **Off until you turn them on** (Settings → Halo): memory, follow-up listening, and the card below.
- **Memory** you control (Settings → Halo lists and forgets it), plus calendar and email context, college and WhatsApp context.
- **"While you were away":** what you missed, when you come back. Ask any time with "what did I miss", "brief me", "wrap up my day" or "how's my computer?".

## Capture

- **One overlay for everything** (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>S</kbd>). The screen freezes, so menus and tooltips can be captured too. Click a window, drag an area, or press <kbd>Enter</kbd> for the whole screen. While you drag there's a size readout and a loupe; <kbd>Space</kbd> moves the area, <kbd>Shift</kbd> keeps it square. <kbd>Tab</kbd> changes what you make:
  - **Picture**, with an optional 3 or 10 second timer;
  - **Mark up:** a picture that opens straight in the editor (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>E</kbd>);
  - **Record** (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>R</kbd>; again to stop): silent, with the computer's sound, or with your microphone. A countdown first, then a thin frame round the area that isn't in the video;
  - **Copy text**, read on your machine (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd>);
  - **Scrolling:** one long picture of something you scroll.
- **At once:** <kbd>PrtSc</kbd> the screen, <kbd>Alt</kbd>+<kbd>PrtSc</kbd> the window, <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>R</kbd> records the screen.
- **Markup editor:** arrow, box, pen, marker, text, numbered steps, hide (coarse blocks that can't be read back) and crop, with undo. The original is kept; the marked copy is saved beside it and copied.
- **Finished recordings** land in the island with a preview: play, copy the file, trim. Right-click the timer to pause.
- **Captures** (<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>PrtSc</kbd>): every picture and recording. Play a recording, drag its ends to trim, make a GIF, copy, move to the Bin.
- **Colour picker:** <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd>.

## Terminal and editor

- **Claude and Codex in the bar:** a ring while one works; a dot and its name when it finished or asks you something, whichever workspace it's on. Click it, or press `Super+Y`, to go there. Several: click for the list. Nothing to set up, and nothing is read from your conversations.
- **A project in one window:** `work shop` in search opens Neovim, Claude and the dev server together, and it comes back after a restart. [How it works](EDITOR.md#a-project-in-one-window)
- **Agents on their own copies:** `Ctrl+Alt+W` starts Claude on a git worktree, so two agents can't overwrite each other.
- **Projects from search:** type a project's name, or `claude lumen`, `codex lumen`, `nvim lumen`, `zed lumen`, `term lumen` to start that program there. The one you worked in last comes first. Right-click (or the Menu key) lists them all.
- **Servers and containers from search:** `ports` shows what you have running and in which project; Enter opens it in the browser. `kill 3000` ends whatever holds that port, after a second Enter. `podman` (or `docker`) lists containers with logs, shell, start and stop. `ssh` lists the hosts in your SSH config.
- **Neovim that works like Zed**, only inside Lumen: Zed's keys, One Dark, panels, autosave, language servers fetched when needed. Your own Neovim config stays as it is. [Keys and details](EDITOR.md)
- **Claude Code and Codex built in:** a panel for each, send the selected lines, see Claude's edits as a diff, and files they change reload by themselves.
- **kitty:** Claude or Codex in a split with one shortcut, tabs that show which agent is working and which is waiting, a project chooser, a question before you close something that's running, scrollback you can search, a notification when a long command ends.

## Calm and focus

- **Focus modes**, each with a checklist of exactly what it does:
  - Do Not Disturb;
  - **Deep work:** notifications held, wallpaper dimmed, screen kept awake, and a 25/5 Pomodoro in the island;
  - **Study:** 50/10 cycles, and the planner opens;
  - Work (apps you allow still get through), Game (effects off, performance power mode), Sleep (quiet and warm light).
  Work and Sleep can run on a schedule, and <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>N</kbd> cycles through the modes.
- **Evening:** after local sunset the accent warms a little, motion calms, and banners are briefer (Settings → Appearance → Adapt to the time of day).
- **Soften bright windows** (Settings → Display, off by default): after sunset the screen turns down while it's mostly white.
- **Night light** by hand, from sunset to sunrise (calculated on your machine), or at custom hours.
- **Battery saver by itself** (Settings → Power): unplugged at 30 % (or 20, 50, never), the power mode goes to Saver, the laptop's screen to 60 Hz, blur off and moving wallpapers still. Plugging in brings it all back. It waits during games, and choosing another power mode yourself turns it off until you next unplug.
- **Wallpapers:** pick, favourite, shuffle, or add your own pictures and videos; dim or blur them, let them drift with the workspaces, or change by themselves. Videos stop for games, a full screen and (unless you say otherwise) the battery.
- **Lumen's own wallpapers:** 40 pictures, drawn once at your screen's size and kept (Settings → Wallpaper → Draw them; *needs numpy and Pillow*). The silks, glows and night skies can move (Let it move): the graphics chip draws them live, sharp on any screen, at a calm, slow or lively pace. They rest under tiled windows, a full screen, games, the lock screen and, unless you say otherwise, on battery.
- **Theme from the wallpaper:** a light picture gets your light theme, a dark one your dark theme (Appearance → Change theme by itself).
- **Wallpaper by time of day:** dawn, day, dusk and night slots.
- **Idle:** dim, lock, screen off and sleep, all adjustable. Sleep can be limited to battery only. A Lumen session running on another TTY never suspends the laptop.

## Look and feel

- **Desktop widgets** (off at first): clock (large, stacked or a dial), weather, music, today's agenda and to-dos, a month, and processor, memory and battery rings. Search for "arrange desktop widgets", or right-click a widget: drag to move (it snaps to edges, the centre and a grid), drag the corner or scroll to resize, change its style, remove or add. Weather takes the colours of the sky, music those of the cover. They stay on the wallpaper, behind windows.
- **Theme engine:** every colour is computed in OKLCH from the tokens, and every combination passes a contrast check. Themes: Dark, Dusk, Midnight, OLED, Light, Paper. Accents: Rose, Ember, Lime, Jade, Ion, Sky, Iris, Orchid, or taken from your wallpaper, with a style (Exact, Adaptive, Subtle, Mono), an intensity, a glass level and an animation speed.
- **Your apps match:** Dolphin, Kate, Okular, Ark and other Qt/KDE apps use a generated Lumen colour scheme, the Darkly style and your icon theme, only inside Lumen; Plasma and your own settings are untouched. Kitty and starship follow the theme too.
- **Dolphin:** right-click → Lumen: ask Halo about the files, send them on WhatsApp, keep them on the shelf, set a picture as the wallpaper, copy the text in it, or open a folder to work in. Bigger picture previews unless you chose your own size.
- **The window for choosing files** (uploads, Save as…) has Lumen's colours and icons and shows pictures as pictures. How you arrange it is remembered. Only inside Lumen (`scripts/picker-look.sh`).

## Lock screen and security

- **Lock screen:**
  - a big clock with now playing, battery, calendar and notification counts (never their content);
  - macOS-style transitions;
  - the wallpaper blurs away while you type, and leans a little with the pointer
  - a glowing avatar (Settings → Lock screen → picture).
- **Login screen** (Settings → Lock & security, *needs SDDM*): the same as the lock screen, with your wallpaper, clock and colours, a session chooser (<kbd>F1</kbd>), sleep and power. One admin password puts it in, one takes it away. Without SDDM, Plasma's login screen gets your wallpaper.
- **Face ID** (Gaze, *needs a supported camera*): the lock screen, Passwords and locked apps, and, if you turn them on, admin prompts and `sudo` in a terminal. Your password always works. On battery the camera starts only when you press <kbd>F2</kbd>, unless you choose otherwise. In the dark the lock screen can light your face.
- **Locked apps:** choose apps that stay covered until it's you, previews included. It keeps people beside you out; it isn't encryption.
- **Passwords and sign-in codes** (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>K</kbd>, *needs `python3-pykeepass`*): one KeePass file, on this computer only, that KeePassXC and the KeePass apps on phones open too. In LibreWolf and Firefox the entries for the site you're on come first, by its address, and Lumen warns you before typing one into a different site. In private windows and other apps it goes by the window's title. <kbd>Enter</kbd> copies the password (cleared after 30 seconds), <kbd>Ctrl</kbd>+<kbd>Enter</kbd> types name and password for you, <kbd>Ctrl</kbd>+<kbd>T</kbd> copies the code, <kbd>Ctrl</kbd>+<kbd>N</kbd> adds one. Codes can be read from a QR on the screen, Google Authenticator's export included, and a browser's passwords from its CSV. It's hidden from screenshots and screen sharing.
- **Passkeys** (*needs `scripts/passkey-setup.sh on` once*): save and use them from Passwords in the browser. They're in the same file, so KeePassXC and KeePassDX can use them too. Turn them on in Passwords → Settings.
- **Admin prompts:** Lumen is the polkit agent, and draws a clear card saying what's asking.
- **Settings → Security:** firewall, SSH, Secure Boot, disk encryption, SELinux and recent logins at a glance (read-only).

## Settings (<kbd>Super</kbd>+<kbd>I</kbd>)

Twenty-four pages in five groups, all searchable; the sidebar scrolls and keeps your page in view.

- **Personalise:** Appearance (themes, accents, glass, icons, sounds), Wallpaper, Bar & Island, Windows (gaps, corners, borders, animation speed, layouts), Default apps (browser, files, editor, terminal, system monitor).
- **Connections:** Network, Bluetooth, Lumen Link (your phone).
- **Devices:** Sound (including your music app), Display, Keyboard & Gestures (read live from the config), Mouse & touchpad (pointer speed, acceleration, tap to click, natural and scroll speed, palm rejection, key repeat, layouts), Power (modes, charge limit, idle).
- **Focus & privacy:** Notifications (Focus, schedules, per-app rules), Lock screen, Face ID, Security.
- **System:** Halo, Backup & recovery, System (hardware, CPU/GPU/NVIDIA, memory, disks, battery health), Updates (one button for system packages, Flatpak apps, Claude Code, Codex, npm, uv and crates.io tools, Neovim from bob, and Aeri; apps can update by themselves, system packages always ask), **Advanced** (config files, a health check, logs, reload, rebuild, safe resets), About.

## Little things

- **Draw on the screen** (<kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>D</kbd>): pen, highlighter, line, arrow, box, circle, text, eraser and a pointer that fades. Hold still at the end of a stroke and it straightens. <kbd>W</kbd> gives a board, <kbd>K</kbd> keeps the ink while you use your apps, <kbd>S</kbd> takes a picture with it.
- **Scratchpads:**
  - <kbd>Super</kbd>+<kbd>S</kbd> for general use;
  - <kbd>Super</kbd>+<kbd>`</kbd> for a drop-down terminal;
  - <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>M</kbd> for music, which starts YouTube Music (as a Brave Origin / Brave / Chrome web app) or Spotify if it's empty.
- **Game mode** (<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>G</kbd>, or by itself when a game starts): effects and notifications off, top power mode, and with a mouse plugged in, the touchpad off and the mouse without acceleration. It sees Steam, Heroic, Lutris and Minecraft games, puts everything back afterwards, and keeps the time you played.
  - Settings → Apps → Games: what it does, what's filling the memory, a launch line for Steam;
  - <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>G</kbd> shows processor, graphics and memory in a corner.
- **Music app:** Aeri (once ytm-rs), Spotify or YouTube Music, in its own scratchpad. Aeri follows Lumen's colours.
- Battery charge limit, keyboard backlight and zoom (<kbd>Super</kbd>+<kbd>=</kbd> and <kbd>Super</kbd>+<kbd>−</kbd>).
- **Hybrid GPUs:** the integrated GPU renders; `lumen-dgpu <app>` runs one app on the discrete GPU.
- **Scroll shortcuts** (one grammar: Super moves you, +Shift carries the window, +Ctrl is the system, +Alt is finer):
  - <kbd>Super</kbd>+scroll: workspaces · +<kbd>Shift</kbd>: carry the window along · <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>Alt</kbd>+scroll: only workspaces with windows;
  - <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+scroll: cycle this workspace's windows;
  - <kbd>Ctrl</kbd>+<kbd>Super</kbd>+scroll: volume · +<kbd>Shift</kbd>: brightness · <kbd>Super</kbd>+<kbd>Alt</kbd>+scroll: zoom;
  - <kbd>Super</kbd>+middle-click: float / tile · <kbd>Ctrl</kbd>+<kbd>Super</kbd>+middle-click: play / pause.
- **More keys:** <kbd>Super</kbd>+<kbd>H</kbd> minimise (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>H</kbd> shows them), <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd> float, size and centre, <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+arrows swap windows, <kbd>Super</kbd>+<kbd>Home</kbd>/<kbd>End</kbd> first / last busy workspace, <kbd>Super</kbd>+<kbd>Backspace</kbd> back to the last workspace, <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>Return</kbd> floating terminal, <kbd>Super</kbd>+<kbd>R</kbd> run a command, <kbd>Super</kbd>+<kbd>X</kbd> Drop Zone shelf, <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>Space</kbd> ask Halo about the screen, <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>W</kbd> send the clipboard to WhatsApp.
- **Hot corners:** top-left for the overview, top-right for the control centre.
- **Gestures:**
  - 4 fingers up or down for the overview, left or right for workspaces;
  - 3 fingers to move a window, pinch out for fullscreen and in to float or tile it;
  - with a key held: Alt + 3 fingers resizes, Super + 3-finger pinch zooms the screen, Super + 3 fingers up / down opens the scratchpad / drop-down terminal, Super + 4 fingers left / right visits only workspaces with windows.
