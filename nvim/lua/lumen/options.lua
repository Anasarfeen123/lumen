-- Zed's defaults, plus the ones changed in ~/.config/zed/settings.json.
local o = vim.opt
o.number = true
o.relativenumber = false
o.signcolumn = "yes"
o.cursorline = true
o.wrap = false
o.linebreak = true
o.breakindent = true
o.scrolloff = 3
o.sidescrolloff = 5
o.expandtab = true
o.tabstop = 4
o.shiftwidth = 4
o.smartindent = true
o.ignorecase = true
o.smartcase = true
o.inccommand = "split"
o.splitright = true
o.splitbelow = true
o.splitkeep = "screen"
o.termguicolors = true
o.showmode = false
o.showcmd = false
o.ruler = false
o.cmdheight = 0
o.laststatus = 3
o.showtabline = 2
o.pumheight = 12
o.winborder = "rounded"
o.mouse = "a"
o.mousemoveevent = true
o.undofile = true
o.swapfile = false        -- autosave writes after a second; a swap file only asks questions
o.autoread = true
o.updatetime = 300
o.timeoutlen = 500
o.confirm = true
o.foldlevelstart = 99
o.foldmethod = "expr"
o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
o.foldtext = ""
o.fillchars = { eob = " ", fold = " ", diff = " ", vert = "│", horiz = "─" }
o.guicursor = "n-v-c-sm:block,i-ci-ve:ver25-blinkwait700-blinkon500-blinkoff500,r-cr-o:hor20,t:ver25"
o.sessionoptions = { "buffers", "curdir", "tabpages", "winsize", "folds" }
o.diffopt:append({ "linematch:60", "algorithm:histogram" })
o.shortmess:append("WIcCs")
o.title = true
o.titlestring = [[%{fnamemodify(getcwd(), ':t') .. (&buftype ==# '' && expand('%:t') !=# '' ? ' – ' .. expand('%:t') : '')}]]
-- Closing panels can leave rows to the (hidden) command line: give them back
vim.api.nvim_create_autocmd({ "WinResized", "WinClosed" }, { callback = vim.schedule_wrap(function() if vim.o.cmdheight ~= 0 and vim.fn.mode() ~= "c" then vim.o.cmdheight = 0 end end) })
vim.schedule(function() vim.o.clipboard = "unnamedplus" end)

-- Languages whose own formatters use two spaces
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "javascript", "javascriptreact", "typescript", "typescriptreact", "json", "jsonc", "html", "css", "scss", "yaml", "lua", "vue", "svelte" },
  callback = function(ev)
    vim.bo[ev.buf].tabstop, vim.bo[ev.buf].shiftwidth = 2, 2
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "gitcommit", "text" },
  callback = function() vim.wo[0][0].wrap = true end,
})

vim.diagnostic.config({
  severity_sort = true,
  virtual_text = false,     -- as in Zed: squiggles, and the message on hover or ]d
  underline = true,
  signs = false,
  float = { border = "rounded", source = "if_many" },
  jump = { on_jump = function(_, buf) vim.diagnostic.open_float({ bufnr = buf, scope = "cursor", focus = false }) end },
})
vim.filetype.add({ extension = { mdx = "markdown" }, filename = { ["AGENTS.md"] = "markdown", ["CLAUDE.md"] = "markdown" } })
