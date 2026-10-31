-- The remaining plugins from the 2023 config
return {
    {
        "tpope/vim-fugitive",
        cmd = { "Git", "G" },
        keys = {
            { "<leader>gs", vim.cmd.Git, desc = "Git status" },
            -- A column with the author and date next to every line; Enter shows the commit, q closes
            { "<leader>gB", "<cmd>Git blame<cr>", desc = "Blame whole file (beside)" },
        },
    },
    {
        -- Conflicts after a merge / rebase: both versions highlighted, picked with a keymap (like "Accept Current / Incoming" in VS Code).
        -- Note for rebase: "ours" is the branch you rebase onto (e.g. main), "theirs" are your commits.
        -- Detects conflicts when Neovim is opened in the repo root (projects from Ctrl+a f open it that way).
        "akinsho/git-conflict.nvim",
        version = "*",
        event = "BufReadPre",
        -- Own keymaps instead of the defaults: co / ct would shadow ct<char> (change till character), and the built-in "ours"
        -- does not work in normal mode. Only in files with a conflict.
        opts = { default_mappings = false },
        init = function()
            vim.api.nvim_create_autocmd("User", {
                pattern = "GitConflictDetected",
                callback = function(event)
                    local function map(lhs, plug, desc)
                        vim.keymap.set({ "n", "x" }, lhs, "<Plug>(git-conflict-" .. plug .. ")", { buffer = event.buf, desc = desc })
                    end
                    map("<leader>mo", "ours", "Conflict: keep ours (upper)")
                    map("<leader>mt", "theirs", "Conflict: take theirs (lower)")
                    map("<leader>mb", "both", "Conflict: keep both")
                    map("<leader>m0", "none", "Conflict: delete both")
                    map("]x", "next-conflict", "Next conflict")
                    map("[x", "prev-conflict", "Previous conflict")
                end,
            })
        end,
        keys = {
            { "<leader>ml", "<cmd>GitConflictListQf<cr>", desc = "All conflicts in repo (quickfix)" },
        },
    },
    {
        "mbbill/undotree",
        keys = { { "<leader>u", vim.cmd.UndotreeToggle, desc = "Undo history" } },
    },
    {
        "folke/trouble.nvim",
        cmd = "Trouble",
        opts = { icons = { indent = {}, folder_closed = "", folder_open = "", kinds = {} } },
        keys = {
            { "<leader>xq", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix (Trouble)" },
            { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics (Trouble)" },
        },
    },
    {
        -- Hides values in .env files (e.g. when sharing your screen on a call)
        "laytan/cloak.nvim",
        event = "BufReadPre",
        opts = {
            enabled = false, -- values visible by default; space t c hides them before sharing the screen
            patterns = {
                { file_pattern = { ".env*", "*.env" }, cloak_pattern = "=.+" },
            },
        },
        keys = { { "<leader>tc", "<cmd>CloakToggle<cr>", desc = "Show / hide .env secrets" } },
    },
    {
        "ThePrimeagen/refactoring.nvim",
        dependencies = { "nvim-lua/plenary.nvim", "nvim-treesitter/nvim-treesitter" },
        opts = {},
        keys = {
            { "<leader>ri", function() require("refactoring").refactor("Inline Variable") end, mode = "x",
                desc = "Inline variable" },
        },
    },
}
