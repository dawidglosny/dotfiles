-- Podpowiada lepsze ruchy, gdy robisz coś dłuższą drogą, np. "użyj 5j" po jjjjj albo "C zamiast d$".
-- Niczego nie blokuje: strzałki, mysz i powtarzane klawisze działają normalnie, przychodzi tylko komunikat.
-- :Hardtime toggle wyłącza na chwilę. Nie pasuje? Usuń ten plik.
return {
    "m4xshen/hardtime.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
        restriction_mode = "hint",
        disable_mouse = false,
        -- Domyślnie strzałki są wyłączone; false je zostawia (pusta tabela nie nadpisałaby domyślnych)
        disabled_keys = {
            ["<Up>"] = false,
            ["<Down>"] = false,
            ["<Left>"] = false,
            ["<Right>"] = false,
        },
        -- Tam przechodzenie po liście j/k jest normalne; oil, neo-tree, telescope, quickfix są wyłączone domyślnie
        disabled_filetypes = {
            ministarter = true,
            trouble = true,
            undotree = true,
        },
    },
}
