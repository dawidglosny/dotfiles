# dotfiles: WezTerm + Neovim + Claude Code

| | |
|---|---|
| [`CHEATSHEET.md`](CHEATSHEET.md) | **every keymap**, start here |
| [`wezterm/`](wezterm/README.md) | WezTerm: `Ctrl+a` leader, project list, layouts, navigation with Neovim |
| [`nvim/`](nvim/README.md) | Neovim: LSP, Harpoon, Claude Code, Rust and Tauri, `:Doctor` |
| `btop/` | a theme for the btop resource monitor in the WezTerm colors |
| [`claude/`](claude/README.md) | Claude Code: the status line (model, context, 5-hour and weekly limits) and the `/ticket` skill: from a ticket to a draft PR/MR |
| `install.sh`, `Brewfile` | setup on macOS |
| `install.ps1` | setup on Windows |
| `.github/workflows/` | CI: setup on a clean macOS and Windows on every push |

## Setup

**macOS** (requires [Homebrew](https://brew.sh))

```bash
git clone https://github.com/dawidglosny/dotfiles.git ~/own/Projects/dotfiles
cd ~/own/Projects/dotfiles
./install.sh
```

**Windows** (PowerShell, no admin rights needed)

```powershell
winget install Git.Git
git clone https://github.com/dawidglosny/dotfiles.git $HOME\own\Projects\dotfiles
cd $HOME\own\Projects\dotfiles
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

The scripts are safe to run repeatedly: anything already in place is skipped. `--links` (`-Links`
on Windows) only creates the config links, without installing tools.

The first run asks where your tickets and PRs/MRs are, for the `/ticket` skill: `github`, `gitlab`, `redmine`,
`jira` (several with commas, e.g. `redmine,gitlab` at work), or `none`. Only their tools are installed: `gh` for
GitHub, `glab` for GitLab; Redmine needs only curl and jq; Jira has no adapter yet. The answer is kept in
`~/.config/dotfiles/install.conf`; to change it: `./install.sh --trackers github,redmine`
(`-Trackers github,redmine` on Windows). Without a terminal (CI) it takes `github`.

### What they install

| | macOS | Windows |
|---|---|---|
| Terminal and editor | WezTerm nightly, Neovim | the same + PowerShell 7 |
| Neovim tools | git, ripgrep, fd, tree-sitter-cli, stylua, prettierd | the same + Node LTS and zig (C compiler for treesitter) |
| Rust | rustup (official script) | rustup + Visual Studio Build Tools (C++ linker) + WebView2 (Tauri) |
| Claude Code | official installer; jq (settings, status line, Redmine adapter); gh and/or glab for the trackers you chose | official installer, jq, gh / glab |
| Monitors | btop (`Ctrl+a M`); devtop (`Ctrl+a m`) is a script in the repo running on the system Python | Python 3.12 and windows-curses for devtop; `Ctrl+a M` opens the Task Manager |
| Neovim plugins | pinned by `nvim/lazy-lock.json` | pinned by `nvim/lazy-lock.json` |

Node is not installed on macOS, nvm is assumed. The Tauri CLI is not installed globally,
because projects have it in `devDependencies` (`npm run tauri dev`).

prettierd and tree-sitter-cli (Windows) are installed with `npm install -g`. If the global npm directory
belongs to root or an administrator (e.g. Node from the `.pkg` installer has the `/usr/local` prefix), the script
does not use `sudo` but installs into the user directory instead: `~/.local` on macOS (binary in
`~/.local/bin`) or `%USERPROFILE%\.local\bin` on Windows. The scripts add both directories to PATH.

### Where the configs go

| Config | macOS | Windows |
|---|---|---|
| `nvim/` | `~/.config/nvim` (symlink) | `%LOCALAPPDATA%\nvim` (junction) |
| `wezterm/` | `~/.config/wezterm` (symlink) | `%USERPROFILE%\.config\wezterm` (junction) |
| `btop/themes/` | `~/.config/btop/themes` (symlink); `btop.conf` only gets `color_theme = "custom"` | (not linked) |
| `claude/skills/ticket/` | `~/.claude/skills/ticket` (symlink) | `%USERPROFILE%\.claude\skills\ticket` (junction) |
| `claude/skills/figma-build-component/` | `~/.claude/skills/figma-build-component` (symlink) | the same under `%USERPROFILE%` (junction) |
| `claude/mcp/figma-components/` | built and registered in Claude Code, when it has a `.env` with your Figma token ([setup](claude/mcp/figma-components/README.md)) | the same |
| Claude Code settings | added to `~/.claude/settings.json`: hooks reporting Claude's state to WezTerm (→ `wezterm/claude-notify.sh`) and the status line `claude/statusline.sh` (replaces an old `ccusage statusline`, keeps any other of your own); the other settings stay, with a `.bak-<date>` copy | the same, with `wezterm\claude-notify.ps1` and `claude\statusline.ps1` |

They are links, so changes in the repo apply right away, without reinstalling. Existing configs are
moved to a `*.bak-<date>` backup.

### PATH on macOS

The script appends `~/.local/bin` (Claude Code, possibly prettierd) and Homebrew (`brew shellenv`) to `~/.zprofile`,
also with `--links`, and rustup appends `~/.cargo/env` to `~/.zshenv`.
It has to be `~/.zprofile` or `~/.zshenv`, not `~/.zshrc`, because `Ctrl+a a` runs `zsh -lc claude`
and `Ctrl+a M` runs `zsh -lc btop`, and such a shell does not read `~/.zshrc`.

## First steps

1. Open WezTerm and press `Ctrl+a f` to pick a project from `~/own/Projects`.
2. Run `nvim .`, then `:Doctor`. Everything should be green.
3. `Ctrl+a a` opens Claude Code next to the code. The first time, type `/ide` in it to connect it to Neovim.
4. Move between the code and Claude with `Ctrl+h` / `Ctrl+l`; everything else is in the [cheat sheet](CHEATSHEET.md).

## Maintenance

| Situation | What to do |
|---|---|
| updating plugins | `:Lazy update` in Neovim, then commit `nvim/lazy-lock.json` |
| new Node version in nvm | `./install.sh` or `npm install -g @fsouza/prettierd` (`:Doctor` reminds you) |
| new project type or a different window layout | `wezterm/layouts.lua`, see the [WezTerm README](wezterm/README.md#project-layouts) |
| new language (LSP server, parser) | see the [Neovim README](nvim/README.md#adding-a-language) |
| new system tool | `Brewfile` and the list in `install.ps1` |
| something does not work | `:Doctor` in Neovim, `Ctrl+a :` → "Show Debug Overlay" in WezTerm |
