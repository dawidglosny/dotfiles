-- Wygląd: motyw lasbones (zenbones stark z morskim tekstem), pasek zakładek na dole jak w tmuxie, status
local wezterm = require 'wezterm'

local M = {}

-- Motyw "lasbones" jak w Neovimie: zenbones dark stark z tekstem w odcieniu morskim, jak koszula z naklejki
-- (paleta w nvim/lua/dawid/lasbones.lua). Kolory z extras/wezterm/Zenbones_dark.toml w repo zenbones;
-- tło stark (#171210, domyślny zenbones ma #1C1917), tekst morski zamiast #B4BDC3.
local BACKGROUND = '#171210'

local palette = {
  fg = '#84ADB1', -- hsluv(201, 40, 68) z nvim/lua/dawid/lasbones.lua
  selection = '#37393B',
  comment = '#6C615B',
  blue = '#6099C0',
  orange = '#B77E64',
}

local lasbones = {
  foreground = palette.fg,
  background = BACKGROUND,
  cursor_fg = BACKGROUND,
  cursor_bg = '#8FBBC0',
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
-- Domyślnie losowa przy każdym uruchomieniu WezTerma. Zmiana: :Sticker w Neovimie (konkretna, random albo none),
-- wybór trafia do stickers/.current (poza gitem).
-- Bez naklejki na stałe: STICKER = nil. Mocniej widoczna: wyższe opacity (1.0 = pełne kolory).
local STICKER = {
  dir = wezterm.config_dir .. '/stickers',
  default = 'random', -- gdy :Sticker jeszcze nic nie wybrał; może być też nazwa pliku, np. 'kot.png'
  height = 215, -- szerokość wynika z proporcji obrazka
  opacity = 0.2,
  -- Stoi na pasku statusu Neovima: pod nim są linia poleceń, pasek zakładek i 4 px marginesu,
  -- więc 3 wiersze w górę; te 4 px dołu naklejki chowają się pod paskiem. W wierszach, bo rozmiar
  -- czcionki jest inny na macOS i Windowsie.
  bottom_offset = 3,
  -- Od prawej krawędzi okna w kolumnach: za paskiem statusu jest jeszcze prawy margines (8 px) i niepełna
  -- kolumna (okno rzadko dzieli się równo na znaki), więc 2 kolumny trzymają naklejkę nad paskiem.
  right_offset = 2,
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

-- Losowanie raz na uruchomienie WezTerma: config jest wczytywany od nowa przy każdym przeładowaniu,
-- ale wezterm.GLOBAL żyje do zamknięcia, więc naklejka nie zmienia się przy Ctrl+a R ani w nowym oknie
local function random_sticker()
  local picked = wezterm.GLOBAL.sticker_pick
  if picked and png_size(STICKER.dir .. '/' .. picked) then return picked end
  local ok, entries = pcall(wezterm.read_dir, STICKER.dir)
  local files = {}
  for _, path in ipairs(ok and entries or {}) do
    local name = path:match('([^/\\]+%.png)$')
    -- Po :Sticker random bez naklejki, która była widoczna, żeby losowanie na pewno coś zmieniło
    if name and name ~= wezterm.GLOBAL.sticker_previous then table.insert(files, name) end
  end
  if #files == 0 and wezterm.GLOBAL.sticker_previous then files = { wezterm.GLOBAL.sticker_previous } end
  if #files == 0 then return nil end
  picked = files[math.random(#files)]
  wezterm.GLOBAL.sticker_pick = picked
  return picked
end

-- Nazwa pliku wybranej naklejki albo nil (wyłączona albo plik zniknął)
local function current_sticker()
  local f = io.open(STICKER_STATE, 'r')
  local chosen = f and f:read('l') or STICKER.default
  if f then f:close() end
  if chosen == RANDOM_STICKER then return random_sticker() end
  if chosen == NO_STICKER or not png_size(STICKER.dir .. '/' .. chosen) then return nil end
  return chosen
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
    if value == RANDOM_STICKER then -- :Sticker random losuje od nowa
      wezterm.GLOBAL.sticker_previous = wezterm.GLOBAL.sticker_pick
      wezterm.GLOBAL.sticker_pick = nil
    end
    wezterm.reload_configuration()
  end)
end

function M.apply(config)
  config.font = wezterm.font('JetBrains Mono') -- wbudowana w WezTerm
  config.color_schemes = { ['lasbones'] = lasbones }
  config.color_scheme = 'lasbones'
  config.window_decorations = 'RESIZE' -- bez paska tytułu; okno przesuwa Cmd/Alt + przeciągnięcie (keys.lua)
  config.window_padding = { left = 8, right = 8, top = 8, bottom = 4 }
  -- Nowe okno w znakach, nie w pikselach, więc pasuje do czcionki na obu systemach (domyślnie 80x24)
  config.initial_cols = 150
  config.initial_rows = 42

  local sticker = STICKER and current_sticker()
  if sticker then
    -- Własne warstwy tła zastępują tło z motywu, więc pierwsza warstwa to jego kolor
    config.background = {
      { source = { Color = BACKGROUND }, width = '100%', height = '100%' },
      sticker_layer(sticker),
    }
  end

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
