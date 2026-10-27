-- Reszta twoich wtyczek z 2023
return {
    {
        "tpope/vim-fugitive",
        cmd = { "Git", "G" },
        keys = {
            { "<leader>gs", vim.cmd.Git, desc = "Git status" },
            -- Kolumna z autorem i datą przy każdej linii; Enter pokazuje commit, q zamyka
            { "<leader>gB", "<cmd>Git blame<cr>", desc = "Blame całego pliku (obok)" },
        },
    },
    {
        "mbbill/undotree",
        keys = { { "<leader>u", vim.cmd.UndotreeToggle, desc = "Historia zmian" } },
    },
    {
        "folke/trouble.nvim",
        cmd = "Trouble",
        opts = { icons = { indent = {}, folder_closed = "", folder_open = "", kinds = {} } },
        keys = {
            { "<leader>xq", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix (Trouble)" },
            { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Błędy (Trouble)" },
        },
    },
    {
        -- Zakrywa wartości w plikach .env (np. przy udostępnianiu ekranu na callu)
        "laytan/cloak.nvim",
        event = "BufReadPre",
        opts = {
            enabled = false, -- wartości widoczne od razu; spacja t c zasłania przed udostępnianiem ekranu
            patterns = {
                { file_pattern = { ".env*", "*.env" }, cloak_pattern = "=.+" },
            },
        },
        keys = { { "<leader>tc", "<cmd>CloakToggle<cr>", desc = "Pokaż / ukryj sekrety w .env" } },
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
