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
  if command -v npm >/dev/null; then
    if ! command -v prettierd >/dev/null && [ ! -x "$HOME/.local/bin/prettierd" ]; then
      local npm_args=(-g)
      if [ ! -w "$(npm config get prefix)/lib/node_modules" ]; then
        npm_args+=(--prefix "$HOME/.local")
      fi
      info "npm install ${npm_args[*]} @fsouza/prettierd"
      npm install "${npm_args[@]}" @fsouza/prettierd
    fi
  else
    warn "Brak npm: zainstaluj Node (nvm albo 'brew install node'), potem 'npm install -g @fsouza/prettierd'"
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
}

install_plugins() {
  info "Wtyczki Neovima według lazy-lock.json"
  nvim --headless "+Lazy! restore" +qa
}

link nvim "$HOME/.config/nvim"
link wezterm "$HOME/.config/wezterm"

if [ "${1:-}" != "--links" ]; then
  install_tools
  ensure_path
  install_plugins
fi

info "Gotowe. Otwórz WezTerma (albo przeładuj go: Ctrl+a R) i uruchom nvim, potem :Doctor"
