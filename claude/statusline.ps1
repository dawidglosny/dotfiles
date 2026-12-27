# Claude Code status line on Windows (statusLine in ~/.claude/settings.json, set by install.ps1).
# Same as statusline.sh, which describes every part:  Opus (high) · ctx 45% · 5h 23% 2h10m · 7d 61%

$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$data = [Console]::In.ReadToEnd() | ConvertFrom-Json
$e = [char]27
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

function Color($code, $text) { "$e[${code}m$text$e[0m" }
function Dim($text) { Color 2 $text }
function Level($p, $warn, $bad) { if ($p -ge $bad) { 31 } elseif ($p -ge $warn) { 33 } else { 32 } }
function Pct($p) { "$([math]::Floor($p))%" }
function Left($t) {
    $s = [math]::Floor($t - $now)
    if ($s -le 0) { '' }
    elseif ($s -lt 3600) { " $([math]::Floor($s / 60))m" }
    else { " $([math]::Floor($s / 3600))h$([math]::Floor(($s % 3600) / 60))m" }
}

$model = if ($data.model.display_name) { $data.model.display_name } else { '?' }
if ($data.effort.level) { $model += Dim " ($($data.effort.level))" }
$parts = @($model)

$ctx = $data.context_window.used_percentage
if ($null -ne $ctx) { $parts += Color (Level $ctx 60 80) "ctx $(Pct $ctx)" }

$five = $data.rate_limits.five_hour
if ($five) {
    $p = $five.used_percentage
    $elapsed = 100 * (1 - ($five.resets_at - $now) / 18000)
    $text = Color (Level $p 70 90) "5h $(Pct $p)"
    if ($p -gt $elapsed + 10 -and $p -ge 30) { $text += Color 33 ' ⇡' }
    $parts += $text + (Dim (Left $five.resets_at))
}

$week = $data.rate_limits.seven_day
if ($week -and $week.used_percentage -ge 50) {
    $parts += Color (Level $week.used_percentage 70 90) "7d $(Pct $week.used_percentage)"
}

if (-not $data.rate_limits -and $data.cost.total_cost_usd -gt 0) {
    $parts += Dim ('$' + [math]::Round($data.cost.total_cost_usd, 2))
}

[Console]::Out.Write($parts -join (Dim ' · '))
