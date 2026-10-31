-- All macOS / Windows differences in one place
local wezterm = require 'wezterm'

local M = {}

M.is_windows = wezterm.target_triple:find('windows') ~= nil
M.is_mac = wezterm.target_triple:find('darwin') ~= nil

-- Line ending used when sending commands to the shell
M.enter = M.is_windows and '\r' or '\n'

-- Runs a command through a login shell to get the full PATH.
-- On a Mac, WezTerm started from the Dock only has the system PATH. "zsh -lc" reads
-- ~/.zprofile (brew, ~/.local/bin with Claude Code) but not ~/.zshrc, so the paths
-- these commands need must be in ~/.zprofile.
function M.shell_command(cmd)
  if M.is_windows then
    return { 'pwsh.exe', '-NoLogo', '-Command', cmd }
  end
  return { os.getenv('SHELL') or '/bin/zsh', '-lc', cmd }
end

-- Expands ~ in paths from project definitions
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
    -- Left Option = Alt (Neovim keymaps), right Option types Polish characters
    config.send_composed_key_when_left_alt_is_pressed = false
    config.send_composed_key_when_right_alt_is_pressed = true
  end
end

return M
