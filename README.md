# dotfiles: WezTerm + Neovim + Claude Code

| | |
|---|---|
| [`CHEATSHEET.md`](CHEATSHEET.md) | **wszystkie skróty**, od tego zacznij |
| [`wezterm/`](wezterm/README.md) | WezTerm: leader `Ctrl+a`, lista projektów, układy, nawigacja z Neovimem |
| [`nvim/`](nvim/README.md) | Neovim: LSP, Harpoon, Claude Code, Rust i Tauri, `:Doctor` |
| `btop/` | motyw monitora zasobów btop w kolorach WezTerma |
| `install.sh`, `Brewfile` | instalacja na macOS |
| `install.ps1` | instalacja na Windowsie |
| `.github/workflows/` | CI: instalacja na czystym macOS i Windowsie przy każdym pushu |

## Instalacja

**macOS** (wymaga [Homebrew](https://brew.sh))

```bash
git clone <adres-repo> ~/own/Projects/dotfiles
cd ~/own/Projects/dotfiles
./install.sh
```

**Windows** (PowerShell, bez uprawnień administratora)

```powershell
winget install Git.Git
git clone <adres-repo> $HOME\own\Projects\dotfiles
cd $HOME\own\Projects\dotfiles
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Skrypty można uruchamiać wielokrotnie: to, co już jest, zostaje pominięte. `--links` (`-Links`
na Windowsie) robi tylko linki do configów, bez instalowania narzędzi.

### Co instalują

| | macOS | Windows |
|---|---|---|
| Terminal i edytor | WezTerm nightly, Neovim | to samo + PowerShell 7 |
| Narzędzia Neovima | git, ripgrep, fd, tree-sitter-cli, stylua, prettierd | to samo + Node LTS i zig (kompilator C dla treesittera) |
| Rust | rustup (oficjalny skrypt) | rustup + Visual Studio Build Tools (linker C++) + WebView2 (Tauri) |
| Claude Code | oficjalny instalator, ccusage (`npm install -g`, pasek statusu) | to samo |
| Monitory | btop (`Ctrl+a M`); devtop (`Ctrl+a m`) to skrypt w repo na systemowym Pythonie | Python 3.12 i windows-curses dla devtopa; `Ctrl+a M` otwiera Menedżer zadań |
| Wtyczki Neovima | według `nvim/lazy-lock.json` | według `nvim/lazy-lock.json` |

Node na macOS nie jest instalowany, bo zakłada się nvm. Tauri CLI nie jest instalowane globalnie,
bo projekty mają je w `devDependencies` (`npm run tauri dev`).

prettierd, ccusage (macOS) i tree-sitter-cli (Windows) idą przez `npm install -g`. Jeśli globalny katalog npm
należy do roota lub administratora (np. Node z instalatora `.pkg` ma prefix `/usr/local`), skrypt
nie używa `sudo`, tylko instaluje do katalogu użytkownika: `~/.local` na macOS (binarka w
`~/.local/bin`) albo `%USERPROFILE%\.local\bin` na Windowsie. Oba katalogi skrypty dodają do PATH.

### Gdzie lądują configi

| Config | macOS | Windows |
|---|---|---|
| `nvim/` | `~/.config/nvim` (symlink) | `%LOCALAPPDATA%\nvim` (junction) |
| `wezterm/` | `~/.config/wezterm` (symlink) | `%USERPROFILE%\.config\wezterm` (junction) |
| `btop/themes/` | `~/.config/btop/themes` (symlink); `btop.conf` dostaje tylko `color_theme = "custom"` | (nie linkuje) |
| ustawienia Claude Code | dopisane do `~/.claude/settings.json`: hooki (Stop, Notification → `wezterm/claude-notify.sh`) i pasek statusu `ccusage statusline` (jeśli nie masz własnego); reszta ustawień zostaje, kopia `.bak-<data>` | to samo, hooki → `wezterm\claude-notify.ps1` |

To linki, więc zmiany w repo działają od razu, bez ponownej instalacji. Istniejące configi skrypt
przenosi do kopii zapasowej `*.bak-<data>`.

### PATH na macOS

Skrypt dopisuje do `~/.zprofile` `~/.local/bin` (Claude Code, ewentualnie prettierd) i Homebrew
(`brew shellenv`), także przy `--links`, a rustup dopisuje `~/.cargo/env` do `~/.zshenv`.
Musi to być `~/.zprofile` albo `~/.zshenv`, a nie `~/.zshrc`, bo `Ctrl+a a` uruchamia `zsh -lc claude`,
a `Ctrl+a M` `zsh -lc btop`, a taki shell nie czyta `~/.zshrc`.

## Pierwsze kroki

1. Otwórz WezTerma i wciśnij `Ctrl+a f`, żeby wybrać projekt z `~/own/Projects`.
2. Uruchom `nvim .`, a potem `:Doctor`. Wszystko powinno być zielone.
3. `Ctrl+a a` otwiera obok Claude Code. Za pierwszym razem wpisz w nim `/ide`, żeby połączył się z Neovimem.
4. Między kodem a Claude'em przechodzisz przez `Ctrl+h` / `Ctrl+l`, resztę znajdziesz w [ściądze](CHEATSHEET.md).

## Utrzymanie

| Sytuacja | Co zrobić |
|---|---|
| aktualizacja wtyczek | `:Lazy update` w Neovimie, potem commit `nvim/lazy-lock.json` |
| nowa wersja Node w nvm | `./install.sh` albo `npm install -g @fsouza/prettierd` (`:Doctor` przypomni) |
| nowy typ projektu albo inny układ okien | `wezterm/layouts.lua`, patrz [README WezTerma](wezterm/README.md#układy-projektów) |
| nowy język (serwer LSP, parser) | patrz [README Neovima](nvim/README.md#dodanie-języka) |
| nowe narzędzie systemowe | `Brewfile` i lista w `install.ps1` |
| coś nie działa | `:Doctor` w Neovimie, `Ctrl+a :` → „Show Debug Overlay” w WezTermie |
