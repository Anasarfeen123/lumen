-- ── Workspaces ───────────────────────────────────────────────────────────────
-- 1–10 are normal workspaces (created on demand). Special workspaces are
-- overlays that slide down over whatever you're doing:
--   special:scratch  Super+S           general scratchpad (send: Super+Alt+S)
--   special:term     Super+`                 drop-down terminal (spawned on first use)
--   special:music    Super+Shift+M           music (starts your music app if empty)
--   special:whatsapp Super+Shift+Z           WhatsApp (starts your WhatsApp app if empty)
hl.workspace_rule({ workspace = "special:scratch", gaps_out = 48 })
hl.workspace_rule({ workspace = "special:term", gaps_out = { top = 48, right = 160, bottom = 360, left = 160 } })
hl.workspace_rule({ workspace = "special:whatsapp", gaps_out = { top = 48, right = 160, bottom = 48, left = 160 } })
hl.workspace_rule({ workspace = "special:music", gaps_out = { top = 48, right = 120, bottom = 48, left = 120 } })

-- What each of them opens when it is shown empty. Hyprland 0.57 wants an event for this; 0.56 has the rule
local opens = {
    ["special:term"] = "kitty --class lumen-dropterm",
    ["special:whatsapp"] = LUMEN_ROOT .. "/scripts/whatsapp.sh",
    ["special:music"] = LUMEN_ROOT .. "/scripts/music.sh",
}
local major, minor = tostring(hl.version and hl.version() or ""):match("^(%d+)%.(%d+)")
if major and (tonumber(major) > 0 or tonumber(minor) >= 57) then
    hl.on("workspace.created", function(ws)
        local cmd = ws and opens[ws.name]
        if cmd and ws.is_empty then hl.exec_cmd(cmd, { workspace = ws.name }) end
    end)
else
    for name, cmd in pairs(opens) do hl.workspace_rule({ workspace = name, on_created_empty = cmd }) end
end
