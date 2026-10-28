#!/usr/bin/env bash
# Instalacja na macOS: narzędzia z Brewfile, symlinki do configów, wtyczki Neovima.
# Można uruchamiać wielokrotnie: to, co już jest, zostaje pominięte.
#
#   ./install.sh            wszystko
#   ./install.sh --links    tylko symlinki (bez brew i npm)

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"

info() { printf '\033[34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m!!\033[0m  %s\n' "$*"; }

# Podlinkowuje $1 (z repo) jako $2. Istniejący plik lub katalog trafia do kopii zapasowej.
link() {
  local src="$DOTFILES/$1" dst="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    info "$dst już wskazuje na repo"
    return
  fi
  mkdir -p "$(dirname "$dst")"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mv "$dst" "$dst.bak-$STAMP"
    warn "stary $dst przeniesiony do $dst.bak-$STAMP"
  fi
  ln -s "$src" "$dst"
  info "$dst -> $src"
}

# npm install -g $1, jeśli nie ma jeszcze komendy $2 (patrz komentarz o prefiksie w install_tools)
npm_global() {
  local pkg="$1" bin="$2"
  if command -v "$bin" >/dev/null || [ -x "$HOME/.local/bin/$bin" ]; then return; fi
  local npm_args=(-g)
  if [ ! -w "$(npm config get prefix)/lib/node_modules" ]; then
    npm_args+=(--prefix "$HOME/.local")
  fi
  info "npm install ${npm_args[*]} $pkg"
  npm install "${npm_args[@]}" "$pkg"
}

install_tools() {
  if ! command -v brew >/dev/null; then
    warn "Brak Homebrew. Zainstaluj go ze strony https://brew.sh i uruchom skrypt ponownie."
    exit 1
  fi
  info "brew bundle"
  brew bundle --no-upgrade --file="$DOTFILES/Brewfile"

  # Node może pochodzić z nvm albo z brew; prettierd trzeba doinstalować po każdej zmianie wersji Node.
  # Node z instalatora .pkg ma globalny prefix /usr/local należący do roota: wtedy zamiast sudo
  # instalujemy do ~/.local (binarka ląduje w ~/.local/bin, które ensure_path dodaje do PATH).
  # ccusage: zużycie Claude Code na pasku statusu Claude'a (statusLine w setup_claude); globalnie, bo pasek
  # odświeża się często, a npx za każdym razem by go spowalniał.
  if command -v npm >/dev/null; then
    npm_global @fsouza/prettierd prettierd
    npm_global ccusage ccusage
  else
    warn "Brak npm: zainstaluj Node (nvm albo 'brew install node'), potem 'npm install -g @fsouza/prettierd ccusage'"
  fi

  # Rust przez rustup; instalator dopisuje ~/.cargo/env do ~/.zshenv, więc cargo widzi każdy zsh
  if ! command -v cargo >/dev/null && [ ! -x "$HOME/.cargo/bin/cargo" ]; then
    info "Rust (rustup)"
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  fi

  if ! command -v claude >/dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
    info "Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash
  fi
}

# Claude Code ląduje w ~/.local/bin. Ścieżka musi być w ~/.zprofile, nie w ~/.zshrc:
# Ctrl+a a w WezTermie uruchamia "zsh -lc claude", a taki shell nie czyta ~/.zshrc.
ensure_path() {
  local line='export PATH="$HOME/.local/bin:$PATH"'
  if ! grep -qF "$line" "$HOME/.zprofile" 2>/dev/null; then
    printf '\n# Claude Code (natywny instalator)\n%s\n' "$line" >> "$HOME/.zprofile"
    info "~/.local/bin dopisane do PATH w ~/.zprofile"
  fi
  # Homebrew też musi być w ~/.zprofile (samo ~/.zshrc nie wystarczy): Ctrl+a m uruchamia "zsh -lc btop"
  local brew_bin
  brew_bin="$(command -v brew || true)"
  if [ -n "$brew_bin" ] && ! grep -qF 'brew shellenv' "$HOME/.zprofile" 2>/dev/null; then
    printf '\n# Homebrew (btop i inne narzędzia z brew w shellach logowania)\neval "$(%s shellenv)"\n' "$brew_bin" >> "$HOME/.zprofile"
    info "Homebrew dopisany do PATH w ~/.zprofile"
  fi
}

# btop sam zapisuje cały btop.conf przy wyjściu, więc w repo jest tylko motyw (link do themes/),
# a w btop.conf ustawiamy go jedną linią. Tło przezroczyste, żeby było tłem WezTerma.
setup_btop() {
  local conf="$HOME/.config/btop/btop.conf"
  if [ ! -f "$conf" ]; then
    printf 'color_theme = "custom"\ntheme_background = False\n' > "$conf"
    info "$conf z motywem custom"
  elif ! grep -q '^color_theme = "custom"' "$conf"; then
    sed -i '' -e 's/^color_theme = .*/color_theme = "custom"/' -e 's/^theme_background = .*/theme_background = False/' "$conf"
    info "btop: ustawiony motyw custom"
  fi
}

# Claude Code, dopisywane do ~/.claude/settings.json bez ruszania reszty ustawień (drugi raz nic nie dubluje):
# - hooki: gdy Claude skończy albo czeka, a ty jesteś gdzie indziej, WezTerm pokazuje powiadomienie
#   i znacznik na pasku (wezterm/claude-notify.sh, wezterm/attention.lua);
# - pasek statusu z ccusage: model, koszt sesji / dnia / 5-godzinnego okna, czas do jego końca, kontekst.
#   Własnego statusLine nie nadpisuje.
setup_claude() {
  local settings="$HOME/.claude/settings.json" script="$HOME/.config/wezterm/claude-notify.sh"
  if ! command -v jq >/dev/null; then
    warn "Brak jq: ustawienia Claude Code pominięte (brew install jq)"
    return
  fi
  mkdir -p "$HOME/.claude"
  [ -s "$settings" ] || echo '{}' > "$settings"
  local merged
  merged="$(jq --arg done "\"$script\" done" --arg wait "\"$script\" waiting" '
    def add(event; cmd):
      .hooks[event] = ((.hooks[event] // []) as $list
        | if any($list[]?.hooks[]?; .command == cmd) then $list
          else $list + [{ hooks: [{ type: "command", command: cmd, async: true }] }] end);
    add("Stop"; $done) | add("Notification"; $wait)
    | .statusLine //= { type: "command", command: "ccusage statusline", padding: 0 }' "$settings")" || {
    warn "$settings nie jest poprawnym JSON-em: ustawienia Claude Code pominięte"
    return
  }
  if [ "$merged" != "$(jq . "$settings")" ]; then
    cp "$settings" "$settings.bak-$STAMP"
    printf '%s\n' "$merged" > "$settings"
    info "Hooki i pasek statusu Claude Code w $settings (kopia: $settings.bak-$STAMP)"
  fi
}

install_plugins() {
  info "Wtyczki Neovima według lazy-lock.json"
  nvim --headless "+Lazy! restore" +qa
}

link nvim "$HOME/.config/nvim"
link wezterm "$HOME/.config/wezterm"
link btop/themes "$HOME/.config/btop/themes"
setup_btop
setup_claude
ensure_path

if [ "${1:-}" != "--links" ]; then
  install_tools
  install_plugins
fi

info "Gotowe. Otwórz WezTerma (albo przeładuj go: Ctrl+a R) i uruchom nvim, potem :Doctor"
