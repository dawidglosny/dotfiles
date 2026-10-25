-- Paleta motywu "lasbones": zenbones dark stark, tylko tekst w kolorze srebrnej folii aluminiowej
-- zamiast chłodnej szarości zenbones.
-- Tło, akcenty (rose, leaf, wood, water, blossom, sky) i wszystkie zasady motywu zostają z zenbones.
-- Wszystkie odcienie tekstu (słowa kluczowe, funkcje, zmienne, napisy) liczą się z `fg`, więc kolor zmienia się tu:
--   hsluv(barwa, nasycenie, jasność): 237, 13, 77 = folia aluminiowa #B8C0C8 (lekko niebieskie srebro;
--   zenbones ma 228, 10, 76). Wcześniej: 130, 24, 76 zielony; 201, 40, 68 morski.
-- WezTerm ma te same kolory w wezterm/appearance.lua.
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
