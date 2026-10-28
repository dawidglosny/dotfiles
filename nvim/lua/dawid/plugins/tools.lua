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
        -- Konflikty po merge / rebase: obie wersje podświetlone, wybór skrótem (jak "Accept Current / Incoming" w VS Code).
        -- Uwaga przy rebase: "nasza" to gałąź, na którą przenosisz (np. main), "ich" to twoje commity.
        -- Wykrywa konflikty, gdy Neovim jest otwarty w katalogu głównym repo (tak otwierają go projekty z Ctrl+a f).
        "akinsho/git-conflict.nvim",
        version = "*",
        event = "BufReadPre",
        -- Własne skróty zamiast domyślnych: co / ct zasłaniałyby ct<znak> (zmień do znaku), a wbudowane "ours"
        -- nie działa w trybie normalnym. Tylko w plikach z konfliktem.
        opts = { default_mappings = false },
        init = function()
            vim.api.nvim_create_autocmd("User", {
                pattern = "GitConflictDetected",
                callback = function(event)
                    local function map(lhs, plug, desc)
                        vim.keymap.set({ "n", "x" }, lhs, "<Plug>(git-conflict-" .. plug .. ")", { buffer = event.buf, desc = desc })
                    end
                    map("<leader>mo", "ours", "Konflikt: zostaw naszą wersję (górną)")
                    map("<leader>mt", "theirs", "Konflikt: weź ich wersję (dolną)")
                    map("<leader>mb", "both", "Konflikt: zostaw obie")
                    map("<leader>m0", "none", "Konflikt: usuń obie")
                    map("]x", "next-conflict", "Następny konflikt")
                    map("[x", "prev-conflict", "Poprzedni konflikt")
                end,
            })
        end,
        keys = {
            { "<leader>ml", "<cmd>GitConflictListQf<cr>", desc = "Wszystkie konflikty w repo (quickfix)" },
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
