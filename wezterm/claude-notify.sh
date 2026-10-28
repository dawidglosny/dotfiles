#!/bin/sh
# Hook Claude Code (Stop i Notification, wpisany do ~/.claude/settings.json przez install.sh).
# Ustawia zmienną claude_status w panelu WezTerma, w którym działa Claude (OSC 1337 SetUserVar,
# jak :Sticker w Neovimie). attention.lua pokazuje wtedy powiadomienie i znacznik na pasku, jeśli
# akurat nie patrzysz na ten panel.
#
#   claude-notify.sh done      Claude skończył odpowiedź
#   claude-notify.sh waiting   czeka na zgodę albo odpowiedź

cat >/dev/null # dane hooka (JSON) na stdin nie są potrzebne
[ -n "$WEZTERM_PANE" ] || exit 0 # Claude poza WezTermem

# Znacznik czasu po #, żeby każde wywołanie zmieniało wartość zmiennej, także dwa razy "done" z rzędu
value=$(printf '%s#%s' "$1" "$(date +%s)" | base64)
osc=$(printf '\033]1337;SetUserVar=claude_status=%s\007' "$value")

# Terminal Claude'a: zwykle /dev/tty, a gdy hook nie ma terminala sterującego, tty panelu z wezterm cli
if ! { printf '%s' "$osc" > /dev/tty; } 2>/dev/null; then
  tty=$(wezterm cli list --format json 2>/dev/null \
    | jq -r --argjson id "$WEZTERM_PANE" '.[] | select(.pane_id == $id) | .tty_name' 2>/dev/null)
  [ -n "$tty" ] && [ -w "$tty" ] && printf '%s' "$osc" > "$tty"
fi
exit 0
