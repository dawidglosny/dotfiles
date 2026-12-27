#!/bin/sh
# Claude Code status line (statusLine in ~/.claude/settings.json, set by install.sh). Everything comes from the JSON
# Claude Code passes on stdin, so no transcript parsing and no npm package:
#
#   Opus (high) · ctx 45% · 5h 23% 2h10m · 7d 61%
#
#   ctx   context used, counted to the auto-compact point: yellow from 60%, red from 80%
#   5h    the 5-hour limit and the time until it resets; ⇡ when you use it faster than time passes
#         (e.g. 50% used one hour into the window)
#   7d    the weekly limit, only from 50% (until then it does not matter)
#   $     session cost, only without a Pro/Max subscription (no limits then, you pay per token)
#
# Limits appear after the first answer in a session. Colors: green / yellow from 70% / red from 90%.
# Test: echo '{"model":{"display_name":"Opus"}}' | ./statusline.sh

exec jq -rj --arg e "$(printf '\033')" '
  def color($code; $s): "\($e)[\($code)m\($s)\($e)[0m";
  def dim($s): color("2"; $s);
  def level($p; $warn; $bad): if $p >= $bad then "31" elif $p >= $warn then "33" else "32" end;
  def pct($p): "\($p | floor)%";
  def left($t): ($t - now | floor) as $s
    | if $s <= 0 then "" elif $s < 3600 then " \($s / 60 | floor)m"
      else " \($s / 3600 | floor)h\(($s % 3600) / 60 | floor)m" end;

  (.rate_limits // {}) as $limits
  | [
      ((.model.display_name // "?") + (if .effort.level then dim(" (\(.effort.level))") else "" end)),

      (.context_window.used_percentage // empty
        | color(level(.; 60; 80); "ctx \(pct(.))")),

      ($limits.five_hour // empty
        | .used_percentage as $p
        | (100 * (1 - (.resets_at - now) / 18000)) as $elapsed
        | color(level($p; 70; 90); "5h \(pct($p))")
          + (if $p > $elapsed + 10 and $p >= 30 then color("33"; " ⇡") else "" end)
          + dim(left(.resets_at))),

      ($limits.seven_day // empty
        | select(.used_percentage >= 50)
        | color(level(.used_percentage; 70; 90); "7d \(pct(.used_percentage))")),

      (if $limits == {} and (.cost.total_cost_usd // 0) > 0
        then dim("$\(.cost.total_cost_usd * 100 | round / 100)") else empty end)
    ]
  | join(dim(" · "))
'
