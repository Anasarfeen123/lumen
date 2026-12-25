-- Formatting on save where Zed does it by default (Rust, Go, Zig…); elsewhere on Ctrl+Shift+I.
-- <leader>uf turns it on or off for everything.
local prettier = { "prettier" }
local by_ft = { python = { "ruff_format" }, lua = { "stylua" }, sh = { "shfmt" }, bash = { "shfmt" }, rust = { "rustfmt" }, go = { "gofmt" }, toml = { "taplo" }, qml = { "qmlformat" } }
for _, ft in ipairs({ "javascript", "javascriptreact", "typescript", "typescriptreact", "vue", "css", "scss", "less", "html", "json", "jsonc", "yaml", "markdown", "graphql" }) do by_ft[ft] = prettier end
local on_save = { rust = true, go = true, zig = true, dart = true, elixir = true, terraform = true }

return {
  formatters_by_ft = by_ft,
  formatters = { qmlformat = { command = "qmlformat", args = { "-i", "$FILENAME" }, stdin = false } },
  default_format_opts = { lsp_format = "fallback" },
  notify_no_formatters = true,
  format_on_save = function(buf)
    if vim.g.lumen_autosaving then return end
    local want = vim.g.lumen_format
    if want == nil then want = on_save[vim.bo[buf].filetype] end
    if want then return { timeout_ms = 2000, lsp_format = "fallback" } end
  end,
}
