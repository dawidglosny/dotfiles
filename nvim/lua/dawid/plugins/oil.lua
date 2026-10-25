-- oil.nvim zamiast netrw (jak u TJ DeVriesa): katalog to zwykły bufor tekstowy.
-- Zmiana nazwy = edycja linii, dd = usunięcie, o = nowy plik (z / na końcu katalog),
-- dd + p w innym katalogu = przeniesienie. :w pokazuje listę zmian do potwierdzenia, u cofa.
-- Otwiera się po `nvim .`, `spacja p v` i `-` z dowolnego pliku. neo-tree (Ctrl+n) zostaje jako drzewo z boku.
return {
    "stevearc/oil.nvim",
    lazy = false, -- musi przejąć katalogi już przy `nvim .`; autor odradza leniwe ładowanie
    dependencies = { "nvim-tree/nvim-web-devicons" },
    keys = {
        { "-", "<cmd>Oil<cr>", desc = "Katalog bieżącego pliku (oil)" },
        { "<leader>pv", "<cmd>Oil<cr>", desc = "Katalog bieżącego pliku (oil)" },
    },
    opts = {
        default_file_explorer = true,
        view_options = { show_hidden = true }, -- jak neo-tree i dawniej netrw
        keymaps = {
            -- Ctrl+h/l to nawigacja z WezTermem, Ctrl+p to szukanie plików
            ["<C-h>"] = false,
            ["<C-l>"] = false,
            ["<C-p>"] = false,
            ["gp"] = "actions.preview",
            ["gr"] = "actions.refresh",
        },
    },
}
