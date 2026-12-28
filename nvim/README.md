# Neovim

ThePrimeagen's 2023 config moved to Neovim 0.12 and lazy.nvim. On top of that: the changes ThePrimeagen
made to his own config up to 2026, Typecraft-style extras, WezTerm and Claude Code integrations,
Rust and Tauri support, and a VS Code mode.

Setup is in the [main README](../README.md), keymaps are in the [cheat sheet](../CHEATSHEET.md).
Requires Neovim **0.12+**, tested on 0.12.6. After changing the config, run `:Doctor`.

## Files

| File | Responsible for |
|---|---|
| `init.lua` | loads `lua/dawid` |
| `colors/custom.lua` | own flavor of the zenbones theme (silver text) |
| `lua/dawid/init.lua` | load order; in VS Code it stops after the keymaps, without plugins |
| `lua/dawid/set.lua` | editor options (from 2023 + `autoread` for changes from Claude + yank highlight + equalizing splits when the terminal is resized) |
| `lua/dawid/remap.lua` | keymaps that do not depend on plugins |
| `lua/dawid/lazy.lua` | lazy.nvim, loads every file from `plugins/` |
| `lua/dawid/lsp.lua` | LSP server settings, LSP keymaps, diagnostics look |
| `lua/dawid/palette.lua` | palette of the custom theme; the text color is changed here |
| `lua/dawid/health.lua` | `:Doctor` |
| `lua/dawid/vscode.lua` | keymaps for the VSCode Neovim extension |
| `lua/dawid/quotes.lua` | quotes for the start screen; add your own |
| `lua/dawid/sticker.lua` | `:Sticker`, changes the sticker in WezTerm |
| `lua/dawid/cheatsheet.lua` | `space ?`, the cheat sheet (`CHEATSHEET.md`) in a window on the side |
| `lua/dawid/plugins/*.lua` | one plugin (or group) per file |
| `lazy-lock.json` | exact plugin versions, committed together with the config |

## Plugins

| File | Plugins | Why |
|---|---|---|
| `colors.lua` | zenbones + lush, own flavor **custom** (`colors/custom.lua`, palette in `lua/dawid/palette.lua`) | zenbones dark stark with aluminium-foil silver text, transparent background, the same theme as in WezTerm; keywords, functions and types use more spread-out shades than the defaults |
| `telescope.lua` | telescope | searching files and text, `.env*` files (`space p e`), git file history (`space g h`) |
| `harpoon.lua` | harpoon 2 | 4 pinned files on `Alt+1–4` |
| `lsp.lua` | mason, mason-lspconfig, nvim-lspconfig, SchemaStore, conform, blink.cmp, friendly-snippets | language servers, formatting, completion |
| `treesitter.lua` | nvim-treesitter (`main`), textobjects, context | syntax, `daf` / `cif`, sticky function header |
| `ui.lua` | neo-tree, lualine, which-key | file tree, statusline (with active LSP servers and a Claude connection marker) and an open files bar at the top, keymap hints |
| `tools.lua` | fugitive, git-conflict, undotree, trouble, cloak, refactoring | git (`space g B` blame of the whole file, conflicts under `space m`), undo history, diagnostics list, hiding `.env` values on demand (`space t c`) |
| `oil.lua` | oil.nvim | a directory as a text buffer instead of netrw: rename by editing a line, `dd` deletes, `:w` applies |
| `hardtime.lua` | hardtime.nvim | suggests shorter motions (e.g. `5j` instead of `jjjjj`, `D` instead of `d$`); blocks nothing |
| `diffview.lua` | diffview.nvim | reviewing all changes (`space g d`) and repo history (`space g H`) like in VS Code: files on the left, side-by-side diff (not developed since 2024, but works with 0.12) |
| `smart-splits.lua` | smart-splits | `Ctrl+h j k l` between Neovim windows and WezTerm panes |
| `claude.lua` | claudecode.nvim | connection with Claude Code |
| `starter.lua` | mini.starter | start screen for a bare `nvim`: date and time, stats (git in the background, Claude Code sessions, plugins and startup time), Harpoon, the `/ticket` tickets of the repository that are not done (Enter: their worktree; and the ticket dashboard), recent files (each once; the folder when two have the same name), actions, a random quote |
| `kickstart.lua` | gitsigns, fidget, mini.surround | git changes next to lines, LSP progress and all notifications as a popup in the top right corner (`:Fidget history`), brackets and quotes around text (borrowed from kickstart.nvim) |

## LSP and formatting

Mason installs the servers from `ensure_installed` in `plugins/lsp.lua`, and mason-lspconfig enables them:

| Server | For |
|---|---|
| `vtsls` | TypeScript / JavaScript, the same engine as in VS Code |
| `eslint`, `tailwindcss` | like the VS Code extensions |
| `rust_analyzer` | Rust, warnings from **clippy** instead of `cargo check` |
| `jsonls` | JSON, schemas from SchemaStore and from the `"$schema"` field (e.g. `tauri.conf.json`) |
| `taplo` | TOML (`Cargo.toml`) |
| `lua_ls` | Lua (this config) |

Format on save is done by conform: **prettierd** (or, if it is missing, prettier from the project, so it
respects `.prettierrc`) for JS/TS/JSON/CSS/HTML/Markdown, `rustfmt` for Rust and `stylua` for Lua.
Other languages are formatted by the LSP. `:FormatToggle` turns format on save off, e.g. in someone else's repo.

### Adding a language

1. LSP server: add it to `ensure_installed` in `plugins/lsp.lua`. Settings, if needed, go into `lsp.lua`.
2. Syntax parser: add it to `opts.parsers` in `plugins/treesitter.lua`.
3. Formatter: add it to `formatters_by_ft` in `plugins/lsp.lua`.
4. `:Doctor` checks the new servers and parsers by itself, because it reads these lists from the config.

## Integrations

### WezTerm

smart-splits moves `Ctrl+h j k l` between Neovim windows and switches the WezTerm pane at the edge
through `wezterm cli`. The other half is handled by WezTerm, see the [WezTerm README](../wezterm/README.md#navigation-with-neovim).

- smart-splits is **pinned to v2** (`v2.1.1-final`). In v3 WezTerm support moved to a separate, still
  unstable plugin, `backend-wezterm`, and without it `Ctrl+l` at the edge of Neovim wraps the cursor instead of
  moving to the pane. `:Doctor` checks that the integration is active.
- `:Sticker` changes the sticker in the WezTerm corner, see the [WezTerm README](../wezterm/README.md#sticker).

### Claude Code

Claude runs in a WezTerm pane next to the code (`Ctrl+a a`), and claudecode.nvim connects it to Neovim. Claude sees
the open file and the selection, and shows its changes as a diff to accept or reject. If it does not connect,
type `/ide` in it. Files changed by Claude are reloaded when you come back to the buffer.

## Rust and Tauri

The equivalent of the setup recommended by the Tauri template (VS Code + Tauri extension + rust-analyzer):

| In VS Code | Here |
|---|---|
| rust-analyzer | `rust_analyzer` with clippy |
| Tauri extension: completions in `tauri.conf.json` | `jsonls` with the Tauri schema |
| Even Better TOML | `taplo` |
| Rust formatting | `rustfmt` on save |
| Tauri commands in the palette | the `dev` tab in the project layout in WezTerm |
| debugger (CodeLLDB) | none for now: `dbg!()` and `tracing` |

rust-analyzer finds the project directory with `cargo metadata`, so without `cargo` in PATH it does not start,
and it does so without any message. `:Doctor` catches that.

## :Doctor

`:Doctor` (the same as `:checkhealth dawid`) checks the whole config and suggests a fix for every problem:

| Section | Checks |
|---|---|
| Neovim | version at least 0.12 |
| Tools | `git`, `rg`, `fd`, `tree-sitter`, `stylua`, a C compiler |
| Node and prettierd | Node version and whether it comes from nvm, whether prettierd exists, whether format on save is on |
| Rust | `rustc`, `rustfmt`, `clippy` |
| Plugins | whether all of them are installed |
| LSP servers | every server from `ensure_installed` |
| Treesitter parsers | every parser from `opts.parsers` |
| WezTerm and Claude Code | whether the smart-splits integration is active, whether `wezterm` and `claude` are in PATH, whether Claude is connected |

## VS Code mode

With the **VSCode Neovim** extension (`asvetliakov.vscode-neovim`) VS Code uses the same config, but loads
only `set.lua`, `remap.lua` and `vscode.lua`, without plugins. Vim motions, the keymaps from `remap.lua`
and the keymaps below, which call VS Code actions, work there. This lets you practice in a familiar editor.

| Keymap | VS Code action |
|---|---|
| `Ctrl+p`, `space p f` | Quick Open |
| `space p g`, `space p s` | Find in Files |
| `space p v` / `Ctrl+n` | Explorer / show or hide the sidebar |
| `gd`, `K` | definition, hover (built into the extension) |
| `space v r r` / `space v r n` / `space v c a` | references / rename / quick fix |
| `space v d` / `space v w s` | hover / workspace symbols |
| `space f` | format |
| `]d` / `[d` | next / previous diagnostic |
| `space b d` | close the editor tab |
| `space x x` / `space g s` | Problems / Source Control |

Harpoon, Claude and pane navigation only work in Neovim.

## Migration from the 2023 config

| Was | Is | Why |
|---|---|---|
| Packer | lazy.nvim | Packer is no longer maintained |
| `after/plugin/*.lua` | `lua/dawid/plugins/*.lua` | one plugin = one file |
| lsp-zero | built-in `vim.lsp.config` + Mason | Neovim 0.11+ does it by itself |
| nvim-cmp + LuaSnip | blink.cmp | simpler and faster, the same `Ctrl+n/p/y` keys |
| `tsserver` | vtsls | the VS Code engine; ThePrimeagen uses it too |
| formatting through LSP | conform + prettier on save | respects the project's `.prettierrc` |
| Trouble 2 | Trouble 3 | new commands |
| treesitter `master`, playground | `main` + textobjects, built-in `:InspectTree` | the new branch for Neovim 0.12 |
| `Ctrl+f` tmux-sessionizer | `Ctrl+a f` in WezTerm | WezTerm replaces tmux |
| vim-with-me, make_it_rain | removed | leftovers from his config |

Changed keymaps:

| Action | Was | Is | Why |
|---|---|---|---|
| Harpoon: file 1–4 | `Ctrl+h t n s` | `Alt+1–4` | those keys are a Dvorak layout; this is what ThePrimeagen uses now |
| quickfix next / previous | `Ctrl+k` / `Ctrl+j` | `]q` / `[q`, `space q n` / `space q p` | `Ctrl+j/k` are taken by navigation |
| diagnostic next / previous | `[d` / `]d` | `]d` / `[d` | they were swapped |
| windows and panes | – | `Ctrl+h j k l` | navigation with WezTerm |
| window size | – | `Alt+h j k l` | |

The undo history in `~/.vim/undodir` is kept.

## Changed Neovim defaults

| Key | Default | Here |
|---|---|---|
| `Ctrl+h j k l` | cursor movement (`h`, `j`) and redraw (`Ctrl+l`) | windows and panes |
| `Ctrl+h` in insert mode | Backspace | signature help (when an LSP is attached) |
| `Ctrl+e` / `Ctrl+p` / `Ctrl+n` | scroll one line / line up / line down | Harpoon / files / file tree |
| `Ctrl+c` in insert mode | interrupt without the insert-leave events | works like `Esc` |
| `Q` | Ex mode | disabled |
| terminal resize | one Neovim window absorbs the whole difference | windows are equalized (`wincmd =`) |
| `gs` | `:sleep` | surround prefix (mini.surround); the native `s` stays |
| `-` | line up, to the first character | directory of the current file (oil) |
| netrw | explorer after `nvim .` | disabled, oil opens directories |

Search results are not highlighted (`hlsearch = false`, like ThePrimeagen's).

## Notes

- **TypeScript 7** (rewritten in Go) has its own language server. vtsls works with TS 5 projects,
  so migrating a project to TS 7 will require switching the server.
