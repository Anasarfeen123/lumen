-- Colours: Zed's own themes (One Dark, New Darcula Light) or Lumen's. Dark or light follows the
-- desktop, live: `lumen theme` rewrites generated/tokens.json and this picks it up.
local M = {}

local zed = {
  dark = {
    bg = "#282c33", panel = "#2f343e", raised = "#2f343e", hover = "#363c46", selected = "#454a56", line = "#2d313a",
    border = "#363c46", border_strong = "#464b57",
    fg = "#acb2be", text = "#dce0e5", muted = "#a9afbc", faint = "#878a98", number = "#4e5a5f", number_active = "#d0d4da",
    accent = "#74ade8", on_accent = "#1d2127", match = "#74ade8", current_match = "#e8af74",
    added = "#27a657", modified = "#d3b020", deleted = "#e06c76",
    error = "#d07277", warning = "#dec184", info = "#74ade8", hint = "#788ca6", success = "#a1c181",
    comment = "#5d636f", doc = "#878e98", keyword = "#b477cf", func = "#73ade9", type = "#6eb4bf", string = "#a1c181",
    escape = "#878e98", num = "#bf956a", constant = "#dfc184", property = "#d07277", param = "#d07277", special = "#bf956a",
    operator = "#6eb4bf", punct = "#b2b9c6", tag = "#74ade8", attribute = "#74ade8", title = "#d07277", var = "#acb2be",
    term = { "#282c34", "#e06c75", "#98c379", "#e5c07b", "#61afef", "#c678dd", "#56b6c2", "#abb2bf",
      "#636d83", "#ea858b", "#aad581", "#ffd885", "#85c1ff", "#d398eb", "#6ed5de", "#fafafa" },
  },
  light = {
    bg = "#f4f4f6", panel = "#f0f0f4", raised = "#ffffff", hover = "#e8e8ec", selected = "#dcdce2", line = "#eeeef1",
    border = "#dddde2", border_strong = "#b8b8be",
    fg = "#1a1a1a", text = "#1a1a1a", muted = "#4a4a52", faint = "#6a6a74", number = "#9898a2", number_active = "#1a1a1a",
    accent = "#1a69c7", on_accent = "#ffffff", match = "#f5d67a", current_match = "#eab13a",
    added = "#2d8a3e", modified = "#c97a0a", deleted = "#c42b1c",
    error = "#c42b1c", warning = "#8a7800", info = "#1a69c7", hint = "#0f7b9a", success = "#2d8a3e",
    comment = "#85858f", doc = "#6a6a74", keyword = "#d14c00", func = "#ca6c00", type = "#b27600", string = "#155a2a",
    escape = "#159062", num = "#135dbf", constant = "#643ddb", property = "#761c8f", param = "#1a1a26", special = "#643ddb",
    operator = "#159062", punct = "#585868", tag = "#c97c0d", attribute = "#2c2c39", title = "#d14c00", var = "#1a1a26",
    term = { "#1a1a1a", "#c42b1c", "#2d8a3e", "#8a7800", "#1a69c7", "#9b5dab", "#0f7b9a", "#5c5c66",
      "#6a6a74", "#c42b1c", "#2d8a3e", "#b27600", "#1a69c7", "#9b6dc9", "#0f7b9a", "#1a1a1a" },
  },
}

local function rgb(hex) return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) end
--- `top` laid over `under` at `alpha`
function M.mix(top, under, alpha)
  local r, g, b = rgb(top)
  local x, y, z = rgb(under)
  local function f(a, c) return math.floor(a * alpha + c * (1 - alpha) + 0.5) end
  return ("#%02x%02x%02x"):format(f(r, x), f(g, y), f(b, z))
end

local generated = (vim.env.LUMEN_ROOT or vim.fn.expand("~/.config/lumen")) .. "/generated"
local function tokens()
  local f = io.open(generated .. "/tokens.json")
  if not f then return end
  local ok, t = pcall(vim.json.decode, f:read("a"))
  f:close()
  return ok and type(t) == "table" and t.colors and t.terminal and t or nil
end

local function is_light(hex)
  local r, g, b = rgb(hex)
  return 0.299 * r + 0.587 * g + 0.114 * b > 140
end

local function from_lumen(t)
  local c, term = {}, {}
  for k, v in pairs(t.colors) do c[k] = type(v) == "string" and #v >= 6 and "#" .. v:sub(1, 6) or nil end
  local names = { "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white" }
  for i, n in ipairs(names) do
    term[i], term[i + 8] = "#" .. t.terminal[n], "#" .. t.terminal["bright_" .. n]
  end
  return {
    bg = c.bg, panel = c.surface, raised = c.surface_elevated, hover = c.surface_hover, selected = M.mix(c.text, c.surface_hover, 0.08),
    line = M.mix(c.text, c.bg, 0.04), border = c.surface_hover, border_strong = M.mix(c.text, c.bg, 0.22),
    fg = M.mix(c.text, c.text_secondary, 0.5), text = c.text, muted = c.text_secondary, faint = c.text_muted, number = M.mix(c.text_muted, c.bg, 0.6),
    number_active = c.text, accent = c.accent, on_accent = c.on_accent, match = c.accent, current_match = c.warning,
    added = c.success, modified = c.warning, deleted = c.error, error = c.error, warning = c.warning, info = c.accent,
    hint = c.text_muted, success = c.success, comment = c.text_muted, doc = c.text_muted, keyword = term[6], func = term[5],
    type = term[7], string = term[3], escape = c.text_muted, num = term[4], constant = term[4], property = c.text_secondary, param = c.text,
    special = term[2], operator = c.text_secondary, punct = c.text_muted, tag = term[5], attribute = term[7], title = c.accent, var = c.text, term = term,
  }
end

local store = vim.fn.stdpath("state") .. "/theme"
local function saved()
  local f = io.open(store)
  if not f then return "zed" end
  local name = f:read("l")
  f:close()
  return name == "lumen" and "lumen" or "zed"
end

--- The terminal's own background, so kitty's padding has the editor's colour. Put back on leaving.
local function tell_terminal(hex)
  if #vim.api.nvim_list_uis() == 0 or not vim.api.nvim_ui_send then return end
  vim.api.nvim_ui_send(hex and ("\27]11;%s\27\\"):format(hex) or "\27]111\27\\")
  -- kitty: no margin round the editor while it's open (kitty.conf allows just this one command)
  local id = tonumber(vim.env.KITTY_WINDOW_ID)
  if not id or vim.g.lumen_pager then return end
  local spacing = {}
  for _, edge in ipairs({ "left", "right", "top", "bottom" }) do spacing["padding-" .. edge] = hex and 0 or vim.NIL end
  vim.api.nvim_ui_send("\27P@kitty-cmd" .. vim.json.encode({ cmd = "set-spacing", version = { 0, 42, 0 }, no_response = true, payload = { settings = spacing, match_window = "id:" .. id } }) .. "\27\\")
end

--- A see-through terminal lets the desktop show wherever a cell has exactly its background colour, so
--- the terminal's is one step off the editor's: same to the eye, and the editor stays solid.
function M.behind(hex)
  local r, g, b = rgb(hex)
  return ("#%02x%02x%02x"):format(r, g, b < 255 and b + 1 or b - 1)
end

function M.groups(p, dark)
  local function tint(c, a) return M.mix(c, p.bg, a) end
  local g = {
    Normal = { fg = p.fg, bg = p.bg }, NormalNC = { link = "Normal" }, EndOfBuffer = { fg = p.bg },
    NormalFloat = { fg = p.fg, bg = p.raised }, FloatBorder = { fg = p.border_strong, bg = p.raised }, FloatTitle = { fg = p.text, bg = p.raised, bold = true },
    FloatFooter = { fg = p.faint, bg = p.raised },
    Cursor = { fg = p.bg, bg = p.accent }, CursorLine = { bg = p.line }, CursorColumn = { bg = p.line }, ColorColumn = { bg = p.line },
    LineNr = { fg = p.number }, CursorLineNr = { fg = p.number_active }, SignColumn = {}, FoldColumn = { fg = p.number }, Folded = { bg = p.line },
    WinSeparator = { fg = p.border, bg = p.bg }, Visual = { bg = tint(p.accent, 0.24) }, MatchParen = { bg = p.selected, bold = true },
    Search = { fg = not dark and p.text or nil, bg = dark and tint(p.match, 0.40) or p.match },
    CurSearch = { fg = p.bg, bg = p.current_match }, IncSearch = { link = "CurSearch" }, Substitute = { link = "CurSearch" },
    NonText = { fg = p.number }, Whitespace = { fg = p.number }, SpecialKey = { fg = p.number }, Conceal = { fg = p.faint }, Directory = { fg = p.text },
    Pmenu = { fg = p.fg, bg = p.raised }, PmenuSel = { bg = p.selected }, PmenuSbar = { bg = p.raised }, PmenuThumb = { bg = p.border_strong },
    PmenuMatch = { fg = p.accent, bold = true }, PmenuBorder = { link = "FloatBorder" },
    StatusLine = { fg = p.muted, bg = p.panel }, StatusLineNC = { link = "StatusLine" }, WinBar = { fg = p.muted, bg = p.bg }, WinBarNC = { fg = p.faint, bg = p.bg },
    TabLine = { fg = p.muted, bg = p.panel }, TabLineFill = { bg = p.panel }, TabLineSel = { fg = p.text, bg = p.bg },
    MsgArea = { fg = p.fg }, ModeMsg = { fg = p.muted }, MoreMsg = { fg = p.accent }, Question = { fg = p.accent }, ErrorMsg = { fg = p.error }, WarningMsg = { fg = p.warning },
    Title = { fg = p.title, bold = true }, QuickFixLine = { bg = p.selected },
    DiffAdd = { bg = tint(p.added, 0.18) }, DiffChange = { bg = tint(p.modified, 0.10) }, DiffDelete = { bg = tint(p.deleted, 0.18) }, DiffText = { bg = tint(p.modified, 0.28) },
    Added = { fg = p.added }, Changed = { fg = p.modified }, Removed = { fg = p.deleted },
    GitSignsAdd = { fg = p.added }, GitSignsChange = { fg = p.modified }, GitSignsDelete = { fg = p.deleted }, GitSignsCurrentLineBlame = { fg = p.faint },

    Comment = { fg = p.comment }, String = { fg = p.string }, Character = { link = "String" }, Number = { fg = p.num }, Boolean = { fg = p.num }, Float = { link = "Number" },
    Constant = { fg = p.constant }, Identifier = { fg = p.var }, Function = { fg = p.func }, Statement = { fg = p.keyword }, Keyword = { fg = p.keyword },
    Operator = { fg = p.operator }, PreProc = { fg = p.keyword }, Type = { fg = p.type }, Special = { fg = p.special }, Delimiter = { fg = p.punct },
    Tag = { fg = p.tag }, Underlined = { fg = p.accent, underline = true }, Error = { fg = p.error }, Todo = { fg = p.warning, bold = true },
    ["@variable"] = { fg = p.var }, ["@variable.parameter"] = { fg = p.param }, ["@variable.builtin"] = { fg = p.special }, ["@variable.member"] = { fg = p.property },
    ["@property"] = { fg = p.property }, ["@module"] = { fg = p.text }, ["@constructor"] = { fg = p.func }, ["@label"] = { fg = p.accent },
    ["@constant"] = { fg = p.constant }, ["@constant.builtin"] = { fg = p.num }, ["@string.escape"] = { fg = p.escape }, ["@string.regexp"] = { fg = p.num },
    ["@string.special"] = { fg = p.num }, ["@comment.documentation"] = { fg = p.doc }, ["@attribute"] = { fg = p.attribute }, ["@type.builtin"] = { fg = p.type },
    ["@function.builtin"] = { fg = p.func }, ["@punctuation.bracket"] = { fg = p.punct }, ["@punctuation.delimiter"] = { fg = p.punct },
    ["@punctuation.special"] = { fg = p.special }, ["@tag"] = { fg = p.tag }, ["@tag.builtin"] = { fg = p.tag }, ["@tag.attribute"] = { fg = p.attribute }, ["@tag.delimiter"] = { fg = p.punct },
    ["@markup.heading"] = { fg = p.title, bold = true }, ["@markup.strong"] = { fg = p.num, bold = true }, ["@markup.italic"] = { fg = p.accent, italic = true },
    ["@markup.raw"] = { fg = p.string }, ["@markup.link"] = { fg = p.func }, ["@markup.link.url"] = { fg = p.type, underline = true }, ["@markup.list"] = { fg = p.property },
    ["@lsp.type.variable"] = {}, ["@lsp.type.parameter"] = { link = "@variable.parameter" }, ["@lsp.type.property"] = { link = "@property" },
    ["@lsp.type.enumMember"] = { link = "@constant" }, ["@lsp.type.namespace"] = { link = "@module" },
    LspReferenceText = { bg = tint(p.accent, 0.12) }, LspReferenceRead = { link = "LspReferenceText" }, LspReferenceWrite = { bg = p.selected },
    LspInlayHint = { fg = p.hint, bg = p.line }, LspSignatureActiveParameter = { fg = p.accent, bold = true },

    SnacksNormal = { link = "NormalFloat" }, SnacksPicker = { fg = p.fg, bg = p.raised }, SnacksPickerBorder = { link = "FloatBorder" }, SnacksPickerTitle = { link = "FloatTitle" },
    SnacksPickerMatch = { fg = p.accent, bold = true }, SnacksPickerListCursorLine = { bg = p.selected }, SnacksPickerDir = { fg = p.faint }, SnacksPickerFile = { fg = p.text },
    SnacksPickerPrompt = { fg = p.accent }, SnacksPickerTree = { fg = p.border_strong }, SnacksPickerDirectory = { fg = p.text }, SnacksPickerPathHidden = { fg = p.faint },
    SnacksPickerPathIgnored = { fg = p.faint }, SnacksPickerTotals = { fg = p.faint }, SnacksPickerSelected = { fg = p.accent },
    SnacksPickerGitStatusUntracked = { fg = p.added }, SnacksPickerGitStatusAdded = { fg = p.added }, SnacksPickerGitStatusStaged = { fg = p.added },
    SnacksPickerGitStatusModified = { fg = p.warning }, SnacksPickerGitStatusDeleted = { fg = p.deleted }, SnacksPickerGitStatusRenamed = { fg = p.accent }, SnacksPickerGitStatusIgnored = { fg = p.faint },
    SnacksIndent = { fg = p.border }, SnacksIndentScope = { fg = p.border_strong }, SnacksInputBorder = { fg = p.accent, bg = p.raised }, SnacksInputTitle = { link = "FloatTitle" },
    SnacksInputNormal = { link = "NormalFloat" }, SnacksDashboardHeader = { fg = p.accent }, SnacksDashboardIcon = { fg = p.faint }, SnacksDashboardDesc = { fg = p.text }, SnacksDashboardKey = { fg = p.faint },
    SnacksDashboardFile = { fg = p.text }, SnacksDashboardDir = { fg = p.faint }, SnacksDashboardTitle = { fg = p.muted }, SnacksDashboardFooter = { fg = p.faint }, SnacksDashboardSpecial = { fg = p.accent },
    BlinkCmpMenuBorder = { link = "FloatBorder" }, BlinkCmpDocBorder = { link = "FloatBorder" }, BlinkCmpLabelMatch = { fg = p.accent, bold = true }, BlinkCmpLabelDescription = { fg = p.faint }, BlinkCmpLabelDetail = { fg = p.faint },
    WhichKey = { fg = p.accent }, WhichKeyDesc = { fg = p.fg }, WhichKeyGroup = { fg = p.text }, WhichKeySeparator = { fg = p.border_strong }, WhichKeyNormal = { bg = p.raised },
    MultiCursorCursor = { bg = p.accent, fg = p.bg }, MultiCursorVisual = { link = "Visual" }, TreesitterContext = { bg = p.panel },

    LumenPanel = { fg = p.fg, bg = p.panel }, LumenPanelSeparator = { fg = p.border, bg = p.panel },
    LumenBarText = { fg = p.text, bg = p.panel }, LumenBarMuted = { fg = p.muted, bg = p.panel }, LumenBarError = { fg = p.error, bg = p.panel }, LumenBarWarn = { fg = p.warning, bg = p.panel },
    LumenBarOk = { fg = p.success, bg = p.panel }, LumenTab = { fg = p.muted, bg = p.panel }, LumenTabOn = { fg = p.text, bg = p.bg }, LumenTabMark = { fg = p.accent, bg = p.bg }, LumenTabMarkOff = { fg = p.accent, bg = p.panel },
  }
  for name, colour in pairs({ Error = p.error, Warn = p.warning, Info = p.info, Hint = p.hint, Ok = p.success }) do
    g["Diagnostic" .. name] = { fg = colour }
    g["DiagnosticUnderline" .. name] = { undercurl = true, sp = colour }
  end
  g.DiagnosticUnnecessary = { fg = p.faint }
  for kind, colour in pairs({ Function = p.func, Method = p.func, Constructor = p.func, Class = p.type, Struct = p.type, Interface = p.type, Enum = p.type, Keyword = p.keyword,
    Variable = p.var, Field = p.property, Property = p.property, Constant = p.constant, EnumMember = p.constant, Value = p.num, Snippet = p.string, Text = p.muted, Module = p.muted, File = p.muted, Folder = p.muted }) do
    g["BlinkCmpKind" .. kind] = { fg = colour }
  end
  return g
end

function M.apply(name)
  M.name = name or M.name or saved()
  local t = tokens()
  local dark = not (t and is_light("#" .. t.colors.bg))
  local p = M.name == "lumen" and t and from_lumen(t) or zed[dark and "dark" or "light"]
  M.palette = p
  vim.o.background = dark and "dark" or "light"
  vim.cmd.highlight("clear")
  vim.g.colors_name = "lumen"
  for group, spec in pairs(M.groups(p, dark)) do vim.api.nvim_set_hl(0, group, spec) end
  for i, colour in ipairs(p.term) do vim.g["terminal_color_" .. (i - 1)] = colour end
  tell_terminal(M.behind(p.bg))
end

function M.set(name)
  vim.fn.mkdir(vim.fn.fnamemodify(store, ":h"), "p")
  vim.fn.writefile({ name }, store)
  M.name = name
  vim.cmd.colorscheme("lumen")
end

function M.pick()
  vim.ui.select({ "zed", "lumen" }, {
    prompt = "Theme",
    format_item = function(n) return n == "zed" and "Zed: One Dark, New Darcula Light" or "Lumen: the desktop's colours" end,
  }, function(n) if n then M.set(n) end end)
end

local group = vim.api.nvim_create_augroup("LumenTheme", {})
vim.api.nvim_create_autocmd({ "UIEnter", "VimResume" }, { group = group, callback = function() tell_terminal(M.behind(M.palette.bg)) end })
vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, { group = group, callback = function() tell_terminal() end })

-- `lumen theme` replaces the file, so the folder is watched, not the file.
local watcher, wait = vim.uv.new_fs_event(), assert(vim.uv.new_timer())
if watcher and vim.uv.fs_stat(generated) then
  watcher:start(generated, {}, function(_, file)
    if file and not file:find("^tokens%.json") then return end
    wait:start(200, 0, vim.schedule_wrap(function() if tokens() then vim.cmd.colorscheme("lumen") end end))
  end)
end

return M
