-- Bridge to VS Code: the same keymaps as in Neovim, calling VS Code actions.
-- Works with the "VSCode Neovim" extension (asvetliakov.vscode-neovim).
local vscode = require("vscode")

local function action(name)
    return function() vscode.action(name) end
end

local map = vim.keymap.set

-- Files and search (like telescope)
map("n", "<leader>pf", action("workbench.action.quickOpen"))
map("n", "<C-p>", action("workbench.action.quickOpen"))
map("n", "<leader>ps", action("workbench.action.findInFiles"))
map("n", "<leader>pg", action("workbench.action.findInFiles"))
map("n", "<leader>pv", action("workbench.view.explorer"))
map("n", "<C-n>", action("workbench.action.toggleSidebarVisibility"))

-- LSP (same keymaps as in lsp.lua)
map("n", "<leader>vca", action("editor.action.quickFix"))
map("n", "<leader>vrr", action("editor.action.goToReferences"))
map("n", "<leader>vrn", action("editor.action.rename"))
map("n", "<leader>vd", action("editor.action.showHover"))
map("n", "<leader>vws", action("workbench.action.showAllSymbols"))
map("n", "<leader>f", action("editor.action.formatDocument"))
map("n", "]d", action("editor.action.marker.next"))
map("n", "[d", action("editor.action.marker.prev"))

-- Tabs
map("n", "<leader>bd", action("workbench.action.closeActiveEditor"))

-- Git, diagnostics
map("n", "<leader>gs", action("workbench.view.scm"))
map("n", "<leader>xx", action("workbench.actions.view.problems"))
