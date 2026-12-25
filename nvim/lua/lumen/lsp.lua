-- Language servers. Like Zed, one is fetched the first time a file needs it (into this config's own
-- folder); ones already on the system, or in the other Neovim's Mason folder, are used as they are.
local bin = vim.fn.expand("~/.local/share/nvim/mason/bin")
if vim.uv.fs_stat(bin) and not vim.env.PATH:find(bin, 1, true) then vim.env.PATH = vim.env.PATH .. ":" .. bin end

-- server = { command, Mason package (nil: only if installed), only when this file mentions this word }
local servers = {
  vtsls = { "vtsls", "vtsls" }, eslint = { "vscode-eslint-language-server", "eslint-lsp", "package.json", "eslint" },
  tailwindcss = { "tailwindcss-language-server", "tailwindcss-language-server", "package.json", "tailwindcss" },
  basedpyright = { "basedpyright-langserver", "basedpyright" }, ruff = { "ruff", "ruff" },
  gopls = { "gopls", "gopls" }, rust_analyzer = { "rust-analyzer", "rust-analyzer" }, clangd = { "clangd", "clangd" },
  lua_ls = { "lua-language-server", "lua-language-server" }, bashls = { "bash-language-server", "bash-language-server" },
  jsonls = { "vscode-json-language-server", "json-lsp" }, yamlls = { "yaml-language-server", "yaml-language-server" },
  html = { "vscode-html-language-server", "html-lsp" }, cssls = { "vscode-css-language-server", "css-lsp" }, emmet_language_server = { "emmet-language-server", "emmet-language-server" },
  dockerls = { "docker-langserver", "dockerfile-language-server" }, taplo = { "taplo", "taplo" }, marksman = { "marksman" },
  intelephense = { "intelephense", "intelephense" }, jdtls = { "jdtls", "jdtls" }, ruby_lsp = { "ruby-lsp" }, qmlls = { "qmlls" },
}

vim.lsp.config("*", { capabilities = (function()
  local ok, blink = pcall(require, "blink.cmp")
  return ok and blink.get_lsp_capabilities() or nil
end)() })
vim.lsp.config("lua_ls", { settings = { Lua = { runtime = { version = "LuaJIT" }, workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } }, telemetry = { enable = false }, diagnostics = { globals = { "vim", "Snacks" } } } } })
vim.lsp.config("basedpyright", { settings = { basedpyright = { analysis = { typeCheckingMode = "standard" } } } })
vim.lsp.config("qmlls", { cmd = { "qmlls", "-E" } })

local function mentions(file, word)
  local found = vim.fs.find(file, { upward = true, path = vim.fn.getcwd() })[1]
  local f = found and io.open(found)
  if not f then return false end
  local text = f:read("a")
  f:close()
  return text:find(word, 1, true) ~= nil
end

local done = {}
local function fetch(name, spec)
  local registry = require("mason-registry")
  registry.refresh(vim.schedule_wrap(function()
    local ok, package = pcall(registry.get_package, spec[2])
    if not ok or package:is_installing() then return end
    vim.notify("Fetching " .. spec[2])
    package:install({}, vim.schedule_wrap(function(worked)
      if worked then vim.lsp.enable(name)
      else vim.notify(spec[2] .. " couldn't be installed. :Mason shows why.", vim.log.levels.WARN) end
    end))
  end))
end

local function want(ft)
  for name, spec in pairs(servers) do
    local config = not done[name] and vim.lsp.config[name]
    if config and vim.tbl_contains(config.filetypes or {}, ft) and (not spec[3] or mentions(spec[3], spec[4])) then
      done[name] = true
      if vim.fn.executable(spec[1]) == 1 then vim.lsp.enable(name)
      elseif spec[2] and #vim.api.nvim_list_uis() > 0 then fetch(name, spec) end
    end
  end
end

local group = vim.api.nvim_create_augroup("LumenLsp", {})
vim.api.nvim_create_autocmd("FileType", { group = group, callback = function(ev)
  if vim.bo[ev.buf].buftype == "" and ev.match ~= "bigfile" then want(ev.match) end
end })
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= "" then want(vim.bo[buf].filetype) end
end
