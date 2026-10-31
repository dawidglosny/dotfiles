-- Options from the 2023 config, unchanged except for an undodir path that also works on Windows
local home = os.getenv("HOME") or os.getenv("USERPROFILE")

vim.opt.guicursor = ""

vim.opt.nu = true
vim.opt.relativenumber = true

vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true

vim.opt.smartindent = true

vim.opt.wrap = false

vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.undodir = home .. "/.vim/undodir" -- keeps the existing undo history
vim.opt.undofile = true

vim.opt.hlsearch = false
vim.opt.incsearch = true

vim.opt.termguicolors = true

vim.opt.scrolloff = 8
vim.opt.signcolumn = "yes"
vim.opt.isfname:append("@-@")

vim.opt.updatetime = 50

vim.opt.colorcolumn = "80"

-- New: a file changed by Claude Code is reloaded when you come back to its buffer
vim.opt.autoread = true
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, { command = "checktime" })

-- New (from kickstart.nvim): yanked text flashes briefly, so you can see what was copied
vim.api.nvim_create_autocmd("TextYankPost", {
    callback = function() vim.hl.on_yank() end,
})

-- New: Neovim splits are equalized when the WezTerm window (or pane) is resized.
-- Otherwise one split absorbs the whole size change and the proportions drift.
vim.api.nvim_create_autocmd("VimResized", {
    callback = function()
        local tab = vim.fn.tabpagenr()
        vim.cmd("tabdo wincmd =")
        vim.cmd("tabnext " .. tab)
    end,
})

-- New: an empty line above the text of every window (winbar = " "), so the code does not stick to the open
-- files bar. Not for floating windows (Telescope, completion): a new window copies the options of the
-- current one, so floating ones have to be cleared.
-- Checks every window in the tab, because a floating window often opens without being entered.
local function pad_windows()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local winbar = vim.api.nvim_win_get_config(win).relative == "" and " " or ""
        if vim.wo[win].winbar ~= winbar then vim.wo[win].winbar = winbar end
    end
end
vim.api.nvim_create_autocmd({ "VimEnter", "WinNew", "WinEnter", "BufWinEnter" }, {
    callback = function() vim.schedule(pad_windows) end,
})
-- The gap uses the background color, not the bar's
local function plain_winbar()
    vim.api.nvim_set_hl(0, "WinBar", { link = "Normal" })
    vim.api.nvim_set_hl(0, "WinBarNC", { link = "Normal" })
end
plain_winbar()
vim.api.nvim_create_autocmd("ColorScheme", { callback = plain_winbar })
