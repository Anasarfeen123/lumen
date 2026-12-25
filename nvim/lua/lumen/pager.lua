-- kitty's scrollback, read in Neovim (Ctrl+Shift+H, and Ctrl+Shift+G for the last command's output)
local M = {}
function M.show(top, line, column)
  local buf = vim.api.nvim_get_current_buf()
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\r\n")
  local view = vim.api.nvim_create_buf(false, true)
  local chan = vim.api.nvim_open_term(view, {})
  vim.api.nvim_set_current_buf(view)
  local w = vim.wo
  w.number, w.signcolumn, w.cursorline = false, "no", false
  vim.o.showtabline, vim.o.laststatus = 0, 0
  for _, group in ipairs({ "Normal", "NormalNC", "EndOfBuffer" }) do vim.api.nvim_set_hl(0, group, {}) end     -- the terminal's own colours
  vim.api.nvim_chan_send(chan, text)
  vim.keymap.set("n", "q", "<Cmd>qa!<CR>", { buffer = view })
  vim.keymap.set("n", "<Esc>", "<Cmd>qa!<CR>", { buffer = view })
  vim.schedule(function()
    local last = vim.api.nvim_buf_line_count(view)
    pcall(vim.api.nvim_win_set_cursor, 0, { math.max(1, math.min(last, (tonumber(top) or 0) + (tonumber(line) or 0))), math.max(0, (tonumber(column) or 1) - 1) })
  end)
end
return M
