-- LSP na wbudowanym API Neovima 0.11+ (zastępuje lsp-zero)
-- Serwery instaluje Mason (plugins/lsp.lua), tu tylko ustawienia i skróty.

vim.lsp.config("lua_ls", {
    settings = {
        Lua = {
            diagnostics = { globals = { "vim" } },
        },
    },
})

-- Clippy zamiast cargo check: ostrzeżenia z podpowiedziami idiomatycznego Rusta od razu w kodzie
vim.lsp.config("rust_analyzer", {
    settings = {
        ["rust-analyzer"] = {
            check = { command = "clippy" },
        },
    },
})

-- Pliki z polem "$schema" (np. tauri.conf.json) używają własnego schematu, reszta bierze go ze SchemaStore
vim.lsp.config("jsonls", {
    settings = {
        json = {
            schemas = require("schemastore").json.schemas(),
            validate = { enable = true },
        },
    },
})

vim.diagnostic.config({
    virtual_text = true,
    -- ]d / [d od razu pokazują okienko z pełnym komunikatem błędu (pomysł z configu TJ DeVriesa)
    jump = {
        on_jump = function(diagnostic, bufnr)
            if diagnostic then vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false }) end
        end,
    },
    signs = {
        text = {
            [vim.diagnostic.severity.ERROR] = "E",
            [vim.diagnostic.severity.WARN] = "W",
            [vim.diagnostic.severity.HINT] = "H",
            [vim.diagnostic.severity.INFO] = "I",
        },
    },
})

-- Twoje dawne skróty z lsp.on_attach
vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(event)
        local opts = { buffer = event.buf }
        vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
        vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
        vim.keymap.set("n", "<leader>vws", vim.lsp.buf.workspace_symbol, opts)
        vim.keymap.set("n", "<leader>vd", vim.diagnostic.open_float, opts)
        vim.keymap.set("n", "<leader>vca", vim.lsp.buf.code_action, opts)
        vim.keymap.set("n", "<leader>vrr", vim.lsp.buf.references, opts)
        vim.keymap.set("n", "<leader>vrn", vim.lsp.buf.rename, opts)
        vim.keymap.set("i", "<C-h>", vim.lsp.buf.signature_help, opts)
        -- [d / ]d (poprzedni / następny błąd) są wbudowane w Neovima 0.11+
    end,
})
