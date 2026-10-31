vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- <leader>pv (file explorer) now lives in plugins/oil.lua

vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")

vim.keymap.set("n", "J", "mzJ`z")
vim.keymap.set("n", "<C-d>", "<C-d>zz")
vim.keymap.set("n", "<C-u>", "<C-u>zz")
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")

-- greatest remap ever
vim.keymap.set("x", "<leader>p", [["_dP]])

-- next greatest remap ever : asbjornHaland
vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]])
vim.keymap.set("n", "<leader>Y", [["+Y]])

vim.keymap.set({ "n", "v" }, "<leader>d", [["_d]])

-- This is going to get me cancelled
vim.keymap.set("i", "<C-c>", "<Esc>")

vim.keymap.set("n", "Q", "<nop>")
-- <leader>f (format) now lives in plugins/lsp.lua, via conform + prettier

-- Quickfix: used to be <C-k>/<C-j>, but those keys now navigate between panes.
-- Neovim 0.11+ also has built-in ]q / [q.
vim.keymap.set("n", "<leader>qn", "<cmd>cnext<CR>zz")
vim.keymap.set("n", "<leader>qp", "<cmd>cprev<CR>zz")
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz")
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz")

vim.keymap.set("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]])
vim.keymap.set("n", "<leader>x", "<cmd>!chmod +x %<CR>", { silent = true })

-- Closes the current file (like closing a tab in VS Code); the window stays and shows the previous file.
-- Refuses when there are unsaved changes: :w saves them first, :e! discards them.
vim.keymap.set("n", "<leader>bd", function()
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].modified then
        vim.notify("The file has unsaved changes: :w saves, :e! discards", vim.log.levels.WARN)
        return
    end
    vim.cmd("bprevious")
    if vim.api.nvim_get_current_buf() == buf then vim.cmd("enew") end
    vim.cmd("bdelete " .. buf)
end, { desc = "Close file" })

-- Quick access to the config
vim.keymap.set("n", "<leader>vpp", function()
    vim.cmd.edit(vim.fn.stdpath("config") .. "/lua/dawid/plugins")
end)

vim.keymap.set("n", "<leader><leader>", function()
    vim.cmd("so")
end)
