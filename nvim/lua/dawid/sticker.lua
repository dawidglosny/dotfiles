-- :Sticker zmienia naklejkę w prawym dolnym rogu WezTerma (wezterm/appearance.lua, obrazki w wezterm/stickers).
--   :Sticker          lista do wyboru
--   :Sticker kot    od razu ta naklejka (Tab podpowiada nazwy), :Sticker none wyłącza
-- Neovim nie zmienia tła WezTerma sam: wysyła nazwę pliku jako zmienną użytkownika "sticker" (OSC 1337,
-- jak IS_NVIM ze smart-splits), a WezTerm zapisuje wybór i przeładowuje config.
local dir = vim.fn.expand("~/.config/wezterm/stickers")
local NONE = "none"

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
    if name ~= NONE and not vim.tbl_contains(stickers(), name) then
        vim.notify("Nie ma naklejki " .. name .. " w " .. dir, vim.log.levels.ERROR)
        return
    end
    local file = name == NONE and NONE or name .. ".png"
    -- Znacznik czasu po #, żeby WezTerm dostał zmianę także przy powrocie do tej samej naklejki
    local value = vim.base64.encode(file .. "#" .. vim.uv.hrtime())
    io.stdout:write("\027]1337;SetUserVar=sticker=" .. value .. "\007")
end

vim.api.nvim_create_user_command("Sticker", function(opts)
    if opts.args ~= "" then
        send(opts.args)
        return
    end
    local choices = vim.list_extend({ NONE }, stickers())
    vim.ui.select(choices, {
        prompt = "Naklejka",
        format_item = function(item) return item == NONE and "bez naklejki" or item end,
    }, function(choice)
        if choice then send(choice) end
    end)
end, {
    nargs = "?",
    complete = function() return vim.list_extend({ NONE }, stickers()) end,
    desc = "Zmień naklejkę w WezTermie",
})

-- :sticker małymi literami też działa (własne komendy Vima muszą zaczynać się wielką literą)
vim.cmd([[cnoreabbrev <expr> sticker getcmdtype() ==# ':' && getcmdline() ==# 'sticker' ? 'Sticker' : 'sticker']])
