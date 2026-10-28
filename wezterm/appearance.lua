-- Wygląd: motyw custom (zenbones stark ze srebrnym tekstem), pasek zakładek na dole jak w tmuxie, status
local wezterm = require 'wezterm'
local attention = require 'attention'

local M = {}

-- Motyw "custom" jak w Neovimie: zenbones dark stark z tekstem w kolorze srebrnej folii aluminiowej
-- (paleta w nvim/lua/dawid/palette.lua). Kolory z extras/wezterm/Zenbones_dark.toml w repo zenbones;
-- tło stark (#171210, domyślny zenbones ma #1C1917), tekst srebrny zamiast #B4BDC3.
local BACKGROUND = '#171210'

local palette = {
  fg = '#B7BFC7', -- hsluv(237, 13, 77) z nvim/lua/dawid/palette.lua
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

-- Naklejka w prawym dolnym rogu jak w Doki Theme: wycięta postać na przezroczystym tle, przygaszona,
-- żeby nie odciągała uwagi od kodu. Neovim ma przezroczyste tło, więc widać ją też pod kodem.
-- Domyślnie losowa, osobno dla każdego okna. Zmiana: :Sticker w Neovimie (konkretna, random albo none),
-- wybór trafia do stickers/.current (poza gitem).
-- Bez naklejki na stałe: STICKER = nil. Mocniej widoczna: wyższe opacity (1.0 = pełne kolory).
local STICKER = {
  dir = wezterm.config_dir .. '/stickers',
  default = 'random', -- gdy :Sticker jeszcze nic nie wybrał; może być też nazwa pliku, np. 'kot.png'
  height = 215, -- szerokość wynika z proporcji obrazka
  opacity = 0.2,
  -- Stoi na pasku statusu Neovima: pod nim są linia poleceń i pasek zakładek (dolny margines okna
  -- to 0, inaczej dół naklejki chowa się pod paskiem), więc 3 wiersze w górę. W wierszach, bo rozmiar
  -- czcionki jest inny na macOS i Windowsie.
  bottom_offset = 3,
  -- Od prawej krawędzi okna w kolumnach: za paskiem statusu jest jeszcze prawy margines (20 px) i niepełna
  -- kolumna (okno rzadko dzieli się równo na znaki), więc 3 kolumny trzymają naklejkę nad paskiem.
  right_offset = 3,
}
local STICKER_STATE = STICKER and STICKER.dir .. '/.current'
local NO_STICKER = 'none'
local RANDOM_STICKER = 'random'

-- Szerokość i wysokość z nagłówka PNG (IHDR zaczyna się na 17. bajcie)
local function png_size(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local header = f:read(24)
  f:close()
  if not header or #header < 24 or header:sub(2, 4) ~= 'PNG' then return nil end
  return string.unpack('>I4I4', header, 17)
end

-- Wybór z :Sticker (stickers/.current) albo STICKER.default: nazwa pliku, 'random' albo 'none'
local function read_choice()
  local f = io.open(STICKER_STATE, 'r')
  local chosen = f and f:read('l') or STICKER.default
  if f then f:close() end
  return chosen
end

-- Naklejka wspólna dla wszystkich okien albo nil (wyłączona, losowana per okno albo plik zniknął)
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

local function sticker_layer(file)
  local path = STICKER.dir .. '/' .. file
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

local function background_with(file)
  -- Własne warstwy tła zastępują tło z motywu, więc pierwsza warstwa to jego kolor
  return {
    { source = { Color = BACKGROUND }, width = '100%', height = '100%' },
    sticker_layer(file),
  }
end

-- Tryb random: każde okno losuje własną naklejkę, w miarę możliwości inną niż w pozostałych oknach, i trzyma
-- ją do zamknięcia (wezterm.GLOBAL przeżywa przeładowanie configu). Działa przez nadpisanie configu okna,
-- wywoływane przy każdym odświeżeniu statusu; gdy naklejka już jest ustawiona, nic nie robi.
local function apply_window_sticker(window)
  if not STICKER then return end
  local id = tostring(window:window_id())
  local overrides = window:get_config_overrides() or {}

  if read_choice() ~= RANDOM_STICKER then
    -- naklejka wspólna albo żadna: nadpisanie z trybu random by ją zasłoniło
    if overrides.background then
      overrides.background = nil
      window:set_config_overrides(overrides)
    end
    return
  end

  local file = wezterm.GLOBAL['sticker_' .. id]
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
    -- Wszystkie zajęte: wolno powtórzyć, byle nie poprzednią w tym oknie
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
  if current and current.source and current.source.File == STICKER.dir .. '/' .. file then return end
  overrides.background = background_with(file)
  window:set_config_overrides(overrides)
end

-- :Sticker w Neovimie (nvim/lua/dawid/sticker.lua) wysyła nazwę pliku jako zmienną użytkownika "sticker"
-- (OSC 1337 SetUserVar, jak IS_NVIM ze smart-splits). Zapis do stickers/.current i przeładowanie configu
-- zmienia naklejkę we wszystkich oknach i zostaje po restarcie. Po # jest znacznik czasu, żeby każde
-- wywołanie zmieniało wartość zmiennej, także przy powrocie do tej samej naklejki.
if STICKER then
  wezterm.on('user-var-changed', function(window, _, name, raw)
    if name ~= 'sticker' then return end
    local value = raw:match('^[^#]*')
    local valid = value == NO_STICKER or value == RANDOM_STICKER
      or (value:match('^[^/\\]+%.png$') and png_size(STICKER.dir .. '/' .. value))
    if not valid then
      window:toast_notification('WezTerm', 'Nie ma naklejki ' .. value, nil, 3000)
      return
    end
    local f = io.open(STICKER_STATE, 'w')
    if not f then return end
    f:write(value, '\n')
    f:close()
    if value == RANDOM_STICKER then -- :Sticker random losuje od nowa, tylko w tym oknie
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
  config.font = wezterm.font('JetBrains Mono') -- wbudowana w WezTerm
  config.color_schemes = { ['custom'] = custom }
  config.color_scheme = 'custom'
  -- Zwykły pasek tytułu: okno łapie się za górę. Bez niego ('RESIZE') macOS nie odsyłał okna na zewnętrzny
  -- monitor po ponownym podłączeniu, jak robi z innymi oknami. Cmd/Alt + przeciągnięcie też działa (keys.lua).
  config.window_decorations = 'TITLE | RESIZE'
  config.window_padding = { left = 20, right = 20, top = 0, bottom = 0 } -- paski Neovima przy samej krawędzi; od dołu patrz STICKER
  -- Nowe okno w znakach, nie w pikselach, więc pasuje do czcionki na obu systemach (domyślnie 80x24)
  config.initial_cols = 150
  config.initial_rows = 42

  -- Naklejka wspólna (przypięta przez :Sticker); w trybie random ustawia ją każde okno osobno
  local sticker = STICKER and current_sticker()
  if sticker then config.background = background_with(sticker) end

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
  -- ● przy zakładce, w której Claude skończył albo czeka (attention.lua)
  local mark = attention.tab_has_attention(tab) and '●' or ''
  return ' ' .. mark .. (tab.tab_index + 1) .. ':' .. title .. ' '
end)

-- Lewa strona: workspace. Prawa: Claude czeka / skończył, leader / tryb + godzina.
wezterm.on('update-status', function(window)
  apply_window_sticker(window) -- nowe okno dostaje swoją naklejkę przy pierwszym odświeżeniu statusu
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
    { Text = attention.indicator(window) .. indicator },
    { Foreground = { Color = colors.muted } },
    { Text = '  ' .. wezterm.strftime('%H:%M') .. '  ' },
  })
end)

return M
