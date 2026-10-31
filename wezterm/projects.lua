-- ThePrimeagen-style sessionizer + project layouts
--
-- Leader f shows a fuzzy list:
--   ● project [type]  – workspace already open, you just switch back to it
--   ○ project [type]  – closed, it will be opened in its directory
--
-- Every subdirectory of PROJECT_ROOTS is a project. The layout of tabs and panes is picked
-- automatically from the files in the project (templates in layouts.lua). A projects/<name>.lua
-- file can override it: pick another template (layout = 'rust'), custom tabs (tabs = {...})
-- or a directory outside PROJECT_ROOTS (cwd = '~/somewhere/else').

local wezterm = require 'wezterm'
local platform = require 'platform'
local layouts = require 'layouts'
local act = wezterm.action
local mux = wezterm.mux

local M = {}

-- Directories with repositories. Those missing on a given machine are skipped.
local PROJECT_ROOTS = {
  '~/own/Projects',
  '~/projects',
  '~/work',
}

-- Also used by devtop (Ctrl+a m), which groups processes by these directories
M.roots = PROJECT_ROOTS

local OVERRIDES_DIR = wezterm.config_dir .. '/projects'

local function basename(path)
  return path:match('([^/\\]+)[/\\]?$')
end

local function is_dir(path)
  return (pcall(wezterm.read_dir, path))
end

-- Overrides from projects/*.lua
local function load_overrides()
  local defs = {}
  local ok, files = pcall(wezterm.glob, OVERRIDES_DIR .. '/*.lua')
  if not ok then return defs end
  for _, file in ipairs(files) do
    local loaded, def = pcall(dofile, file)
    if loaded and type(def) == 'table' then
      def.name = def.name or basename(file):gsub('%.lua$', '')
      defs[def.name] = def
    else
      wezterm.log_error('Error in project definition: ' .. file)
    end
  end
  return defs
end

-- All projects: directories from PROJECT_ROOTS + overrides outside them
local function collect_projects()
  local projects = load_overrides()
  for _, root in ipairs(PROJECT_ROOTS) do
    local ok, entries = pcall(wezterm.read_dir, platform.expand(root))
    if ok then
      for _, path in ipairs(entries) do
        local name = basename(path)
        if is_dir(path) and not name:match('^%.') then
          projects[name] = projects[name] or {}
          projects[name].name = name
          projects[name].cwd = projects[name].cwd or path
        end
      end
    end
  end
  return projects
end

-- Project description passed to the templates
local function describe(project)
  local dir = platform.expand(project.cwd)
  local function has(file)
    local ok, matches = pcall(wezterm.glob, dir .. '/' .. file)
    return ok and #matches > 0
  end
  local pm = 'npm'
  if has('pnpm-lock.yaml') then
    pm = 'pnpm'
  elseif has('yarn.lock') then
    pm = 'yarn'
  elseif has('bun.lock') or has('bun.lockb') then
    pm = 'bun'
  end
  -- Scripts from package.json, read only on first use (the project list only checks files)
  local scripts
  local function script_names()
    if scripts then return scripts end
    scripts = {}
    local f = io.open(dir .. '/package.json', 'r')
    if not f then return scripts end
    local text = f:read('a')
    f:close()
    local decode = wezterm.serde and wezterm.serde.json_decode or wezterm.json_parse
    local ok, pkg = pcall(decode, text)
    if ok and type(pkg) == 'table' and type(pkg.scripts) == 'table' then
      for name in pairs(pkg.scripts) do table.insert(scripts, name) end
      table.sort(scripts)
    end
    return scripts
  end
  -- The first existing script from the list; 'dev:*' is the alphabetically first script with that prefix
  local function first_script(candidates)
    for _, want in ipairs(candidates) do
      local prefix = want:match('^(.*)%*$')
      for _, name in ipairs(script_names()) do
        if name == want or (prefix and name:sub(1, #prefix) == prefix) then return name end
      end
    end
  end
  return { name = project.name, dir = dir, has = has, pm = pm, first_script = first_script }
end

-- Returns the layout name and its tabs
local function resolve_layout(project)
  if project.tabs then return 'custom', project.tabs end
  local p = describe(project)
  for _, layout in ipairs(layouts) do
    local chosen = project.layout and layout.name == project.layout
    if chosen or (not project.layout and layout.detect(p)) then
      return layout.name, layout.tabs(p)
    end
  end
  wezterm.log_error('Unknown layout "' .. tostring(project.layout) .. '" in project ' .. project.name)
  return 'default', layouts[#layouts].tabs(p)
end

-- Runs the pane command (or only types it in when run = false)
local function start(pane, def, nvmrc)
  if def.node and nvmrc and not platform.is_windows then
    pane:send_text('nvm use --silent' .. platform.enter)
  end
  if def.cmd and def.cmd ~= '' then
    pane:send_text(def.cmd .. (def.run == false and '' or platform.enter))
  end
end

local function build_workspace(project)
  local cwd = platform.expand(project.cwd)
  local _, tabs = resolve_layout(project)
  local nvmrc = describe(project).has('.nvmrc')
  local window, first_tab, first_pane

  for i, tab_def in ipairs(tabs) do
    local tab, pane
    if i == 1 then
      tab, pane, window = mux.spawn_window { workspace = project.name, cwd = cwd }
      first_tab, first_pane = tab, pane
    else
      tab, pane = window:spawn_tab { cwd = cwd }
    end
    if tab_def.title then tab:set_title(tab_def.title) end

    local panes = tab_def.panes or { { cmd = tab_def.cmd } }
    for j, pane_def in ipairs(panes) do
      local target = pane
      if j > 1 then
        target = pane:split {
          direction = pane_def.split or 'Right',
          size = pane_def.size or 0.5,
          cwd = cwd,
        }
      end
      start(target, pane_def, nvmrc)
    end
    pane:activate()
  end

  first_tab:activate()
  first_pane:activate()
end

local function open_project(window, pane, name, projects)
  local exists = false
  for _, ws in ipairs(mux.get_workspace_names()) do
    if ws == name then exists = true end
  end

  if not exists then
    local project = projects[name] or { name = name, cwd = wezterm.home_dir }
    build_workspace(project)
  end
  window:perform_action(act.SwitchToWorkspace { name = name }, pane)
end

M.picker = wezterm.action_callback(function(window, pane)
  local projects = collect_projects()
  local active = {}
  for _, ws in ipairs(mux.get_workspace_names()) do
    active[ws] = true
    -- ad-hoc workspaces (e.g. "default") are on the list too
    projects[ws] = projects[ws] or { name = ws }
  end

  local choices = {}
  for name, project in pairs(projects) do
    local marker = active[name] and '● ' or '○ '
    local layout = ''
    if not active[name] and project.cwd then
      layout = '  [' .. resolve_layout(project) .. ']'
    end
    table.insert(choices, { id = name, label = marker .. name .. layout })
  end
  table.sort(choices, function(a, b)
    local a_active, b_active = active[a.id] or false, active[b.id] or false
    if a_active ~= b_active then return a_active end
    return a.id < b.id
  end)

  window:perform_action(
    act.InputSelector {
      title = 'Projects',
      fuzzy = true,
      fuzzy_description = 'Project: ',
      choices = choices,
      action = wezterm.action_callback(function(win, p, id)
        if id then open_project(win, p, id, projects) end
      end),
    },
    pane
  )
end)

return M
