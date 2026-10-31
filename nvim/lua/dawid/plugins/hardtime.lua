-- Suggests better motions when you take the long way, e.g. "use 5j" after jjjjj or "C instead of d$".
-- Blocks nothing: arrows, the mouse and repeated keys work normally, you only get a message.
-- :Hardtime toggle turns it off for a while. Don't like it? Delete this file.
return {
    "m4xshen/hardtime.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
        restriction_mode = "hint",
        disable_mouse = false,
        -- Arrows are disabled by default; false keeps them (an empty table would not override the defaults)
        disabled_keys = {
            ["<Up>"] = false,
            ["<Down>"] = false,
            ["<Left>"] = false,
            ["<Right>"] = false,
        },
        -- Moving through a list with j/k is normal there; oil, neo-tree, telescope and quickfix are excluded by default
        disabled_filetypes = {
            ministarter = true,
            trouble = true,
            undotree = true,
        },
    },
}
