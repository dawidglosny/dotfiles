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
-- Bez Claude'a w zakładce: otwiera go po prawej. Jest, a jesteś w kodzie: przechodzi do niego.
-- Jesteś w nim: chowa go, czyli wraca do panelu, z którego przyszedłeś, i powiększa ten panel na całą
-- zakładkę (jak Ctrl+a z). Claude działa dalej w tle z całą rozmową; kolejne Ctrl+a a pokazuje go z powrotem.
-- Nigdy nie otwiera drugiego Claude'a w tej samej zakładce.

-- Natywny instalator uruchamia plik ~/.local/share/claude/versions/<wersja>, więc nazwa procesu to numer
-- wersji, a nie "claude". Rozpoznajemy go po ścieżce albo po komendzie (argv[1]).
local function is_claude(pane)
  local info = pane:get_foreground_process_info()
  if not info then return false end
  local exe = (info.executable or ''):gsub('\\', '/')
  local cmd = ((info.argv or {})[1] or ''):gsub('\\', '/')
  return exe:find('/claude/', 1, true) ~= nil or exe:match('/claude[^/]*$') ~= nil or cmd:match('claude[^/]*$') ~= nil
end

-- Fokus na panel przez akcję okna; pane:activate() zmienia aktywny panel w muxie, ale okno tego nie odświeża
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

  -- Claude schowany (zakładka powiększona na jeden panel): najpierw pokaż wszystkie panele
  local zoomed = false
  for _, info in ipairs(tab:panes_with_info()) do
    if info.is_zoomed then zoomed = true end
  end
  if zoomed then window:perform_action(act.SetPaneZoomState(false), pane) end

  -- W Claudzie: schowaj go, czyli wróć do kodu i powiększ go na całą zakładkę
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

  -- W kodzie: przejdź do Claude'a albo go otwórz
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

-- ─── Leader m (devtop) i Leader M (btop): monitory w osobnej zakładce ───
-- Przechodzi do zakładki narzędzia, jeśli już jest w tym oknie (po tytule zakładki), inaczej otwiera nową.
-- Jedna na okno, bo pokazuje cały komputer, a nie projekt. Zamknięcie narzędzia zamyka zakładkę.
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

-- btop na macOS; bez niego zakładka nie znika od razu, tylko mówi, jak go zainstalować.
-- Na Windowsie Menedżer zadań: btop4win nie ma pakietu w wingecie i trzyma config obok swojego .exe.
local btop = platform.is_windows
    and wezterm.action_callback(function() wezterm.background_child_process { 'taskmgr.exe' } end)
  or tool_tab('btop', 'command -v btop >/dev/null || { echo "Brak btop: brew install btop"; read -r _; exit; }; exec btop')

-- devtop.py: tylko rzeczy deweloperskie, pogrupowane (projekty z portami, edytory, przeglądarki, Docker).
-- Ścieżki w apostrofach działają tak samo w zsh i w PowerShellu.
local devtop_cmd = {
  platform.is_windows and "py -3 '" .. wezterm.config_dir .. "\\devtop.py'"
    or "exec /usr/bin/python3 '" .. wezterm.config_dir .. "/devtop.py'",
}
for _, root in ipairs(projects.roots) do
  table.insert(devtop_cmd, "'" .. platform.expand(root) .. "'")
end
local devtop = tool_tab('devtop', table.concat(devtop_cmd, ' '))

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
    { key = 'm', mods = 'LEADER', action = devtop },
    { key = 'M', mods = 'LEADER|SHIFT', action = btop },
    { key = ':', mods = 'LEADER|SHIFT', action = act.ActivateCommandPalette },
    { key = 'R', mods = 'LEADER|SHIFT', action = act.ReloadConfiguration },
  }

  -- Leader 1..9 → zakładka o danym numerze
  for i = 1, 9 do
    table.insert(config.keys, { key = tostring(i), mods = 'LEADER', action = act.ActivateTab(i - 1) })
  end

  -- Okno przesuwa się też z dowolnego miejsca, nie tylko za pasek tytułu: Cmd (Windows: Alt) + przeciągnięcie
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
