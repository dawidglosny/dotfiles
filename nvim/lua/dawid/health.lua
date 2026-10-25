-- :Doctor (albo :checkhealth dawid): cały config w jednym raporcie
-- Sprawdza narzędzia, wtyczki, serwery LSP, parsery treesittera i integracje z WezTermem i Claude'em.
local M = {}

local health = vim.health

-- opts wtyczki z lazy.nvim, czyli te same listy, których używa config
local function plugin_opts(name)
    local plugin = require("lazy.core.config").spec.plugins[name]
    if not plugin then return {} end
    return require("lazy.core.plugin").values(plugin, "opts", false)
end

local function output(cmd)
    local ok, result = pcall(vim.fn.system, cmd)
    if not ok or vim.v.shell_error ~= 0 then return nil end
    return vim.trim(result)
end

local function check_neovim()
    health.start("Neovim")
    local v = vim.version()
    local version = string.format("%d.%d.%d", v.major, v.minor, v.patch)
    if vim.version.ge(v, { 0, 12, 0 }) then
        health.ok("Neovim " .. version)
    elseif vim.version.ge(v, { 0, 11, 0 }) then
        health.warn("Neovim " .. version .. ": treesitter main i textobjects wymagają 0.12")
    else
        health.error("Neovim " .. version .. ": config wymaga co najmniej 0.11 (vim.lsp.config)")
    end
end

local function check_tools()
    health.start("Narzędzia")
    local tools = {
        { "git", "lazy.nvim i Mason" },
        { "rg", "telescope: <leader>pg i <leader>ps" },
        { "fd", "telescope: szybsze <leader>pf" },
        { "tree-sitter", "kompilacja parserów treesittera" },
        { "stylua", "formatowanie Lua" },
    }
    for _, tool in ipairs(tools) do
        local name, purpose = tool[1], tool[2]
        if vim.fn.executable(name) == 1 then
            health.ok(name)
        else
            health.warn(name .. " nie znaleziony (" .. purpose .. ")")
        end
    end

    local compilers = { "cc", "gcc", "clang", "zig" }
    for _, cc in ipairs(compilers) do
        if vim.fn.executable(cc) == 1 then
            health.ok("kompilator C: " .. cc)
            return
        end
    end
    health.error("brak kompilatora C, parsery treesittera się nie zbudują",
        { "macOS: xcode-select --install", "Windows: winget install zig.zig" })
end

-- prettierd jest instalowany globalnie przez npm, więc znika po zmianie wersji Node w nvm
local function check_node()
    health.start("Node i prettierd")
    if vim.fn.executable("node") == 0 then
        health.warn("node nie znaleziony: brak vtsls, eslint, tailwind i prettierd",
            { "zainstaluj Node przez nvm albo brew" })
        return
    end

    local node = vim.fn.exepath("node")
    local version = output({ "node", "--version" }) or "?"
    local source = node:find("[/\\]%.?nvm[/\\]") and " (nvm)" or ""
    health.ok("node " .. version .. source .. ": " .. node)

    if vim.fn.executable("prettierd") == 1 then
        health.ok("prettierd: " .. vim.fn.exepath("prettierd"))
    else
        health.warn("prettierd nie jest zainstalowany dla node " .. version
            .. ". Formatowanie użyje wolniejszego prettiera z projektu albo LSP.",
            { "npm install -g @fsouza/prettierd", "potrzebne po każdej zmianie wersji Node w nvm" })
    end

    if vim.g.disable_autoformat then
        health.info("formatowanie przy zapisie jest wyłączone (:FormatToggle)")
    else
        health.ok("formatowanie przy zapisie włączone")
    end
end

local function check_rust()
    health.start("Rust")
    if vim.fn.executable("cargo") == 0 then
        health.warn("cargo nie znaleziony: brak budowania i rustfmt przy zapisie",
            { "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", "Windows: winget install Rustlang.Rustup" })
        return
    end
    health.ok(output({ "rustc", "--version" }) or "rustc")
    for _, tool in ipairs({ { "rustfmt", "rustfmt" }, { "cargo-clippy", "clippy" } }) do
        if vim.fn.executable(tool[1]) == 1 then
            health.ok(tool[2])
        else
            health.warn(tool[2] .. " nie znaleziony", { "rustup component add " .. tool[2] })
        end
    end
end

local function check_plugins()
    health.start("Wtyczki")
    local missing = {}
    local count = 0
    for name, plugin in pairs(require("lazy.core.config").plugins) do
        count = count + 1
        if not plugin._.installed then table.insert(missing, name) end
    end
    if #missing == 0 then
        health.ok(count .. " wtyczek zainstalowanych")
    else
        table.sort(missing)
        health.error("niezainstalowane: " .. table.concat(missing, ", "), { ":Lazy restore" })
    end
end

local function check_lsp()
    health.start("Serwery LSP (Mason)")
    local ok, registry = pcall(require, "mason-registry")
    if not ok then
        health.error("Mason nie jest załadowany")
        return
    end
    local mappings = require("mason-lspconfig").get_mappings().lspconfig_to_package
    for _, server in ipairs(plugin_opts("mason-lspconfig.nvim").ensure_installed or {}) do
        local package = mappings[server] or server
        if registry.is_installed(package) then
            health.ok(server)
        else
            health.warn(server .. " nie jest zainstalowany", { ":MasonInstall " .. package })
        end
    end
end

local function check_treesitter()
    health.start("Parsery treesittera")
    local installed = {}
    for _, lang in ipairs(require("nvim-treesitter").get_installed()) do
        installed[lang] = true
    end
    local missing = {}
    local wanted = plugin_opts("nvim-treesitter").parsers or {}
    for _, lang in ipairs(wanted) do
        if not installed[lang] then table.insert(missing, lang) end
    end
    if #missing == 0 then
        health.ok(#wanted .. " parserów zainstalowanych")
    else
        health.warn("brakuje: " .. table.concat(missing, ", "), { ":TSInstall " .. table.concat(missing, " ") })
    end
end

local function check_integrations()
    health.start("WezTerm i Claude Code")
    if vim.env.TERM_PROGRAM == "WezTerm" then
        -- Sam WezTerm nie wystarczy: smart-splits musi mieć aktywną integrację, inaczej
        -- Ctrl+l na krawędzi Neovima zawija kursor zamiast przejść do panelu obok
        local ok, mux = pcall(function() return require("smart-splits.mux").get() end)
        if ok and mux and mux.type == "wezterm" then
            health.ok("Neovim działa w WezTermie, Ctrl+h j k l przechodzi między panelami")
        else
            health.error("Neovim działa w WezTermie, ale smart-splits nie ma integracji z WezTermem: "
                .. "Ctrl+h j k l nie wyjdzie poza Neovima",
                { "smart-splits musi być w v2 (tag v2.1.1-final w plugins/smart-splits.lua)", ":checkhealth smart-splits" })
        end
        if vim.fn.executable("wezterm") == 0 then
            health.error("brak komendy wezterm w PATH, smart-splits używa `wezterm cli` do przejścia do panelu")
        end
    else
        health.info("Neovim nie działa w WezTermie (" .. (vim.env.TERM_PROGRAM or "?")
            .. "), Ctrl+h j k l działa tylko między oknami Neovima")
    end

    if vim.fn.executable("claude") == 1 then
        health.ok("claude: " .. vim.fn.exepath("claude"))
    else
        health.warn("claude nie znaleziony w PATH", { "curl -fsSL https://claude.ai/install.sh | bash" })
    end

    local loaded, claudecode = pcall(require, "claudecode")
    if not loaded or not claudecode.state.server then
        health.warn("serwer claudecode.nvim nie działa", { ":ClaudeCodeStart" })
    elseif claudecode.is_claude_connected() then
        health.ok("Claude Code jest połączony z Neovimem (port " .. claudecode.state.port .. ")")
    else
        health.info("serwer claudecode.nvim działa na porcie " .. claudecode.state.port
            .. ", Claude nie jest połączony. Otwórz go przez Ctrl+a a, w razie czego wpisz /ide")
    end
end

function M.check()
    check_neovim()
    check_tools()
    check_node()
    check_rust()
    check_plugins()
    check_lsp()
    check_treesitter()
    check_integrations()
end

return M
