-- File history (or the history of selected lines): commits on the left, the diff of the selected one on the right.
-- By default Enter overwrites the file with the commit's version (git checkout), so here it opens it beside,
-- in diff mode, like Ctrl+v. Closing the old version takes the file out of diff mode.
local function file_history(range)
    local builtin = require("telescope.builtin")
    local picker = range and builtin.git_bcommits_range or builtin.git_bcommits
    picker({
        prompt_title = range and "History of selected lines" or "File history",
        attach_mappings = function()
            local actions = require("telescope.actions")
            actions.select_default:replace(function(prompt_bufnr)
                actions.select_vertical(prompt_bufnr)
                vim.api.nvim_create_autocmd("WinClosed", {
                    buffer = vim.api.nvim_get_current_buf(),
                    once = true,
                    callback = function() vim.schedule(function() vim.cmd("diffoff!") end) end,
                })
            end)
            return true
        end,
    })
end

return {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd = "Telescope",
    keys = {
        { "<leader>pf", function() require("telescope.builtin").find_files() end, desc = "Files" },
        { "<C-p>", function() require("telescope.builtin").git_files() end, desc = "Git files" },
        -- .env* files (also hidden and gitignored ones, which space p f does not show), without node_modules
        {
            "<leader>pe",
            function()
                require("telescope.builtin").find_files({
                    prompt_title = ".env files",
                    find_command = { "rg", "--files", "--hidden", "--no-ignore", "--sort", "path",
                        "--glob", ".env*", "--glob", "!node_modules", "--glob", "!.git" },
                })
            end,
            desc = ".env files",
        },
        {
            "<leader>ps",
            function() require("telescope.builtin").grep_string({ search = vim.fn.input("Grep > ") }) end,
            desc = "Grep",
        },
        { "<leader>pg", function() require("telescope.builtin").live_grep() end, desc = "Live grep (ripgrep)" },
        { "<leader>vh", function() require("telescope.builtin").help_tags() end, desc = "Help" },
        { "<leader>pr", function() require("telescope.builtin").resume() end, desc = "Resume last search" },
        { "<leader>po", function() require("telescope.builtin").oldfiles() end, desc = "Recent files" },
        { "<leader>pb", function() require("telescope.builtin").buffers() end, desc = "Open files (buffers)" },
        { "<leader>pw", function() require("telescope.builtin").grep_string() end, desc = "Search word under cursor" },
        { "<leader>pd", function() require("telescope.builtin").diagnostics() end, desc = "Diagnostics" },
        { "<leader>gh", function() file_history(false) end, desc = "File history (commits with diff)" },
        { "<leader>gh", function() file_history(true) end, mode = "x", desc = "History of selected lines" },
        -- Best for learning: forgot a keymap? type "harpoon" or "git"
        { "<leader>pk", function() require("telescope.builtin").keymaps() end, desc = "Search keymaps" },
    },
}
