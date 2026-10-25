-- Paleta motywu "lasbones": zenbones dark stark, tylko tekst w odcieniu leśnej zieleni zamiast chłodnej szarości.
-- Tło, akcenty (rose, leaf, wood, water, blossom, sky) i wszystkie zasady motywu zostają z zenbones.
-- Wszystkie odcienie tekstu (słowa kluczowe, funkcje, zmienne, napisy) liczą się z `fg`, więc zieleń zmienia się tu:
--   hsluv(barwa, nasycenie, jasność): 130 = zieleń, 24 = umiarkowanie zielony (16 ledwo, 32 mocno), 76 jak w zenbones
-- WezTerm ma te same kolory w wezterm/appearance.lua.
local hsluv = require("lush").hsluv
local zen = require("zenbones.palette").dark

return require("zenbones.util").palette_extend({
    bg = zen.bg_stark,
    fg = hsluv(130, 24, 76),
    rose = zen.rose,
    leaf = zen.leaf,
    wood = zen.wood,
    water = zen.water,
    blossom = zen.blossom,
    sky = zen.sky,
}, "dark")
