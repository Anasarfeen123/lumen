-- Lumen's Neovim: Zed with Vim mode, in the terminal.
--
-- Used inside Lumen only: kitty.conf sets NVIM_APPNAME=lumen/nvim, so this folder is the config and
-- ~/.config/nvim stays as it is (`NVIM_APPNAME=nvim nvim` runs that one). Plugins and state live in
-- ~/.local/share/lumen/nvim and ~/.local/state/lumen/nvim.
--
-- Your own changes: ~/.config/lumen/nvim/lua/local.lua (git-ignored), loaded last.
vim.loader.enable()
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
-- Neovim nightly calls vim.F.if_nil vim.nonnil now and warns about the old name, which plugins
-- (bufferline, dropbar, conform) still use. It's the same function.
if vim.nonnil then vim.F.if_nil = vim.nonnil end

require("lumen.options")
if vim.g.lumen_pager then return end      -- reading kitty's scrollback: nothing else needed
vim.cmd.colorscheme("lumen")
require("lumen.plugins")
require("lumen.keys")
require("lumen.files")
require("lumen.bars")
require("lumen.start")
if vim.uv.fs_stat(vim.fn.stdpath("config") .. "/lua/local.lua") then require("local") end
