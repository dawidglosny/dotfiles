-- Layout templates, picked by the files in the project directory.
-- The first match wins, so the order matters (a tauri project also has package.json).
--
-- Every pane is { cmd = '...', run = true|false, node = true|false, split = 'Right', size = 0.4 }:
--   run = false  the command is only typed in, Enter runs it when you need it
--   node = true  if the project has .nvmrc, run `nvm use` first (not on Windows, nvm-windows does not read .nvmrc)
--
-- `p` describes the project: p.has('file') checks whether a file exists in the project,
-- p.pm is the package manager detected from the lockfile (npm, pnpm, yarn, bun),
-- p.first_script({ 'dev', 'start', 'dev:*' }) is the first existing script from package.json (or nil).

local function code_tab()
  return {
    title = 'code',
    panes = {
      { cmd = 'nvim .', node = true },
      { cmd = 'claude', split = 'Right', size = 0.4 },
    },
  }
end

-- Without a command (cmd = nil) the dev tab is an empty shell
local function dev_tab(cmd)
  return { title = 'dev', panes = { { cmd = cmd, run = false, node = true } } }
end

-- Script for the dev tab: not every project has "dev" (e.g. dev:dc, dev-server, a monorepo with dev:portal).
-- start comes last because it is often the production version (build + node dist, next start)
local DEV_SCRIPTS = { 'dev', 'dev:*', 'dev-*', 'serve', 'start' }

local shell_tab = { title = 'shell', panes = { { node = true } } }

return {
  {
    name = 'tauri',
    -- src-tauri/ in the standard template; tauri.conf.json in the root for a flat layout (e.g. erl-app)
    detect = function(p) return p.has('src-tauri') or p.has('tauri.conf.json') end,
    tabs = function(p) return { code_tab(), dev_tab(p.pm .. ' run tauri dev'), shell_tab } end,
  },
  {
    name = 'rust',
    detect = function(p) return p.has('Cargo.toml') end,
    tabs = function() return { code_tab(), dev_tab('cargo run'), shell_tab } end,
  },
  {
    name = 'node',
    detect = function(p) return p.has('package.json') end,
    tabs = function(p)
      local script = p.first_script(DEV_SCRIPTS)
      return { code_tab(), dev_tab(script and p.pm .. ' run ' .. script), shell_tab }
    end,
  },
  {
    name = 'default',
    detect = function() return true end,
    tabs = function() return { code_tab(), shell_tab } end,
  },
}
