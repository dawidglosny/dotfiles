-- Claude Code woła o uwagę: hook (claude-notify.sh na macOS, claude-notify.ps1 na Windowsie, wpisany do
-- ~/.claude/settings.json przez install) zapisuje plik ~/.cache/wezterm-claude/<id panelu> ze statusem
-- "done" albo "waiting". WezTerm sprawdza ten katalog przy odświeżaniu paska (co sekundę). Jeśli na ten panel
-- akurat nie patrzysz (inne okno, inna zakładka, schowany przez Ctrl+a a, WezTerm w tle), przychodzi
-- powiadomienie systemowe, a pasek na dole pokazuje znacznik, aż przejdziesz do Claude'a.
-- Plik zamiast sekwencji do terminala, bo hook na Windowsie nie ma dostępu do terminala Claude'a.
local wezterm = require 'wezterm'

local M = {}

M.dir = wezterm.home_dir .. '/.cache/wezterm-claude'

local MESSAGES = {
  done = 'skończył',
  waiting = 'czeka na ciebie',
}

-- Panele z niewidzianym statusem: id panelu → 'done' / 'waiting' (GLOBAL przeżywa przeładowanie configu)
local function pending()
  return wezterm.GLOBAL.claude_attention or {}
end

local function is_watching(gui, pane_id)
  return gui ~= nil and gui:is_focused() and gui:active_pane():pane_id() == pane_id
end

-- Odbiera nowe statusy z plików hooka; window służy tylko do pokazania powiadomienia
local function poll(window)
  local ok, files = pcall(wezterm.read_dir, M.dir)
  if not ok then return end
  local list = pending()
  for _, path in ipairs(files) do
    local id = tonumber(path:match('([^/\\]+)$'))
    local f = io.open(path, 'r')
    local status = f and (f:read('a') or ''):match('%a+')
    if f then f:close() end
    os.remove(path)
    local pane = id and wezterm.mux.get_pane(id)
    if pane and MESSAGES[status] then
      local mux_window = pane:tab() and pane:tab():window()
      if not is_watching(mux_window and mux_window:gui_window(), id) then
        list[tostring(id)] = status
        local project = mux_window and mux_window:get_workspace() or ''
        window:toast_notification('Claude Code', 'Claude ' .. MESSAGES[status] .. ' (' .. project .. ')', nil, 5000)
      end
    end
  end
  wezterm.GLOBAL.claude_attention = list
end

-- Wołane z update-status: odbiera nowe statusy, czyści panel, na który patrzysz (i panele, których już nie ma).
-- Zwraca tekst na pasek albo '' (np. " ● Claude czeka na ciebie ").
function M.indicator(window)
  poll(window)
  local kept, status = {}, nil
  local active = window:is_focused() and tostring(window:active_pane():pane_id())
  for id, value in pairs(pending()) do
    if id ~= active and wezterm.mux.get_pane(tonumber(id)) then
      kept[id] = value
      if status ~= 'waiting' then status = value end -- "czeka" ważniejsze niż "skończył"
    end
  end
  wezterm.GLOBAL.claude_attention = kept
  return status and (' ● Claude ' .. MESSAGES[status] .. ' ') or ''
end

-- Czy w zakładce jest Claude z niewidzianym statusem (znacznik przy jej numerze)
function M.tab_has_attention(tab)
  local list = pending()
  for _, p in ipairs(tab.panes) do
    if list[tostring(p.pane_id)] then return true end
  end
  return false
end

return M
