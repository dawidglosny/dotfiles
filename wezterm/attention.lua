-- Claude Code asks for attention: a hook (claude-notify.sh on macOS, claude-notify.ps1 on Windows, added to
-- ~/.claude/settings.json by install) writes the file ~/.cache/wezterm-claude/<pane id> with the status
-- "done" or "waiting". WezTerm checks that directory when it refreshes the bar (every second). If you are not
-- looking at that pane (another window, another tab, hidden with Ctrl+a a, WezTerm in the background), a system
-- notification appears and the bar at the bottom shows a marker until you go to Claude.
-- A file instead of a terminal escape sequence, because the hook on Windows has no access to Claude's terminal.
local wezterm = require 'wezterm'

local M = {}

M.dir = wezterm.home_dir .. '/.cache/wezterm-claude'

local MESSAGES = {
  done = 'finished',
  waiting = 'is waiting for you',
}

-- Panes with an unseen status: pane id -> 'done' / 'waiting' (GLOBAL survives a config reload)
local function pending()
  return wezterm.GLOBAL.claude_attention or {}
end

local function is_watching(gui, pane_id)
  return gui ~= nil and gui:is_focused() and gui:active_pane():pane_id() == pane_id
end

-- Picks up new statuses from the hook files; window is only used to show the notification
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

-- Called from update-status: picks up new statuses, clears the pane you are looking at (and panes that are gone).
-- Returns the text for the bar or '' (e.g. " ● Claude is waiting for you ").
function M.indicator(window)
  poll(window)
  local kept, status = {}, nil
  local active = window:is_focused() and tostring(window:active_pane():pane_id())
  for id, value in pairs(pending()) do
    if id ~= active and wezterm.mux.get_pane(tonumber(id)) then
      kept[id] = value
      if status ~= 'waiting' then status = value end -- "waiting" matters more than "finished"
    end
  end
  wezterm.GLOBAL.claude_attention = kept
  return status and (' ● Claude ' .. MESSAGES[status] .. ' ') or ''
end

-- Whether the tab has a Claude with an unseen status (a marker next to its number)
function M.tab_has_attention(tab)
  local list = pending()
  for _, p in ipairs(tab.panes) do
    if list[tostring(p.pane_id)] then return true end
  end
  return false
end

return M
