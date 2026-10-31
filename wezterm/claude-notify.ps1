# Claude Code hook on Windows (Stop and Notification, added to ~/.claude/settings.json by install.ps1).
# Same as claude-notify.sh: saves the status for the WezTerm pane Claude runs in.
#
#   claude-notify.ps1 done      Claude finished its answer
#   claude-notify.ps1 waiting   waiting for permission or an answer

param([string]$Status)

$null = $input | Out-String # the hook data (JSON) on stdin is not needed
if (-not $env:WEZTERM_PANE) { exit 0 } # Claude outside WezTerm
$dir = Join-Path $HOME '.cache\wezterm-claude'
New-Item -ItemType Directory -Force $dir | Out-Null
Set-Content -Path (Join-Path $dir $env:WEZTERM_PANE) -Value $Status -NoNewline
exit 0
