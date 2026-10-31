-- LSP on the built-in Neovim 0.11+ API (replaces lsp-zero)
-- Mason installs the servers (plugins/lsp.lua); this file only has settings and keymaps.

vim.lsp.config("lua_ls", {
    settings = {
        Lua = {
            diagnostics = { globals = { "vim" } },
        },
    },
})

-- Clippy instead of cargo check: warnings with idiomatic Rust suggestions right in the code
vim.lsp.config("rust_analyzer", {
    settings = {
        ["rust-analyzer"] = {
            check = { command = "clippy" },
        },
    },
})

-- Files with a "$schema" field (e.g. tauri.conf.json) use their own schema, the rest get one from SchemaStore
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
    -- ]d / [d immediately show a float with the full diagnostic message (idea from TJ DeVries' config)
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

-- The old keymaps from lsp.on_attach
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
        -- [d / ]d (previous / next diagnostic) are built into Neovim 0.11+
    end,
})
