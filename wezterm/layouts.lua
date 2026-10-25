-- Szablony układów, wybierane po plikach w katalogu projektu.
-- Wygrywa pierwszy pasujący, więc kolejność ma znaczenie (tauri ma też package.json).
--
-- Każdy panel to { cmd = '...', run = true|false, node = true|false, split = 'Right', size = 0.4 }:
--   run = false  komenda jest tylko wpisana, Enter uruchamia ją, kiedy jest potrzebna
--   node = true  jeśli projekt ma .nvmrc, najpierw `nvm use` (poza Windowsem, nvm-windows nie czyta .nvmrc)
--
-- `p` to opis projektu: p.has('plik') sprawdza, czy plik istnieje w projekcie,
-- p.pm to menedżer pakietów wykryty po lockfile (npm, pnpm, yarn, bun).

local function code_tab()
  return {
    title = 'code',
    panes = {
      { cmd = 'nvim .', node = true },
      { cmd = 'claude', split = 'Right', size = 0.4 },
    },
  }
end

local function dev_tab(cmd)
  return { title = 'dev', panes = { { cmd = cmd, run = false, node = true } } }
end

local shell_tab = { title = 'shell', panes = { { node = true } } }

return {
  {
    name = 'tauri',
    detect = function(p) return p.has('src-tauri') end,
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
    tabs = function(p) return { code_tab(), dev_tab(p.pm .. ' run dev'), shell_tab } end,
  },
  {
    name = 'default',
    detect = function() return true end,
    tabs = function() return { code_tab(), shell_tab } end,
  },
}
