-- Wygląd: motyw Zenbones (stark), pasek zakładek na dole jak w tmuxie, status
local wezterm = require 'wezterm'

local M = {}

-- Motyw Zenbones dark, wariant "stark", ten sam co w Neovimie (nvim/lua/dawid/plugins/colors.lua).
-- Kolory z extras/wezterm/Zenbones_dark.toml w repo zenbones; tło podmienione na stark (#171210,
-- odczytane z motywu w Neovimie; domyślny zenbones ma #1C1917).
local BACKGROUND = '#171210'

local palette = {
  fg = '#B4BDC3',
  selection = '#37393B',
  comment = '#6C615B',
  blue = '#6099C0',
  orange = '#B77E64',
}

local zenbones_stark = {
  foreground = palette.fg,
  background = BACKGROUND,
  cursor_fg = BACKGROUND,
  cursor_bg = '#C4CACF',
  cursor_border = BACKGROUND,
  selection_fg = palette.fg,
  selection_bg = palette.selection,
  ansi = { BACKGROUND, '#DE6E7C', '#819B69', '#B77E64', '#6099C0', '#B279A7', '#66A5AD', '#B4BDC3' },
  brights = { '#403833', '#E8838F', '#8BAE68', '#D68C67', '#61ABDA', '#CF86C1', '#65B8C1', '#888F94' },
  tab_bar = {
    background = BACKGROUND,
    active_tab = { bg_color = palette.selection, fg_color = palette.fg },
    inactive_tab = { bg_color = BACKGROUND, fg_color = palette.comment },
    inactive_tab_hover = { bg_color = palette.selection, fg_color = palette.fg },
  },
}

local colors = {
  workspace = palette.blue,
  leader = palette.orange,
  muted = palette.comment,
}

function M.apply(config)
  config.font = wezterm.font('JetBrains Mono') -- wbudowana w WezTerm
  config.color_schemes = { ['zenbones-stark'] = zenbones_stark }
  config.color_scheme = 'zenbones-stark'
  config.window_decorations = 'RESIZE'
  config.window_padding = { left = 8, right = 8, top = 8, bottom = 4 }

  config.use_fancy_tab_bar = false
  config.tab_bar_at_bottom = true
  config.show_new_tab_button_in_tab_bar = false
  config.tab_max_width = 32
end

-- Tytuł zakładki w formacie "1:nazwa", jak w tmuxie
wezterm.on('format-tab-title', function(tab)
  local title = tab.tab_title
  if not title or title == '' then
    title = tab.active_pane.title
  end
  if #title > 20 then
    title = wezterm.truncate_right(title, 19) .. '…'
  end
  return ' ' .. (tab.tab_index + 1) .. ':' .. title .. ' '
end)

-- Lewa strona: workspace. Prawa: leader / tryb + godzina.
wezterm.on('update-status', function(window)
  window:set_left_status(wezterm.format {
    { Foreground = { Color = colors.workspace } },
    { Text = '  ' .. window:active_workspace() .. '  ' },
  })

  local indicator = ''
  if window:leader_is_active() then
    indicator = ' LEADER '
  elseif window:active_key_table() then
    indicator = ' ' .. window:active_key_table() .. ' '
  end

  window:set_right_status(wezterm.format {
    { Foreground = { Color = colors.leader } },
    { Text = indicator },
    { Foreground = { Color = colors.muted } },
    { Text = '  ' .. wezterm.strftime('%H:%M') .. '  ' },
  })
end)

return M
