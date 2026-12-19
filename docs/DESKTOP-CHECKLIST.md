# Everyday desktop checklist

A manual end-to-end pass over the core desktop, in a real Lumen session on real
hardware. The automated tests run offscreen and can't see the compositor,
layer-shell surfaces, input grabs, the lock screen or a real login. This list
covers that gap. Run it after an update, before a release, or after touching
the shell's core.

**Before you start**

- Save your work: the lock, restart and log-out steps interrupt the session.
- Note the version: `git -C ~/.config/lumen describe --always --dirty`.
- Run the health check: Settings → Advanced → Check. Write down anything that
  isn't green; it explains failures later.
- Keep a terminal open. When something fails, save the logs before you retry:
  `~/.config/lumen/scripts/doctor.sh shell-log ~/lumen-shell.log` and
  `~/.config/lumen/scripts/doctor.sh journal ~/lumen-journal.log`.

Mark each line ✅ pass, ❌ fail (add what you saw), or ➖ not applicable.

## 1. Login

| # | Do | Expect |
|---|---|---|
| 1.1 | Log out (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>Super</kbd>+<kbd>Esc</kbd>) and log in to the Lumen session | The desktop appears with the bar and wallpaper, and no error card in the island |
| 1.2 | Time it from pressing Enter to the bar being visible | Write down the time; compare it with the last run |
| 1.3 | `cat $XDG_RUNTIME_DIR/lumen-startup.log` | No failed services that matter to you |
| 1.4 | Check that apps follow the theme: open Dolphin or Kate, and kitty | Lumen colours, not defaults |
| 1.5 | Log out, then log in to another session (Plasma, if installed), then back | Plasma has no Lumen colours left behind; Lumen comes back unchanged |

## 2. Bar and island

| # | Do | Expect |
|---|---|---|
| 2.1 | Empty workspace | Three glass pills: workspaces, island, status |
| 2.2 | Open two windows | The island stretches into the Ribbon, with the app name and its window icons |
| 2.3 | Click a window icon; middle-click another | Focuses it; closes it |
| 2.4 | Hover a window icon or workspace dot | A Peek preview with title and workspace, and it goes away when you move off |
| 2.5 | Click the app name (App menu) | Its menu opens; Esc closes it and focus returns to the app |
| 2.6 | Play music | Now playing shows in the island; play/pause works from it |
| 2.7 | Plug in a USB drive or headphones | The island says what it is, once |
| 2.8 | Open the tray drawer | Background apps (Discord, Steam…) are there; their menus open and work |
| 2.9 | Scroll on the island | The Now timeline (or volume, per Settings → Bar & Island) |
| 2.10 | With a second monitor attached | A bar on each, and island content on the right one |
| 2.11 | Fullscreen a video | The bar hides; it comes back after leaving fullscreen |

## 3. App search (overview)

| # | Do | Expect |
|---|---|---|
| 3.1 | Tap <kbd>Super</kbd> | The overview opens with the cursor in search, within a moment |
| 3.2 | Type `fire` and press Enter | Firefox (or your browser) launches, and the overview closes |
| 3.3 | Type part of an open window's title | The window is listed; Enter focuses it |
| 3.4 | Type `bluetooth` | The Bluetooth settings page is offered |
| 3.5 | Type `2+2*3` and `$100` | `8`, and a ₹ conversion |
| 3.6 | Type nonsense (`qqqxz`) | An empty state, not an error |
| 3.7 | Esc; then the top-left hot corner | Closes; the corner opens it again |
| 3.8 | <kbd>Alt</kbd>+<kbd>Tab</kbd> with three windows | Live previews in most-recent order; releasing Alt switches |

## 4. Notifications

| # | Do | Expect |
|---|---|---|
| 4.1 | `notify-send "Test" "Hello from the checklist"` | A banner in the island, once |
| 4.2 | `notify-send -u critical "Critical" "Stays"` | It stays until you dismiss it |
| 4.3 | <kbd>Super</kbd>+<kbd>N</kbd> | Both are in the list, grouped per app |
| 4.4 | Swipe one right; clear all (<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>N</kbd>) | Gone, and they stay gone |
| 4.5 | Turn on Do Not Disturb, then `notify-send "Quiet"` | No banner; it's in the list afterwards |
| 4.6 | Turn Do Not Disturb off | Banners again |
| 4.7 | A notification with an action (a browser download, say) | The action button works |

## 5. Controls (control centre)

| # | Do | Expect |
|---|---|---|
| 5.1 | <kbd>Super</kbd>+<kbd>A</kbd>, or the top-right corner | The control centre opens; arrows move between toggles |
| 5.2 | Wi-Fi off, then on | Really disconnects and reconnects (`nmcli general` agrees) |
| 5.3 | Open the Wi-Fi list and join a network | Networks are listed; a password prompt appears when needed |
| 5.4 | Bluetooth off/on; open its list | It agrees with `bluetoothctl show`; a paired device connects |
| 5.5 | Volume slider and the volume keys | Changes the output you're hearing; feedback in the island |
| 5.6 | Switch the output device (speakers ↔ headphones) | Sound moves |
| 5.7 | Brightness slider and keys | The screen dims and brightens |
| 5.8 | Night light | The screen warms; turning it off restores it |
| 5.9 | Power profile, if shown | `powerprofilesctl get` agrees |
| 5.10 | Open Controls, then the planner (<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>A</kbd>), then Halo, then a bar menu | Each closes the one before; nothing stays stuck open |

## 6. Settings

| # | Do | Expect |
|---|---|---|
| 6.1 | <kbd>Super</kbd>+<kbd>I</kbd> | Settings opens on the last page |
| 6.2 | Search `wallpaper` in Settings | Goes to the page |
| 6.3 | Change the accent, then the theme (light ↔ dark) | Shell, apps and kitty follow within a few seconds |
| 6.4 | Change a switch (e.g. Bar & Island → Announce workspace changes), close Settings and reopen | The change is kept and takes effect |
| 6.5 | Restart the shell (section 8), then reopen Settings | Still kept |
| 6.6 | Visit every page in the sidebar once | Each opens without a blank page or a frozen window |
| 6.7 | Settings → Advanced → Check | The same result as before you started, or better |

## 7. Lock and unlock

| # | Do | Expect |
|---|---|---|
| 7.1 | <kbd>Super</kbd>+<kbd>L</kbd> | The lock screen appears at once on every monitor, with nothing from the desktop showing through |
| 7.2 | Type a wrong password | A clear "wrong password" and you can try again; no lockout after one try |
| 7.3 | Type the right password | Unlocks; your windows and focus are where they were |
| 7.4 | Lock, then press volume and media keys | They work on the lock screen |
| 7.5 | Lock, then try <kbd>Super</kbd>+<kbd>Enter</kbd>, <kbd>Alt</kbd>+<kbd>Tab</kbd>, the overview and the hot corners | Nothing opens behind the lock |
| 7.6 | With Face ID set up: lock and look at the camera | Unlocks; the password still works if you look away |
| 7.7 | Leave it idle until the idle lock (Settings → Lock screen) | Dims, then locks; unlock works |
| 7.8 | Suspend (close the lid), resume | The lock screen is up before the desktop is visible; unlock works |
| 7.9 | Lock while a notification arrives | Lock-screen notifications follow your Lock screen settings |

## 8. Restart and recovery

| # | Do | Expect |
|---|---|---|
| 8.1 | `lumen reload` | Theme and config reload; the shell stays up |
| 8.2 | Simulate a shell crash: `pkill -KILL -f '^qs -p .*/lumen/shell$'` | The bar returns within a few seconds and the island says the shell restarted |
| 8.3 | After 8.2: open the overview, Controls and Settings | All work; settings unchanged |
| 8.4 | Reboot and log in | Same as section 1; your settings and wallpaper are kept |
| 8.5 | `lumen recovery` from a TTY (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F3</kbd>) | The recovery menu opens; leave without changing anything |

Don't kill the shell more than four times within five minutes: the supervisor
gives up after five crashes in that window (by design).

## Record the result

Put the date, version, machine and any ❌ lines with their logs in
[FEATURE-AUDIT.md](FEATURE-AUDIT.md). Move an area from "unverified" to
"checked manually" only when every applicable line in its section passed.
