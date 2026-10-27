-- Twoje ustawienia z 2023, bez zmian poza ścieżką undodir działającą też na Windowsie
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
vim.opt.undodir = home .. "/.vim/undodir" -- zachowuje twoją dotychczasową historię
vim.opt.undofile = true

vim.opt.hlsearch = false
vim.opt.incsearch = true

vim.opt.termguicolors = true

vim.opt.scrolloff = 8
vim.opt.signcolumn = "yes"
vim.opt.isfname:append("@-@")

vim.opt.updatetime = 50

vim.opt.colorcolumn = "80"

-- Nowe: plik zmieniony przez Claude Code wczytuje się sam po powrocie do bufora
vim.opt.autoread = true
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, { command = "checktime" })

-- Nowe (z kickstart.nvim): skopiowany tekst krótko błyska, widać, co trafiło do schowka
vim.api.nvim_create_autocmd("TextYankPost", {
    callback = function() vim.hl.on_yank() end,
})

-- Nowe: po zmianie rozmiaru okna WezTerma (albo panelu) okna Neovima wyrównują się.
-- Bez tego całą różnicę szerokości dostaje jedno okno i proporcje się rozjeżdżają.
vim.api.nvim_create_autocmd("VimResized", {
    callback = function()
        local tab = vim.fn.tabpagenr()
        vim.cmd("tabdo wincmd =")
        vim.cmd("tabnext " .. tab)
    end,
})

-- Nowe: pusta linia nad tekstem każdego okna (winbar = " "), żeby kod nie kleił się do paska
-- otwartych plików. Bez okien pływających (Telescope, podpowiedzi): nowe okno kopiuje opcje
-- z bieżącego, więc pływające trzeba wyczyścić.
-- Sprawdza wszystkie okna karty, bo okno pływające często otwiera się bez wejścia do niego.
local function pad_windows()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local winbar = vim.api.nvim_win_get_config(win).relative == "" and " " or ""
        if vim.wo[win].winbar ~= winbar then vim.wo[win].winbar = winbar end
    end
end
vim.api.nvim_create_autocmd({ "VimEnter", "WinNew", "WinEnter", "BufWinEnter" }, {
    callback = function() vim.schedule(pad_windows) end,
})
-- Odstęp w kolorze tła, a nie paska
local function plain_winbar()
    vim.api.nvim_set_hl(0, "WinBar", { link = "Normal" })
    vim.api.nvim_set_hl(0, "WinBarNC", { link = "Normal" })
end
plain_winbar()
vim.api.nvim_create_autocmd("ColorScheme", { callback = plain_winbar })
