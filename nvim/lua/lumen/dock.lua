-- The bottom dock (terminal) and the right dock (Claude, Codex), as in Zed.
-- One terminal and one of each agent per Neovim; hiding a dock leaves them running.
local M = {}
local bufs, wins = {}, {}
local agents = { claude = { name = "Claude", cmd = "claude" }, codex = { name = "Codex", cmd = "codex" } }
M.current = nil

local function alive(b) return b and vim.api.nvim_buf_is_valid(b) and vim.fn.jobwait({ vim.b[b].terminal_job_id or -1 }, 0)[1] == -1 end
local function shown(side) return wins[side] and vim.api.nvim_win_is_valid(wins[side]) end

local function other() return M.current == "claude" and "codex" or "claude" end
_G.LumenClick_dock = function(which) M.agent(which == 1 and "claude" or "codex", true) end
local function heading()
  local out = {}
  for i, id in ipairs({ "claude", "codex" }) do
    out[#out + 1] = ("%%#%s#%%%d@v:lua.LumenClick_dock@  %s  %%X"):format(id == M.current and "LumenTabOn" or "LumenTab", i, agents[id].name)
  end
  return table.concat(out) .. "%#LumenTab#"
end

local function dress(win, side)
  local w = vim.wo[win]
  w.number, w.relativenumber, w.signcolumn, w.cursorline, w.foldcolumn, w.wrap = false, false, "no", false, "0", false
  w.winhighlight = "Normal:LumenPanel,WinSeparator:LumenPanelSeparator"
  w.winfixwidth, w.winfixheight, w.winfixbuf = side == "right", side == "bottom", false
  w.winbar = side == "right" and heading() or ""
end

local function width() return math.max(48, math.floor(vim.o.columns * 0.34)) end

--- The side docks run the full height, so they're put back outside after the terminal opens
local function settle()
  if shown("right") and shown("bottom") then
    local now = vim.api.nvim_get_current_win()
    vim.api.nvim_win_call(wins.right, function() vim.cmd("wincmd L") end)
    vim.api.nvim_win_set_width(wins.right, width())
    if vim.api.nvim_win_is_valid(now) then vim.api.nvim_set_current_win(now) end
  end
  local tree = Snacks and Snacks.picker.get({ source = "explorer" })[1]
  local root = tree and tree.layout and tree.layout.root and tree.layout.root.win
  if root and vim.api.nvim_win_is_valid(root) and vim.api.nvim_win_get_config(root).relative == "" and shown("bottom") then
    local w = vim.api.nvim_win_get_width(root)
    vim.api.nvim_win_call(root, function() vim.cmd("wincmd H") end)
    vim.api.nvim_win_set_width(root, w)
  end
end

local function open(side, buf)
  if shown(side) then
    vim.api.nvim_win_set_buf(wins[side], buf)
  else
    wins[side] = vim.api.nvim_open_win(buf, false, side == "right" and { split = "right", win = -1, width = width() } or { split = "below", win = -1, height = math.max(8, math.floor(vim.o.lines * 0.27)) })
  end
  dress(wins[side], side)
  settle()
end

local function start(id, cmd, side)
  local buf = vim.api.nvim_create_buf(false, true)
  bufs[id] = buf
  open(side, buf)
  local env = { EDITOR = "nvim", NVIM_DOCK = id }
  if id == "claude" then
    local ok, cc = pcall(require, "claudecode")
    if ok and cc.state and cc.state.port then env.CLAUDE_CODE_SSE_PORT, env.ENABLE_IDE_INTEGRATION = tostring(cc.state.port), "true" end
  end
  vim.api.nvim_buf_call(buf, function()
    -- This terminal is Neovim's: programs mustn't take it for kitty and draw pictures in it
    vim.fn.jobstart(vim.list_extend({ "env", "-u", "KITTY_WINDOW_ID", "-u", "KITTY_PID", "-u", "KITTY_PUBLIC_KEY" }, cmd), { term = true, cwd = vim.fn.getcwd(), env = env, on_exit = vim.schedule_wrap(function()
      if shown(side) and vim.api.nvim_win_get_buf(wins[side]) == buf then pcall(vim.api.nvim_win_close, wins[side], true) end
      if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_delete(buf, { force = true }) end
      if bufs[id] == buf then bufs[id] = nil end
      if id ~= "terminal" and not alive(bufs.claude) and not alive(bufs.codex) then require("lumen.files").watch(false) end
    end) })
  end)
  vim.bo[buf].buflisted, vim.bo[buf].filetype = false, "lumen_dock"
  if id ~= "terminal" then require("lumen.files").watch(true)
  else M.settle_shell(buf) end
  return buf
end

--- Shells often greet with a logo that this terminal can't draw: once it's quiet, clear the screen
function M.settle_shell(buf)
  local last, tries = "", 0
  local function look()
    if not alive(buf) or tries > 12 then return end
    tries = tries + 1
    local lines = vim.tbl_filter(function(l) return l ~= "" end, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    local now = table.concat(lines, "\n")
    if now ~= last or now == "" then last = now return vim.defer_fn(look, 350) end
    if #lines > 4 then vim.fn.chansend(vim.b[buf].terminal_job_id, " clear\r") end
  end
  vim.defer_fn(look, 350)
end

local function focus(side)
  vim.api.nvim_set_current_win(wins[side])
  vim.cmd.startinsert()
end

local function away()
  vim.cmd("wincmd p")
  if vim.bo.buftype ~= "" then
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].buftype == "" and vim.api.nvim_win_get_config(w).relative == "" then return vim.api.nvim_set_current_win(w) end
    end
  end
end

function M.hide(side)
  if not shown(side) then return end
  if vim.api.nvim_get_current_win() == wins[side] then vim.cmd.stopinsert() away() end
  pcall(vim.api.nvim_win_close, wins[side], true)
end

--- Ctrl+`: open and go there; again: hide
function M.terminal(quiet)
  if shown("bottom") and not quiet then
    if vim.api.nvim_get_current_win() == wins.bottom then return M.hide("bottom") end
    return focus("bottom")
  end
  if alive(bufs.terminal) then open("bottom", bufs.terminal) else start("terminal", { vim.o.shell }, "bottom") end
  if not quiet then focus("bottom") end
end

--- Ctrl+? : go to the agent and back. `id` picks one.
--- `go_on` continues Claude's last conversation in this folder, if there is one.
function M.agent(id, stay, go_on)
  id = id or M.current or "claude"
  if vim.fn.executable(agents[id].cmd) == 0 then return vim.notify(agents[id].name .. " isn't installed.", vim.log.levels.WARN) end
  if shown("right") and M.current == id and alive(bufs[id]) and not stay then
    if vim.api.nvim_get_current_win() == wins.right then vim.cmd.stopinsert() return away() end
    return focus("right")
  end
  M.current = id
  if alive(bufs[id]) then open("right", bufs[id]) else
    local cmd = { agents[id].cmd }
    local talks = (vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand("~/.claude")) .. "/projects/" .. vim.fn.getcwd():gsub("[^%w]", "-")
    if go_on and id == "claude" and #vim.fn.glob(vim.fn.escape(talks, "[]*?") .. "/*.jsonl", true, true) > 0 then cmd[2] = "--continue" end
    start(id, cmd, "right")
  end
  focus("right")
end

function M.swap() M.agent(other(), true) end
function M.toggle_right() if shown("right") then M.hide("right") else M.agent() end end
function M.toggle_all()
  local tree = Snacks.picker.get({ source = "explorer" })[1]
  if shown("bottom") or shown("right") or tree then
    M.hide("bottom") M.hide("right")
    if tree then tree:close() end
  else
    Snacks.explorer.open({ enter = false })
    M.terminal(true)
  end
end

--- Types into the agent's prompt. Starting one takes a moment, so what's sent waits for its screen.
function M.send(text, submit)
  local id = M.current or "claude"
  local fresh = not alive(bufs[id])
  M.agent(id, true)
  local buf, tries = bufs[id], 0
  local function go()
    if not alive(buf) then return end
    tries = tries + 1
    local ready = #vim.trim(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "")) > 80
    if fresh and not ready and tries < 40 then return vim.defer_fn(go, 250) end
    local chan = vim.b[buf].terminal_job_id
    vim.fn.chansend(chan, "\27[200~" .. text .. "\27[201~")
    if submit then vim.defer_fn(function() vim.fn.chansend(chan, "\r") end, 120) end
  end
  vim.defer_fn(go, fresh and 1200 or 0)
end

--- The file, or the selected lines, written the way each agent reads them
function M.reference()
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
  if name == "" or vim.bo.buftype ~= "" then return end
  local a, b = vim.fn.line("v"), vim.fn.line(".")
  if a > b then a, b = b, a end
  local lines = vim.fn.mode():find("[vV\22]") and (a == b and tostring(a) or a .. "-" .. b)
  if (M.current or "claude") == "claude" then return "@" .. name .. (lines and "#L" .. lines or "") .. " " end
  return name .. (lines and ":" .. lines or "") .. " "
end

function M.add() local ref = M.reference() if ref then M.send(ref) end end

function M.ask()
  local ref = M.reference()
  vim.ui.input({ prompt = "Ask " .. agents[M.current or "claude"].name }, function(q)
    if q and vim.trim(q) ~= "" then M.send((ref or "") .. q, true) end
  end)
end

function M.fix()
  local ref, list = M.reference(), {}
  for _, d in ipairs(vim.diagnostic.get(0)) do
    if d.severity <= vim.diagnostic.severity.WARN and #list < 20 then list[#list + 1] = ("line %d: %s"):format(d.lnum + 1, d.message:gsub("%s+", " ")) end
  end
  if not ref or #list == 0 then return vim.notify("No errors in this file.") end
  M.send(ref .. "Fix these:\n" .. table.concat(list, "\n"))
end

--- What the panel is doing: agents put a spinner in the title while they work
function M.status()
  local id = M.current
  if not id or not alive(bufs[id]) then return end
  local title = vim.b[bufs[id]].term_title or ""
  local first = vim.fn.strcharpart(title, 0, 1)
  local busy = first ~= "" and (vim.fn.char2nr(first) >= 0x2800 and vim.fn.char2nr(first) <= 0x28FF or ("◐◓◑◒"):find(first, 1, true) ~= nil)
  return { busy = busy, text = agents[id].name .. (busy and " working" or "") }
end

local group = vim.api.nvim_create_augroup("LumenDock", {})
vim.api.nvim_create_autocmd("TermRequest", { group = group, callback = vim.schedule_wrap(function() pcall(vim.cmd.redrawstatus) end) })
vim.api.nvim_create_autocmd("WinEnter", { group = group, callback = function()
  if vim.bo.filetype == "lumen_dock" and vim.api.nvim_get_mode().mode == "n" then vim.cmd.startinsert() end
end })
vim.api.nvim_create_autocmd("VimResized", { group = group, callback = function() if shown("right") then vim.api.nvim_win_set_width(wins.right, width()) end end })
-- Closing the last file closes Neovim, not into an empty dock
vim.api.nvim_create_autocmd("QuitPre", { group = group, callback = function()
  local files, here = 0, vim.api.nvim_get_current_win()
  if vim.bo.buftype ~= "" then return end
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if w ~= here and vim.api.nvim_win_get_config(w).relative == "" and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == "" and vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "snacks_layout_box" then files = files + 1 end
  end
  if files == 0 then
    M.close_all()
    vim.schedule(function() vim.cmd("confirm qa") end)     -- the panels close a moment later, which would keep it open
  end
end })
-- Leaving ends the shell and the agents (`claude -c` and `codex resume --last` pick up again)
vim.api.nvim_create_autocmd("ExitPre", { group = group, callback = function()
  for _, b in pairs(bufs) do if vim.api.nvim_buf_is_valid(b) then pcall(vim.api.nvim_buf_delete, b, { force = true }) end end
end })
function M.close_all()
  M.hide("bottom") M.hide("right")
  for _, p in ipairs(Snacks and Snacks.picker.get({ source = "explorer" }) or {}) do p:close() end
end
return M
