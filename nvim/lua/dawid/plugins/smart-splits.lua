-- Ctrl+h/j/k/l moves between Neovim windows and, at the edge,
-- jumps to the neighbouring WezTerm pane (like vim-tmux-navigator).
--
-- Pinned to the last v2: since v3 WezTerm support lives in a separate plugin (backend-wezterm),
-- which is still unstable. Without it Ctrl+l at the edge of Neovim wraps the cursor instead of
-- moving to the WezTerm pane. v2 does this itself through `wezterm cli`.
return {
    "mrjones2014/smart-splits.nvim",
    tag = "v2.1.1-final",
    lazy = false, -- must start right away, so WezTerm knows the pane runs Neovim
    config = function()
        local ss = require("smart-splits")
        ss.setup({})

        vim.keymap.set("n", "<C-h>", ss.move_cursor_left)
        vim.keymap.set("n", "<C-j>", ss.move_cursor_down)
        vim.keymap.set("n", "<C-k>", ss.move_cursor_up)
        vim.keymap.set("n", "<C-l>", ss.move_cursor_right)

        -- Alt+h/j/k/l resize the window
        vim.keymap.set("n", "<A-h>", ss.resize_left)
        vim.keymap.set("n", "<A-j>", ss.resize_down)
        vim.keymap.set("n", "<A-k>", ss.resize_up)
        vim.keymap.set("n", "<A-l>", ss.resize_right)
    end,
}
