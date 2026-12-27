#!/bin/sh
# Claude Code hook (added to ~/.claude/settings.json by install.sh). Saves what Claude is doing in the WezTerm
# pane it runs in: the file ~/.cache/wezterm-claude/<pane id> holds "<state> <unix time>". attention.lua colors
# the tab by it and shows a notification when Claude finished or waits while you look elsewhere.
#
#   claude-notify.sh working   a prompt was sent / a tool ran (UserPromptSubmit, PostToolUse)
#   claude-notify.sh waiting   waiting for permission or an answer (PermissionRequest, Notification, AskUserQuestion)
#   claude-notify.sh done      finished its answer (Stop, StopFailure)
#   claude-notify.sh reset     no state: a session started, also after /clear or compacting (SessionStart)
#   claude-notify.sh end       the session ended: no state, and no /ticket ticket on the tab (SessionEnd)

cat >/dev/null # the hook data (JSON) on stdin is not needed
[ -n "$WEZTERM_PANE" ] || exit 0 # Claude outside WezTerm
dir="$HOME/.cache/wezterm-claude"
file="$dir/$WEZTERM_PANE"
case "$1" in
  reset) rm -f "$file" ;;
  end) rm -f "$file" "$file.ticket" ;; # .ticket: written by the /ticket skill for this pane
  working | waiting | done)
    # PostToolUse runs after every tool: nothing to write when Claude is already working
    [ "$1" = working ] && grep -q '^working' "$file" 2>/dev/null && exit 0
    mkdir -p "$dir" || exit 0
    # Through a temporary file, so WezTerm never reads a half-written one (it skips names that are not numbers)
    printf '%s %s\n' "$1" "$(date +%s)" > "$file.tmp" && mv -f "$file.tmp" "$file"
    ;;
esac
exit 0
