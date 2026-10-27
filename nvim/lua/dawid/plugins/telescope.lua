-- Historia pliku (albo zaznaczonych linii): commity po lewej, diff wybranego po prawej.
-- Enter domyślnie nadpisuje plik wersją z commita (git checkout), więc tu otwiera ją obok w porównaniu,
-- jak Ctrl+v. Po zamknięciu starej wersji plik wychodzi z trybu porównania.
local function file_history(range)
    local builtin = require("telescope.builtin")
    local picker = range and builtin.git_bcommits_range or builtin.git_bcommits
    picker({
        prompt_title = range and "Historia zaznaczonych linii" or "Historia pliku",
        attach_mappings = function()
            local actions = require("telescope.actions")
            actions.select_default:replace(function(prompt_bufnr)
                actions.select_vertical(prompt_bufnr)
                vim.api.nvim_create_autocmd("WinClosed", {
                    buffer = vim.api.nvim_get_current_buf(),
                    once = true,
                    callback = function() vim.schedule(function() vim.cmd("diffoff!") end) end,
                })
            end)
            return true
        end,
    })
end

return {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd = "Telescope",
    keys = {
        { "<leader>pf", function() require("telescope.builtin").find_files() end, desc = "Pliki" },
        { "<C-p>", function() require("telescope.builtin").git_files() end, desc = "Pliki w gicie" },
        -- Pliki .env* (także ukryte i z .gitignore, których spacja p f nie pokazuje), bez node_modules
        {
            "<leader>pe",
            function()
                require("telescope.builtin").find_files({
                    prompt_title = "Pliki .env",
                    find_command = { "rg", "--files", "--hidden", "--no-ignore", "--sort", "path",
                        "--glob", ".env*", "--glob", "!node_modules", "--glob", "!.git" },
                })
            end,
            desc = "Pliki .env",
        },
        {
            "<leader>ps",
            function() require("telescope.builtin").grep_string({ search = vim.fn.input("Grep > ") }) end,
            desc = "Grep",
        },
        { "<leader>pg", function() require("telescope.builtin").live_grep() end, desc = "Grep na żywo (ripgrep)" },
        { "<leader>vh", function() require("telescope.builtin").help_tags() end, desc = "Pomoc" },
        { "<leader>pr", function() require("telescope.builtin").resume() end, desc = "Wróć do ostatniego wyszukiwania" },
        { "<leader>po", function() require("telescope.builtin").oldfiles() end, desc = "Ostatnio otwierane pliki" },
        { "<leader>pb", function() require("telescope.builtin").buffers() end, desc = "Otwarte pliki (bufory)" },
        { "<leader>pw", function() require("telescope.builtin").grep_string() end, desc = "Szukaj słowa pod kursorem" },
        { "<leader>pd", function() require("telescope.builtin").diagnostics() end, desc = "Błędy i ostrzeżenia" },
        { "<leader>gh", function() file_history(false) end, desc = "Historia pliku (commity z diffem)" },
        { "<leader>gh", function() file_history(true) end, mode = "x", desc = "Historia zaznaczonych linii" },
        -- Najlepsze do nauki: nie pamiętasz skrótu, wpisujesz "harpoon" albo "git"
        { "<leader>pk", function() require("telescope.builtin").keymaps() end, desc = "Szukaj skrótów" },
    },
}
