-- tmux-style keys. Leader: Ctrl+a
local wezterm = require 'wezterm'
local platform = require 'platform'
local projects = require 'projects'
local act = wezterm.action

local M = {}

-- ─── Ctrl+h/j/k/l: seamlessly between Neovim windows and WezTerm panes ───
-- Like vim-tmux-navigator, with one difference: the key is intercepted only when
-- there is a pane in that direction. At the edge the key goes to the program, so the shell
-- and Claude Code (usually on the right) keep Ctrl+l (clear screen), Ctrl+k (kill to end of
-- line) and Ctrl+j (newline). Neovim needs the smart-splits.nvim plugin.

-- Programs that handle Ctrl+h/j/k/l themselves: Neovim moves between its windows
-- (and switches the WezTerm pane itself at the edge), fzf moves through its list.
local function handles_nav_keys(pane)
  if pane:get_user_vars().IS_NVIM == 'true' then return true end
  local process = (pane:get_foreground_process_name() or ''):match('([^/\\]+)$') or ''
  return process:find('^n?vim') ~= nil or process:find('^fzf') ~= nil
end

local function split_nav(key, direction)
  return {
    key = key,
    mods = 'CTRL',
    action = wezterm.action_callback(function(window, pane)
      if not handles_nav_keys(pane) and pane:tab():get_pane_direction(direction) then
        window:perform_action(act.ActivatePaneDirection(direction), pane)
      else
        window:perform_action(act.SendKey { key = key, mods = 'CTRL' }, pane)
      end
    end),
  }
end

-- ─── Leader a: Claude Code next to the code, as a toggle ───
-- No Claude in the tab: opens it on the right. Claude is there and you are in the code: moves to it.
-- You are in Claude: hides it, i.e. goes back to the pane you came from and zooms that pane to the whole
-- tab (like Ctrl+a z). Claude keeps running in the background with the whole conversation; the next Ctrl+a a shows it again.
-- Never opens a second Claude in the same tab.

-- The native installer runs ~/.local/share/claude/versions/<version>, so the process name is the version
-- number, not "claude". It is recognised by its path or by its command (argv[1]).
local function is_claude(pane)
  local info = pane:get_foreground_process_info()
  if not info then return false end
  local exe = (info.executable or ''):gsub('\\', '/')
  local cmd = ((info.argv or {})[1] or ''):gsub('\\', '/')
  return exe:find('/claude/', 1, true) ~= nil or exe:match('/claude[^/]*$') ~= nil or cmd:match('claude[^/]*$') ~= nil
end

-- Focus a pane through a window action; pane:activate() changes the active pane in the mux, but the window does not redraw
local function focus(window, pane, target)
  for _, info in ipairs(pane:tab():panes_with_info()) do
    if info.pane:pane_id() == target:pane_id() then
      window:perform_action(act.ActivatePaneByIndex(info.index), pane)
      return
    end
  end
end

local function toggle_claude(window, pane)
  local tab = pane:tab()
  local key = tostring(tab:tab_id())
  local back = wezterm.GLOBAL.claude_back or {}

  -- Claude hidden (tab zoomed to one pane): show all panes first
  local zoomed = false
  for _, info in ipairs(tab:panes_with_info()) do
    if info.is_zoomed then zoomed = true end
  end
  if zoomed then window:perform_action(act.SetPaneZoomState(false), pane) end

  -- In Claude: hide it, i.e. go back to the code and zoom it to the whole tab
  if is_claude(pane) and not zoomed then
    local target
    for _, p in ipairs(tab:panes()) do
      if tostring(p:pane_id()) == back[key] then target = p end
    end
    if target then
      focus(window, pane, target)
    else
      window:perform_action(act.ActivatePaneDirection 'Left', pane)
    end
    window:perform_action(act.SetPaneZoomState(true), window:active_pane())
    return
  end

  -- In the code: move to Claude or open it
  if not is_claude(pane) then
    back[key] = tostring(pane:pane_id())
    wezterm.GLOBAL.claude_back = back
  end
  for _, p in ipairs(tab:panes()) do
    if is_claude(p) then
      focus(window, pane, p)
      return
    end
  end
  window:perform_action(act.SplitPane {
    direction = 'Right',
    size = { Percent = 40 },
    command = { args = platform.shell_command('claude') },
  }, pane)
end

-- ─── Leader m (devtop) and Leader M (btop): monitors in their own tab ───
-- Switches to the tool's tab if it already exists in this window (by tab title), otherwise opens a new one.
-- One per window, because it shows the whole computer, not a project. Quitting the tool closes the tab.
local function tool_tab(title, cmd)
  return wezterm.action_callback(function(window, pane)
    for _, info in ipairs(window:mux_window():tabs_with_info()) do
      if info.tab:get_title() == title then
        window:perform_action(act.ActivateTab(info.index), pane)
        return
      end
    end
    local tab = window:mux_window():spawn_tab { args = platform.shell_command(cmd) }
    tab:set_title(title)
    tab:activate()
  end)
end

-- btop on macOS; without it the tab does not close right away but tells you how to install it.
-- On Windows the Task Manager: btop4win has no winget package and keeps its config next to its .exe.
local btop = platform.is_windows
    and wezterm.action_callback(function() wezterm.background_child_process { 'taskmgr.exe' } end)
  or tool_tab('btop', 'command -v btop >/dev/null || { echo "btop is missing: brew install btop"; read -r _; exit; }; exec btop')

-- devtop.py: only developer things, grouped (projects with ports, editors, browsers, Docker).
-- Paths in single quotes work the same in zsh and PowerShell.
local devtop_cmd = {
  platform.is_windows and "py -3 '" .. wezterm.config_dir .. "\\devtop.py'"
    or "exec /usr/bin/python3 '" .. wezterm.config_dir .. "/devtop.py'",
}
for _, root in ipairs(projects.roots) do
  table.insert(devtop_cmd, "'" .. platform.expand(root) .. "'")
end
local devtop = tool_tab('devtop', table.concat(devtop_cmd, ' '))

-- ─── Leader t: ticket.dash, the dashboard of the /ticket sessions (claude/skills/ticket/dash) ───
-- The server runs in its own tab titled ticket.dash and opens the browser; quitting it (Ctrl+c) closes the tab.
-- When the tab is already there, only the browser opens again, and you stay where you are.
local DASH_URL = 'http://127.0.0.1:7341/'
local dash_server = wezterm.home_dir .. '/.claude/skills/ticket/dash/server.py'
local dash_cmd = platform.is_windows and ("py -3 '" .. dash_server:gsub('/', '\\') .. "'")
  or ("exec /usr/bin/python3 '" .. dash_server .. "'")
local ticket_dash = wezterm.action_callback(function(window)
  for _, tab in ipairs(window:mux_window():tabs()) do
    if tab:get_title() == 'ticket.dash' then
      wezterm.open_with(DASH_URL)
      return
    end
  end
  local current = window:active_tab()
  local tab = window:mux_window():spawn_tab { args = platform.shell_command(dash_cmd) }
  tab:set_title('ticket.dash')
  current:activate() -- the server tab stays in the background: the page is in the browser
end)

-- Leader u: pick a URL on the screen and open it in the browser
local open_url = act.QuickSelectArgs {
  label = 'open URL',
  patterns = { 'https?://\\S+' },
  action = wezterm.action_callback(function(window, pane)
    local url = window:get_selection_text_for_pane(pane)
    wezterm.open_with(url)
  end),
}

function M.apply(config)
  config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }

  config.keys = {
    -- Ctrl+a twice -> Ctrl+a to the program (e.g. increment in Vim)
    { key = 'a', mods = 'LEADER|CTRL', action = act.SendKey { key = 'a', mods = 'CTRL' } },

    -- Navigation with Neovim (no leader)
    split_nav('h', 'Left'),
    split_nav('j', 'Down'),
    split_nav('k', 'Up'),
    split_nav('l', 'Right'),

    -- Projects and workspaces
    { key = 'f', mods = 'LEADER', action = projects.picker },
    { key = 's', mods = 'LEADER', action = act.ShowLauncherArgs { flags = 'FUZZY|WORKSPACES' } },
    { key = 'Tab', mods = 'LEADER', action = act.SwitchWorkspaceRelative(1) },

    -- Claude Code in a pane on the right, in the current project directory; pressing again toggles instead of adding one
    {
      key = 'a',
      mods = 'LEADER',
      action = wezterm.action_callback(toggle_claude),
    },

    -- Panes
    { key = '\\', mods = 'LEADER', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
    { key = '-', mods = 'LEADER', action = act.SplitVertical { domain = 'CurrentPaneDomain' } },
    { key = 'h', mods = 'LEADER', action = act.ActivatePaneDirection 'Left' },
    { key = 'j', mods = 'LEADER', action = act.ActivatePaneDirection 'Down' },
    { key = 'k', mods = 'LEADER', action = act.ActivatePaneDirection 'Up' },
    { key = 'l', mods = 'LEADER', action = act.ActivatePaneDirection 'Right' },
    { key = 'r', mods = 'LEADER', action = act.ActivateKeyTable { name = 'resize_pane', one_shot = false } },
    { key = 'z', mods = 'LEADER', action = act.TogglePaneZoomState },
    { key = 'x', mods = 'LEADER', action = act.CloseCurrentPane { confirm = true } },
    { key = '{', mods = 'LEADER|SHIFT', action = act.RotatePanes 'CounterClockwise' },
    { key = '}', mods = 'LEADER|SHIFT', action = act.RotatePanes 'Clockwise' },

    -- Tabs (windows in tmux)
    { key = 'c', mods = 'LEADER', action = act.SpawnTab 'CurrentPaneDomain' },
    { key = 'n', mods = 'LEADER', action = act.ActivateTabRelative(1) },
    { key = 'p', mods = 'LEADER', action = act.ActivateTabRelative(-1) },
    { key = '&', mods = 'LEADER|SHIFT', action = act.CloseCurrentTab { confirm = true } },
    {
      key = ',',
      mods = 'LEADER',
      action = act.PromptInputLine {
        description = 'New tab name:',
        action = wezterm.action_callback(function(window, _, line)
          if line then window:active_tab():set_title(line) end
        end),
      },
    },

    -- Copy, search, clipboard
    { key = '[', mods = 'LEADER', action = act.ActivateCopyMode },
    { key = ']', mods = 'LEADER', action = act.PasteFrom 'Clipboard' },
    { key = '/', mods = 'LEADER', action = act.Search { CaseInSensitiveString = '' } },
    { key = 'q', mods = 'LEADER', action = act.QuickSelect },
    { key = 'u', mods = 'LEADER', action = open_url },

    -- Tools
    { key = 'm', mods = 'LEADER', action = devtop },
    { key = 'M', mods = 'LEADER|SHIFT', action = btop },
    { key = 't', mods = 'LEADER', action = ticket_dash },
    { key = ':', mods = 'LEADER|SHIFT', action = act.ActivateCommandPalette },
    { key = 'R', mods = 'LEADER|SHIFT', action = act.ReloadConfiguration },
  }

  -- Leader 1..9 -> the tab with that number
  for i = 1, 9 do
    table.insert(config.keys, { key = tostring(i), mods = 'LEADER', action = act.ActivateTab(i - 1) })
  end

  -- The window can also be moved from anywhere, not only by the title bar: Cmd (Windows: Alt) + drag
  config.mouse_bindings = {
    {
      event = { Drag = { streak = 1, button = 'Left' } },
      mods = platform.is_windows and 'ALT' or 'SUPER',
      action = act.StartWindowDrag,
    },
  }

  config.key_tables = {
    resize_pane = {
      { key = 'h', action = act.AdjustPaneSize { 'Left', 3 } },
      { key = 'j', action = act.AdjustPaneSize { 'Down', 3 } },
      { key = 'k', action = act.AdjustPaneSize { 'Up', 3 } },
      { key = 'l', action = act.AdjustPaneSize { 'Right', 3 } },
      { key = 'Escape', action = 'PopKeyTable' },
      { key = 'Enter', action = 'PopKeyTable' },
    },
  }
end

return M
