-- WezTerm: entry point
-- Location: ~/.config/wezterm/wezterm.lua (Windows: %USERPROFILE%\.config\wezterm\)
--
-- Structure:
--   wezterm.lua     <- this file, global options and wiring the modules together
--   platform.lua    <- macOS / Windows differences
--   appearance.lua  <- looks, tab bar, status
--   keys.lua        <- leader, tmux-style keys, navigation with Neovim
--   projects.lua    <- sessionizer, picking and building layouts
--   layouts.lua     <- layout templates (tauri, rust, node, default)
--   projects/*.lua  <- optional overrides for single projects

local wezterm = require 'wezterm'
local config = wezterm.config_builder()

config.automatically_reload_config = true
config.scrollback_lines = 30000
config.audible_bell = 'Disabled'

require('platform').apply(config)
require('appearance').apply(config)
require('keys').apply(config)

return config
