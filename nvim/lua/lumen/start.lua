-- Opening a folder (or `nvim` inside a project) brings back its files, with the project panel and the
-- terminal open, as Zed does. `nvim file` is just the file: nothing beside it.
local M = {}
local dir = vim.fn.stdpath("state") .. "/sessions/"
local project = false

local function session() return dir .. vim.fn.getcwd():gsub("[/\\:]", "%%") .. ".vim" end

function M.save()
  if not project then return end
  local files = vim.tbl_filter(function(b) return vim.bo[b].buflisted and vim.bo[b].buftype == "" and vim.fn.filereadable(vim.api.nvim_buf_get_name(b)) == 1 end, vim.api.nvim_list_bufs())
  require("lumen.dock").close_all()
  if #files == 0 then return vim.fn.delete(session()) end
  vim.fn.mkdir(dir, "p")
  vim.cmd("mksession! " .. vim.fn.fnameescape(session()))
end

local function docks()
  if vim.o.columns >= 110 then Snacks.explorer.open({ enter = false, focus = false }) end
  if vim.o.lines >= 32 then vim.defer_fn(function() require("lumen.dock").terminal(true) end, 60) end
end

function M.open(path)
  M.save()
  vim.cmd("silent! %bwipeout")
  vim.cmd.cd(vim.fn.fnameescape(path))
  project = true
  if vim.fn.filereadable(session()) == 1 then pcall(vim.cmd, "silent source " .. vim.fn.fnameescape(session())) end
  if vim.api.nvim_buf_get_name(0) == "" and not vim.bo.modified then
    Snacks.dashboard.open({ win = vim.api.nvim_get_current_win(), buf = vim.api.nvim_get_current_buf(), sections = { { section = "keys", gap = 0, padding = 1 }, { title = "Recent", section = "recent_files", cwd = true, limit = 6 } } })
  end
  docks()
  pcall(require, "claudecode")
  -- Opened as a whole project (scripts/work.sh): Claude too, going on where it was after a restart
  local work = vim.env.LUMEN_WORK
  vim.env.LUMEN_WORK = nil
  if work then
    vim.defer_fn(function()
      local editor = vim.api.nvim_get_current_win()
      require("lumen.dock").agent("claude", true, work == "again")
      vim.schedule(function() vim.cmd.stopinsert() pcall(vim.api.nvim_set_current_win, editor) end)
    end, 300)
  end
end

vim.api.nvim_create_autocmd("VimLeavePre", { callback = function() pcall(M.save) end })
vim.api.nvim_create_autocmd("VimEnter", { once = true, nested = true, callback = function()
  if #vim.api.nvim_list_uis() == 0 then return end
  local arg = vim.fn.argc() == 1 and vim.fn.argv(0) or nil
  if arg and vim.fn.isdirectory(arg) == 1 then
    local path = vim.fn.fnamemodify(arg, ":p")
    vim.cmd("silent! %argdelete")
    vim.schedule(function() M.open(path) end)
  elseif vim.fn.argc() == 0 and vim.api.nvim_buf_line_count(0) == 1 and vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == "" and vim.fn.getcwd() ~= vim.env.HOME and vim.fs.root(0, ".git") then
    local root = vim.fs.root(vim.fn.getcwd(), ".git")
    if root then vim.schedule(function() M.open(root) end) end
  end
end })

-- Tells kitty an editor is in this window, so it leaves Zed's Ctrl+Shift keys to it (kitty.conf)
local function tell(on) if vim.env.KITTY_WINDOW_ID and vim.api.nvim_ui_send then vim.api.nvim_ui_send("\27]1337;SetUserVar=in_editor" .. (on and "=MQ==" or "") .. "\7") end end
vim.api.nvim_create_autocmd({ "UIEnter", "VimResume" }, { callback = function() tell(true) end })
vim.api.nvim_create_autocmd({ "VimLeave", "VimSuspend" }, { callback = function() tell(false) end })
return M
