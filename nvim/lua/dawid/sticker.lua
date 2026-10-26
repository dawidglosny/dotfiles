-- :Sticker zmienia naklejkę w prawym dolnym rogu WezTerma (wezterm/appearance.lua, obrazki w wezterm/stickers).
--   :Sticker          lista do wyboru
--   :Sticker kot      od razu ta naklejka (Tab podpowiada nazwy), :Sticker none wyłącza
--   :Sticker random   losowa, osobna w każdym oknie WezTerma (domyślnie); w bieżącym oknie od razu losuje nową
-- Neovim nie zmienia tła WezTerma sam: wysyła nazwę pliku jako zmienną użytkownika "sticker" (OSC 1337,
-- jak IS_NVIM ze smart-splits), a WezTerm zapisuje wybór i przeładowuje config.
local dir = vim.fn.expand("~/.config/wezterm/stickers")
local NONE = "none"
local RANDOM = "random"

local function stickers()
    local names = {}
    for _, path in ipairs(vim.fn.glob(dir .. "/*.png", false, true)) do
        table.insert(names, vim.fn.fnamemodify(path, ":t:r"))
    end
    table.sort(names)
    return names
end

local function send(name)
    if not vim.env.WEZTERM_PANE then
        vim.notify("Naklejki działają tylko w WezTermie", vim.log.levels.WARN)
        return
    end
    if name ~= NONE and name ~= RANDOM and not vim.tbl_contains(stickers(), name) then
        vim.notify("Nie ma naklejki " .. name .. " w " .. dir, vim.log.levels.ERROR)
        return
    end
    local file = (name == NONE or name == RANDOM) and name or name .. ".png"
    -- Znacznik czasu po #, żeby WezTerm dostał zmianę także przy powrocie do tej samej naklejki
    local value = vim.base64.encode(file .. "#" .. vim.uv.hrtime())
    io.stdout:write("\027]1337;SetUserVar=sticker=" .. value .. "\007")
end

vim.api.nvim_create_user_command("Sticker", function(opts)
    if opts.args ~= "" then
        send(opts.args)
        return
    end
    local choices = vim.list_extend({ RANDOM, NONE }, stickers())
    local labels = { [RANDOM] = "losowa w każdym oknie", [NONE] = "bez naklejki" }
    vim.ui.select(choices, {
        prompt = "Naklejka",
        format_item = function(item) return labels[item] or item end,
    }, function(choice)
        if choice then send(choice) end
    end)
end, {
    nargs = "?",
    complete = function() return vim.list_extend({ RANDOM, NONE }, stickers()) end,
    desc = "Zmień naklejkę w WezTermie",
})

-- :sticker małymi literami też działa (własne komendy Vima muszą zaczynać się wielką literą)
vim.cmd([[cnoreabbrev <expr> sticker getcmdtype() ==# ':' && getcmdline() ==# 'sticker' ? 'Sticker' : 'sticker']])
