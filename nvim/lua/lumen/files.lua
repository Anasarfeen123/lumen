-- Files that look after themselves: saved a second after you stop typing (as in your Zed settings),
-- and reloaded when Claude, Codex or git changes them.
local M = {}
local seen, timers, warned = {}, {}, {}

local function stamp(buf)
  local s = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
  return s and ("%d.%d.%d"):format(s.mtime.sec, s.mtime.nsec, s.size) or nil
end

local function ours(buf)
  return vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.bo[buf].modifiable and not vim.bo[buf].readonly
    and vim.api.nvim_buf_get_name(buf) ~= "" and not vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo[buf].filetype)
end

--- Writes only over what was last read or written here: never over someone else's newer version.
function M.save(buf)
  if not ours(buf) or not vim.bo[buf].modified or vim.g.lumen_autosave == false or not seen[buf] then return end
  if stamp(buf) ~= seen[buf] then
    if not warned[buf] then
      warned[buf] = true
      vim.notify(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t") .. " also changed on disk, so it isn't being saved by itself.\n:e! takes the one on disk, :w! keeps yours.", vim.log.levels.WARN)
    end
    return
  end
  vim.g.lumen_autosaving = true
  local ok, err = pcall(vim.api.nvim_buf_call, buf, function() vim.cmd("silent lockmarks write") end)
  vim.g.lumen_autosaving = false
  if not ok and not warned[buf] then
    warned[buf] = true
    vim.notify("Not saved: " .. tostring(err):gsub("^.-(E%d+:)", "%1"), vim.log.levels.WARN)
  end
end

local group = vim.api.nvim_create_augroup("LumenFiles", {})
local function on(events, fn) vim.api.nvim_create_autocmd(events, { group = group, callback = fn }) end

on({ "BufReadPost", "BufWritePost", "FileChangedShellPost" }, function(ev) seen[ev.buf], warned[ev.buf] = stamp(ev.buf), nil end)
on({ "TextChanged", "TextChangedI" }, function(ev)
  if not ours(ev.buf) then return end
  timers[ev.buf] = timers[ev.buf] or vim.uv.new_timer()
  timers[ev.buf]:start(1000, 0, vim.schedule_wrap(function() if vim.api.nvim_buf_is_valid(ev.buf) then M.save(ev.buf) end end))
end)
on("BufWipeout", function(ev)
  if timers[ev.buf] then timers[ev.buf]:close() end
  timers[ev.buf], seen[ev.buf], warned[ev.buf] = nil, nil, nil
end)

-- On a save you ask for: no trailing spaces (Markdown keeps its line breaks)
on("BufWritePre", function(ev)
  if vim.g.lumen_autosaving or not ours(ev.buf) or vim.b[ev.buf].editorconfig and vim.b[ev.buf].editorconfig.trim_trailing_whitespace == "false" then return end
  if vim.tbl_contains({ "markdown", "diff" }, vim.bo[ev.buf].filetype) then return end
  local view = vim.fn.winsaveview()
  vim.cmd([[silent keepjumps keeppatterns %s/\s\+$//e]])
  vim.fn.winrestview(view)
end)
on("BufWritePre", function(ev)
  if not ev.match:match("^%w+://") then vim.fn.mkdir(vim.fn.fnamemodify(ev.match, ":p:h"), "p") end
end)

local function check() if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then pcall(vim.cmd, "silent! checktime") end end
on({ "FocusGained", "TermLeave", "BufEnter", "CursorHold" }, check)
local every = assert(vim.uv.new_timer())
--- While an agent is running its edits should show up at once
function M.watch(yes)
  if yes then every:start(1000, 1000, vim.schedule_wrap(check)) else every:stop() end
end

on("TextYankPost", function() vim.hl.on_yank({ timeout = 150 }) end)
on("BufReadPost", function(ev)
  local line = vim.api.nvim_buf_get_mark(ev.buf, '"')[1]
  if line > 0 and line <= vim.api.nvim_buf_line_count(ev.buf) and vim.bo[ev.buf].filetype ~= "gitcommit" then pcall(vim.cmd, 'normal! g`"zz') end
end)
return M
