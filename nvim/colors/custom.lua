-- Własny wariant zenbones według jego dokumentacji ("Create your own colorscheme").
-- Paleta jest w lua/dawid/palette.lua, ustawienia w vim.g.custom (jak vim.g.zenbones).
local colors_name = "custom"
vim.g.colors_name = colors_name

local lush = require("lush")
local palette = require("dawid.palette")
local generator = require("zenbones.specs")

lush(generator.generate(palette, "dark", generator.get_global_config(colors_name, "dark")))
require("zenbones.term").apply_colors(palette)
