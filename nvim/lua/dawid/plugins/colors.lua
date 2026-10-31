-- "custom": zenbones dark stark with aluminium-foil silver text (nvim/colors/custom.lua,
-- palette in lua/dawid/palette.lua). WezTerm has the same colors in wezterm/appearance.lua.
-- Back to plain zenbones: colorscheme "zenbones" with vim.g.zenbones = { darkness = "stark" }
-- and the require("zenbones.palette").dark palette in apply_accents.
--
-- Zenbones tells code apart with shades of gray and font weight, but the differences are small: keywords and
-- functions share the text shade (keywords are only bold), and functions barely differ from variables.
-- The zenbones rules stay, only the lightness levels are spread apart (lush, as in zenbones' specs/dark.lua):
--   keywords   fg          bold  ->  fg.li(30) bold
--   functions  fg                ->  fg.li(15)
--   types      bg.li(58) (warm gray from the background) -> bg.li(66)
-- Variables (fg.da(14)), strings and constants (fg.da(24), italic) and comments keep the defaults.

local accents = {
    {
        shade = function(p) return p.fg.li(30) end,
        style = { bold = true },
        groups = { "Statement", "Keyword", "@keyword", "@keyword.function", "@keyword.return", "@keyword.import",
            "@keyword.conditional", "@keyword.repeat", "@keyword.operator", "@keyword.coroutine",
            "@keyword.modifier", "@tag", "@tag.builtin", "@lsp.type.keyword" },
    },
    {
        shade = function(p) return p.fg.li(15) end,
        style = {},
        groups = { "Function", "@function", "@function.call", "@function.method", "@function.method.call",
            "@function.builtin", "@function.macro", "@constructor", "@lsp.type.function", "@lsp.type.method",
            "@lsp.type.macro" },
    },
    {
        shade = function(p) return p.bg.li(66) end,
        style = {},
        groups = { "Type", "@type", "@type.builtin", "@type.definition", "@lsp.type.type", "@lsp.type.class",
            "@lsp.type.interface", "@lsp.type.struct", "@lsp.type.enum", "@lsp.type.typeParameter" },
    },
}

local function apply_accents()
    local palette = require("dawid.palette")
    for _, accent in ipairs(accents) do
        local hl = vim.tbl_extend("force", { fg = accent.shade(palette).hex }, accent.style)
        for _, group in ipairs(accent.groups) do
            vim.api.nvim_set_hl(0, group, hl)
        end
    end
end

return {
    "zenbones-theme/zenbones.nvim",
    dependencies = { "rktjmp/lush.nvim" },
    lazy = false,
    priority = 1000,
    config = function()
        vim.o.background = "dark"
        -- Transparent background (like ThePrimeagen's): the WezTerm background, the same color, shows under the code
        vim.g.custom = { transparent_background = true }
        vim.api.nvim_create_autocmd("ColorScheme", { pattern = "custom", callback = apply_accents })
        vim.cmd.colorscheme("custom")
    end,
}
