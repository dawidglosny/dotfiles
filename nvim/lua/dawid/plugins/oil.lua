-- oil.nvim instead of netrw (like TJ DeVries): a directory is a plain text buffer.
-- Rename = edit the line, dd = delete, o = new file (a trailing / makes a directory),
-- dd + p in another directory = move. :w shows the list of changes to confirm, u undoes.
-- Opens with `nvim .`, `space p v` and `-` from any file. neo-tree (Ctrl+n) stays as the sidebar tree.
return {
    "stevearc/oil.nvim",
    lazy = false, -- must take over directories already at `nvim .`; the author advises against lazy loading
    dependencies = { "nvim-tree/nvim-web-devicons" },
    keys = {
        { "-", "<cmd>Oil<cr>", desc = "Directory of current file (oil)" },
        { "<leader>pv", "<cmd>Oil<cr>", desc = "Directory of current file (oil)" },
    },
    opts = {
        default_file_explorer = true,
        view_options = { show_hidden = true }, -- like neo-tree and netrw before
        keymaps = {
            -- Ctrl+h/l navigate with WezTerm, Ctrl+p searches files
            ["<C-h>"] = false,
            ["<C-l>"] = false,
            ["<C-p>"] = false,
            ["gp"] = "actions.preview",
            ["gr"] = "actions.refresh",
        },
    },
}
