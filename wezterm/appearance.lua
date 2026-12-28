-- Looks: the custom theme (zenbones stark with silver text), tab bar at the bottom like tmux, status
local wezterm = require 'wezterm'
local attention = require 'attention'

local M = {}

-- The "custom" theme, same as in Neovim: zenbones dark stark with aluminium-foil silver text
-- (palette in nvim/lua/dawid/palette.lua). Colors from extras/wezterm/Zenbones_dark.toml in the zenbones repo;
-- stark background (#171210, default zenbones uses #1C1917), silver text instead of #B4BDC3.
local BACKGROUND = '#171210'

local palette = {
  fg = '#B7BFC7', -- hsluv(237, 13, 77) from nvim/lua/dawid/palette.lua
  selection = '#37393B',
  comment = '#6C615B',
  blue = '#6099C0',
  orange = '#B77E64',
}

local custom = {
  foreground = palette.fg,
  background = BACKGROUND,
  cursor_fg = BACKGROUND,
  cursor_bg = '#C7CDD3',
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

-- Sticker in the bottom right corner like in Doki Theme: a cut-out character on a transparent background, dimmed
-- so it does not distract from the code. Neovim has a transparent background, so it also shows under the code.
-- Random by default, separately for every window. To change it: :Sticker in Neovim (a specific one, random or none),
-- the choice is saved to stickers/.current (outside git): the image in the first line, the place in the second.
-- Place: :Sticker corner (default) or :Sticker wallpaper (big, slightly right of the center).
-- No sticker at all: STICKER = nil. More visible: a higher opacity (1.0 = full colors).
local STICKER = {
  dir = wezterm.config_dir .. '/stickers',
  default = 'random', -- used until :Sticker picks something; can also be a file name, e.g. 'cat.png'
  height = 215, -- the width follows the image proportions
  opacity = 0.2,
  -- Sits on the Neovim statusline: below it are the command line and the tab bar (the bottom window padding
  -- is 0, otherwise the bottom of the sticker hides under the bar), hence 3 rows up. In rows, because the font
  -- size differs between macOS and Windows.
  bottom_offset = 3,
  -- From the right edge of the window in columns: past the statusline there is still the right padding (20 px) and
  -- a partial column (the window rarely divides evenly into cells), so 3 columns keep the sticker above the bar.
  right_offset = 3,
  wallpaper_size = 0.8, -- part of the window the wallpaper takes, 1.0 = as big as fits
  wallpaper_shift = 0.1, -- to the right of the center, as a part of the window width (0 = centered, never past the edge)
  wallpaper_opacity = 0.12, -- lower than in the corner, because the code is on top of it
}
local STICKER_STATE = STICKER and STICKER.dir .. '/.current'
local NO_STICKER = 'none'
local RANDOM_STICKER = 'random'
local CORNER, WALLPAPER = 'corner', 'wallpaper'

-- Width and height from the PNG header (IHDR starts at byte 17)
local function png_size(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local header = f:read(24)
  f:close()
  if not header or #header < 24 or header:sub(2, 4) ~= 'PNG' then return nil end
  return string.unpack('>I4I4', header, 17)
end

-- Choice from :Sticker (stickers/.current) or STICKER.default: a file name, 'random' or 'none',
-- and the place: 'corner' or 'wallpaper'
local function read_choice()
  local f = io.open(STICKER_STATE, 'r')
  local chosen = f and f:read('l') or STICKER.default
  local place = f and f:read('l') or CORNER
  if f then f:close() end
  return chosen, place
end

-- A sticker shared by all windows, or nil (turned off, picked per window, or the file is gone)
local function current_sticker()
  local chosen = read_choice()
  if chosen == NO_STICKER or chosen == RANDOM_STICKER or not png_size(STICKER.dir .. '/' .. chosen) then return nil end
  return chosen
end

local function sticker_files()
  local ok, entries = pcall(wezterm.read_dir, STICKER.dir)
  local files = {}
  for _, path in ipairs(ok and entries or {}) do
    local name = path:match('([^/\\]+%.png)$')
    if name then table.insert(files, name) end
  end
  table.sort(files)
  return files
end

-- window is needed only for the wallpaper: its size in pixels follows the window size
local function sticker_layer(file, window)
  local path = STICKER.dir .. '/' .. file
  if window then
    -- A sharper version for the big size, if there is one: stickers/wallpaper/<same name>
    local big = STICKER.dir .. '/wallpaper/' .. file
    if png_size(big) then path = big end
    local w, h = png_size(path)
    local dims = window:get_dimensions()
    local scale = STICKER.wallpaper_size * math.min(dims.pixel_width / w, dims.pixel_height / h)
    local shift = math.min(STICKER.wallpaper_shift * dims.pixel_width, (dims.pixel_width - w * scale) / 2)
    return {
      source = { File = path },
      width = math.floor(w * scale) .. 'px',
      height = math.floor(h * scale) .. 'px',
      repeat_x = 'NoRepeat',
      repeat_y = 'NoRepeat',
      horizontal_align = 'Center',
      horizontal_offset = math.floor(shift) .. 'px',
      vertical_align = 'Middle',
      opacity = STICKER.wallpaper_opacity,
    }
  end
  local w, h = png_size(path)
  return {
    source = { File = path },
    width = math.floor(STICKER.height * w / h) .. 'px',
    height = STICKER.height .. 'px',
    repeat_x = 'NoRepeat',
    repeat_y = 'NoRepeat',
    horizontal_align = 'Right',
    horizontal_offset = -STICKER.right_offset .. 'cell',
    vertical_align = 'Bottom',
    vertical_offset = -STICKER.bottom_offset .. 'cell',
    opacity = STICKER.opacity,
  }
end

local function background_with(file, window)
  -- Custom background layers replace the theme background, so the first layer is its color
  return {
    { source = { Color = BACKGROUND }, width = '100%', height = '100%' },
    sticker_layer(file, window),
  }
end

-- Random mode: every window draws its own sticker, different from the other windows when possible, and keeps
-- it until it closes (wezterm.GLOBAL survives config reloads). Works by overriding the window config,
-- called on every status update; when the sticker is already set, it does nothing.
-- The wallpaper is also set per window, because its size depends on the window size.
local function apply_window_sticker(window)
  if not STICKER then return end
  local id = tostring(window:window_id())
  local overrides = window:get_config_overrides() or {}

  local chosen, place = read_choice()
  local shared = current_sticker()
  if chosen ~= RANDOM_STICKER and not (shared and place == WALLPAPER) then
    -- shared sticker in the corner or none: an override from random or wallpaper mode would cover it
    if overrides.background then
      overrides.background = nil
      window:set_config_overrides(overrides)
    end
    return
  end

  local file = shared or wezterm.GLOBAL['sticker_' .. id]
  if not file or not png_size(STICKER.dir .. '/' .. file) then
    local taken = {}
    for _, other in ipairs(wezterm.gui.gui_windows()) do
      local other_id = tostring(other:window_id())
      if other_id ~= id and wezterm.GLOBAL['sticker_' .. other_id] then
        taken[wezterm.GLOBAL['sticker_' .. other_id]] = true
      end
    end
    local previous = wezterm.GLOBAL['sticker_previous_' .. id]
    local files, free = sticker_files(), {}
    for _, name in ipairs(files) do
      if not taken[name] and name ~= previous then table.insert(free, name) end
    end
    -- All taken: repeating is fine, just not the previous one in this window
    if #free == 0 then
      for _, name in ipairs(files) do
        if name ~= previous then table.insert(free, name) end
      end
    end
    if #free == 0 then free = files end
    if #free == 0 then return end
    file = free[math.random(#free)]
    wezterm.GLOBAL['sticker_' .. id] = file
  end

  local current = overrides.background and overrides.background[2]
  local background = background_with(file, place == WALLPAPER and window or nil)
  local same = current and current.source and current.source.File == background[2].source.File
  for _, field in ipairs({ 'height', 'horizontal_align', 'horizontal_offset', 'opacity' }) do
    same = same and current[field] == background[2][field]
  end
  if same then return end
  overrides.background = background
  window:set_config_overrides(overrides)
end

-- :Sticker in Neovim (nvim/lua/dawid/sticker.lua) sends the file name as the user variable "sticker"
-- (OSC 1337 SetUserVar, like IS_NVIM from smart-splits). Saving to stickers/.current and reloading the config
-- changes the sticker in every window and survives a restart. A timestamp follows #, so every call
-- changes the variable's value, even when switching back to the same sticker.
if STICKER then
  wezterm.on('user-var-changed', function(window, _, name, raw)
    if name ~= 'sticker' then return end
    local value = raw:match('^[^#]*')
    local is_place = value == CORNER or value == WALLPAPER
    local valid = is_place or value == NO_STICKER or value == RANDOM_STICKER
      or (value:match('^[^/\\]+%.png$') and png_size(STICKER.dir .. '/' .. value))
    if not valid then
      window:toast_notification('WezTerm', 'No sticker ' .. value, nil, 3000)
      return
    end
    local chosen, place = read_choice()
    if is_place then place = value else chosen = value end
    local f = io.open(STICKER_STATE, 'w')
    if not f then return end
    f:write(chosen, '\n', place, '\n')
    f:close()
    if value == RANDOM_STICKER then -- :Sticker random draws again, only in this window
      local id = tostring(window:window_id())
      wezterm.GLOBAL['sticker_previous_' .. id] = wezterm.GLOBAL['sticker_' .. id]
      wezterm.GLOBAL['sticker_' .. id] = nil
    end
    wezterm.reload_configuration()
    apply_window_sticker(window)
  end)

  wezterm.on('window-config-reloaded', apply_window_sticker)
end

function M.apply(config)
  config.font = wezterm.font('JetBrains Mono') -- built into WezTerm
  config.color_schemes = { ['custom'] = custom }
  config.color_scheme = 'custom'
  -- Regular title bar: the window is grabbed by its top. Without it ('RESIZE') macOS did not send the window back to
  -- the external monitor after reconnecting it, as it does with other windows. Cmd/Alt + drag works too (keys.lua).
  config.window_decorations = 'TITLE | RESIZE'
  config.window_padding = { left = 20, right = 20, top = 0, bottom = 0 } -- Neovim bars right at the edge; for the bottom see STICKER
  -- New window size in cells, not pixels, so it fits the font on both systems (default 80x24)
  config.initial_cols = 150
  config.initial_rows = 42

  -- Shared sticker (pinned with :Sticker); in random and wallpaper mode every window sets its own
  local sticker = STICKER and current_sticker()
  if sticker and select(2, read_choice()) ~= WALLPAPER then config.background = background_with(sticker) end

  config.use_fancy_tab_bar = false
  config.tab_bar_at_bottom = true
  config.show_new_tab_button_in_tab_bar = false
  config.tab_max_width = 32
end

-- Tab title as "1:name", like in tmux. A tab with Claude gets its state color and icon (attention.lua):
-- ○ working, ● waiting for you, ✓ finished (until you look at it). A /ticket session shows "#12 review" as the title.
wezterm.on('format-tab-title', function(tab)
  local title = tab.tab_title
  if not title or title == '' then
    title = tab.active_pane.title
  end
  if #title > 20 then
    title = wezterm.truncate_right(title, 19) .. '…'
  end
  -- A /ticket session shows its ticket and stage instead of the title, and ⚠ when it shares files with another
  local ticket = attention.tab_ticket(tab)
  if ticket then title = '#' .. ticket.id .. ' ' .. ticket.stage end
  local state = attention.tab_state(tab)
  local items = {}
  if state then table.insert(items, { Foreground = { Color = state.color } }) end
  table.insert(items, { Text = ' ' .. (state and (state.icon .. ' ') or '') .. (tab.tab_index + 1) .. ':' .. title .. ' ' })
  if ticket and ticket.overlap ~= '' then
    table.insert(items, { Foreground = { Color = attention.OVERLAP_COLOR } })
    table.insert(items, { Text = '⚠ ' })
  end
  return items
end)

-- Left side: workspace. Right side: Claude states, leader / mode + time.
wezterm.on('update-status', function(window)
  apply_window_sticker(window) -- a new window gets its sticker on the first status update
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

  local right = attention.summary(window) -- Claude states, e.g. "● 1  ○ 2"
  for _, item in ipairs({
    { Foreground = { Color = colors.leader } },
    { Text = indicator },
    { Foreground = { Color = colors.muted } },
    { Text = '  ' .. wezterm.strftime('%H:%M') .. '  ' },
  }) do
    table.insert(right, item)
  end
  window:set_right_status(wezterm.format(right))
end)

return M
