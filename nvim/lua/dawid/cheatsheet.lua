-- spacja ? otwiera ściągę (CHEATSHEET.md z repo dotfiles) w oknie po prawej, tylko do czytania,
-- od razu na sekcji o Neovimie. Drugie spacja ? albo q w ściądze ją zamyka.
-- ~/.config/nvim to link do nvim/ w repo, więc ściąga leży katalog wyżej niż prawdziwa ścieżka configu.
local config = vim.uv.fs_realpath(vim.fn.stdpath("config")) or vim.fn.stdpath("config")
local path = vim.fs.dirname(config) .. "/CHEATSHEET.md"

local function find_window()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.b[vim.api.nvim_win_get_buf(win)].dawid_cheatsheet then return win end
    end
end

local function toggle()
    local win = find_window()
    if win then
        vim.api.nvim_win_close(win, true)
        return
    end
    if vim.fn.filereadable(path) == 0 then
        vim.notify("Nie ma ściągi w " .. path, vim.log.levels.ERROR)
        return
    end
    vim.cmd("botright vsplit " .. vim.fn.fnameescape(path))
    vim.api.nvim_win_set_width(0, math.max(60, math.floor(vim.o.columns * 0.45)))
    vim.b.dawid_cheatsheet = true
    vim.bo.readonly = true
    vim.bo.modifiable = false
    vim.bo.buflisted = false -- bez karty na pasku otwartych plików
    vim.wo.wrap = false -- tabele zawinięte w wąskim oknie są nieczytelne; w bok przewija zl / zh
    vim.wo.conceallevel = 2 -- bez znaczników ` i ** wokół skrótów
    vim.wo.number = false
    vim.wo.relativenumber = false
    vim.wo.scrolloff = 0 -- inaczej scrolloff = 8 z set.lua nie pozwala ustawić nagłówka na samej górze
    vim.keymap.set("n", "q", toggle, { buffer = true, desc = "Zamknij ściągę" })
    vim.fn.search("^## Neovim", "w")
    vim.cmd("normal! zt")
end

vim.keymap.set("n", "<leader>?", toggle, { desc = "Ściąga ze skrótami (obok)" })
