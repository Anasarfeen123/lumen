-- ── Keybinds ─────────────────────────────────────────────────────────────────
-- Mirrors illogical-impulse muscle memory where it makes sense. Shell actions
-- use hl.dsp.global("lumen:<name>") so Quickshell receives them directly.
-- Every bind carries "Section: Label" — the cheatsheet (Super+/) reads these
-- live from Hyprland, so it can never drift from what is bound here. Settings →
-- Keyboard gives an action other keys by its "Section: Label": renaming one here
-- loses that choice.

local bin = LUMEN_ROOT .. "/bin"
local scripts = LUMEN_ROOT .. "/scripts"
local ipc = bin .. "/lumen-shell-ipc"            -- this session's shell only

-- Default apps: your choice in Settings → Default apps first, then Lumen's
-- own list (the first one that's installed)
local A = LM.apps or {}
local function launch(choice, fallbacks)
    local first = (choice and choice ~= "") and ("'" .. choice .. "' ") or ""
    return bin .. "/lumen-launch " .. first .. fallbacks
end
local terminal    = (A.terminal and A.terminal ~= "") and A.terminal or "kitty"
local fileManager = launch(A.files, "dolphin nautilus 'kitty -e yazi'")
local browser     = launch(A.browser, "brave-origin brave-browser firefox chromium")
local editor      = launch(A.editor, "code codium zed kate")
local taskManager = launch(A.monitor, bin .. "/lumen-monitor plasma-systemmonitor 'kitty -e btop'")

-- key(keys, dispatcher, label[, opts]); label=nil is another way to do the action
-- above it and stays out of the sheet. See hypr/keys.lua: Settings can change these.
local keys = require("keys")
local key = keys.key
local function group(name) keys.section = name end
local exec, global = hl.dsp.exec_cmd, hl.dsp.global

-- ── Apps ──
group("Apps")
key("SUPER + Return", exec(terminal), "Terminal")
key("SUPER + T", exec(terminal))
key("CTRL + ALT + T", exec(terminal))
-- Goes to the app if it's open; press again there for another window
local jump = require("jump")
key("SUPER + E", jump.to(A.files, { "dolphin", "nautilus" }, fileManager), "Files")
key("SUPER + W", jump.to(A.browser, { "brave-origin", "brave-browser", "firefox", "chromium" }, browser), "Browser")
key("SUPER + C", jump.to(A.editor, { "code", "codium", "zed", "kate" }, editor), "Code editor")
key("CTRL + SHIFT + Escape", exec(taskManager), "Task manager")
key("CTRL + SUPER + V", exec("pavucontrol"), "Volume mixer")
-- Overview & search: tap Super (release without another key) — like ii
key("SUPER + SUPER_L", global("lumen:overviewTap"), "Overview & search", { release = true, fixed = true })
key("SUPER + Space", global("lumen:overview"), "Search")
key("SUPER + V", global("lumen:clipboard"), "Clipboard history")
key("SUPER + period", global("lumen:emoji"), "Emoji picker")
key("SUPER + I", global("lumen:settings"), "Settings")
key("SUPER + O", global("lumen:notes"), "Notes")
key("SUPER + SHIFT + O", global("lumen:notesNew"), "New note")

-- ── Halo ──
group("Halo")
key("SUPER + SHIFT + Space", global("lumen:ai"), "Halo")
key("SUPER + Z", global("lumen:lens"), "Circle to search")
-- Talk to Halo: a tap listens until you pause; hold it to talk (push-to-talk)
key("SUPER + ALT + H", exec(ipc .. " converse press"), "Talk to Halo (tap or hold)")
key("SUPER + ALT + H", exec(ipc .. " converse release"), nil, { release = true, with = true })
key("SUPER + ALT + R", exec(ipc .. " halo handle 'read this'"), "Read the selection aloud")
key("SUPER + ALT + period", exec(ipc .. " voice stop"), "Stop talking or listening")
group("Apps")
key("CTRL + SUPER + A", global("lumen:amazecc"), "AmazeCC")
key("SUPER + SHIFT + W", global("lumen:inbox"), "Messages")

-- ── Windows ──
group("Windows")
key("SUPER + Q", hl.dsp.window.close(), "Close window")
key("ALT + F4", hl.dsp.window.close())
key("SUPER + SHIFT + ALT + Q", exec("hyprctl kill"), "Force-kill (click a window)")
key("SUPER + ALT + Space", function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    hl.dispatch(hl.dsp.window.center())
end, "Float / tile")
key("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), "Fullscreen")
key("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }), "Maximise")
key("SUPER + ALT + P", hl.dsp.window.pin(), "Keep on all workspaces")
group("Tools")
key("CTRL + SUPER + C", global("lumen:captions"), "Live captions")
key("CTRL + SUPER + SHIFT + T", global("lumen:reopenClosed"), "Reopen the app you just closed")
key("CTRL + SUPER + F", global("lumen:findPointer"), "Find the pointer")
key("CTRL + SUPER + D", global("lumen:draw"), "Draw on the screen")
key("CTRL + SUPER + P", global("lumen:pip"), "Picture in picture")
group("Windows")
key("SUPER + U", hl.dsp.window.pseudo(), "Pseudo-tile")
key("SUPER + J", hl.dsp.layout("togglesplit"), "Flip split")
key("SUPER + ALT + Return", global("lumen:appMenu"), "Menu of the focused app")
key("SUPER + ALT + T", global("lumen:tray"), "Background apps (tray)")
key("SUPER + SHIFT + G", exec(bin .. "/lumen transparency toggle"), "Window transparency")
-- Caps Lock indicator: passes the key through, then the shell reads the LED
key("Caps_Lock", global("lumen:capsLock"), nil, { transparent = true, non_consuming = true, ignore_mods = true })

-- ── Arrange: focus, move, resize, tabs ──
group("Arrange")
key("SUPER + K", global("lumen:snap"), "Snap layouts")
key("SUPER + left",  hl.dsp.focus({ direction = "left" }),  "Focus ← → ↑ ↓")
key("SUPER + right", hl.dsp.focus({ direction = "right" }))
key("SUPER + up",    hl.dsp.focus({ direction = "up" }))
key("SUPER + down",  hl.dsp.focus({ direction = "down" }))
key("SUPER + SHIFT + left",  hl.dsp.window.move({ direction = "left" }), "Move window ← → ↑ ↓")
key("SUPER + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
key("SUPER + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
key("SUPER + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))
key("CTRL + SUPER + SHIFT + right", hl.dsp.window.move({ workspace = "r+1", follow = true }), "Take window to next / previous workspace", { fixed = true })
key("CTRL + SUPER + SHIFT + left",  hl.dsp.window.move({ workspace = "r-1", follow = true }))
key("CTRL + SUPER + SHIFT + up",    hl.dsp.window.move({ monitor = "u" }), "Send window to the monitor above / below", { fixed = true })
key("CTRL + SUPER + SHIFT + down",  hl.dsp.window.move({ monitor = "d" }))
key("SUPER + ALT + left",  hl.dsp.window.resize({ x = -40, y = 0, relative = true }), "Resize window ← → ↑ ↓", { repeating = true })
key("SUPER + ALT + right", hl.dsp.window.resize({ x = 40, y = 0, relative = true }),  nil, { repeating = true })
key("SUPER + ALT + up",    hl.dsp.window.resize({ x = 0, y = -40, relative = true }), nil, { repeating = true })
key("SUPER + ALT + down",  hl.dsp.window.resize({ x = 0, y = 40, relative = true }),  nil, { repeating = true })
key("SUPER + Semicolon",  hl.dsp.layout("splitratio -0.1"), "Resize split", { repeating = true, fixed = true })
key("SUPER + Apostrophe", hl.dsp.layout("splitratio +0.1"), nil, { repeating = true })
-- Resize mode: bare arrows until Esc, Enter or any other key
local arrow = false
local function leave() hl.dispatch(hl.dsp.submap("reset")) end
hl.define_submap("resize", function()
    for dir, by in pairs({ left = { -40, 0 }, right = { 40, 0 }, up = { 0, -40 }, down = { 0, 40 } }) do
        hl.bind(dir, function()
            arrow = true
            hl.timer(function() arrow = false end, { timeout = 40, type = "oneshot" })
            hl.dispatch(hl.dsp.window.resize({ x = by[1], y = by[2], relative = true }))
        end, { repeating = true, ignore_mods = true })
    end
    hl.bind("Escape", leave, { ignore_mods = true })
    hl.bind("Return", leave, { ignore_mods = true })
    -- catchall hears the arrows as well, so it waits to see if it was one
    hl.bind("catchall", function()
        hl.timer(function() if not arrow then leave() end end, { timeout = 10, type = "oneshot" })
    end)
end)
key("CTRL + SUPER + S", function()
    if hl.get_active_window() then hl.dispatch(hl.dsp.submap("resize")) end
end, "Resize with just the arrow keys")
key("SUPER + mouse:272", hl.dsp.window.drag(), "Move with the mouse", { mouse = true })
key("SUPER + mouse:273", hl.dsp.window.resize(), "Resize with the mouse", { mouse = true })
-- Tabs (hypr/tabs.lua)
local tabs = require("tabs")
key("SUPER + G", tabs.toggle, "Tab this window with the last one / take it out")
key("CTRL + SUPER + G", tabs.all, "Tab every window here / split them up")
key("SUPER + ALT + Tab", hl.dsp.group.next(), "Next tab")
key("SUPER + ALT + SHIFT + Tab", hl.dsp.group.prev(), "Previous tab")
-- ── Switch: windows and workspaces ──
group("Windows")
key("ALT + Tab", global("lumen:switcherNext"), "Switch windows", { fixed = true })
key("ALT + SHIFT + Tab", global("lumen:switcherPrev"))
key("ALT + grave", global("lumen:switcherApp"), "Switch between this app's windows", { fixed = true })
-- Releasing Alt picks the window (transparent: the key still reaches apps)
key("ALT + ALT_L", global("lumen:switcherCommit"), nil, { release = true, transparent = true, ignore_mods = true })
key("ALT + ALT_R", global("lumen:switcherCommit"), nil, { release = true, transparent = true, ignore_mods = true })

-- ── Workspaces ──
group("Workspaces")
for i = 1, 10 do
    local k = tostring(i % 10)
    key("SUPER + " .. k, hl.dsp.focus({ workspace = i }), i == 1 and "Go to workspace 1…0" or nil)
    key("SUPER + SHIFT + " .. k, hl.dsp.window.move({ workspace = i }), i == 1 and "Send window to 1…0 (follow)" or nil)
    key("SUPER + ALT + " .. k, hl.dsp.window.move({ workspace = i, follow = false }), i == 1 and "Send window to 1…0 (stay)" or nil)
end
key("SUPER + Tab", global("lumen:overview"), nil, { of = "Apps: Search" })
key("SUPER + SHIFT + Tab", global("lumen:expose"), "All windows (Exposé)")
key("CTRL + SUPER + right", hl.dsp.focus({ workspace = "r+1" }), "Next workspace")
key("CTRL + SUPER + left",  hl.dsp.focus({ workspace = "r-1" }), "Previous workspace")
-- Only workspaces that have windows, wrapping from the last back to the first
local function occupied(step)
    return function()
        local ids = {}
        for _, ws in ipairs(hl.get_workspaces()) do
            if ws.id > 0 and not ws.is_empty then ids[#ids + 1] = ws.id end
        end
        if #ids == 0 then return end
        table.sort(ids)
        local cur = hl.get_active_workspace()
        local here = cur and cur.id or ids[1]
        local target
        if step > 0 then
            for _, id in ipairs(ids) do if id > here then target = id; break end end
            target = target or ids[1]
        else
            for i = #ids, 1, -1 do if ids[i] < here then target = ids[i]; break end end
            target = target or ids[#ids]
        end
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end
key("CTRL + SUPER + ALT + right", occupied(1), "Next workspace with windows")
key("CTRL + SUPER + ALT + left",  occupied(-1), "Previous workspace with windows")
key("SUPER + Page_Down", hl.dsp.focus({ workspace = "r+1" }), nil, { of = "Workspaces: Next workspace" })
key("SUPER + Page_Up",   hl.dsp.focus({ workspace = "r-1" }), nil, { of = "Workspaces: Previous workspace" })
key("SUPER + SHIFT + Page_Down", hl.dsp.window.move({ workspace = "r+1" }), "Send window to next workspace")
key("SUPER + SHIFT + Page_Up",   hl.dsp.window.move({ workspace = "r-1" }), "Send window to previous workspace")
key("SUPER + mouse_down", hl.dsp.focus({ workspace = "r+1" }))
key("SUPER + mouse_up",   hl.dsp.focus({ workspace = "r-1" }))
key("SUPER + mouse:275", hl.dsp.focus({ workspace = "r-1" }), "Previous / next workspace (Back / Forward buttons)")
key("SUPER + mouse:276", hl.dsp.focus({ workspace = "r+1" }))
key("SUPER + S", hl.dsp.workspace.toggle_special("scratch"), "Scratchpad")
key("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:scratch", follow = false }), "Send window to scratchpad")
key("F12", hl.dsp.workspace.toggle_special("term"), "Drop-down terminal")
key("SUPER + grave", hl.dsp.workspace.toggle_special("term"))
key("SUPER + SHIFT + M", hl.dsp.workspace.toggle_special("music"), "Music scratchpad")
key("SUPER + SHIFT + grave", hl.dsp.workspace.toggle_special("music"))
key("SUPER + SHIFT + Z", hl.dsp.workspace.toggle_special("whatsapp"), "WhatsApp scratchpad")

-- ── Media & hardware keys (work on the lock screen) ──
-- These only change state; the shell listens to PipeWire / backlight and
-- shows the island. Brightness goes through the shell so the island knows it
-- was you (hypridle's dimming stays silent); falls back without the shell.
group("Media")
local lr = { locked = true, repeating = true }
key("XF86AudioRaiseVolume", exec("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), nil, lr)
key("XF86AudioLowerVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), nil, { locked = true, repeating = true })
key("XF86AudioMute", exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), nil, { locked = true })
key("XF86AudioMicMute", exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), nil, { locked = true })
key("SUPER + ALT + M", exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), "Mute microphone", { locked = true })
key("XF86MonBrightnessUp", exec(ipc .. " brightness up || brightnessctl -e4 -n2 set 5%+"), nil, { locked = true, repeating = true })
key("XF86MonBrightnessDown", exec(ipc .. " brightness down || brightnessctl -e4 -n2 set 5%-"), nil, { locked = true, repeating = true })
-- the player Lumen shows (services/Media.qml); playerctl if the shell isn't running
key("XF86AudioPlay",  exec(ipc .. " media toggle || playerctl play-pause"), nil, { locked = true })
key("XF86AudioPause", exec(ipc .. " media toggle || playerctl play-pause"), nil, { locked = true })
key("XF86AudioNext",  exec(ipc .. " media next || playerctl next"), nil, { locked = true })
key("XF86AudioPrev",  exec(ipc .. " media previous || playerctl previous"), nil, { locked = true })
key("SUPER + SHIFT + P", exec("playerctl play-pause"), "Play / pause", { locked = true })
key("SUPER + SHIFT + N", exec("playerctl next"), "Next track", { locked = true })
key("SUPER + SHIFT + B", exec("playerctl previous"), "Previous track", { locked = true })
key("SUPER + M", global("lumen:island"), "Open the player")

-- ── Laptop keys (Fn row, ASUS WMI hotkeys and friends) ──
-- Each one says what it did in the island (services/HwKeys.qml). Not bound
-- here on purpose: the sleep key (logind suspends, hypridle locks first) and
-- Fn+F5 on ASUS (the firmware switches the performance profile itself — the
-- island still shows the new mode). The power button opens the power menu:
-- Lumen holds logind's power-key inhibitor while it runs (bin/lumen-startup).
group("Laptop keys")
local hw = ipc .. " keys "
key("XF86RFKill", exec(hw .. "airplane"), "Airplane mode", { locked = true })
key("XF86WLAN", exec(hw .. "wifi"), nil, { locked = true })
key("XF86Bluetooth", exec(hw .. "bluetooth"), nil, { locked = true })
key("XF86TouchpadToggle", exec(hw .. "touchpad"), "Touchpad on / off", { locked = true })
key("CTRL + SUPER + F24", exec(hw .. "touchpad"), nil, { locked = true })   -- how many laptops send the touchpad key
key("XF86TouchpadOn", exec(hw .. "touchpadOn"), nil, { locked = true })
key("XF86TouchpadOff", exec(hw .. "touchpadOff"), nil, { locked = true })
key("XF86KbdBrightnessUp", exec(hw .. "kbdUp"), "Keyboard light up", lr)
key("XF86KbdBrightnessDown", exec(hw .. "kbdDown"), "Keyboard light down", lr)
key("XF86KbdLightOnOff", exec(hw .. "kbdCycle"), nil, { locked = true })
key("SUPER + P", exec(hw .. "display"), "Displays")
key("XF86Display", exec(hw .. "display"), nil)
key("XF86Calculator", exec(hw .. "calculator"), "Calculator")
key("XF86Launch3", exec(hw .. "performance"), "Power mode")
key("XF86Launch4", exec(hw .. "performance"), nil)
key("XF86Launch1", global("lumen:settings"), nil)
key("XF86PowerOff", exec(hw .. "power"), "Power menu")
key("XF86LogOff", exec(hw .. "power"), nil)
key("XF86ScreenSaver", exec(ipc .. " lock lock"), nil)
key("XF86WebCam", exec(hw .. "camera"), nil)
key("XF86AudioStop", exec(ipc .. " media stop || playerctl stop"), nil, { locked = true })
key("XF86AudioMedia", hl.dsp.workspace.toggle_special("music"), nil)
key("XF86WWW", exec(browser), nil)
key("XF86Mail", exec("xdg-open mailto:"), nil)
key("XF86Phone", exec(ipc .. " link ring"), nil)
key("XF86Tools", global("lumen:settings"), nil)

-- ── Sidebar & notifications (same keys as ii) ──
group("Control centre")
key("SUPER + N", global("lumen:sidebar"), "Notifications")
key("SUPER + A", global("lumen:controlCenter"), "Control centre")
key("SUPER + Y", global("lumen:nextAgent"), "Go to the Claude or Codex that wants you")
key("SUPER + SHIFT + A", global("lumen:planner"), "Planner")
key("SUPER + ALT + N", global("lumen:dnd"), "Do Not Disturb")
key("CTRL + SUPER + N", global("lumen:focusCycle"), "Next Focus mode")
key("SUPER + ALT + SHIFT + N", global("lumen:clearNotifications"), "Clear notifications")

-- ── Capture ──
group("Capture")
key("Print", exec(scripts .. "/screenshot.sh screen"), "Screenshot (screen)")
key("SUPER + SHIFT + S", exec(scripts .. "/screenshot.sh region"), "Capture (picture, recording, text)")
key("ALT + Print", exec(scripts .. "/screenshot.sh window"), "Screenshot (window)")
key("SUPER + SHIFT + E", exec(scripts .. "/screenshot.sh edit"), "Screenshot and mark up")
key("CTRL + SUPER + SHIFT + S", exec(scripts .. "/screenshot.sh scroll"), "Scrolling screenshot (again: finish)")
group("Tools")
key("SUPER + SHIFT + T", exec(scripts .. "/screen-text.sh"), "Copy text from the screen (OCR)")
key("SUPER + SHIFT + C", exec(ipc .. " tools colour"), "Colour picker")
group("Capture")
key("SUPER + SHIFT + R", exec(scripts .. "/screen-record.sh toggle region"), "Record an area (again: stop)", { locked = true })
key("CTRL + ALT + R", exec(scripts .. "/screen-record.sh toggle screen"), "Record the screen", { locked = true })
key("SUPER + SHIFT + ALT + R", exec(scripts .. "/screen-record.sh toggle screen computer"), "Record the screen with its sound", { locked = true })

-- ── Look ──
group("Lumen")
key("CTRL + SUPER + T", global("lumen:wallpapers"), "Wallpaper picker")
key("CTRL + SUPER + ALT + T", global("lumen:wallpaperRandom"), "Random wallpaper")
-- Zoom (accessibility): multiply / divide, never below 1×
local function zoom(f)
    return function()
        local z = hl.get_config("cursor.zoom_factor") or 1
        hl.config({ cursor = { zoom_factor = math.max(1, z * f) } })
    end
end
key("SUPER + Equal", zoom(1.25), "Zoom in", { repeating = true })
key("SUPER + Minus", zoom(1 / 1.25), "Zoom out", { repeating = true })

-- ── Scroll & mouse: one grammar with the keyboard ──
-- Super moves you · +Shift carries the window · +Ctrl is the system
-- (volume, brightness) · +Alt is the finer variant. Up = previous / more.
group("Scroll & mouse")
local function both(mods, up, down, label)
    key(mods .. " + mouse_up", up, label)
    key(mods .. " + mouse_down", down, nil)
end
local function sh(cmd) return exec(cmd) end
both("SUPER + SHIFT", hl.dsp.window.move({ workspace = "r-1" }), hl.dsp.window.move({ workspace = "r+1" }),
     "Scroll: carry the window to the previous / next workspace")
both("CTRL + SUPER + ALT", occupied(-1), occupied(1), "Scroll: workspaces that have windows")
both("SUPER + ALT + SHIFT", hl.dsp.window.cycle_next({ next = false }), hl.dsp.window.cycle_next(),
     "Scroll: cycle through this workspace's windows")
both("CTRL + SUPER", sh("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), sh("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
     "Scroll: volume")
both("CTRL + SUPER + SHIFT", sh(ipc .. " brightness up"), sh(ipc .. " brightness down"), "Scroll: screen brightness")
both("SUPER + ALT", zoom(1.15), zoom(1 / 1.15), "Scroll: zoom in / out (magnifier)")
key("SUPER + mouse:274", function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    hl.dispatch(hl.dsp.window.center())
end, "Middle-click: float / tile the window")
key("CTRL + SUPER + mouse:274", exec("playerctl play-pause"), "Ctrl+middle-click: play / pause")

-- ── More windows & places ──
group("Windows")
key("SUPER + H", hl.dsp.window.move({ workspace = "special:minimized", follow = false }), "Minimise")
key("SUPER + SHIFT + H", hl.dsp.workspace.toggle_special("minimized"), "Show minimised windows")
key("SUPER + SHIFT + Return", hl.dsp.exec_cmd(terminal, { float = true, size = "1100 680", center = true }), "Floating terminal")
key("SUPER + SHIFT + F", function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    hl.dispatch(hl.dsp.window.resize({ x = 1280, y = 800, relative = false }))
    hl.dispatch(hl.dsp.window.center())
end, "Float and centre")
group("Arrange")
key("SUPER + ALT + SHIFT + left",  hl.dsp.window.swap({ direction = "left" }), "Swap windows ← → ↑ ↓")
key("SUPER + ALT + SHIFT + right", hl.dsp.window.swap({ direction = "right" }))
key("SUPER + ALT + SHIFT + up",    hl.dsp.window.swap({ direction = "up" }))
key("SUPER + ALT + SHIFT + down",  hl.dsp.window.swap({ direction = "down" }))
group("Workspaces")
key("SUPER + Home", function()
    local ids = {}
    for _, ws in ipairs(hl.get_workspaces()) do if ws.id > 0 and not ws.is_empty then ids[#ids + 1] = ws.id end end
    table.sort(ids)
    if #ids > 0 then hl.dispatch(hl.dsp.focus({ workspace = ids[1] })) end
end, "First workspace with windows")
key("SUPER + End", function()
    local ids = {}
    for _, ws in ipairs(hl.get_workspaces()) do if ws.id > 0 and not ws.is_empty then ids[#ids + 1] = ws.id end end
    table.sort(ids)
    if #ids > 0 then hl.dispatch(hl.dsp.focus({ workspace = ids[#ids] })) end
end, "Last workspace with windows")
key("SUPER + Backspace", hl.dsp.focus({ workspace = "previous" }), "Back to the last workspace")

group("Lumen")
key("SUPER + R", exec(ipc .. ' overview search ">"'), "Run a command")
key("SUPER + X", exec(ipc .. " dropzone toggle"), "Drop Zone shelf")
key("SUPER + ALT + F", exec(ipc .. " tools open folders"), "Folders")
key("SUPER + ALT + Print", exec(ipc .. " tools open screenshots"), "Captures")
key("SUPER + ALT + C", exec(ipc .. " caffeine toggle"), "Keep awake")
group("Halo")
key("CTRL + SUPER + Space", exec(ipc .. ' ai ask "/screen"'), "Ask Halo about the screen")
group("Lumen")
key("SUPER + B", global("lumen:planner"), nil, { of = "Control centre: Planner" })
key("SUPER + comma", global("lumen:settings"), nil, { of = "Apps: Settings" })
key("CTRL + SUPER + W", exec(ipc .. " inbox shareClipboard"), "Send the clipboard to WhatsApp")


-- ── Session ──
group("Session")
key("SUPER + L", exec(ipc .. " lock lock || loginctl lock-session"), "Lock")
key("SUPER + SHIFT + L", exec("systemctl suspend"), "Sleep")
key("SUPER + Escape", global("lumen:powerMenu"), "Power menu")
-- Screens off, still awake (music, a download); any key or the mouse wakes them.
-- The pause lets this key's own release pass first.
key("CTRL + SUPER + Escape", exec("sh -c 'sleep 0.6; hyprctl dispatch \"hl.dsp.dpms({ action = [[off]] })\"'"), "Turn the screens off")
key("CTRL + ALT + Delete", global("lumen:powerMenu"), nil, { of = "Session: Power menu" })
-- Emergency exit if the shell itself is broken (the power menu needs it)
key("CTRL + ALT + SHIFT + SUPER + Escape", hl.dsp.exit(), "Exit Hyprland (emergency)", { fixed = true })
key("CTRL + SUPER + R", exec(bin .. "/lumen reload"), "Reload Lumen")
key("SUPER + Slash", global("lumen:cheatsheet"), "Shortcuts")

keys.apply()
