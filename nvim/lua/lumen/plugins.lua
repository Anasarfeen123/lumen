-- Few plugins, each for something Zed has built in.
local path = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(path) then
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", "https://github.com/folke/lazy.nvim.git", path })
  if vim.v.shell_error ~= 0 then
    vim.notify("The plugins couldn't be downloaded, so this is plain Neovim for now.\n" .. out, vim.log.levels.WARN)
    return
  end
end
vim.opt.rtp:prepend(path)

--- A picker that sits on the left, like Zed's panels
local function left(width) return { preset = "sidebar", preview = false, layout = { position = "left", width = width or 32 } } end

require("lazy").setup({
  { "folke/snacks.nvim", lazy = false, priority = 900, opts = {
    bigfile = {}, quickfile = {}, input = {}, words = { debounce = 100 },
    notifier = { style = "compact", timeout = 3000, top_down = false, margin = { bottom = 1, right = 1 } },
    indent = { indent = { char = "│" }, scope = { char = "│" }, animate = { enabled = false } },
    scroll = { animate = { duration = { step = 12, total = 160 }, easing = "outCubic" } },
    explorer = { replace_netrw = true },
    dashboard = {
      width = 44,
      preset = { keys = {
        { icon = "\u{f07b}  ", key = "p", desc = "Projects", action = function() Snacks.picker.projects() end },
        { icon = "\u{f002}  ", key = "f", desc = "Find a file", action = function() Snacks.picker.files() end },
        { icon = "\u{f1da}  ", key = "r", desc = "Recent files", action = function() Snacks.picker.recent() end },
        { icon = "\u{f15b}  ", key = "n", desc = "New file", action = ":enew" },
        { icon = "\u{f011}  ", key = "q", desc = "Quit", action = ":qa" },
      } },
      sections = { { section = "keys", gap = 0, padding = 1 }, { title = "Projects", section = "projects", limit = 6, padding = 1 } },
    },
    picker = {
      prompt = "\u{f002}  ", ui_select = true,
      layout = { preset = function() return vim.o.columns >= 130 and "lumen" or "lumen_small" end },
      layouts = {
        lumen = { layout = { box = "horizontal", width = 0.8, height = 0.72, row = 3, backdrop = 80,
          { box = "vertical", border = "rounded", title = "{title}", { win = "input", height = 1, border = "bottom" }, { win = "list", border = "none" } },
          { win = "preview", border = "rounded", width = 0.55 } } },
        lumen_small = { preview = false, layout = { box = "vertical", width = 0.6, min_width = 60, height = 0.6, row = 3, border = "rounded", title = "{title}", backdrop = 80,
          { win = "input", height = 1, border = "bottom" }, { win = "list", border = "none" } } },
      },
      formatters = { file = { filename_first = true } },
      win = { input = { keys = { ["<Esc>"] = { "close", mode = { "n", "i" } }, ["<C-Enter>"] = { "edit_vsplit", mode = { "n", "i" } } } } },
      sources = {
        files = { hidden = true }, grep = { hidden = true },
        explorer = { hidden = true, follow_file = true, title = "", layout = vim.tbl_extend("force", left(32), { hidden = { "input" } }), win = { list = { keys = {
          ["<Esc>"] = false, ["<Space>"] = "confirm", ["R"] = "explorer_rename", ["<F2>"] = "explorer_rename", ["D"] = "explorer_del", ["-"] = "explorer_up", ["<C-n>"] = "explorer_add",
          ["<C-k>"] = false, ["<C-j>"] = false, ["<C-t>"] = false, ["<C-p>"] = false, ["<C-b>"] = false,
        } } } },
        projects = { dev = { "~/Projects" }, patterns = { ".git", "package.json", "Cargo.toml", "go.mod", "pyproject.toml" },
          confirm = function(picker, item) picker:close() if item then require("lumen.start").open(item.file) end end },
      },
    },
  } },

  { "nvim-treesitter/nvim-treesitter", branch = "main", lazy = false, build = ":TSUpdate", config = function()
    local ts = require("nvim-treesitter")
    local known, asked = nil, {}
    vim.api.nvim_create_autocmd("FileType", { callback = function(ev)
      local lang = vim.treesitter.language.get_lang(ev.match)
      if not lang or vim.bo[ev.buf].buftype ~= "" then return end
      if pcall(vim.treesitter.start, ev.buf, lang) then
        vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        return
      end
      known = known or ts.get_available()
      if asked[lang] or #vim.api.nvim_list_uis() == 0 or not vim.tbl_contains(known, lang) then return end
      asked[lang] = true
      ts.install({ lang }):await(vim.schedule_wrap(function()
        if vim.api.nvim_buf_is_valid(ev.buf) then pcall(vim.treesitter.start, ev.buf, lang) end
      end))
    end })
  end },
  { "windwp/nvim-ts-autotag", event = "InsertEnter", opts = {} },

  { "neovim/nvim-lspconfig", event = { "BufReadPre", "BufNewFile" }, dependencies = { "mason-org/mason.nvim" }, config = function() require("lumen.lsp") end },
  { "mason-org/mason.nvim", cmd = "Mason", opts = { ui = { border = "rounded", backdrop = 80 } } },
  { "saghen/blink.cmp", version = "1.*", event = { "InsertEnter", "CmdlineEnter" }, dependencies = { "rafamadriz/friendly-snippets" }, opts = {
    -- Enter and Tab both accept, as in Zed
    keymap = { preset = "enter", ["<Tab>"] = { "snippet_forward", "accept", "fallback" }, ["<S-Tab>"] = { "snippet_backward", "fallback" } },
    completion = {
      list = { selection = { preselect = true, auto_insert = false } },
      menu = { border = "rounded", draw = { treesitter = { "lsp" } } },
      documentation = { auto_show = true, auto_show_delay_ms = 250, window = { border = "rounded" } },
    },
    signature = { enabled = true, window = { border = "rounded" } },
    cmdline = { keymap = { preset = "cmdline" }, completion = { menu = { auto_show = true }, list = { selection = { preselect = false } } } },
    sources = { default = { "lsp", "path", "snippets", "buffer" } },
  } },
  { "stevearc/conform.nvim", cmd = "ConformInfo", event = "BufWritePre", opts = function() return require("lumen.format") end },

  { "lewis6991/gitsigns.nvim", event = { "BufReadPre", "BufNewFile" }, opts = {
    signs = { add = { text = "▎" }, change = { text = "▎" }, delete = { text = "▁" }, topdelete = { text = "▔" }, changedelete = { text = "▎" }, untracked = { text = "▎" } },
    signs_staged_enable = false, current_line_blame = true, current_line_blame_opts = { delay = 400 },
    current_line_blame_formatter = "    <author>, <author_time:%R> · <summary>",
    on_attach = function(buf) require("lumen.keys").git(buf) end,
  } },

  { "akinsho/bufferline.nvim", event = "VeryLazy", dependencies = { "echasnovski/mini.icons" }, opts = function() return require("lumen.tabs") end },
  { "Bekaboo/dropbar.nvim", event = { "BufReadPost", "BufNewFile" }, opts = {
    icons = { ui = { bar = { separator = " › " } } },
    bar = { enable = function(buf, win)
      return vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= "" and vim.fn.win_gettype(win) == ""
    end },
  } },
  { "echasnovski/mini.icons", lazy = true, opts = {}, init = function()
    package.preload["nvim-web-devicons"] = function() require("mini.icons").mock_nvim_web_devicons() return package.loaded["nvim-web-devicons"] end
  end },
  { "folke/which-key.nvim", event = "VeryLazy", opts = { preset = "helix", delay = 350, icons = { mappings = false }, show_help = false,
    spec = { { "<leader>a", group = "Agent" }, { "<leader>g", group = "Git" }, { "<leader>u", group = "Switch" }, { "<C-k>", group = "More" } } } },

  { "jake-stewart/multicursor.nvim", keys = require("lumen.keys").cursors, config = function() require("lumen.keys").multicursor() end },
  { "echasnovski/mini.ai", event = "VeryLazy", opts = { n_lines = 300 } },
  { "echasnovski/mini.pairs", event = "InsertEnter", opts = {} },
  { "echasnovski/mini.surround", event = "VeryLazy", opts = { mappings = { add = "ys", delete = "ds", replace = "cs", find = "", find_left = "", highlight = "", update_n_lines = "" }, search_method = "cover_or_next" },
    config = function(_, opts)
      require("mini.surround").setup(opts)
      vim.keymap.del("x", "ys")
      vim.keymap.set("x", "S", [[:<C-u>lua MiniSurround.add('visual')<CR>]], { silent = true, desc = "Surround" })
      vim.keymap.set("n", "yss", "ys_", { remap = true, desc = "Surround the line" })
    end },

  -- Makes this Neovim an "IDE" Claude Code can connect to: it sees the open file, the selection and
  -- the errors, and its edits come up as a diff to accept. The panel itself is lumen.dock.
  { "coder/claudecode.nvim", lazy = true, opts = { auto_start = true, terminal = { provider = "none" }, log_level = "error",
    diff_opts = { layout = "vertical", open_in_new_tab = true, keep_terminal_focus = false } } },
}, {
  defaults = { lazy = false },
  lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json",
  install = { colorscheme = { "lumen" } },
  checker = { enabled = false }, change_detection = { enabled = false },
  ui = { border = "rounded", backdrop = 80 }, rocks = { enabled = false },
  performance = { rtp = { disabled_plugins = { "gzip", "netrwPlugin", "tarPlugin", "tohtml", "tutor", "zipPlugin" } } },
})
