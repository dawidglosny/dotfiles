-- Mason installs the language servers, mason-lspconfig enables them automatically.
-- They are the same servers VS Code uses, so completions and diagnostics are identical.
-- blink.cmp is the completion engine (instead of nvim-cmp). Same keys as before:
--   <C-n>/<C-p> select, <C-y> accept, <C-Space> open the menu, Tab does nothing.
return {
    {
        "mason-org/mason-lspconfig.nvim",
        dependencies = {
            { "mason-org/mason.nvim", opts = {} },
            "neovim/nvim-lspconfig",
            "b0o/SchemaStore.nvim", -- JSON schemas (package.json, tsconfig...) for jsonls
        },
        opts = {
            -- vtsls: the same TypeScript engine as in VS Code, faster than ts_ls
            -- jsonls: completions in tauri.conf.json (from its "$schema"), like the Tauri extension in VS Code
            -- taplo: Cargo.toml, like Even Better TOML in VS Code
            ensure_installed = { "vtsls", "rust_analyzer", "lua_ls", "eslint", "tailwindcss", "jsonls", "taplo" },
        },
    },
    {
        -- Format on save, like "Format on Save" in VS Code.
        -- Prettier comes from the project's node_modules, so it respects its .prettierrc.
        "stevearc/conform.nvim",
        event = "BufWritePre",
        cmd = "ConformInfo",
        init = function()
            vim.api.nvim_create_user_command("FormatToggle", function()
                vim.g.disable_autoformat = not vim.g.disable_autoformat
                print("Format on save: " .. (vim.g.disable_autoformat and "off" or "on"))
            end, {})
        end,
        keys = {
            { "<leader>f", function() require("conform").format({ async = true }) end, desc = "Format file" },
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
            -- :FormatToggle turns format on save off / on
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
