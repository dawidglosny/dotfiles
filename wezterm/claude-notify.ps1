# Claude Code hook on Windows (added to ~/.claude/settings.json by install.ps1).
# Same as claude-notify.sh: saves "<state> <unix time>" for the WezTerm pane Claude runs in.
#
#   claude-notify.ps1 working | waiting | done | reset | end

param([string]$State)

$null = $input | Out-String # the hook data (JSON) on stdin is not needed
if (-not $env:WEZTERM_PANE) { exit 0 } # Claude outside WezTerm
$dir = Join-Path $HOME '.cache\wezterm-claude'
$file = Join-Path $dir $env:WEZTERM_PANE
if ($State -eq 'reset') {
    Remove-Item -Force -ErrorAction SilentlyContinue $file
    exit 0
}
if ($State -eq 'end') {
    Remove-Item -Force -ErrorAction SilentlyContinue $file, "$file.ticket" # .ticket: written by the /ticket skill
    exit 0
}
if ($State -notin @('working', 'waiting', 'done')) { exit 0 }
# PostToolUse runs after every tool: nothing to write when Claude is already working
if ($State -eq 'working' -and (Test-Path $file) -and ((Get-Content $file -Raw) -match '^working')) { exit 0 }
New-Item -ItemType Directory -Force $dir | Out-Null
# Through a temporary file, so WezTerm never reads a half-written one (it skips names that are not numbers)
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
Set-Content -Path "$file.tmp" -Value "$State $now" -NoNewline
Move-Item -Force "$file.tmp" $file
exit 0
