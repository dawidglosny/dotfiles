-- Ekran startowy po samym `nvim` (bez pliku). Po `nvim .` od razu otwiera się lista plików.
-- Wpisywanie liter zawęża listę, Enter otwiera zaznaczoną pozycję, strzałki / Ctrl+n / Ctrl+p wybierają.
return {
    "nvim-mini/mini.starter",
    lazy = false, -- musi być gotowy przed VimEnter, inaczej się nie otworzy
    config = function()
        local starter = require("mini.starter")

        local function ago(seconds)
            if seconds < 120 then return "przed chwilą" end
            if seconds < 3600 then return math.floor(seconds / 60) .. " min temu" end
            if seconds < 86400 then return math.floor(seconds / 3600) .. " h temu" end
            local days = math.floor(seconds / 86400)
            return days == 1 and "wczoraj" or days .. " dni temu"
        end

        local function run(cmd)
            local ok, result = pcall(function()
                return vim.system(cmd, { text = true, cwd = vim.fn.getcwd() }):wait(500)
            end)
            if not ok or result.code ~= 0 then return nil end
            return result.stdout
        end

        -- Gałąź, zmienione pliki, commity do wysłania i dzisiejsze
        local function git_line()
            local status = run({ "git", "status", "--porcelain=v2", "--branch" })
            if not status then return nil end
            local branch, ahead, changed = "?", 0, 0
            for line in status:gmatch("[^\n]+") do
                if line:match("^# branch.head ") then
                    branch = line:sub(15)
                elseif line:match("^# branch.ab ") then
                    ahead = tonumber(line:match("%+(%d+)")) or 0
                elseif not line:match("^#") then
                    changed = changed + 1
                end
            end
            local today = select(2, (run({ "git", "log", "--since=midnight", "--format=%h" }) or ""):gsub("\n", ""))
            local parts = { "\u{e725} " .. branch, "zmienione pliki: " .. changed }
            if ahead > 0 then table.insert(parts, "do wysłania: " .. ahead) end
            table.insert(parts, "commity dziś: " .. today)
            return table.concat(parts, "  ·  ")
        end

        -- Sesje Claude Code w tym projekcie: pliki w ~/.claude/projects/<katalog>/
        local function claude_line()
            local dir = vim.fn.expand("~/.claude/projects/") .. vim.fn.getcwd():gsub("[^%w]", "-")
            local sessions = vim.fn.glob(dir .. "/*.jsonl", false, true)
            if #sessions == 0 then return nil end
            local newest = 0
            for _, file in ipairs(sessions) do
                newest = math.max(newest, vim.fn.getftime(file))
            end
            return "\u{f06a9} Claude: sesje w projekcie: " .. #sessions .. "  ·  ostatnia: " .. ago(os.time() - newest)
        end

        local function nvim_line()
            local stats = require("lazy").stats()
            local line = "⚡ " .. stats.loaded .. "/" .. stats.count .. " wtyczek"
            if stats.startuptime > 0 then line = line .. "  ·  start: " .. math.floor(stats.startuptime) .. " ms" end
            return line
        end

        local function header()
            local days = { "niedziela", "poniedziałek", "wtorek", "środa", "czwartek", "piątek", "sobota" }
            local lines = { days[os.date("*t").wday] .. ", " .. os.date("%d.%m.%Y  ·  %H:%M"), "" }
            for _, get in ipairs({ git_line, claude_line, nvim_line }) do
                local line = get()
                if line then table.insert(lines, line) end
            end
            return table.concat(lines, "\n")
        end

        -- Czas startu lazy.nvim zna dopiero po pełnym starcie, więc wtedy odświeżamy ekran
        vim.api.nvim_create_autocmd("User", {
            pattern = "LazyVimStarted",
            once = true,
            callback = function()
                if vim.bo.filetype == "ministarter" then starter.refresh() end
            end,
        })

        -- Losowy cytat, zawinięty do 60 znaków
        local function footer()
            local quotes = require("dawid.quotes")
            local quote = quotes[(vim.uv.hrtime() % #quotes) + 1]
            local lines, line = {}, ""
            for word in quote[1]:gmatch("%S+") do
                if #line + #word + 1 > 60 and line ~= "" then
                    table.insert(lines, line)
                    line = word
                else
                    line = line == "" and word or line .. " " .. word
                end
            end
            table.insert(lines, line)
            return "„" .. table.concat(lines, "\n ") .. "”\n — " .. quote[2]
        end

        -- Pliki przypięte w Harpoonie dla bieżącego projektu
        local function harpoon_items()
            local ok, harpoon = pcall(require, "harpoon")
            if not ok then return {} end
            local items = {}
            for i, item in ipairs(harpoon:list().items) do
                local path = item.value
                table.insert(items, {
                    name = string.format("%d  %s", i, path),
                    action = function() vim.cmd.edit(vim.fn.fnameescape(path)) end,
                    section = "Harpoon (Alt+1–4)",
                })
            end
            return items
        end

        -- Ostatnie pliki z polską nazwą sekcji; bez historii w tym katalogu sekcja znika
        local function recent_files()
            local items = starter.sections.recent_files(5, true, false)()
            if #items == 1 and items[1].action == "" then return {} end
            for _, item in ipairs(items) do
                item.section = "Ostatnie w tym katalogu"
            end
            return items
        end

        local function action(name, cmd)
            return { name = name, action = cmd, section = "Akcje" }
        end

        starter.setup({
            evaluate_single = true,
            header = header,
            footer = footer,
            items = {
                harpoon_items,
                recent_files,
                action("Znajdź plik            spacja p f", "Telescope find_files"),
                action("Szukaj tekstu          spacja p g", "Telescope live_grep"),
                action("Drzewo plików          Ctrl+n", "Neotree toggle reveal left"),
                action("Nowy plik", "enew"),
                action("Doctor", "Doctor"),
                action("Wtyczki (Lazy)", "Lazy"),
                action("Wyjście", "qa"),
            },
            content_hooks = {
                starter.gen_hook.adding_bullet("› "),
                starter.gen_hook.aligning("center", "center"),
            },
        })
    end,
}
