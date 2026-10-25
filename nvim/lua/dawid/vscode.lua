-- Most do VS Code: te same skróty co w Neovimie, wywołujące akcje VS Code.
-- Działa z rozszerzeniem "VSCode Neovim" (asvetliakov.vscode-neovim).
local vscode = require("vscode")

local function action(name)
    return function() vscode.action(name) end
end

local map = vim.keymap.set

-- Pliki i szukanie (jak telescope)
map("n", "<leader>pf", action("workbench.action.quickOpen"))
map("n", "<C-p>", action("workbench.action.quickOpen"))
map("n", "<leader>ps", action("workbench.action.findInFiles"))
map("n", "<leader>pg", action("workbench.action.findInFiles"))
map("n", "<leader>pv", action("workbench.view.explorer"))
map("n", "<C-n>", action("workbench.action.toggleSidebarVisibility"))

-- LSP (te same skróty co w lsp.lua)
map("n", "<leader>vca", action("editor.action.quickFix"))
map("n", "<leader>vrr", action("editor.action.goToReferences"))
map("n", "<leader>vrn", action("editor.action.rename"))
map("n", "<leader>vd", action("editor.action.showHover"))
map("n", "<leader>vws", action("workbench.action.showAllSymbols"))
map("n", "<leader>f", action("editor.action.formatDocument"))
map("n", "]d", action("editor.action.marker.next"))
map("n", "[d", action("editor.action.marker.prev"))

-- Karty
map("n", "<leader>bd", action("workbench.action.closeActiveEditor"))

-- Git, błędy
map("n", "<leader>gs", action("workbench.view.scm"))
map("n", "<leader>xx", action("workbench.actions.view.problems"))
