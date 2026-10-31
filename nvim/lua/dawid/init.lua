require("dawid.set")
require("dawid.remap")

-- In VS Code with the "VSCode Neovim" extension only options and keymaps are loaded.
-- Plugins (LSP, file tree, telescope) are replaced by VS Code itself.
if vim.g.vscode then
    require("dawid.vscode")
    return
end

require("dawid.lazy")
require("dawid.lsp")
require("dawid.sticker")
require("dawid.cheatsheet")

-- Report from lua/dawid/health.lua
vim.api.nvim_create_user_command("Doctor", "checkhealth dawid", { desc = "Check the whole config" })
