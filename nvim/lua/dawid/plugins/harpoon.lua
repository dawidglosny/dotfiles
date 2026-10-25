-- Harpoon 2, skróty jak u Primeagena w 2026:
--   <leader>a dodaj plik na koniec, <leader>A na początek, <C-e> menu, Alt+1..4 skok do pliku.
-- Alt to lewy Option na Macu (tak jest ustawione w configu WezTerma).
return {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
        local harpoon = require("harpoon")
        harpoon:setup()

        vim.keymap.set("n", "<leader>a", function() harpoon:list():add() end, { desc = "Harpoon: dodaj plik" })
        vim.keymap.set("n", "<leader>A", function() harpoon:list():prepend() end,
            { desc = "Harpoon: dodaj na początek" })
        vim.keymap.set("n", "<C-e>", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end,
            { desc = "Harpoon: menu" })

        for i = 1, 4 do
            vim.keymap.set("n", "<M-" .. i .. ">", function() harpoon:list():select(i) end,
                { desc = "Harpoon: plik " .. i })
        end
    end,
}
