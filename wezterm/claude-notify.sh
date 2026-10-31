#!/bin/sh
# Claude Code hook (Stop and Notification, added to ~/.claude/settings.json by install.sh).
# Saves the status for the WezTerm pane Claude runs in; attention.lua then shows a notification
# and a marker in the tab bar if you are not looking at that pane.
#
#   claude-notify.sh done      Claude finished its answer
#   claude-notify.sh waiting   waiting for permission or an answer

cat >/dev/null # the hook data (JSON) on stdin is not needed
[ -n "$WEZTERM_PANE" ] || exit 0 # Claude outside WezTerm
dir="$HOME/.cache/wezterm-claude"
mkdir -p "$dir" && printf '%s\n' "$1" > "$dir/$WEZTERM_PANE"
exit 0
