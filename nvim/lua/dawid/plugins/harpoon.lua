-- Harpoon 2, keymaps like ThePrimeagen's in 2026:
--   <leader>a append the file, <leader>A prepend it, <C-e> menu, Alt+1..4 jump to a file.
-- Alt is the left Option key on a Mac (set up that way in the WezTerm config).
return {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
        local harpoon = require("harpoon")
        harpoon:setup()

        vim.keymap.set("n", "<leader>a", function() harpoon:list():add() end, { desc = "Harpoon: add file" })
        vim.keymap.set("n", "<leader>A", function() harpoon:list():prepend() end,
            { desc = "Harpoon: prepend file" })
        vim.keymap.set("n", "<C-e>", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end,
            { desc = "Harpoon: menu" })

        for i = 1, 4 do
            vim.keymap.set("n", "<M-" .. i .. ">", function() harpoon:list():select(i) end,
                { desc = "Harpoon: file " .. i })
        end
    end,
}
