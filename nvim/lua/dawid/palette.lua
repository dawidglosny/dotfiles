-- Palette of the "custom" theme: zenbones dark stark, only the text is aluminium-foil silver
-- instead of the cool zenbones gray.
-- Background, accents (rose, leaf, wood, water, blossom, sky) and all the theme rules come from zenbones.
-- Every text shade (keywords, functions, variables, strings) is derived from `fg`, so this is where the color changes:
--   hsluv(hue, saturation, lightness): 237, 13, 77 = aluminium foil #B8C0C8 (slightly blue silver;
--   zenbones uses 228, 10, 76). Earlier: 130, 24, 76 green; 201, 40, 68 teal.
-- WezTerm has the same colors in wezterm/appearance.lua.
local hsluv = require("lush").hsluv
local zen = require("zenbones.palette").dark

return require("zenbones.util").palette_extend({
    bg = zen.bg_stark,
    fg = hsluv(237, 13, 77),
    rose = zen.rose,
    leaf = zen.leaf,
    wood = zen.wood,
    water = zen.water,
    blossom = zen.blossom,
    sky = zen.sky,
}, "dark")
