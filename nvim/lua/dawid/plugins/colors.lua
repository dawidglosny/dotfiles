-- "lasbones": zenbones dark stark z tekstem w odcieniu leśnej zieleni (nvim/colors/lasbones.lua,
-- paleta w lua/dawid/lasbones.lua). WezTerm ma te same kolory w wezterm/appearance.lua.
-- Powrót do zwykłego zenbones: colorscheme "zenbones" z vim.g.zenbones = { darkness = "stark" }
-- i paletą require("zenbones.palette").dark w apply_accents.
--
-- Zenbones różnicuje kod odcieniami szarości i grubością, ale różnice są małe: słowa kluczowe i funkcje
-- mają ten sam odcień co tekst (kluczowe tylko pogrubione), a funkcje niewiele różnią się od zmiennych.
-- Tu zostają zasady zenbones, tylko jasności są rozsunięte (lush, jak w specs/dark.lua zenbones):
--   słowa kluczowe  fg          bold  →  fg.li(30) bold
--   funkcje         fg                →  fg.li(15)
--   typy            bg.li(58) (ciepła szarość z tła) → bg.li(66)
-- Zmienne (fg.da(14)), napisy i stałe (fg.da(24), kursywa) i komentarze zostają domyślne.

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
    local palette = require("dawid.lasbones")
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
        -- Przezroczyste tło (jak u Primeagena): pod kodem widać tło WezTerma, czyli to samo
        vim.g.lasbones = { transparent_background = true }
        vim.api.nvim_create_autocmd("ColorScheme", { pattern = "lasbones", callback = apply_accents })
        vim.cmd.colorscheme("lasbones")
    end,
}
