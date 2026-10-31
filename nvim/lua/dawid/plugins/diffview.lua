-- Review changes like in VS Code: changed files on the left, side-by-side diff next to them.
-- Best before a commit, e.g. to review what Claude changed.
--   space g d   all uncommitted changes (press again to close)
--   space g H   history of the whole repo (file history is space g h in telescope.lua)
-- Inside: Tab / Shift+Tab next / previous file, s (or -) stages the file, q closes, g? help.
-- Note: the plugin has not been developed since 2024, but it works with Neovim 0.12 (tested).
local close = { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } }

return {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    keys = {
        {
            "<leader>gd",
            function()
                if require("diffview.lib").get_current_view() then
                    vim.cmd("DiffviewClose")
                else
                    vim.cmd("DiffviewOpen")
                end
            end,
            desc = "Repo changes (diffview)",
        },
        { "<leader>gH", "<cmd>DiffviewFileHistory<cr>", desc = "Repo history" },
    },
    opts = {
        keymaps = {
            view = { close },
            file_panel = { close },
            file_history_panel = { close },
        },
    },
}
