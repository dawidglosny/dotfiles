-- Skróty w stylu tmuxa. Leader: Ctrl+a
local wezterm = require 'wezterm'
local platform = require 'platform'
local projects = require 'projects'
local act = wezterm.action

local M = {}

-- ─── Ctrl+h/j/k/l: płynnie między panelami Neovima i WezTerma ───
-- Jak vim-tmux-navigator, z jedną różnicą: skrót jest przechwytywany tylko wtedy,
-- gdy w tym kierunku jest panel. Na krawędzi klawisz trafia do programu, więc w shellu
-- i w Claude Code (zwykle po prawej) zostają Ctrl+l (czyść ekran), Ctrl+k (usuń do końca
-- linii) i Ctrl+j (nowa linia). Neovim potrzebuje wtyczki smart-splits.nvim.

-- Programy, które same obsługują Ctrl+h/j/k/l: Neovim nawiguje między swoimi oknami
-- (a na krawędzi sam przełącza panel WezTerma), fzf przesuwa się po liście.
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

-- ─── Leader a: Claude Code obok, jak przełącznik ───
-- Bez Claude'a w zakładce: otwiera go po prawej. Jest, a jesteś gdzie indziej: przechodzi do niego.
-- Jesteś w nim: wraca do panelu, z którego przyszedłeś. Dzięki temu nigdy nie otworzy drugiego.

-- Natywny instalator uruchamia plik ~/.local/share/claude/versions/<wersja>, więc nazwa procesu to numer
-- wersji, a nie "claude". Rozpoznajemy go po ścieżce albo po komendzie (argv[1]).
local function is_claude(pane)
  local info = pane:get_foreground_process_info()
  if not info then return false end
  local exe = (info.executable or ''):gsub('\\', '/')
  local cmd = ((info.argv or {})[1] or ''):gsub('\\', '/')
  return exe:find('/claude/', 1, true) ~= nil or exe:match('/claude[^/]*$') ~= nil or cmd:match('claude[^/]*$') ~= nil
end

local function toggle_claude(window, pane)
  local tab = pane:tab()
  local key = tostring(tab:tab_id())
  local back = wezterm.GLOBAL.claude_back or {}

  if is_claude(pane) then
    for _, p in ipairs(tab:panes()) do
      if tostring(p:pane_id()) == back[key] then
        p:activate()
        return
      end
    end
    window:perform_action(act.ActivatePaneDirection 'Left', pane)
    return
  end

  back[key] = tostring(pane:pane_id())
  wezterm.GLOBAL.claude_back = back
  for _, p in ipairs(tab:panes()) do
    if is_claude(p) then
      p:activate()
      return
    end
  end
  window:perform_action(act.SplitPane {
    direction = 'Right',
    size = { Percent = 40 },
    command = { args = platform.shell_command('claude') },
  }, pane)
end

-- Leader u: wybór URL-a z ekranu i otwarcie w przeglądarce
local open_url = act.QuickSelectArgs {
  label = 'otwórz URL',
  patterns = { 'https?://\\S+' },
  action = wezterm.action_callback(function(window, pane)
    local url = window:get_selection_text_for_pane(pane)
    wezterm.open_with(url)
  end),
}

function M.apply(config)
  config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }

  config.keys = {
    -- Ctrl+a dwa razy → Ctrl+a do programu (np. inkrementacja w Vimie)
    { key = 'a', mods = 'LEADER|CTRL', action = act.SendKey { key = 'a', mods = 'CTRL' } },

    -- Nawigacja z Neovimem (bez leadera)
    split_nav('h', 'Left'),
    split_nav('j', 'Down'),
    split_nav('k', 'Up'),
    split_nav('l', 'Right'),

    -- Projekty i workspace'y
    { key = 'f', mods = 'LEADER', action = projects.picker },
    { key = 's', mods = 'LEADER', action = act.ShowLauncherArgs { flags = 'FUZZY|WORKSPACES' } },
    { key = 'Tab', mods = 'LEADER', action = act.SwitchWorkspaceRelative(1) },

    -- Claude Code w panelu po prawej, w katalogu bieżącego projektu; drugie wciśnięcie przełącza, nie dokłada
    {
      key = 'a',
      mods = 'LEADER',
      action = wezterm.action_callback(toggle_claude),
    },

    -- Panele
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

    -- Zakładki (okna w tmuxie)
    { key = 'c', mods = 'LEADER', action = act.SpawnTab 'CurrentPaneDomain' },
    { key = 'n', mods = 'LEADER', action = act.ActivateTabRelative(1) },
    { key = 'p', mods = 'LEADER', action = act.ActivateTabRelative(-1) },
    { key = '&', mods = 'LEADER|SHIFT', action = act.CloseCurrentTab { confirm = true } },
    {
      key = ',',
      mods = 'LEADER',
      action = act.PromptInputLine {
        description = 'Nowa nazwa zakładki:',
        action = wezterm.action_callback(function(window, _, line)
          if line then window:active_tab():set_title(line) end
        end),
      },
    },

    -- Kopiowanie, wyszukiwanie, schowek
    { key = '[', mods = 'LEADER', action = act.ActivateCopyMode },
    { key = ']', mods = 'LEADER', action = act.PasteFrom 'Clipboard' },
    { key = '/', mods = 'LEADER', action = act.Search { CaseInSensitiveString = '' } },
    { key = 'q', mods = 'LEADER', action = act.QuickSelect },
    { key = 'u', mods = 'LEADER', action = open_url },

    -- Narzędzia
    { key = ':', mods = 'LEADER|SHIFT', action = act.ActivateCommandPalette },
    { key = 'R', mods = 'LEADER|SHIFT', action = act.ReloadConfiguration },
  }

  -- Leader 1..9 → zakładka o danym numerze
  for i = 1, 9 do
    table.insert(config.keys, { key = tostring(i), mods = 'LEADER', action = act.ActivateTab(i - 1) })
  end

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
