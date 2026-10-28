# Hook Claude Code na Windowsie (Stop i Notification, wpisany do ~/.claude/settings.json przez install.ps1).
# To samo co claude-notify.sh: zapisuje status dla panelu WezTerma, w którym działa Claude.
#
#   claude-notify.ps1 done      Claude skończył odpowiedź
#   claude-notify.ps1 waiting   czeka na zgodę albo odpowiedź

param([string]$Status)

$null = $input | Out-String # dane hooka (JSON) na stdin nie są potrzebne
if (-not $env:WEZTERM_PANE) { exit 0 } # Claude poza WezTermem
$dir = Join-Path $HOME '.cache\wezterm-claude'
New-Item -ItemType Directory -Force $dir | Out-Null
Set-Content -Path (Join-Path $dir $env:WEZTERM_PANE) -Value $Status -NoNewline
exit 0
