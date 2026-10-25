-- Dodatki podpatrzone w kickstart.nvim
return {
    {
        -- Zmiany z gita przy numerach linii (jak w VS Code), skoki między nimi, podgląd i cofanie
        "lewis6991/gitsigns.nvim",
        event = "BufReadPre",
        opts = {
            on_attach = function(buf)
                local gs = require("gitsigns")
                local function map(lhs, rhs, desc)
                    vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc })
                end
                map("]h", function() gs.nav_hunk("next") end, "Następna zmiana (git)")
                map("[h", function() gs.nav_hunk("prev") end, "Poprzednia zmiana (git)")
                map("<leader>gp", gs.preview_hunk, "Podgląd zmiany")
                map("<leader>gr", gs.reset_hunk, "Cofnij zmianę")
                map("<leader>ga", gs.stage_hunk, "Dodaj zmianę do commita (stage / unstage)")
                map("<leader>gb", gs.blame_line, "Kto i kiedy zmienił tę linię")
                -- Cofnięcie zmienia tylko bufor: nic nie jest zapisane, dopóki nie zrobisz :w, a u cofa
                map("<leader>gR", gs.reset_buffer, "Cofnij wszystkie zmiany w pliku")
                map("<leader>gq", function() gs.setqflist("all") end, "Wszystkie zmiany w repo (quickfix)")
            end,
        },
    },
    {
        -- Postęp pracy LSP w rogu, np. "rust-analyzer: indexing 45%"
        -- Do tego wszystkie powiadomienia (vim.notify: hardtime, lazy, conform...) jako okienko w prawym
        -- górnym rogu zamiast znikającej linii na dole. :Fidget history pokazuje wcześniejsze.
        "j-hui/fidget.nvim",
        event = "VeryLazy",
        opts = {
            notification = {
                override_vim_notify = true,
                window = {
                    align = "top",
                    y_padding = 1, -- pod paskiem kart
                    border = "rounded",
                    winblend = 0, -- pełne tło, żeby było widać na przezroczystym motywie
                },
            },
        },
    },
    {
        -- Nawiasy, cudzysłowy i tagi wokół tekstu. Prefiks gs zamiast domyślnego s,
        -- żeby nie zabierać natywnego s (zamień znak); gs domyślnie to nieprzydatne :sleep.
        --   gsaiw"   otocz słowo cudzysłowem      gsd"   usuń cudzysłowy wokół
        --   gsr"'    zamień " na '                gsa w zaznaczeniu: otocz zaznaczenie
        "nvim-mini/mini.surround",
        keys = {
            { "gs", desc = "+otaczanie", mode = { "n", "x" } },
        },
        opts = {
            mappings = {
                add = "gsa",
                delete = "gsd",
                replace = "gsr",
                find = "gsf",
                find_left = "gsF",
                highlight = "gsh",
                update_n_lines = "",
                suffix_last = "",
                suffix_next = "",
            },
        },
    },
}
