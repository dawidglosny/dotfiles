-- WezTerm: punkt wejścia
-- Lokalizacja: ~/.config/wezterm/wezterm.lua (Windows: %USERPROFILE%\.config\wezterm\)
--
-- Struktura:
--   wezterm.lua     ← ten plik, ustawienia globalne i składanie modułów
--   platform.lua    ← różnice macOS / Windows
--   appearance.lua  ← wygląd, pasek zakładek, status
--   keys.lua        ← leader, skróty w stylu tmuxa, nawigacja z Neovimem
--   projects.lua    ← sessionizer, wybór i budowanie układów
--   layouts.lua     ← szablony układów (tauri, rust, node, default)
--   projects/*.lua  ← opcjonalne nadpisania dla pojedynczych projektów

local wezterm = require 'wezterm'
local config = wezterm.config_builder()

config.automatically_reload_config = true
config.scrollback_lines = 30000
config.audible_bell = 'Disabled'

require('platform').apply(config)
require('appearance').apply(config)
require('keys').apply(config)

return config
