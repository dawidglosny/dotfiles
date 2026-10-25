return {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd = "Telescope",
    keys = {
        { "<leader>pf", function() require("telescope.builtin").find_files() end, desc = "Pliki" },
        { "<C-p>", function() require("telescope.builtin").git_files() end, desc = "Pliki w gicie" },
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
        -- Najlepsze do nauki: nie pamiętasz skrótu, wpisujesz "harpoon" albo "git"
        { "<leader>pk", function() require("telescope.builtin").keymaps() end, desc = "Szukaj skrótów" },
    },
}
