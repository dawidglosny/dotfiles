-- Extras borrowed from kickstart.nvim
return {
    {
        -- Git changes next to the line numbers (like in VS Code), jumping between them, preview and reset
        "lewis6991/gitsigns.nvim",
        event = "BufReadPre",
        opts = {
            on_attach = function(buf)
                local gs = require("gitsigns")
                local function map(lhs, rhs, desc)
                    vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc })
                end
                map("]h", function() gs.nav_hunk("next") end, "Next hunk (git)")
                map("[h", function() gs.nav_hunk("prev") end, "Previous hunk (git)")
                map("<leader>gp", gs.preview_hunk, "Preview hunk")
                map("<leader>gr", gs.reset_hunk, "Reset hunk")
                map("<leader>ga", gs.stage_hunk, "Stage / unstage hunk")
                map("<leader>gb", gs.blame_line, "Blame line")
                -- Reset only changes the buffer: nothing is written until you :w, and u undoes it
                map("<leader>gR", gs.reset_buffer, "Reset all changes in file")
                map("<leader>gq", function() gs.setqflist("all") end, "All changes in repo (quickfix)")
            end,
        },
    },
    {
        -- LSP progress in the corner, e.g. "rust-analyzer: indexing 45%"
        -- Plus all notifications (vim.notify: hardtime, lazy, conform...) as a popup in the top right
        -- corner instead of a line at the bottom that disappears. :Fidget history shows earlier ones.
        "j-hui/fidget.nvim",
        event = "VeryLazy",
        opts = {
            notification = {
                override_vim_notify = true,
                window = {
                    align = "top",
                    y_padding = 1, -- below the tabline
                    border = "rounded",
                    winblend = 0, -- solid background, so it stands out on the transparent theme
                },
            },
        },
    },
    {
        -- Brackets, quotes and tags around text. The gs prefix instead of the default s,
        -- so the native s (substitute character) stays; gs is the rarely useful :sleep by default.
        --   gsaiw"   surround a word with quotes    gsd"   delete surrounding quotes
        --   gsr"'    replace " with '               gsa in visual mode: surround the selection
        "nvim-mini/mini.surround",
        keys = {
            { "gs", desc = "+surround", mode = { "n", "x" } },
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
