#!/usr/bin/env bash
# Setup on macOS: tools from the Brewfile, symlinks to the configs, Neovim plugins.
# Safe to run repeatedly: anything already in place is skipped.
#
#   ./install.sh            everything
#   ./install.sh --links    only the symlinks (no brew or npm)

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"

info() { printf '\033[34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m!!\033[0m  %s\n' "$*"; }

# Links $1 (from the repo) as $2. An existing file or directory is moved to a backup.
link() {
  local src="$DOTFILES/$1" dst="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    info "$dst already points to the repo"
    return
  fi
  mkdir -p "$(dirname "$dst")"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mv "$dst" "$dst.bak-$STAMP"
    warn "old $dst moved to $dst.bak-$STAMP"
  fi
  ln -s "$src" "$dst"
  info "$dst -> $src"
}

# npm install -g $1 unless the command $2 already exists (see the comment about the prefix in install_tools)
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
    warn "Homebrew is missing. Install it from https://brew.sh and run the script again."
    exit 1
  fi
  info "brew bundle"
  brew bundle --no-upgrade --file="$DOTFILES/Brewfile"

  # Node can come from nvm or brew; prettierd has to be reinstalled after every Node version change.
  # Node from the .pkg installer has a global prefix /usr/local owned by root: then instead of sudo
  # we install into ~/.local (the binary lands in ~/.local/bin, which ensure_path adds to PATH).
  if command -v npm >/dev/null; then
    npm_global @fsouza/prettierd prettierd
  else
    warn "npm is missing: install Node (nvm or 'brew install node'), then 'npm install -g @fsouza/prettierd'"
  fi

  # Rust via rustup; the installer appends ~/.cargo/env to ~/.zshenv, so every zsh sees cargo
  if ! command -v cargo >/dev/null && [ ! -x "$HOME/.cargo/bin/cargo" ]; then
    info "Rust (rustup)"
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  fi

  if ! command -v claude >/dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
    info "Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash
  fi
}

# Claude Code lands in ~/.local/bin. The path must be in ~/.zprofile, not in ~/.zshrc:
# Ctrl+a a in WezTerm runs "zsh -lc claude", and such a shell does not read ~/.zshrc.
ensure_path() {
  local line='export PATH="$HOME/.local/bin:$PATH"'
  if ! grep -qF "$line" "$HOME/.zprofile" 2>/dev/null; then
    printf '\n# Claude Code (native installer)\n%s\n' "$line" >> "$HOME/.zprofile"
    info "~/.local/bin added to PATH in ~/.zprofile"
  fi
  # Homebrew must be in ~/.zprofile too (~/.zshrc alone is not enough): Ctrl+a M runs "zsh -lc btop"
  local brew_bin
  brew_bin="$(command -v brew || true)"
  if [ -n "$brew_bin" ] && ! grep -qF 'brew shellenv' "$HOME/.zprofile" 2>/dev/null; then
    printf '\n# Homebrew (btop and other brew tools in login shells)\neval "$(%s shellenv)"\n' "$brew_bin" >> "$HOME/.zprofile"
    info "Homebrew added to PATH in ~/.zprofile"
  fi
}

# btop writes the whole btop.conf itself on exit, so the repo only has the theme (a link to themes/),
# and btop.conf gets it with a single line. Transparent background, so it uses the WezTerm background.
setup_btop() {
  local conf="$HOME/.config/btop/btop.conf"
  if [ ! -f "$conf" ]; then
    printf 'color_theme = "custom"\ntheme_background = False\n' > "$conf"
    info "$conf with the custom theme"
  elif ! grep -q '^color_theme = "custom"' "$conf"; then
    sed -i '' -e 's/^color_theme = .*/color_theme = "custom"/' -e 's/^theme_background = .*/theme_background = False/' "$conf"
    info "btop: custom theme set"
  fi
}

# Claude Code, added to ~/.claude/settings.json without touching the other settings (a second run changes nothing):
# - hooks: Claude's state per WezTerm pane (working / waiting / done) for the tab colors, the counts in the bar and
#   notifications (wezterm/claude-notify.sh, wezterm/attention.lua). Hooks from older versions of this script
#   are replaced;
# - status line: model, context, 5-hour and weekly limits (claude/statusline.sh). It replaces the old
#   "ccusage statusline"; any other statusLine of your own is not overwritten.
setup_claude() {
  local settings="$HOME/.claude/settings.json" script="$HOME/.config/wezterm/claude-notify.sh"
  local statusline="$DOTFILES/claude/statusline.sh"
  if ! command -v jq >/dev/null; then
    warn "jq is missing: Claude Code settings skipped (brew install jq)"
    return
  fi
  mkdir -p "$HOME/.claude"
  [ -s "$settings" ] || echo '{}' > "$settings"
  local merged
  merged="$(jq --arg script "$script" --arg statusline "$statusline" '
    # event, matcher (or null), state for claude-notify.sh
    [ ["SessionStart", null, "reset"], ["SessionEnd", null, "end"],
      ["UserPromptSubmit", null, "working"], ["PostToolUse", null, "working"],
      ["PermissionRequest", null, "waiting"], ["PreToolUse", "AskUserQuestion", "waiting"],
      ["Notification", "permission_prompt|elicitation_dialog", "waiting"],
      ["Stop", null, "done"], ["StopFailure", null, "done"] ] as $spec
    | def ours: any(.hooks[]?; (.command // "") | contains("claude-notify"));
    .hooks = ((.hooks // {}) | map_values(map(select(ours | not))) | with_entries(select(.value | length > 0)))
    | reduce $spec[] as [$event, $matcher, $state] (.;
        .hooks[$event] += [(if $matcher then { matcher: $matcher } else {} end)
          + { hooks: [{ type: "command", command: "\"\($script)\" \($state)", async: true }] }])
    | if (.statusLine.command // "ccusage statusline") | test("^ccusage statusline")
      then .statusLine = { type: "command", command: "\"\($statusline)\"", padding: 0 } else . end
  ' "$settings")" || {
    warn "$settings is not valid JSON: Claude Code settings skipped"
    return
  }
  if [ "$merged" != "$(jq . "$settings")" ]; then
    cp "$settings" "$settings.bak-$STAMP"
    printf '%s\n' "$merged" > "$settings"
    info "Claude Code hooks and status line in $settings (backup: $settings.bak-$STAMP)"
  fi
}

install_plugins() {
  info "Neovim plugins pinned by lazy-lock.json"
  nvim --headless "+Lazy! restore" +qa
}

link nvim "$HOME/.config/nvim"
link wezterm "$HOME/.config/wezterm"
link btop/themes "$HOME/.config/btop/themes"
link claude/skills/ticket "$HOME/.claude/skills/ticket" # /ticket: from a ticket to a draft PR/MR
setup_btop
setup_claude
ensure_path

if [ "${1:-}" != "--links" ]; then
  install_tools
  install_plugins
fi

info "Done. Open WezTerm (or reload it: Ctrl+a R) and run nvim, then :Doctor"
