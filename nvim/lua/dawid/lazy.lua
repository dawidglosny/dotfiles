-- lazy.nvim instead of Packer (Packer is no longer maintained)
-- Every file in lua/dawid/plugins/ is one plugin, the equivalent of the old after/plugin/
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
