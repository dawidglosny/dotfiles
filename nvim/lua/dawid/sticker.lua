-- :Sticker changes the sticker in WezTerm (wezterm/appearance.lua, images in wezterm/stickers).
--   :Sticker          pick from a list
--   :Sticker cat      that sticker right away (Tab completes names), :Sticker none turns it off
--   :Sticker random   random, separate in every WezTerm window (default); picks a new one in the current window right away
--   :Sticker wallpaper   the current sticker big, slightly right of the center, :Sticker corner back to the bottom right corner
-- Neovim cannot change the WezTerm background itself: it sends the file name as the user variable "sticker"
-- (OSC 1337, like IS_NVIM from smart-splits), and WezTerm saves the choice and reloads its config.
local dir = vim.fn.expand("~/.config/wezterm/stickers")
local NONE = "none"
local RANDOM = "random"
-- Words that WezTerm understands besides image names
local LABELS = {
    [RANDOM] = "random in every window",
    [NONE] = "no sticker",
    wallpaper = "place: wallpaper (big)",
    corner = "place: bottom right corner",
}
local WORDS = { RANDOM, NONE, "wallpaper", "corner" }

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
        vim.notify("Stickers only work in WezTerm", vim.log.levels.WARN)
        return
    end
    if not LABELS[name] and not vim.tbl_contains(stickers(), name) then
        vim.notify("No sticker " .. name .. " in " .. dir, vim.log.levels.ERROR)
        return
    end
    local file = LABELS[name] and name or name .. ".png"
    -- Timestamp after #, so WezTerm sees a change even when switching back to the same sticker
    local value = vim.base64.encode(file .. "#" .. vim.uv.hrtime())
    io.stdout:write("\027]1337;SetUserVar=sticker=" .. value .. "\007")
end

vim.api.nvim_create_user_command("Sticker", function(opts)
    if opts.args ~= "" then
        send(opts.args)
        return
    end
    local choices = vim.list_extend(vim.deepcopy(WORDS), stickers())
    vim.ui.select(choices, {
        prompt = "Sticker",
        format_item = function(item) return LABELS[item] or item end,
    }, function(choice)
        if choice then send(choice) end
    end)
end, {
    nargs = "?",
    complete = function() return vim.list_extend(vim.deepcopy(WORDS), stickers()) end,
    desc = "Change the WezTerm sticker",
})

-- Lowercase :sticker works too (user commands in Vim must start with an uppercase letter)
vim.cmd([[cnoreabbrev <expr> sticker getcmdtype() ==# ':' && getcmdline() ==# 'sticker' ? 'Sticker' : 'sticker']])
