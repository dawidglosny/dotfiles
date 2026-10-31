-- Start screen for a bare `nvim` (no file). `nvim .` opens the file list right away instead.
-- Typing letters narrows the list, Enter opens the selected item, arrows / Ctrl+n / Ctrl+p select.
return {
    "nvim-mini/mini.starter",
    lazy = false, -- must be ready before VimEnter, otherwise it does not open
    config = function()
        local starter = require("mini.starter")

        local function ago(seconds)
            if seconds < 120 then return "just now" end
            if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
            if seconds < 86400 then return math.floor(seconds / 3600) .. " h ago" end
            local days = math.floor(seconds / 86400)
            return days == 1 and "yesterday" or days .. " days ago"
        end

        local function run(cmd)
            local ok, result = pcall(function()
                return vim.system(cmd, { text = true, cwd = vim.fn.getcwd() }):wait(500)
            end)
            if not ok or result.code ~= 0 then return nil end
            return result.stdout
        end

        -- Branch, changed files, commits to push and commits made today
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
            local parts = { "\u{e725} " .. branch, "changed files: " .. changed }
            if ahead > 0 then table.insert(parts, "to push: " .. ahead) end
            table.insert(parts, "commits today: " .. today)
            return table.concat(parts, "  ·  ")
        end

        -- Claude Code sessions in this project: files in ~/.claude/projects/<directory>/
        local function claude_line()
            local dir = vim.fn.expand("~/.claude/projects/") .. vim.fn.getcwd():gsub("[^%w]", "-")
            local sessions = vim.fn.glob(dir .. "/*.jsonl", false, true)
            if #sessions == 0 then return nil end
            local newest = 0
            for _, file in ipairs(sessions) do
                newest = math.max(newest, vim.fn.getftime(file))
            end
            return "\u{f06a9} Claude: sessions in this project: " .. #sessions .. "  ·  last: " .. ago(os.time() - newest)
        end

        local function nvim_line()
            local stats = require("lazy").stats()
            local line = "⚡ " .. stats.loaded .. "/" .. stats.count .. " plugins"
            if stats.startuptime > 0 then line = line .. "  ·  start: " .. math.floor(stats.startuptime) .. " ms" end
            return line
        end

        local function header()
            local days = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
            local lines = { days[os.date("*t").wday] .. ", " .. os.date("%d.%m.%Y  ·  %H:%M"), "" }
            for _, get in ipairs({ git_line, claude_line, nvim_line }) do
                local line = get()
                if line then table.insert(lines, line) end
            end
            return table.concat(lines, "\n")
        end

        -- lazy.nvim only knows the startup time after a full start, so the screen is refreshed then
        vim.api.nvim_create_autocmd("User", {
            pattern = "LazyVimStarted",
            once = true,
            callback = function()
                if vim.bo.filetype == "ministarter" then starter.refresh() end
            end,
        })

        -- Random quote, wrapped at 60 characters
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
            return "“" .. table.concat(lines, "\n ") .. "”\n — " .. quote[2]
        end

        -- Files pinned in Harpoon for the current project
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

        -- Recent files with a custom section name; the section disappears when this directory has no history
        local function recent_files()
            local items = starter.sections.recent_files(5, true, false)()
            if #items == 1 and items[1].action == "" then return {} end
            for _, item in ipairs(items) do
                item.section = "Recent in this directory"
            end
            return items
        end

        local function action(name, cmd)
            return { name = name, action = cmd, section = "Actions" }
        end

        starter.setup({
            evaluate_single = true,
            header = header,
            footer = footer,
            items = {
                harpoon_items,
                recent_files,
                action("Find file              space p f", "Telescope find_files"),
                action("Search text            space p g", "Telescope live_grep"),
                action("File tree              Ctrl+n", "Neotree toggle reveal left"),
                action("New file", "enew"),
                action("Doctor", "Doctor"),
                action("Plugins (Lazy)", "Lazy"),
                action("Quit", "qa"),
            },
            content_hooks = {
                starter.gen_hook.adding_bullet("› "),
                starter.gen_hook.aligning("center", "center"),
            },
        })
    end,
}
