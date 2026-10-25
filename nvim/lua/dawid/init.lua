require("dawid.set")
require("dawid.remap")

-- W VS Code z rozszerzeniem "VSCode Neovim" ładujemy tylko ustawienia i skróty.
-- Wtyczki (LSP, drzewo, telescope) zastępuje tam sam VS Code.
if vim.g.vscode then
    require("dawid.vscode")
    return
end

require("dawid.lazy")
require("dawid.lsp")
require("dawid.sticker")
require("dawid.cheatsheet")

-- Raport z lua/dawid/health.lua
vim.api.nvim_create_user_command("Doctor", "checkhealth dawid", { desc = "Sprawdź cały config" })
