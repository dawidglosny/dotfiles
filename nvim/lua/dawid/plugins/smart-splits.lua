-- Ctrl+h/j/k/l przechodzi między oknami Neovima, a na krawędzi
-- przeskakuje do sąsiedniego panelu WezTerma (jak vim-tmux-navigator).
--
-- Przypięte do ostatniej v2: od v3 obsługa WezTerma jest w osobnej wtyczce (backend-wezterm),
-- która jest jeszcze niestabilna. Bez niej Ctrl+l na krawędzi Neovima zawija kursor zamiast
-- przejść do panelu WezTerma. v2 robi to sama przez `wezterm cli`.
return {
    "mrjones2014/smart-splits.nvim",
    tag = "v2.1.1-final",
    lazy = false, -- musi wystartować od razu, żeby WezTerm wiedział, że panel to Neovim
    config = function()
        local ss = require("smart-splits")
        ss.setup({})

        vim.keymap.set("n", "<C-h>", ss.move_cursor_left)
        vim.keymap.set("n", "<C-j>", ss.move_cursor_down)
        vim.keymap.set("n", "<C-k>", ss.move_cursor_up)
        vim.keymap.set("n", "<C-l>", ss.move_cursor_right)

        -- netrw (nvim ., <leader>pv) ma własne <C-l> (odśwież) i <C-h> (lista ukrytych),
        -- które przykrywają nawigację. Tu <C-h/j/k/l> nawigują jak wszędzie, a listę odświeża :e .
        vim.api.nvim_create_autocmd("FileType", {
            pattern = "netrw",
            callback = function(args)
                local opts = { buffer = args.buf }
                vim.keymap.set("n", "<C-h>", ss.move_cursor_left, opts)
                vim.keymap.set("n", "<C-j>", ss.move_cursor_down, opts)
                vim.keymap.set("n", "<C-k>", ss.move_cursor_up, opts)
                vim.keymap.set("n", "<C-l>", ss.move_cursor_right, opts)
            end,
        })

        -- Alt+h/j/k/l zmienia rozmiar okna
        vim.keymap.set("n", "<A-h>", ss.resize_left)
        vim.keymap.set("n", "<A-j>", ss.resize_down)
        vim.keymap.set("n", "<A-k>", ss.resize_up)
        vim.keymap.set("n", "<A-l>", ss.resize_right)
    end,
}
