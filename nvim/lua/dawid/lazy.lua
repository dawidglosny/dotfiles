-- lazy.nvim zamiast Packera (Packer nie jest już rozwijany)
-- Każdy plik w lua/dawid/plugins/ to jedna wtyczka, odpowiednik dawnego after/plugin/
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
    vim.fn.system({
        "git", "clone", "--filter=blob:none", "--branch=stable",
        "https://github.com/folke/lazy.nvim.git", lazypath,
    })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup("dawid.plugins", {
    change_detection = { notify = false },
    rocks = { enabled = false },
})
