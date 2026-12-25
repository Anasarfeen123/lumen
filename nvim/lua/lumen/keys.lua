-- Zed's keys with Vim mode on (assets/keymaps/default-linux.json and vim.json, 1.33), under the same
-- names. As in Zed, Vim keeps Ctrl+B/F/D/U/E/Y/O/I/R/W/T in normal mode.
-- <leader> is Space: a short menu of what's here, for when you don't remember.
local M = { all = {} }
local function map(mode, keys, fn, desc)
  M.all[#M.all + 1] = { desc = desc, key = type(keys) == "table" and keys[1] or keys, fn = fn, mode = mode }
  for _, k in ipairs(type(keys) == "table" and keys or { keys }) do vim.keymap.set(mode, k, fn, { desc = desc, silent = true }) end
end
local function pick(source, opts) return function() Snacks.picker[source](opts) end end
local function dock(name, ...) local args = { ... } return function() require("lumen.dock")[name](unpack(args)) end end
local all = { "n", "x", "i", "t" }
--- The left dock holds one panel at a time, as in Zed: the project panel steps aside and returns
local function aside(source, opts)
  return function()
    local tree = Snacks.picker.get({ source = "explorer" })[1]
    if tree then tree:close() end
    opts = vim.tbl_extend("force", opts, { on_close = function() if tree then vim.schedule(function() Snacks.explorer.open({ enter = false }) end) end end })
    vim.schedule(function() Snacks.picker[source](opts) end)
  end
end
local side = { preset = "sidebar", preview = false, layout = { position = "left", width = 38 } }

-- Finding things
map({ "n", "x", "i" }, "<C-p>", function() if require("blink.cmp").is_visible() then require("blink.cmp").select_prev() else Snacks.picker.smart({ title = "Files" }) end end, "Files")
map(all, { "<C-S-p>", "<F1>" }, function() M.palette() end, "Commands")
map({ "n", "x", "i" }, "<C-S-f>", function() Snacks.picker.grep({ search = vim.fn.mode():find("[vV]") and Snacks.picker.util.visual() and Snacks.picker.util.visual().text or nil }) end, "Search the project")
map({ "n", "i" }, "<C-S-h>", function() vim.api.nvim_feedkeys(vim.keycode("<Esc>:%s/" .. vim.fn.escape(vim.fn.expand("<cword>"), "/\\") .. "//gc<Left><Left><Left>"), "n", false) end, "Replace")
map({ "n", "i" }, "<C-S-o>", pick("lsp_symbols"), "Symbols in this file")
map("n", "gs", pick("lsp_symbols"), "Symbols in this file")
map("n", "gS", pick("lsp_workspace_symbols"), "Symbols in the project")
map("n", "g/", pick("grep"), "Search the project")
map(all, "<C-S-m>", pick("diagnostics"), "Problems")
map(all, { "<C-Tab>" }, pick("buffers", { current = false, title = "Open files" }), "Open files")
map({ "n", "t" }, "<C-M-o>", pick("projects"), "Projects")
map("n", "<C-k><C-p>", pick("resume"), "The last search again")
map("n", "<C-k><C-s>", pick("keymaps"), "Keys")
map("n", "<C-k><C-t>", function() require("lumen.theme").pick() end, "Theme")

-- Docks
map(all, "<C-S-e>", function()
  local tree = Snacks.picker.get({ source = "explorer" })[1]
  if tree and tree:is_focused() then vim.cmd("wincmd p") elseif tree then tree:focus() else Snacks.explorer.open() end
end, "Project panel")
map(all, "<C-S-g>", aside("git_status", { layout = side, title = "Changes", win = { input = { keys = { ["c"] = { "lumen_commit", mode = "n" } } }, list = { keys = { ["c"] = "lumen_commit" } } },
  actions = { lumen_commit = function(p) p:close() M.commit() end } }), "Git panel")
map({ "n", "i" }, "<C-S-b>", aside("lsp_symbols", { layout = side, tree = true, title = "Outline", auto_close = false, jump = { close = false } }), "Outline")
map(all, { "<C-`>", "<C-@>" }, dock("terminal"), "Terminal")
map(all, { "<C-?>", "<C-S-/>" }, dock("agent"), "Agent")
map(all, "<C-M-b>", dock("toggle_right"), "Right dock")
map(all, "<C-M-y>", dock("toggle_all"), "All docks")
map({ "n", "x" }, { "<C->>", "<C-S-.>" }, dock("add"), "Add to the agent")
map({ "n", "x" }, "<C-CR>", dock("ask"), "Ask the agent about this")
map("t", "<C-S-Space>", "<C-\\><C-n>", "Scroll with Vim keys")
map("t", { "<M-Left>", "<C-k><C-Left>" }, "<C-\\><C-n><C-w>h", "Left")
map("t", { "<M-Up>", "<C-k><C-Up>" }, "<C-\\><C-n><C-w>k", "Up")
for key, dir in pairs({ Left = "h", Right = "l", Up = "k", Down = "j" }) do map("n", "<C-k><C-" .. key .. ">", "<C-w>" .. dir, "Pane " .. key:lower()) end

-- Files and tabs
map({ "n", "x", "i" }, "<C-s>", "<Cmd>write<CR>", "Save")
map("n", "<C-k>s", "<Cmd>noautocmd write<CR>", "Save without formatting")
map({ "n", "x", "i" }, "<C-S-s>", function() vim.ui.input({ prompt = "Save as", default = vim.fn.expand("%:."), completion = "file" }, function(f) if f and f ~= "" then vim.cmd("saveas " .. vim.fn.fnameescape(f)) end end) end, "Save as")
map("n", "<C-S-t>", function()
  for _, f in ipairs(vim.v.oldfiles) do
    if vim.fn.bufloaded(f) == 0 and vim.startswith(f, vim.fn.getcwd() .. "/") and vim.fn.filereadable(f) == 1 then return vim.cmd.edit(vim.fn.fnameescape(f)) end
  end
end, "Open the last closed file")
map({ "n", "i" }, { "<C-PageDown>" }, "<Cmd>BufferLineCycleNext<CR>", "Next tab")
map({ "n", "i" }, { "<C-PageUp>" }, "<Cmd>BufferLineCyclePrev<CR>", "Previous tab")
map("n", { "gt", "]b" }, "<Cmd>BufferLineCycleNext<CR>", "Next tab")
map("n", { "gT", "[b" }, "<Cmd>BufferLineCyclePrev<CR>", "Previous tab")
for i = 1, 9 do map({ "n", "i" }, "<M-" .. i .. ">", "<Cmd>BufferLineGoToBuffer " .. i .. "<CR>", "Tab " .. i) end
map({ "n", "i" }, "<C-F4>", function() Snacks.bufdelete() end, "Close the tab")
map("n", "<C-k>w", function() Snacks.bufdelete.all() end, "Close all tabs")
map("n", "<M-C-t>", function() Snacks.bufdelete.other() end, "Close the other tabs")
map("n", "<C-\\>", "<Cmd>vsplit<CR>", "Split right")
for key, cmd in pairs({ Right = "vsplit", Down = "split", Left = "leftabove vsplit", Up = "leftabove split" }) do map("n", "<C-k><" .. key .. ">", "<Cmd>" .. cmd .. "<CR>", "Split " .. key:lower()) end
map("n", "<C-k>p", function() vim.fn.setreg("+", vim.fn.expand("%:p")) vim.notify("Path copied") end, "Copy the path")
map("n", "<C-k>r", function() vim.ui.open(vim.fn.expand("%:p:h")) end, "Open the folder")
map("n", "<C-k>z", "<Cmd>set wrap!<CR>", "Wrap lines")
map("n", "<C-;>", "<Cmd>set number!<CR>", "Line numbers")

-- Editing
map("n", "<C-/>", "gcc", "Comment") vim.keymap.set("n", "<C-/>", "gcc", { remap = true, desc = "Comment" })
vim.keymap.set("x", "<C-/>", "gcgv", { remap = true, desc = "Comment" })
vim.keymap.set("i", "<C-/>", "<Esc>gcca", { remap = true, desc = "Comment" })
map({ "n", "i" }, "<M-Up>", "<Cmd>move .-2<CR><Cmd>normal! ==<CR>", "Move the line up")
map({ "n", "i" }, "<M-Down>", "<Cmd>move .+1<CR><Cmd>normal! ==<CR>", "Move the line down")
map("x", "<M-Up>", ":move '<-2<CR>gv=gv", "Move up")
map("x", "<M-Down>", ":move '>+1<CR>gv=gv", "Move down")
map({ "n", "i" }, "<C-M-S-Down>", "<Cmd>copy .<CR>", "Duplicate the line")
map({ "n", "i" }, "<C-M-S-Up>", "<Cmd>copy .-1<CR>", "Duplicate the line up")
map("i", "<C-CR>", "<C-o>o", "New line below")
map("i", "<C-S-CR>", "<C-o>O", "New line above")
map("i", "<C-BS>", "<C-w>", "Delete a word")
map("i", "<C-S-v>", "<C-r><C-o>+", "Paste")
map("x", "p", "P", "Paste, keeping what was copied")
map("n", "<Esc>", function() vim.cmd.nohlsearch() if package.loaded["multicursor-nvim"] then require("multicursor-nvim").clearCursors() end end, "Clear")
map("n", { "<C-S-i>" }, function() require("conform").format({ async = true }) end, "Format")
map("x", { "<C-S-i>" }, function() require("conform").format({ async = true }) end, "Format")

-- Code
map("n", { "gd", "<F12>" }, pick("lsp_definitions"), "Definition")
map("n", "gD", function() vim.lsp.buf.declaration() end, "Declaration")
map("n", { "gy", "<C-F12>" }, pick("lsp_type_definitions"), "Type")
map("n", { "gI", "<S-F12>" }, pick("lsp_implementations"), "Implementation")
map("n", { "gA", "grr", "<M-S-F12>" }, pick("lsp_references"), "References")
map("n", "gh", function() vim.lsp.buf.hover() end, "What is this")
map({ "n", "x" }, { "g.", "<C-.>" }, function() vim.lsp.buf.code_action() end, "Fixes")
map("i", "<C-.>", function() vim.lsp.buf.code_action() end, "Fixes")
map("n", { "cd", "<F2>" }, function() vim.lsp.buf.rename() end, "Rename")
map("n", { "g]", "<F8>" }, function() vim.diagnostic.jump({ count = 1 }) end, "Next problem")
map("n", { "g[", "<S-F8>" }, function() vim.diagnostic.jump({ count = -1 }) end, "Previous problem")
map("n", "]r", function() Snacks.words.jump(1, true) end, "Next use")
map("n", "[r", function() Snacks.words.jump(-1, true) end, "Previous use")

-- Several cursors: gl next, gL previous, ga every one; then I or A to type
M.cursors = { { "gl", mode = { "n", "x" } }, { "gL", mode = { "n", "x" } }, { "ga", mode = { "n", "x" } }, { "<M-S-Up>", mode = { "n", "x" } }, { "<M-S-Down>", mode = { "n", "x" } }, { "<M-LeftMouse>", mode = "n" } }
function M.multicursor()
  local mc = require("multicursor-nvim")
  mc.setup()
  map({ "n", "x" }, "gl", function() mc.matchAddCursor(1) end, "Cursor on the next match")
  map({ "n", "x" }, "gL", function() mc.matchAddCursor(-1) end, "Cursor on the previous match")
  map({ "n", "x" }, "ga", function() mc.matchAllAddCursors() end, "Cursor on every match")
  map({ "n", "x" }, "<M-S-Up>", function() mc.lineAddCursor(-1) end, "Cursor above")
  map({ "n", "x" }, "<M-S-Down>", function() mc.lineAddCursor(1) end, "Cursor below")
  map("n", "<M-LeftMouse>", mc.handleMouse, "Cursor here")
end

--- Every action here by name, with its key
function M.palette()
  local items, seen = {}, {}
  for _, a in ipairs(M.all) do
    if not seen[a.desc] and a.desc ~= "Commands" and a.desc ~= "Clear" then
      seen[a.desc] = true
      local parts = {}
      for chord in a.key:gsub("<leader>", "<Space>"):gmatch("%b<>>?[^<]*") do
        local inside, rest = chord:match("^<(.->?)>([^>]*)$")
        parts[#parts + 1] = inside:gsub("C%-", "Ctrl+"):gsub("S%-", "Shift+"):gsub("M%-", "Alt+"):gsub("CR$", "Enter"):gsub("%+(%l)$", function(c) return "+" .. c:upper() end)
        if rest ~= "" then parts[#parts + 1] = rest end
      end
      local key = #parts > 0 and table.concat(parts, " ") or a.key
      items[#items + 1] = { text = a.desc, key = key, action = a }
    end
  end
  for name, c in pairs(vim.api.nvim_get_commands({})) do
    if name:match("^Mason$") or name:match("^Lazy$") or name:match("^Lsp") then items[#items + 1] = { text = name, key = ":" .. name, ex = name } end
  end
  Snacks.picker.pick({ title = "Commands", items = items, layout = "lumen_small", preview = "none",
    format = function(i) return { { i.text }, { col = 0, virt_text = { { i.key, "SnacksPickerDir" } }, virt_text_pos = "right_align", hl_mode = "combine" } } end,
    confirm = function(p, i)
      p:close()
      if not i then return end
      vim.schedule(function()
        if i.ex then return vim.cmd(i.ex) end
        if type(i.action.fn) == "function" then return i.action.fn() end
        vim.api.nvim_feedkeys(vim.keycode(i.action.fn), "m", false)
      end)
    end })
end

-- Git
function M.commit()
  local staged = vim.system({ "git", "diff", "--cached", "--quiet" }):wait().code == 1
  if not staged then return vim.notify("Nothing is staged. Tab in the git panel stages a file.") end
  vim.ui.input({ prompt = "Commit message" }, function(msg)
    if not msg or vim.trim(msg) == "" then return end
    vim.system({ "git", "commit", "-m", msg }, { text = true }, vim.schedule_wrap(function(r)
      vim.notify(vim.trim(r.code == 0 and vim.split(r.stdout, "\n")[1] or r.stderr), r.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR)
    end))
  end)
end
function M.git(buf)
  local gs = require("gitsigns")
  local function m(k, fn, desc) vim.keymap.set("n", k, fn, { buffer = buf, desc = desc }) end
  m("]c", function() if vim.wo.diff then vim.cmd.normal({ "]c", bang = true }) else gs.nav_hunk("next") end end, "Next change")
  m("[c", function() if vim.wo.diff then vim.cmd.normal({ "[c", bang = true }) else gs.nav_hunk("prev") end end, "Previous change")
  m("<C-'>", gs.preview_hunk_inline, "Show the change")
  m("<leader>gs", gs.stage_hunk, "Stage or unstage this change")
  m("<leader>gr", gs.reset_hunk, "Undo this change")
  m("<leader>gd", gs.diffthis, "Compare with the last commit")
  m("<leader>gb", function() gs.blame_line({ full = true }) end, "Who wrote this line")
end

-- Space
map("n", "<leader><space>", pick("smart", { title = "Files" }), "Files")
map("n", "<leader>/", pick("grep"), "Search the project")
map("n", "<leader>e", "<C-S-e>", "Project panel") vim.keymap.set("n", "<leader>e", "<C-S-e>", { remap = true, desc = "Project panel" })
map("n", "<leader>t", dock("terminal"), "Terminal")
map("n", "<leader>aa", dock("agent"), "Open")
map("n", "<leader>ac", dock("agent", "claude", true), "Claude")
map("n", "<leader>ax", dock("agent", "codex", true), "Codex")
map({ "n", "x" }, "<leader>as", dock("add"), "Add this file or selection")
map({ "n", "x" }, "<leader>aq", dock("ask"), "Ask about this")
map("n", "<leader>af", dock("fix"), "Fix this file's errors")
map("n", "<leader>ay", "<Cmd>ClaudeCodeDiffAccept<CR>", "Accept Claude's change")
map("n", "<leader>an", "<Cmd>ClaudeCodeDiffDeny<CR>", "Refuse Claude's change")
map("n", "<leader>gg", "<C-S-g>", "Changes") vim.keymap.set("n", "<leader>gg", "<C-S-g>", { remap = true, desc = "Changes" })
map("n", "<leader>gc", M.commit, "Commit what's staged")
map("n", "<leader>gl", pick("git_log"), "History")
map("n", "<leader>gB", pick("git_branches"), "Branches")
map("n", "<leader>gh", function() Snacks.gitbrowse() end, "Open on GitHub")
map("n", "<leader>ut", function() require("lumen.theme").pick() end, "Theme")
map("n", "<leader>uw", "<Cmd>set wrap!<CR>", "Wrap lines")
map("n", "<leader>uh", function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled()) end, "Inlay hints")
map("n", "<leader>ub", "<Cmd>Gitsigns toggle_current_line_blame<CR>", "Blame beside the line")
map("n", "<leader>uf", function() vim.g.lumen_format = not vim.g.lumen_format vim.notify("Format on save: " .. (vim.g.lumen_format and "on" or "off")) end, "Format on save")
map("n", "<leader>ua", function() vim.g.lumen_autosave = vim.g.lumen_autosave == false vim.notify("Autosave: " .. (vim.g.lumen_autosave and "on" or "off")) end, "Autosave")
map("n", "<leader>?", pick("keymaps"), "Keys")
return M
