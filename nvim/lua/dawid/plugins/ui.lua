-- Typecraft-style extras: file tree, statusline, keymap hints.
-- Icons use Nerd Font Symbols, which WezTerm has built in.

-- A color from a theme highlight group as "#rrggbb"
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
                    -- The tree always starts at the project directory (like the VS Code Explorer), with the current file revealed.
                    -- In oil the "file" is an oil:///... address that neo-tree does not understand (it asks to change cwd),
                    -- so there the tree opens without revealing anything.
                    local reveal = vim.bo.filetype == "oil" and "" or " reveal"
                    vim.cmd("Neotree toggle" .. reveal .. " left dir=" .. vim.fn.fnameescape(vim.fn.getcwd()))
                end,
                desc = "File tree",
            },
            { "<leader>e", "<cmd>Neotree focus<cr>", desc = "Focus file tree" },
            { "<leader>bf", "<cmd>Neotree buffers reveal float<cr>", desc = "Open buffers" },            { "<leader>gt", "<cmd>Neotree git_status float<cr>", desc = "Changed files (git)" },
        },
        opts = {
            close_if_last_window = true,
            filesystem = {
                follow_current_file = { enabled = true },
                use_libuv_file_watcher = true, -- refreshes the tree when Claude adds a file
                hijack_netrw_behavior = "disabled", -- directories (nvim ., -, <leader>pv) are opened by oil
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
                    -- LSP servers attached to the file; empty = no completions (e.g. rust-analyzer without cargo in PATH)
                    function()
                        local names = {}
                        for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
                            table.insert(names, client.name)
                        end
                        return #names > 0 and "\u{f013} " .. table.concat(names, ", ") or ""
                    end,
                    -- Icon when Claude Code is connected to Neovim (it sees the file and the selection)
                    function()
                        local ok, claude = pcall(require, "claudecode")
                        return ok and claude.is_claude_connected() and "\u{f06a9} Claude" or ""
                    end,
                },
                lualine_z = { "location" },
            },
            -- Open files bar at the top, like tabs in VS Code.
            -- ]b / [b next / previous, Ctrl+6 previous and back, space b d closes
            tabline = {
                lualine_a = {
                    {
                        "buffers",
                        padding = { left = 2, right = 2 }, -- wider tabs; taller ones are impossible, the terminal has fixed rows
                        symbols = { modified = " ●", alternate_file = "", directory = "" },
                        filetype_names = { oil = "oil", ministarter = "start", TelescopePrompt = "Telescope" },
                        -- The theme gives active and inactive tabs the same color, so colors come from theme groups:
                        -- the displayed file like keywords on the selection background, the rest dimmed like comments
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
                { "<leader>p", group = "files / search" },
                { "<leader>v", group = "LSP" },
                { "<leader>c", group = "Claude" },
                { "<leader>g", group = "git" },
                { "<leader>m", group = "konflikt (merge)" },
                { "<leader>x", group = "Trouble" },
                { "<leader>q", group = "quickfix" },
                { "<leader>r", group = "refactor", mode = "x" },
                { "<leader>b", group = "buffers" },
                { "<leader>t", group = "toggles" },
                { "gs", group = "surround", mode = { "n", "x" } },
            },
        },
    },
}
