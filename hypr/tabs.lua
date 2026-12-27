-- ── Tabs: windows sharing one spot ──────────────────────────────────────────
-- Super+G puts this window in tabs with the one you were in before (or in the
-- tabs already here), and takes it out again. Ctrl+Super+G does the whole
-- workspace. A group left with one window goes back to being a plain window.
local M = {}

local function split(w) hl.dispatch(hl.dsp.group.toggle({ window = w })) end

-- The tiled windows on this one's workspace, last used first
local function others(w)
    local list = {}
    for _, o in ipairs(hl.get_windows()) do
        if o.address ~= w.address and o.mapped and not o.floating and o.workspace and w.workspace and o.workspace.name == w.workspace.name then
            list[#list + 1] = o
        end
    end
    table.sort(list, function(a, b) return a.focus_history_id < b.focus_history_id end)
    return list
end

local function join(w, into)
    if not into.group then split(into) end      -- on a plain window this starts a group
    if into.group then into.group:add(w) end
end

local function leave(w)
    local g = w.group
    if g.size <= 1 then split(w) return end
    local rest
    for _, m in ipairs(g.members) do if m.address ~= w.address then rest = m end end
    hl.dispatch(hl.dsp.window.move({ out_of_group = true, window = w }))
    if rest and rest.group and rest.group.size == 1 then split(rest) end
end

function M.toggle()
    local w = hl.get_active_window()
    if not w or w.fullscreen ~= 0 then return end
    if w.group then leave(w) return end
    local list = w.floating and {} or others(w)
    local into = list[1]
    for _, o in ipairs(list) do if o.group then into = o break end end
    if into then join(w, into) else split(w) end      -- alone: the next window you open joins it
    hl.dispatch(hl.dsp.focus({ window = w }))
end

function M.all()
    local w = hl.get_active_window()
    if not w or w.floating or w.fullscreen ~= 0 then return end
    local list, mine = others(w), w.group
    local together = mine ~= nil
    for _, o in ipairs(list) do if not o.group or not mine or o.group.current.address ~= mine.current.address then together = false end end
    if together then split(w) return end
    if not mine then split(w) end
    for _, o in ipairs(list) do
        if not (o.group and o.group.current.address == w.group.current.address) then
            if o.group then hl.dispatch(hl.dsp.window.move({ out_of_group = true, window = o })) end
            w.group:add(o)
        end
    end
    hl.dispatch(hl.dsp.focus({ window = w }))
end

-- Closing all but one of the tabs leaves a plain window
hl.on("window.close", function(w)
    local g = w and w.group
    if not g or g.size ~= 2 then return end
    local rest
    for _, m in ipairs(g.members) do if m.address ~= w.address then rest = m end end
    hl.timer(function()
        if rest and rest.mapped and rest.group and rest.group.size == 1 then split(rest) end
    end, { timeout = 60, type = "oneshot" })
end)

return M
