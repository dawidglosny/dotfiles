-- Claude Code woła o uwagę: hook claude-notify.sh (Stop / Notification) ustawia zmienną claude_status
-- w swoim panelu. Jeśli na ten panel akurat nie patrzysz (inne okno, inna zakładka, schowany przez
-- Ctrl+a a, WezTerm w tle), przychodzi powiadomienie macOS, a pasek na dole pokazuje znacznik, aż
-- przejdziesz do Claude'a.
local wezterm = require 'wezterm'

local M = {}

local MESSAGES = {
  done = 'skończył',
  waiting = 'czeka na ciebie',
}

-- Panele z niewidzianym statusem: pane_id → 'done' / 'waiting' (GLOBAL przeżywa przeładowanie configu)
local function pending()
  return wezterm.GLOBAL.claude_attention or {}
end

local function is_watching(window, pane)
  return window:is_focused() and window:active_pane():pane_id() == pane:pane_id()
end

wezterm.on('user-var-changed', function(window, pane, name, value)
  if name ~= 'claude_status' then return end
  local status = value:match('^[^#]*')
  if not MESSAGES[status] or is_watching(window, pane) then return end
  local list = pending()
  list[tostring(pane:pane_id())] = status
  wezterm.GLOBAL.claude_attention = list
  local project = window:active_workspace()
  window:toast_notification('Claude Code', 'Claude ' .. MESSAGES[status] .. ' (' .. project .. ')', nil, 5000)
end)

-- Czyści status panelu, na który patrzysz (i paneli, których już nie ma).
-- Zwraca tekst na pasek albo '' (np. "● Claude czeka na ciebie").
function M.indicator(window)
  local list, kept, status = pending(), {}, nil
  local active = window:is_focused() and tostring(window:active_pane():pane_id())
  for id, value in pairs(list) do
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
