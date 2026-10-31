-- space ? opens the cheat sheet (CHEATSHEET.md from the dotfiles repo) read-only in a window on the right,
-- scrolled to the Neovim section. A second space ? or q inside the cheat sheet closes it.
-- ~/.config/nvim links to nvim/ in the repo, so the cheat sheet is one directory above the real config path.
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
        vim.notify("No cheat sheet at " .. path, vim.log.levels.ERROR)
        return
    end
    vim.cmd("botright vsplit " .. vim.fn.fnameescape(path))
    vim.api.nvim_win_set_width(0, math.max(60, math.floor(vim.o.columns * 0.45)))
    vim.b.dawid_cheatsheet = true
    vim.bo.readonly = true
    vim.bo.modifiable = false
    vim.bo.buflisted = false -- no tab in the open files bar
    vim.wo.wrap = false -- wrapped tables are unreadable in a narrow window; zl / zh scroll sideways
    vim.wo.conceallevel = 2 -- hide the ` and ** markers around keys
    vim.wo.number = false
    vim.wo.relativenumber = false
    vim.wo.scrolloff = 0 -- otherwise scrolloff = 8 from set.lua keeps the heading from reaching the top
    vim.keymap.set("n", "q", toggle, { buffer = true, desc = "Close the cheat sheet" })
    vim.fn.search("^## Neovim", "w")
    vim.cmd("normal! zt")
end

vim.keymap.set("n", "<leader>?", toggle, { desc = "Cheat sheet (on the side)" })
