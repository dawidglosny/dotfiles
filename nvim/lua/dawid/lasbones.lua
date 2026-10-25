-- Paleta motywu "lasbones": zenbones dark stark, tylko tekst w odcieniu morskim (jak koszula z naklejki w WezTermie) zamiast chłodnej szarości.
-- Tło, akcenty (rose, leaf, wood, water, blossom, sky) i wszystkie zasady motywu zostają z zenbones.
-- Wszystkie odcienie tekstu (słowa kluczowe, funkcje, zmienne, napisy) liczą się z `fg`, więc kolor zmienia się tu:
--   hsluv(barwa, nasycenie, jasność): 201 = barwa koszuli #2DA3AB (0 = róż, 130 = zieleń), 40 = wyraźny, ale stonowany
--   (24 prawie szary, 92 jak koszula), 68 = jasność (zenbones ma 76, ale morski przy 76 wydaje się za jasny;
--   koszula ma 61, za ciemno na tekst)
-- WezTerm ma te same kolory w wezterm/appearance.lua.
local hsluv = require("lush").hsluv
local zen = require("zenbones.palette").dark

return require("zenbones.util").palette_extend({
    bg = zen.bg_stark,
    fg = hsluv(201, 40, 68),
    rose = zen.rose,
    leaf = zen.leaf,
    wood = zen.wood,
    water = zen.water,
    blossom = zen.blossom,
    sky = zen.sky,
}, "dark")
