-- :Doctor (or :checkhealth dawid): the whole config in one report
-- Checks tools, plugins, LSP servers, treesitter parsers and the WezTerm and Claude integrations.
local M = {}

local health = vim.health

-- Plugin opts from lazy.nvim, i.e. the same lists the config uses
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
        health.warn("Neovim " .. version .. ": treesitter main and textobjects require 0.12")
    else
        health.error("Neovim " .. version .. ": the config requires at least 0.11 (vim.lsp.config)")
    end
end

local function check_tools()
    health.start("Tools")
    local tools = {
        { "git", "lazy.nvim and Mason" },
        { "rg", "telescope: <leader>pg and <leader>ps" },
        { "fd", "telescope: faster <leader>pf" },
        { "tree-sitter", "compiling treesitter parsers" },
        { "stylua", "Lua formatting" },
    }
    for _, tool in ipairs(tools) do
        local name, purpose = tool[1], tool[2]
        if vim.fn.executable(name) == 1 then
            health.ok(name)
        else
            health.warn(name .. " not found (" .. purpose .. ")")
        end
    end

    local compilers = { "cc", "gcc", "clang", "zig" }
    for _, cc in ipairs(compilers) do
        if vim.fn.executable(cc) == 1 then
            health.ok("C compiler: " .. cc)
            return
        end
    end
    health.error("no C compiler, treesitter parsers will not build",
        { "macOS: xcode-select --install", "Windows: winget install zig.zig" })
end

-- prettierd is installed globally with npm, so it disappears after switching Node versions in nvm
local function check_node()
    health.start("Node and prettierd")
    if vim.fn.executable("node") == 0 then
        health.warn("node not found: no vtsls, eslint, tailwind or prettierd",
            { "install Node with nvm or brew" })
        return
    end

    local node = vim.fn.exepath("node")
    local version = output({ "node", "--version" }) or "?"
    local source = node:find("[/\\]%.?nvm[/\\]") and " (nvm)" or ""
    health.ok("node " .. version .. source .. ": " .. node)

    if vim.fn.executable("prettierd") == 1 then
        health.ok("prettierd: " .. vim.fn.exepath("prettierd"))
    else
        health.warn("prettierd is not installed for node " .. version
            .. ". Formatting will use the slower prettier from the project or the LSP.",
            { "npm install -g @fsouza/prettierd", "needed after every Node version change in nvm" })
    end

    if vim.g.disable_autoformat then
        health.info("format on save is off (:FormatToggle)")
    else
        health.ok("format on save is on")
    end
end

local function check_rust()
    health.start("Rust")
    if vim.fn.executable("cargo") == 0 then
        health.warn("cargo not found: no builds and no rustfmt on save",
            { "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", "Windows: winget install Rustlang.Rustup" })
        return
    end
    health.ok(output({ "rustc", "--version" }) or "rustc")
    for _, tool in ipairs({ { "rustfmt", "rustfmt" }, { "cargo-clippy", "clippy" } }) do
        if vim.fn.executable(tool[1]) == 1 then
            health.ok(tool[2])
        else
            health.warn(tool[2] .. " not found", { "rustup component add " .. tool[2] })
        end
    end
end

local function check_plugins()
    health.start("Plugins")
    local missing = {}
    local count = 0
    for name, plugin in pairs(require("lazy.core.config").plugins) do
        count = count + 1
        if not plugin._.installed then table.insert(missing, name) end
    end
    if #missing == 0 then
        health.ok(count .. " plugins installed")
    else
        table.sort(missing)
        health.error("not installed: " .. table.concat(missing, ", "), { ":Lazy restore" })
    end
end

local function check_lsp()
    health.start("LSP servers (Mason)")
    local ok, registry = pcall(require, "mason-registry")
    if not ok then
        health.error("Mason is not loaded")
        return
    end
    local mappings = require("mason-lspconfig").get_mappings().lspconfig_to_package
    for _, server in ipairs(plugin_opts("mason-lspconfig.nvim").ensure_installed or {}) do
        local package = mappings[server] or server
        if registry.is_installed(package) then
            health.ok(server)
        else
            health.warn(server .. " is not installed", { ":MasonInstall " .. package })
        end
    end
end

local function check_treesitter()
    health.start("Treesitter parsers")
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
        health.ok(#wanted .. " parsers installed")
    else
        health.warn("missing: " .. table.concat(missing, ", "), { ":TSInstall " .. table.concat(missing, " ") })
    end
end

local function check_integrations()
    health.start("WezTerm and Claude Code")
    if vim.env.TERM_PROGRAM == "WezTerm" then
        -- Running in WezTerm is not enough: smart-splits must have the integration active, otherwise
        -- Ctrl+l at the edge of Neovim wraps the cursor instead of moving to the next pane
        local ok, mux = pcall(function() return require("smart-splits.mux").get() end)
        if ok and mux and mux.type == "wezterm" then
            health.ok("Neovim runs in WezTerm, Ctrl+h j k l moves between panes")
        else
            health.error("Neovim runs in WezTerm, but smart-splits has no WezTerm integration: "
                .. "Ctrl+h j k l will not leave Neovim",
                { "smart-splits must be on v2 (tag v2.1.1-final in plugins/smart-splits.lua)", ":checkhealth smart-splits" })
        end
        if vim.fn.executable("wezterm") == 0 then
            health.error("no wezterm command in PATH, smart-splits uses `wezterm cli` to move to a pane")
        end
    else
        health.info("Neovim is not running in WezTerm (" .. (vim.env.TERM_PROGRAM or "?")
            .. "), Ctrl+h j k l only moves between Neovim windows")
    end

    if vim.fn.executable("claude") == 1 then
        health.ok("claude: " .. vim.fn.exepath("claude"))
    else
        health.warn("claude not found in PATH", { "curl -fsSL https://claude.ai/install.sh | bash" })
    end

    local loaded, claudecode = pcall(require, "claudecode")
    if not loaded or not claudecode.state.server then
        health.warn("the claudecode.nvim server is not running", { ":ClaudeCodeStart" })
    elseif claudecode.is_claude_connected() then
        health.ok("Claude Code is connected to Neovim (port " .. claudecode.state.port .. ")")
    else
        health.info("the claudecode.nvim server runs on port " .. claudecode.state.port
            .. ", Claude is not connected. Open it with Ctrl+a a, type /ide if needed")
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
