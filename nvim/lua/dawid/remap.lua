vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- <leader>pv (eksplorator plików) jest teraz w plugins/oil.lua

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
-- <leader>f (formatowanie) jest teraz w plugins/lsp.lua, przez conform + prettier

-- Quickfix: było <C-k>/<C-j>, ale te klawisze przejęła nawigacja między panelami.
-- Neovim 0.11+ ma też wbudowane ]q / [q.
vim.keymap.set("n", "<leader>qn", "<cmd>cnext<CR>zz")
vim.keymap.set("n", "<leader>qp", "<cmd>cprev<CR>zz")
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz")
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz")

vim.keymap.set("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]])
vim.keymap.set("n", "<leader>x", "<cmd>!chmod +x %<CR>", { silent = true })

-- Zamyka bieżący plik (jak zamknięcie karty w VS Code); okno zostaje z poprzednim plikiem.
-- Z niezapisanymi zmianami odmawia: najpierw :w albo :e! żeby je porzucić.
vim.keymap.set("n", "<leader>bd", function()
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].modified then
        vim.notify("Plik ma niezapisane zmiany: :w zapisuje, :e! porzuca", vim.log.levels.WARN)
        return
    end
    vim.cmd("bprevious")
    if vim.api.nvim_get_current_buf() == buf then vim.cmd("enew") end
    vim.cmd("bdelete " .. buf)
end, { desc = "Zamknij plik" })

-- Szybki dostęp do configu
vim.keymap.set("n", "<leader>vpp", function()
    vim.cmd.edit(vim.fn.stdpath("config") .. "/lua/dawid/plugins")
end)

vim.keymap.set("n", "<leader><leader>", function()
    vim.cmd("so")
end)
