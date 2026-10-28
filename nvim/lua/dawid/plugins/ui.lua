-- Dodatki w stylu Typecrafta: drzewo plików, pasek statusu, podpowiedzi skrótów.
-- Ikony korzystają z Nerd Font Symbols, które WezTerm ma wbudowane.

-- Kolor z grupy podświetleń motywu jako "#rrggbb"
local function hl_color(group, attr)
    local value = vim.api.nvim_get_hl(0, { name = group, link = false })[attr]
    return value and string.format("#%06x", value)
end

return {
    {
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        dependencies = {
            "nvim-lua/plenary.nvim",
            "MunifTanjim/nui.nvim",
            "nvim-tree/nvim-web-devicons",
        },
        cmd = "Neotree",
        keys = {
            {
                "<C-n>",
                function()
                    -- Drzewo zawsze z katalogu projektu (jak Explorer w VS Code), z podświetlonym bieżącym plikiem.
                    -- W oil "plik" to adres oil:///..., którego neo-tree nie rozumie i pyta o zmianę cwd,
                    -- więc tam otwieramy drzewo bez podświetlania.
                    local reveal = vim.bo.filetype == "oil" and "" or " reveal"
                    vim.cmd("Neotree toggle" .. reveal .. " left dir=" .. vim.fn.fnameescape(vim.fn.getcwd()))
                end,
                desc = "Drzewo plików",
            },
            { "<leader>e", "<cmd>Neotree focus<cr>", desc = "Przejdź do drzewa plików" },
            { "<leader>bf", "<cmd>Neotree buffers reveal float<cr>", desc = "Otwarte bufory" },            { "<leader>gt", "<cmd>Neotree git_status float<cr>", desc = "Zmienione pliki (git)" },
        },
        opts = {
            close_if_last_window = true,
            filesystem = {
                follow_current_file = { enabled = true },
                use_libuv_file_watcher = true, -- odświeża drzewo, gdy Claude doda plik
                hijack_netrw_behavior = "disabled", -- katalogi (nvim ., -, <leader>pv) otwiera oil
                filtered_items = { hide_dotfiles = false, hide_gitignored = true },
            },
            window = { width = 32 },
        },
    },
    {
        "nvim-lualine/lualine.nvim",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        event = "VeryLazy",
        opts = {
            options = {
                theme = "auto",
                globalstatus = true,
                component_separators = "|",
                section_separators = "",
            },
            sections = {
                lualine_a = { "mode" },
                lualine_b = { "branch", "diff", "diagnostics" },
                lualine_c = { { "filename", path = 1 } },
                lualine_x = { "filetype" },
                lualine_y = {
                    -- Serwery LSP podłączone do pliku; puste = brak podpowiedzi (np. rust-analyzer bez cargo w PATH)
                    function()
                        local names = {}
                        for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
                            table.insert(names, client.name)
                        end
                        return #names > 0 and "\u{f013} " .. table.concat(names, ", ") or ""
                    end,
                    -- Ikona, gdy Claude Code jest połączony z Neovimem (widzi plik i zaznaczenie)
                    function()
                        local ok, claude = pcall(require, "claudecode")
                        return ok and claude.is_claude_connected() and "\u{f06a9} Claude" or ""
                    end,
                },
                lualine_z = { "location" },
            },
            -- Pasek otwartych plików na górze, jak karty w VS Code.
            -- ]b / [b następny / poprzedni, Ctrl+6 poprzedni i z powrotem, spacja b d zamyka
            tabline = {
                lualine_a = {
                    {
                        "buffers",
                        padding = { left = 2, right = 2 }, -- szersze karty; wyższych nie da się zrobić, terminal ma stałe wiersze
                        symbols = { modified = " ●", alternate_file = "", directory = "" },
                        filetype_names = { oil = "oil", ministarter = "start", TelescopePrompt = "Telescope" },
                        -- Motyw daje aktywnej i nieaktywnym kartom ten sam kolor, więc kolory z grup motywu:
                        -- wyświetlany plik jak słowa kluczowe na tle zaznaczenia, reszta przygaszona jak komentarze
                        buffers_color = {
                            active = function()
                                return { fg = hl_color("Keyword", "fg"), bg = hl_color("Visual", "bg"), gui = "bold" }
                            end,
                            inactive = function()
                                return { fg = hl_color("Comment", "fg"), bg = hl_color("StatusLine", "bg") }
                            end,
                        },
                    },
                },
            },
        },
    },
    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        opts = {
            preset = "modern",
            spec = {
                { "<leader>p", group = "pliki / szukanie" },
                { "<leader>v", group = "LSP" },
                { "<leader>c", group = "Claude" },
                { "<leader>g", group = "git" },
                { "<leader>m", group = "konflikt (merge)" },
                { "<leader>x", group = "Trouble" },
                { "<leader>q", group = "quickfix" },
                { "<leader>r", group = "refactor", mode = "x" },
                { "<leader>b", group = "bufory" },
                { "<leader>t", group = "przełączniki" },
                { "gs", group = "otaczanie (surround)", mode = { "n", "x" } },
            },
        },
    },
}
