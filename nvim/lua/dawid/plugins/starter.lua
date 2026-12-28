-- Start screen for a bare `nvim` (no file). `nvim .` opens the file list right away instead.
-- Typing letters narrows the list, Enter opens the selected item, arrows / Ctrl+n / Ctrl+p select.
-- The git line comes in the background (git status can take a second in a big repository, Windows especially),
-- so the screen never waits for it. The Tickets section lists the /ticket tickets of this repository that are
-- not done, from the skill's local state (no tracker is asked, so it costs nothing at start).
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

        local function refresh()
            if vim.bo.filetype == "ministarter" then starter.refresh() end
        end

        -- Runs a command in the background; on_done(stdout) gets nil when it fails
        local function run_async(cmd, on_done)
            local ok = pcall(vim.system, cmd, { text = true, cwd = vim.fn.getcwd() }, function(result)
                vim.schedule(function() on_done(result.code == 0 and result.stdout or nil) end)
            end)
            if not ok then on_done(nil) end
        end

        -- Branch, changed files, commits to push and commits made today; nil until git has answered
        local git_info = nil
        run_async({ "git", "status", "--porcelain=v2", "--branch" }, function(status)
            if not status then return end
            run_async({ "git", "log", "--since=midnight", "--format=%h" }, function(log)
                git_info = { status = status, today = select(2, (log or ""):gsub("\n", "")) }
                refresh()
            end)
        end)

        local function git_line()
            if not git_info then return nil end
            local status = git_info.status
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
            local today = git_info.today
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
            -- The same mark as ticket.dash, so the two screens look like one set
            local lines = {
                "░▒▓ nvim ▓▒░   " .. days[os.date("*t").wday] .. ", " .. os.date("%d.%m.%Y  ·  %H:%M"),
                "",
            }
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
            callback = refresh,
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

        -- One spelling of a path, to compare: forward slashes, symlinks resolved (/var -> /private/var on macOS),
        -- and on Windows one case, since C:\x and c:/x are the same file there
        local windows = vim.fn.has("win32") == 1
        local function full_path(path) return vim.fs.normalize(vim.fn.resolve(vim.fn.fnamemodify(path, ":p"))) end
        local function same_path(path) return windows and full_path(path):lower() or full_path(path) end

        -- The 5 files edited last in this directory. The history keeps a file under every spelling of its path,
        -- so it is deduplicated; two files of the same name show their folder. The section disappears when
        -- this directory has no history.
        local function recent_files()
            local cwd = same_path(vim.fn.getcwd()):gsub("/$", "") .. "/"
            local seen, files = {}, {}
            for _, path in ipairs(vim.v.oldfiles) do
                local key = same_path(path)
                if #files < 5 and not seen[key] and key:sub(1, #cwd) == cwd and vim.fn.filereadable(path) == 1 then
                    seen[key] = true
                    table.insert(files, { path = path, rel = full_path(path):sub(#cwd + 1) })
                end
            end
            local names = {}
            for _, f in ipairs(files) do
                local name = vim.fs.basename(f.rel)
                names[name] = (names[name] or 0) + 1
            end
            local items = {}
            for _, f in ipairs(files) do
                local name, dir = vim.fs.basename(f.rel), vim.fs.dirname(f.rel)
                table.insert(items, {
                    name = (names[name] > 1 and dir ~= ".") and (name .. "  (" .. dir .. ")") or name,
                    action = function() vim.cmd.edit(vim.fn.fnameescape(f.path)) end,
                    section = "Recent in this directory",
                })
            end
            return items
        end

        -- The /ticket tickets of this repository that are not done (the skill's state: see claude/README.md)
        local dash = vim.fn.expand("~/.claude/skills/ticket/dash/tui.py")

        -- The repository's name as the ticket script gives it: the folder of the main checkout, also from a worktree
        local function repo_name()
            local dotgit = vim.fs.find(".git", { upward = true, path = vim.fn.getcwd() })[1]
            if not dotgit then return nil end
            if vim.fn.isdirectory(dotgit) == 1 then return vim.fs.basename(vim.fs.dirname(dotgit)) end
            local line = (vim.fn.readfile(dotgit, "", 1)[1] or ""):match("^gitdir: (.+)$") -- a worktree
            local common = line and vim.fs.normalize(line):match("^(.*)/%.git/worktrees/[^/]+$")
            return common and vim.fs.basename(common) or nil
        end

        local function ticket_items()
            local repo = repo_name()
            if not repo or vim.fn.filereadable(dash) == 0 then return {} end
            local state = (vim.env.XDG_STATE_HOME or vim.fn.expand("~/.local/state")) .. "/claude-ticket/" .. repo
            local items = {}
            for _, dir in ipairs(vim.fn.glob(state .. "/*/", false, true)) do
                local stage = vim.trim((vim.fn.readfile(dir .. "stage", "", 1)[1] or ""))
                if stage ~= "" and stage ~= "done" then
                    local id = vim.fs.basename(vim.fs.normalize(dir))
                    local json = vim.fn.filereadable(dir .. "ticket.json") == 1 and vim.fn.readfile(dir .. "ticket.json") or {}
                    local ok, ticket = pcall(vim.json.decode, table.concat(json, "\n"))
                    ticket = ok and type(ticket) == "table" and ticket or {}
                    local worktree
                    local log = dir .. "events.jsonl"
                    for _, line in ipairs(vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {}) do
                        local okl, event = pcall(vim.json.decode, line)
                        if okl and type(event) == "table" and event.type == "branch" and event.path then
                            worktree = event.path
                        end
                    end
                    local title = tostring(ticket.title or "")
                    if #title > 44 then title = title:sub(1, 43) .. "…" end
                    table.insert(items, {
                        name = string.format("#%s  %-9s %s", id, stage, title),
                        -- the worktree when it still exists (its files), otherwise the ticket in the browser
                        action = function()
                            if worktree and vim.fn.isdirectory(worktree) == 1 then
                                vim.cmd.tcd(vim.fn.fnameescape(worktree))
                                vim.cmd("Telescope find_files")
                            elseif ticket.url then
                                vim.ui.open(ticket.url)
                            end
                        end,
                        section = "Tickets",
                    })
                end
            end
            if #items > 0 then
                local python = windows and "py -3" or "python3"
                table.insert(items, {
                    name = "Ticket dashboard       Ctrl+a t",
                    action = "tabnew | terminal " .. python .. " " .. vim.fn.shellescape(dash),
                    section = "Tickets",
                })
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
                ticket_items,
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
