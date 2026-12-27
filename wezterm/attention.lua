-- What Claude Code is doing in each pane, from its hooks: claude-notify.sh on macOS, claude-notify.ps1 on Windows,
-- added to ~/.claude/settings.json by install. A hook writes ~/.cache/wezterm-claude/<pane id> with
-- "<state> <unix time>": working, waiting (for permission or an answer) or done. WezTerm reads that directory when
-- it refreshes the bar (every second) and:
--   - colors the tab: blue ○ working, orange ● waiting for you, green ✓ finished and you have not looked yet;
--   - counts them on the right side of the bar;
--   - shows a system notification when Claude finished or waits while you are not looking at that pane
--     (another window, another tab, hidden with Ctrl+a a, WezTerm in the background).
-- A file instead of a terminal escape sequence, because the hook on Windows has no access to Claude's terminal.
local wezterm = require 'wezterm'

local M = {}

M.dir = wezterm.home_dir .. '/.cache/wezterm-claude'

-- In order of importance: a tab with several Claudes shows the most important one
M.STATES = {
  { name = 'waiting', icon = '●', color = '#D68C67', message = 'is waiting for you' },
  { name = 'done', icon = '✓', color = '#8BAE68', message = 'finished' },
  { name = 'working', icon = '○', color = '#6099C0' },
}
local BY_NAME = {}
for rank, s in ipairs(M.STATES) do
  s.rank = rank
  BY_NAME[s.name] = s
end

-- pane id -> { state, raw (file contents), unseen }; GLOBAL survives a config reload
local function agents()
  return wezterm.GLOBAL.claude_agents or {}
end

local function is_watching(gui, pane_id)
  return gui ~= nil and gui:is_focused() and gui:active_pane():pane_id() == pane_id
end

local function read(path)
  local f = io.open(path, 'r')
  if not f then return nil end
  local raw = f:read('a') or ''
  f:close()
  return raw
end

-- Syncs the list with the hook files. window is only used to show the notification.
local function poll(window)
  local ok, files = pcall(wezterm.read_dir, M.dir)
  if not ok then files = {} end
  local old, list = agents(), {}
  for _, path in ipairs(files) do
    local id = tonumber(path:match('([^/\\]+)$')) -- skips *.tmp written by the hook
    local pane = id and wezterm.mux.get_pane(id)
    if id and not pane then
      os.remove(path) -- the pane is gone
    elseif pane then
      local key = tostring(id)
      local raw = read(path) or ''
      local state = BY_NAME[raw:match('^%a+')]
      local before = old[key]
      if state and before and before.raw == raw then
        list[key] = before
      elseif state then
        -- a new state: notify about done / waiting unless you are looking at that pane
        local mux_window = pane:tab() and pane:tab():window()
        local watching = is_watching(mux_window and mux_window:gui_window(), id)
        local unseen = state.message ~= nil and not watching
        if unseen then
          local project = mux_window and mux_window:get_workspace() or ''
          window:toast_notification('Claude Code', 'Claude ' .. state.message .. ' (' .. project .. ')', nil, 5000)
        end
        list[key] = { state = state.name, raw = raw, unseen = unseen }
      end
    end
  end
  -- The pane you are looking at counts as seen
  if window:is_focused() then
    local active = list[tostring(window:active_pane():pane_id())]
    if active then active.unseen = false end
  end
  wezterm.GLOBAL.claude_agents = list
end

-- What a pane shows: waiting and working always, done only until you look at it
local function shown(agent)
  if not agent or (agent.state == 'done' and not agent.unseen) then return nil end
  return BY_NAME[agent.state]
end

-- The most important state among the tab's panes, or nil (used by format-tab-title)
function M.tab_state(tab)
  local list, best = agents(), nil
  for _, p in ipairs(tab.panes) do
    local s = shown(list[tostring(p.pane_id)])
    if s and (not best or s.rank < best.rank) then best = s end
  end
  return best
end

-- Called from update-status: syncs the states and returns format items for the bar, e.g. "● 1  ○ 2"
function M.summary(window)
  poll(window)
  local counts = {}
  for _, agent in pairs(agents()) do
    local s = shown(agent)
    if s then counts[s.name] = (counts[s.name] or 0) + 1 end
  end
  local items = {}
  for _, s in ipairs(M.STATES) do
    if counts[s.name] then
      table.insert(items, { Foreground = { Color = s.color } })
      table.insert(items, { Text = ' ' .. s.icon .. ' ' .. counts[s.name] .. ' ' })
    end
  end
  return items
end

return M
