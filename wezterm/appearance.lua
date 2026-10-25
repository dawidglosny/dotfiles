-- Wygląd: motyw, pasek zakładek na dole jak w tmuxie, status
local wezterm = require 'wezterm'

local M = {}

local colors = {
  workspace = '#7aa2f7',
  leader = '#e0af68',
  muted = '#565f89',
}

function M.apply(config)
  config.font = wezterm.font('JetBrains Mono') -- wbudowana w WezTerm
  config.color_scheme = 'Tokyo Night'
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
