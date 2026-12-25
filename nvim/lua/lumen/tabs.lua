-- Zed's tab bar: the name, a dot when unsaved, the active tab in the editor's colour.
local on, off = "LumenTabOn", "LumenTab"
local function same(group) return { fg = { attribute = "fg", highlight = group }, bg = { attribute = "bg", highlight = group }, bold = false, italic = false } end
local groups = { fill = same(off), offset_separator = same("LumenPanelSeparator"), tab_close = same(off), trunc_marker = same(off) }
for _, part in ipairs({ "background", "buffer", "close_button", "duplicate", "numbers", "tab", "separator", "indicator", "modified" }) do
  local mark = part == "modified"
  if part == "background" or part == "buffer" then
    groups[part == "buffer" and "buffer_visible" or part] = same(off)
    if part == "buffer" then groups.buffer_selected = same(on) end
  else
    if part ~= "indicator" then groups[part] = same(mark and "LumenTabMarkOff" or off) end
    if part ~= "tab" then groups[part .. "_visible"] = same(mark and "LumenTabMarkOff" or off) end
    groups[part .. "_selected"] = same(mark and "LumenTabMark" or on)
  end
end
return {
  highlights = groups,
  options = {
    close_command = function(n) Snacks.bufdelete(n) end, middle_mouse_command = function(n) Snacks.bufdelete(n) end, right_mouse_command = false,
    indicator = { style = "none" }, separator_style = { "", "" }, modified_icon = "●", buffer_close_icon = "×", close_icon = "×",
    show_close_icon = false, always_show_bufferline = true, tab_size = 14, themable = true,
    offsets = { { filetype = "snacks_layout_box", text = function() return " " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":t") end, highlight = "LumenBarText", text_align = "left", separator = true } },
    custom_filter = function(buf) return vim.bo[buf].buftype == "" and (vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].modified) end,
  },
}
