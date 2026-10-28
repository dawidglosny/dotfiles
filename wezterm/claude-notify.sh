#!/bin/sh
# Hook Claude Code (Stop i Notification, wpisany do ~/.claude/settings.json przez install.sh).
# Zapisuje status dla panelu WezTerma, w którym działa Claude; attention.lua pokazuje wtedy powiadomienie
# i znacznik na pasku, jeśli akurat nie patrzysz na ten panel.
#
#   claude-notify.sh done      Claude skończył odpowiedź
#   claude-notify.sh waiting   czeka na zgodę albo odpowiedź

cat >/dev/null # dane hooka (JSON) na stdin nie są potrzebne
[ -n "$WEZTERM_PANE" ] || exit 0 # Claude poza WezTermem
dir="$HOME/.cache/wezterm-claude"
mkdir -p "$dir" && printf '%s\n' "$1" > "$dir/$WEZTERM_PANE"
exit 0
