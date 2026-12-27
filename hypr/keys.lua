-- ── Shortcuts you can change ────────────────────────────────────────────────
-- keybinds.lua says what the keys do; Settings → Keyboard may give an action
-- other keys. Those choices are lines of "Section: Label<TAB>KEYS" in
-- ~/.local/state/lumen/shortcuts.tsv (empty KEYS: no shortcut), written by
-- scripts/shortcuts.py, which then calls LumenKeys.apply() — no reload.
-- Keys you chose always win: whatever had them by default steps aside.
local M = { list = {}, section = "General" }

local state = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/lumen/shortcuts.tsv"

-- "SUPER + SHIFT + S" and "shift+super+s" are the same keys
function M.canon(keys)
    local mods, last = {}, ""
    for part in keys:gmatch("[^+%s]+") do
        local p = part:upper()
        if p == "SUPER" or p == "CTRL" or p == "ALT" or p == "SHIFT" then mods[p] = true else last = part:lower() end
    end
    return (mods.SUPER and "s" or "") .. (mods.CTRL and "c" or "") .. (mods.ALT and "a" or "") .. (mods.SHIFT and "h" or "") .. "+" .. last
end

-- Families (arrows, 1…0), the mouse and laptop keys belong together or to the hardware
local function stays(keys, label)
    return keys:find("mouse") ~= nil or keys:find("XF86") ~= nil or keys:find("Caps_Lock") ~= nil
        or (label or ""):find("←") ~= nil or (label or ""):find("1…0") ~= nil
end

-- key(keys, dispatcher, label[, opts]). Without a label it's another way to do the
-- action above it. Extra opts: fixed (can't be changed), of (the action it belongs
-- to, if not the one above), with (moves together with the action above it).
local leader
function M.key(keys, dsp, label, opts)
    local o = {}
    for k, v in pairs(opts or {}) do o[k] = v end
    local e = { default = keys, dsp = dsp, opts = o, label = label }
    e.fixed, e.of, e.with = o.fixed, o.of, o.with
    o.fixed, o.of, o.with = nil, nil, nil
    if label then
        e.id = M.section .. ": " .. label
        o.description = e.id
        if e.fixed == nil then e.fixed = stays(keys, label) end
        leader = e
    else
        e.id = e.of or (leader and leader.id) or ""
        if e.with then e.leader = leader end
        if e.fixed == nil then e.fixed = stays(keys) or (not e.of and leader ~= nil and leader.fixed) end
    end
    M.list[#M.list + 1] = e
end

local function chosen()
    local mine, f = {}, io.open(state, "r")
    if not f then return mine end
    for line in f:lines() do
        local id, keys = line:match("^([^\t]+)\t([^\t]*)$")
        if id then mine[id] = keys end
    end
    f:close()
    return mine
end

-- What each action has now, for Settings and the cheatsheet
local function publish()
    local run, sig = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if not run or not sig then return end
    local f = io.open(run .. "/lumen-shortcuts-" .. sig .. ".tsv", "w")
    if not f then return end
    for _, e in ipairs(M.list) do
        f:write(table.concat({ e.label and "main" or "also", e.id, e.now or "", e.default, e.fixed and "1" or "0" }, "\t"), "\n")
    end
    f:close()
end

function M.apply()
    local mine, held, taken = chosen(), {}, {}
    for _, e in ipairs(M.list) do if e.fixed then held[M.canon(e.default)] = true end end
    for _, e in ipairs(M.list) do
        local k = e.label and not e.fixed and mine[e.id]
        if k and k ~= "" then
            if held[M.canon(k)] or taken[M.canon(k)] then mine[e.id] = nil else taken[M.canon(k)] = e end
        end
    end
    local want = {}
    for _, e in ipairs(M.list) do
        local k = e.default
        if e.label and not e.fixed and mine[e.id] then k = mine[e.id]
        elseif not e.fixed and taken[M.canon(k)] then k = "" end
        if e.leader then k = want[e.leader] end
        want[e] = k
    end
    -- Let go first, by name and once for each: that drops everything on those keys, and
    -- Hyprland 0.56 crashes if a bind's own unbind() is called after it's already gone.
    local freed = {}
    for _, e in ipairs(M.list) do
        if e.now and e.now ~= "" and e.now ~= want[e] and not freed[M.canon(e.now)] then
            freed[M.canon(e.now)] = true
            hl.unbind(e.now)
        end
    end
    for _, e in ipairs(M.list) do
        if want[e] ~= "" and (e.now ~= want[e] or freed[M.canon(want[e])]) then hl.bind(want[e], e.dsp, e.opts) end
        e.now = want[e]
    end
    publish()
end

LumenKeys = M
return M
