# Troubleshooting

Start with the logs:

```sh
cat ~/.cache/lumen-session.log              # Hyprland session
cat $XDG_RUNTIME_DIR/lumen-startup.log      # things started at login
qs log --pid "$(pgrep -n -x qs)"            # the shell
Hyprland --verify-config -c ~/.config/lumen/hypr/hyprland.lua
```

### Lumen doesn't start / black screen
- Check `Hyprland --version`: Lumen needs **0.56+**.
- Check that `qs --version` works (Quickshell).
- On hybrid laptops, try `LUMEN_DGPU=off` in `~/.config/lumen/session.env`.

### Icons show as words ("battery_full")
The Material Symbols font is missing. Re-run `./install.sh`; the fonts step fetches it.

### The shell disappeared or restarted
Quickshell restarts itself after a crash, and the report is in `~/.cache/quickshell/crashes/`. To reload by hand, press <kbd>Ctrl</kbd>+<kbd>Super</kbd>+<kbd>R</kbd>.

### Notifications don't appear
Only one program can own the notification service. If another desktop's shell is running (another TTY, for example), Lumen mirrors its notifications instead: they show without action buttons. Log out of the other session to give Lumen the service.

### File pickers or screen sharing fail in Flatpak apps
The desktop portal needs `graphical-session.target`, which `lumen-session.target` starts. Check with:

```sh
systemctl --user status lumen-session.target xdg-desktop-portal
```

### My laptop sleeps while I'm using another desktop
Fixed: idle steps now skip any session that isn't on screen. If you're on an old checkout, `git pull` and log in again.

### The drop-down terminal or music key does nothing
They are <kbd>Super</kbd>+<kbd>`</kbd> and <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>M</kbd>. Some keyboard layouts have no plain backtick key: give the terminal other keys in Settings → Mouse & keyboard → Keyboard & Gestures. The music scratchpad opens the app chosen in Settings → Sound.

### Face ID never recognises me
Settings → Face ID → Details shows Gaze's per-step scores. On ordinary RGB webcams the anti-photo check (liveness) often fails; turning it off is your choice (Settings → Face ID). Your password always works.

### Qt apps don't match the colours
Install `qt6ct`, then log in again. Lumen styles Qt only inside its own session.

### An update broke the system
On Btrfs, Settings → Updates keeps a read-only copy of the system from just before each update, in `/.lumen-restore` (the last two). Your files in `/home` aren't part of it and don't change.

1. **Try the older kernel first.** Hold <kbd>Shift</kbd> or press <kbd>Esc</kbd> while starting, and pick the second entry. Many graphics problems end there.
2. **One package:** `sudo dnf history` lists the updates; `sudo dnf history undo last` takes the last one back.
3. **The whole system** (Fedora's layout: the system is the subvolume `root`). From a terminal, a text console (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F3</kbd>) or a live USB:

```sh
sudo ls /.lumen-restore                                    # pick a date
sudo mount -o subvolid=5 "$(findmnt -nvo SOURCE /)" /mnt
sudo btrfs subvolume snapshot /mnt/root/.lumen-restore/DATE /mnt/root-new
sudo mv /mnt/root /mnt/root-broken && sudo mv /mnt/root-new /mnt/root
sudo reboot                                                # and start the kernel you had then
```

From a live USB, mount the disk's partition instead of asking `findmnt`. Once all is well, `root-broken` can go (`btrfs subvolume delete`, its nested copies first).
