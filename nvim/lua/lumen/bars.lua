-- The status bar, as in Zed: errors on the left; the agent, language, position and mode on the right.
local M = {}
local modes = { n = "NORMAL", i = "INSERT", v = "VISUAL", V = "V-LINE", ["\22"] = "V-BLOCK", R = "REPLACE", c = "COMMAND", t = "TERMINAL", s = "SELECT", S = "SELECT" }

local function click(name, text) return ("%%@v:lua.LumenClick_%s@%s%%X"):format(name, text) end
local function hl(name, text) return ("%%#LumenBar%s#%s"):format(name, text) end
_G.LumenClick_errors = function() Snacks.picker.diagnostics() end
_G.LumenClick_branch = function() Snacks.picker.git_branches() end
_G.LumenClick_agent = function() require("lumen.dock").agent() end
_G.LumenClick_terminal = function() require("lumen.dock").terminal() end

function M.draw()
  local win = vim.g.statusline_winid ~= 0 and vim.g.statusline_winid or vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local count = vim.diagnostic.count(nil)
  local e, w = count[1] or 0, count[2] or 0
  local left = { " " }
  left[#left + 1] = click("errors", e + w == 0 and hl("Ok", "✓ ") or
    (e > 0 and hl("Error", "● " .. e .. " ") or "") .. (w > 0 and hl("Warn", "▲ " .. w .. " ") or ""))
  local head = vim.b[buf].gitsigns_head or vim.g.gitsigns_head
  if head and head ~= "" then left[#left + 1] = click("branch", hl("Muted", "  \u{e0a0} " .. head:gsub("%%", "%%%%"))) end
  local rec = vim.fn.reg_recording()
  if rec ~= "" then left[#left + 1] = hl("Error", "   recording @" .. rec) end

  local right = {}
  local agent = require("lumen.dock").status()
  if agent then right[#right + 1] = click("agent", hl(agent.busy and "Text" or "Muted", agent.text)) end
  if vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= "" then
    local pos = vim.api.nvim_win_get_cursor(win)
    local sel = ""
    if vim.fn.mode():find("[vV\22]") then sel = (" (%d lines)"):format(math.abs(vim.fn.line("v") - pos[1]) + 1) end
    right[#right + 1] = hl("Muted", ("%d:%d%s"):format(pos[1], pos[2] + 1, sel))
    if vim.bo[buf].filetype ~= "" then right[#right + 1] = hl("Muted", vim.bo[buf].filetype) end
  end
  right[#right + 1] = hl("Text", modes[vim.fn.mode():sub(1, 1)] or "NORMAL")
  return table.concat(left) .. hl("Muted", "%=") .. table.concat(right, "    ") .. " "
end

vim.o.statusline = "%!v:lua.require'lumen.bars'.draw()"
vim.api.nvim_create_autocmd({ "DiagnosticChanged", "ModeChanged", "RecordingEnter", "RecordingLeave" }, { callback = vim.schedule_wrap(function() pcall(vim.cmd.redrawstatus) end) })
return M
