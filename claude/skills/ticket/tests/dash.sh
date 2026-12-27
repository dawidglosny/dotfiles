#!/bin/sh
# Checks `ticket dash` on made-up state: tickets in the right columns, stage times, findings, the diff of a worktree,
# overlaps, a damaged log line, and that only localhost may ask. KEEP=1 leaves the server running for a look
# (prints its URL and state directory).
set -eu

here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
port="${PORT:-7349}"
pid=""
cleanup() {
  [ -n "$pid" ] && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null || true; }
  rm -rf "$tmp"
}
[ "${KEEP:-}" = 1 ] || trap cleanup EXIT

fail() { printf 'dash test: FAIL %s\n' "$*" >&2; exit 1; }

export XDG_STATE_HOME="$tmp/state" HOME="$tmp/home"
mkdir -p "$HOME/.cache/wezterm-claude"
root="$XDG_STATE_HOME/claude-ticket/shop"

# A repository with a worktree for ticket 1234 that changes two files
git init -q -b main "$tmp/shop"
git -C "$tmp/shop" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
git -C "$tmp/shop" worktree add -q -b feature/1234-csv "$tmp/shop/.claude/worktrees/ticket-1234"
wt="$tmp/shop/.claude/worktrees/ticket-1234"
printf 'a\nb\n' > "$wt/orders.rb"; printf 'x\n' > "$wt/csv.rb"
git -C "$wt" add -A && git -C "$wt" -c user.name=t -c user.email=t@t commit -q -m "Add the CSV export"

ev() { # ev <id> <json fields without braces>
  mkdir -p "$root/$1"
  printf '{"ts":"%s","repo":"shop","ticket":"%s",%s}\n' "${TS:-2026-12-27T22:00:00Z}" "$1" "$2" >> "$root/$1/events.jsonl"
}

# 1234: in review, 2 findings, a worktree, an overlap with 1240, its Claude session working in pane 7
TS=2026-12-27T22:00:00Z ev 1234 '"type":"start","tracker":"redmine","title":"Eksport zamówień do CSV","url":"https://redmine.example/issues/1234","pane":"7"'
TS=2026-12-27T22:00:00Z ev 1234 '"type":"stage","name":"intake"'
TS=2026-12-27T22:02:00Z ev 1234 '"type":"stage","name":"implement"'
TS=2026-12-27T22:02:00Z ev 1234 "\"type\":\"branch\",\"name\":\"feature/1234-csv\",\"base\":\"main\",\"path\":\"$wt\""
TS=2026-12-27T22:20:00Z ev 1234 '"type":"test","command":"bin/rspec","result":"pass","summary":"214 passed"'
TS=2026-12-27T22:30:00Z ev 1234 '"type":"stage","name":"review"'
TS=2026-12-27T22:31:00Z ev 1234 '"type":"finding","fid":"F1","severity":"high","file":"orders.rb:2","summary":"Decimal comma"'
TS=2026-12-27T22:31:00Z ev 1234 '"type":"finding","fid":"F2","severity":"low","file":"csv.rb:1","summary":"Streaming"'
TS=2026-12-27T22:32:00Z ev 1234 '"type":"finding_answer","fid":"F1","outcome":"fixed","reason":"9c1d7aa"'
TS=2026-12-27T22:33:00Z ev 1234 '"type":"review","round":"1","findings":"2"'
echo review > "$root/1234/stage"
printf '1240\torders.rb\n' > "$root/1234/overlap"
echo 'not json {' >> "$root/1234/events.jsonl"
printf 'working 1\n' > "$HOME/.cache/wezterm-claude/7"

# 1251: asks questions (clarify) -> needs you
ev 1251 '"type":"start","tracker":"redmine","title":"Walidacja NIP"'
ev 1251 '"type":"stage","name":"clarify"'
echo clarify > "$root/1251/stage"

# 1: done, its worktree gone (merged) -> archived
ev 1 '"type":"start","tracker":"github","title":"Old one"'
ev 1 '"type":"branch","name":"ticket/1-old","base":"main","path":"/nonexistent/worktree"'
ev 1 '"type":"stage","name":"done"'
echo done > "$root/1/stage"

"$here/bin/ticket" dash --dump > "$tmp/state.json"
python3 - "$tmp/state.json" <<'EOF' || fail "state JSON (see above)"
import json, sys
d = json.load(open(sys.argv[1]))
t = {x["id"]: x for x in d["tickets"]}
assert set(t) == {"1234", "1251", "1"}, t.keys()
a = t["1234"]
assert a["column"] == "review" and a["agent"] == "working" and not a["archived"], a["column"]
assert a["durations"]["implement"] == 28 * 60, a["durations"]
assert sorted(f["path"] for f in a["files"]) == ["csv.rb", "orders.rb"], a["files"]
assert [f["outcome"] for f in a["findings"]] == ["fixed", ""], a["findings"]
assert a["overlaps"] == [{"ticket": "1240", "files": ["orders.rb"]}], a["overlaps"]
assert a["title"] == "Eksport zamówień do CSV" and len(a["events"]) == 10  # the damaged line skipped
assert t["1251"]["column"] == "you"
assert t["1"]["archived"] and t["1"]["column"] == "yours"
EOF

"$here/bin/ticket" dash --port "$port" --no-open > "$tmp/server.log" 2>&1 &
pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -fs "http://127.0.0.1:$port/" -o /dev/null && break
  sleep 0.3
done
curl -fs "http://127.0.0.1:$port/" | grep -q 'ticket.dash' || fail "page not served: $(cat "$tmp/server.log")"
curl -fs "http://127.0.0.1:$port/api/state" | grep -q '"1251"' || fail "/api/state"
code="$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: evil.example' "http://127.0.0.1:$port/api/state")"
[ "$code" = 403 ] || fail "a foreign Host got $code, expected 403"
code="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/../server.py")"
[ "$code" = 404 ] || fail "path outside the page got $code"

if [ "${KEEP:-}" = 1 ]; then
  printf 'ticket.dash test server: http://127.0.0.1:%s/ (pid %s, state %s)\n' "$port" "$pid" "$tmp"
else
  printf 'ticket dash: ok\n'
fi
