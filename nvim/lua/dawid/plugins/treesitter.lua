return {
    {
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        lazy = false,
        build = ":TSUpdate",
        -- The list is in opts so :Doctor can check that all parsers are installed
        opts = {
            parsers = {
                "javascript", "typescript", "tsx", "rust", "lua", "vim", "vimdoc", "query",
                "json", "html", "css", "markdown",
            },
        },
        config = function(_, opts)
            require("nvim-treesitter").install(opts.parsers)

            vim.api.nvim_create_autocmd("FileType", {
                callback = function(args)
                    if pcall(vim.treesitter.start, args.buf) then
                        vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                    end
                end,
            })
        end,
    },
    { "nvim-treesitter/nvim-treesitter-context", event = "BufReadPost", opts = {} },
    {
        -- Syntax-aware text objects: daf deletes a function, vif selects its body,
        -- cic changes the body of a class, via selects an argument, etc.
        "nvim-treesitter/nvim-treesitter-textobjects",
        branch = "main",
        lazy = false,
        config = function()
            require("nvim-treesitter-textobjects").setup({
                select = { lookahead = true },
            })

            local select = require("nvim-treesitter-textobjects.select")
            local objects = {
                af = "@function.outer",
                ["if"] = "@function.inner",
                ac = "@class.outer",
                ic = "@class.inner",
                aa = "@parameter.outer",
                ia = "@parameter.inner",
            }
            for key, query in pairs(objects) do
                vim.keymap.set({ "x", "o" }, key, function()
                    select.select_textobject(query, "textobjects")
                end, { desc = query })
            end
        end,
    },
}
