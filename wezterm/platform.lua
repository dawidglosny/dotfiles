-- Różnice między macOS a Windowsem w jednym miejscu
local wezterm = require 'wezterm'

local M = {}

M.is_windows = wezterm.target_triple:find('windows') ~= nil
M.is_mac = wezterm.target_triple:find('darwin') ~= nil

-- Znak końca linii przy wysyłaniu komend do shella
M.enter = M.is_windows and '\r' or '\n'

-- Uruchamia komendę przez shell logowania, żeby widzieć pełny PATH.
-- Na Macu WezTerm odpalony z Docka ma tylko systemowy PATH. "zsh -lc" czyta
-- ~/.zprofile (brew, ~/.local/bin z Claude Code), ale nie ~/.zshrc, więc ścieżki
-- potrzebne tym komendom muszą być w ~/.zprofile.
function M.shell_command(cmd)
  if M.is_windows then
    return { 'pwsh.exe', '-NoLogo', '-Command', cmd }
  end
  return { os.getenv('SHELL') or '/bin/zsh', '-lc', cmd }
end

-- Rozwija ~ w ścieżkach z definicji projektów
function M.expand(path)
  if not path then return nil end
  return (path:gsub('^~', wezterm.home_dir))
end

function M.apply(config)
  if M.is_windows then
    config.default_prog = { 'pwsh.exe', '-NoLogo' }
    config.font_size = 11
  else
    config.font_size = 14
    -- Lewy Option = Alt (skróty Neovima), prawy wpisuje polskie znaki
    config.send_composed_key_when_left_alt_is_pressed = false
    config.send_composed_key_when_right_alt_is_pressed = true
  end
end

return M
