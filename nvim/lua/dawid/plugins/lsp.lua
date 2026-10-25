-- Mason instaluje serwery językowe, mason-lspconfig włącza je automatycznie.
-- To te same serwery, których używa VS Code, więc podpowiedzi i błędy będą identyczne.
-- blink.cmp to podpowiedzi (zamiast nvim-cmp). Skróty jak u ciebie:
--   <C-n>/<C-p> wybór, <C-y> zatwierdzenie, <C-Space> otwarcie listy, Tab nic nie robi.
return {
    {
        "mason-org/mason-lspconfig.nvim",
        dependencies = {
            { "mason-org/mason.nvim", opts = {} },
            "neovim/nvim-lspconfig",
            "b0o/SchemaStore.nvim", -- schematy JSON (package.json, tsconfig...) dla jsonls
        },
        opts = {
            -- vtsls: ten sam silnik TypeScriptu co w VS Code, szybszy niż ts_ls
            -- jsonls: podpowiedzi w tauri.conf.json (z jego "$schema"), jak rozszerzenie Tauri w VS Code
            -- taplo: Cargo.toml, jak Even Better TOML w VS Code
            ensure_installed = { "vtsls", "rust_analyzer", "lua_ls", "eslint", "tailwindcss", "jsonls", "taplo" },
        },
    },
    {
        -- Formatowanie przy zapisie, jak "Format on Save" w VS Code.
        -- Prettier jest brany z node_modules projektu, więc respektuje jego .prettierrc.
        "stevearc/conform.nvim",
        event = "BufWritePre",
        cmd = "ConformInfo",
        init = function()
            vim.api.nvim_create_user_command("FormatToggle", function()
                vim.g.disable_autoformat = not vim.g.disable_autoformat
                print("Formatowanie przy zapisie: " .. (vim.g.disable_autoformat and "wyłączone" or "włączone"))
            end, {})
        end,
        keys = {
            { "<leader>f", function() require("conform").format({ async = true }) end, desc = "Formatuj plik" },
        },
        opts = {
            formatters_by_ft = {
                javascript = { "prettierd", "prettier", stop_after_first = true },
                typescript = { "prettierd", "prettier", stop_after_first = true },
                javascriptreact = { "prettierd", "prettier", stop_after_first = true },
                typescriptreact = { "prettierd", "prettier", stop_after_first = true },
                json = { "prettierd", "prettier", stop_after_first = true },
                css = { "prettierd", "prettier", stop_after_first = true },
                scss = { "prettierd", "prettier", stop_after_first = true },
                html = { "prettierd", "prettier", stop_after_first = true },
                markdown = { "prettierd", "prettier", stop_after_first = true },
                lua = { "stylua" },
                rust = { "rustfmt" },
            },
            default_format_opts = { lsp_format = "fallback" },
            -- :FormatToggle wyłącza / włącza formatowanie przy zapisie
            format_on_save = function()
                if vim.g.disable_autoformat then return end
                return { timeout_ms = 1000 }
            end,
        },
    },
    {
        "saghen/blink.cmp",
        version = "1.*",
        dependencies = { "rafamadriz/friendly-snippets" },
        event = "InsertEnter",
        opts = {
            keymap = { preset = "default" },
            completion = { documentation = { auto_show = true } },
            sources = { default = { "lsp", "path", "snippets", "buffer" } },
            fuzzy = { implementation = "prefer_rust_with_warning" },
        },
    },
}
