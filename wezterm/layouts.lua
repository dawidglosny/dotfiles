-- Szablony układów, wybierane po plikach w katalogu projektu.
-- Wygrywa pierwszy pasujący, więc kolejność ma znaczenie (tauri ma też package.json).
--
-- Każdy panel to { cmd = '...', run = true|false, node = true|false, split = 'Right', size = 0.4 }:
--   run = false  komenda jest tylko wpisana, Enter uruchamia ją, kiedy jest potrzebna
--   node = true  jeśli projekt ma .nvmrc, najpierw `nvm use` (poza Windowsem, nvm-windows nie czyta .nvmrc)
--
-- `p` to opis projektu: p.has('plik') sprawdza, czy plik istnieje w projekcie,
-- p.pm to menedżer pakietów wykryty po lockfile (npm, pnpm, yarn, bun),
-- p.first_script({ 'dev', 'start', 'dev:*' }) to pierwszy istniejący skrypt z package.json (albo nil).

local function code_tab()
  return {
    title = 'code',
    panes = {
      { cmd = 'nvim .', node = true },
      { cmd = 'claude', split = 'Right', size = 0.4 },
    },
  }
end

-- Bez komendy (cmd = nil) zakładka dev to pusty shell
local function dev_tab(cmd)
  return { title = 'dev', panes = { { cmd = cmd, run = false, node = true } } }
end

-- Skrypt do zakładki dev: nie każdy projekt ma "dev" (np. dev:dc, dev-server, monorepo z dev:portal).
-- start jest na końcu, bo często to wersja produkcyjna (build + node dist, next start)
local DEV_SCRIPTS = { 'dev', 'dev:*', 'dev-*', 'serve', 'start' }

local shell_tab = { title = 'shell', panes = { { node = true } } }

return {
  {
    name = 'tauri',
    -- src-tauri/ w zwykłym szablonie; tauri.conf.json w katalogu głównym przy płaskim układzie (np. erl-app)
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
