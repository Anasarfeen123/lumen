-- ── One key per app ─────────────────────────────────────────────────────────
-- Goes to the app if it's open (minimised and on other workspaces too), starts
-- it if it isn't, and opens another window if you're already in it.
local M = {}

local function installed(prog)
    for dir in (os.getenv("PATH") or ""):gmatch("[^:]+") do
        local f = io.open(dir .. "/" .. prog, "r")
        if f then f:close() return true end
    end
    return false
end

-- A program and the window it opens don't always share a name
local classes = { zeditor = "zed", ["google-chrome-stable"] = "google-chrome", codium = "vscodium", ["chromium-browser"] = "chromium" }

-- "org.kde.dolphin" is dolphin's; a web app's "brave-site__-Default" isn't brave's
function M.is(class, prog)
    class, prog = (class or ""):lower(), (prog:match("[^/]+$") or prog):lower()
    for _, name in ipairs({ prog, classes[prog] }) do
        if class == name or class:sub(-#name - 1) == "." .. name then return true end
    end
    return false
end

-- choice: your pick in Settings → Default apps; else the first of `others` that's installed
function M.to(choice, others, start)
    return function()
        local prog = (choice and choice ~= "") and choice or nil
        for _, p in ipairs(others) do
            if prog then break end
            if installed(p) then prog = p end
        end
        local here, best = hl.get_active_window(), nil
        if prog and not (here and M.is(here.class, prog)) then
            for _, w in ipairs(hl.get_windows()) do
                if w.mapped and M.is(w.class, prog) and (not best or w.focus_history_id < best.focus_history_id) then best = w end
            end
        end
        if not best then hl.dispatch(hl.dsp.exec_cmd(start)) return end
        if best.workspace and best.workspace.name == "special:minimized" then
            local ws = hl.get_active_workspace()
            if ws then hl.dispatch(hl.dsp.window.move({ workspace = ws.id, follow = false, window = best })) end
        end
        hl.dispatch(hl.dsp.focus({ window = best }))
    end
end

return M
