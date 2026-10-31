-- Own zenbones flavor, following its docs ("Create your own colorscheme").
-- The palette is in lua/dawid/palette.lua, options in vim.g.custom (like vim.g.zenbones).
local colors_name = "custom"
vim.g.colors_name = colors_name

local lush = require("lush")
local palette = require("dawid.palette")
local generator = require("zenbones.specs")

lush(generator.generate(palette, "dark", generator.get_global_config(colors_name, "dark")))
require("zenbones.term").apply_colors(palette)
