-- Wygląd: motyw lasbones (zenbones stark z zielonym tekstem), pasek zakładek na dole jak w tmuxie, status
local wezterm = require 'wezterm'

local M = {}

-- Motyw "lasbones" jak w Neovimie: zenbones dark stark z tekstem w odcieniu leśnej zieleni
-- (paleta w nvim/lua/dawid/lasbones.lua). Kolory z extras/wezterm/Zenbones_dark.toml w repo zenbones;
-- tło stark (#171210, domyślny zenbones ma #1C1917), tekst zielony zamiast #B4BDC3.
local BACKGROUND = '#171210'

local palette = {
  fg = '#A2C4A5', -- hsluv(130, 24, 76) z nvim/lua/dawid/lasbones.lua
  selection = '#37393B',
  comment = '#6C615B',
  blue = '#6099C0',
  orange = '#B77E64',
}

local lasbones = {
  foreground = palette.fg,
  background = BACKGROUND,
  cursor_fg = BACKGROUND,
  cursor_bg = '#AED2B1',
  cursor_border = BACKGROUND,
  selection_fg = palette.fg,
  selection_bg = palette.selection,
  ansi = { BACKGROUND, '#DE6E7C', '#819B69', '#B77E64', '#6099C0', '#B279A7', '#66A5AD', palette.fg },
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
  config.color_schemes = { ['lasbones'] = lasbones }
  config.color_scheme = 'lasbones'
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
