#!/bin/sh
# Tests the overlap warnings of bin/ticket: two tickets in worktrees of a scratch repository that change the same
# files. Run from anywhere: claude/skills/ticket/tests/overlap.sh
set -eu
skill="$(cd "$(dirname "$0")/.." && pwd)"
ticket="$skill/bin/ticket"
tmp="$(mktemp -d)"
fake="$skill/trackers/test-fake.sh"
trap 'rm -rf "$tmp" "$fake"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" TICKET_GLOBAL_CONFIG="$tmp/no-global.json"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir -p "$HOME"
printf '#!/bin/sh\nprintf "{\\"id\\":\\"%%s\\",\\"title\\":\\"Ticket %%s\\",\\"url\\":\\"u\\"}" "$2" "$2"\n' > "$fake"

git init -q -b main "$tmp/shop"
cd "$tmp/shop"
echo a > orders.ts; echo b > cart.ts; echo c > readme.md
git add -A; git commit -qm init
for id in 12 15; do
  WEZTERM_PANE=$id "$ticket" start test-fake $id >/dev/null
  git worktree add -q ".claude/worktrees/ticket-$id" -b "ticket/$id" main
  WEZTERM_PANE=$id "$ticket" event $id branch name="ticket/$id" base=main path="$tmp/shop/.claude/worktrees/ticket-$id" >/dev/null
  WEZTERM_PANE=$id "$ticket" event $id stage name=implement >/dev/null
done
commit() { # <id> <file>…
  id=$1; shift
  (cd ".claude/worktrees/ticket-$id" && for f in "$@"; do echo "$id" >> "$f"; done && git commit -qam "change #$id" \
    && WEZTERM_PANE=$id "$ticket" event "$id" commit sha=x message=m)
}

out="$(commit 12 orders.ts readme.md)"; [ -z "$out" ] || fail "no overlap yet, got: $out"
out="$(commit 15 cart.ts)"; [ -z "$out" ] || fail "different files, got: $out"
out="$(commit 15 orders.ts readme.md)"
[ "$(printf '%s\n' "$out" | grep -c WARNING)" = 1 ] || fail "one warning for ticket 15, got: $out"
printf '%s' "$out" | grep -q 'ticket 15 and ticket 12 change the same files: orders.ts, readme.md' || fail "warning text: $out"
out="$(WEZTERM_PANE=15 "$ticket" event 15 stage name=review)"; [ -z "$out" ] || fail "warned twice: $out"

pane="$HOME/.cache/wezterm-claude"
[ "$(cat "$pane/12.ticket")" = "$(printf '12\timplement\t#15: orders.ts, readme.md')" ] || fail "pane 12: $(cat "$pane/12.ticket")"
[ "$(cat "$pane/15.ticket")" = "$(printf '15\treview\t#12: orders.ts, readme.md')" ] || fail "pane 15: $(cat "$pane/15.ticket")"
[ "$(grep -c '"type":"overlap"' "$XDG_STATE_HOME"/claude-ticket/shop/*/events.jsonl | grep -c ':1$')" = 2 ] \
  || fail "one overlap event per ticket"
grep -q '"type":"overlap","with"' "$XDG_STATE_HOME/claude-ticket/shop/12/events.jsonl" || fail "no pane on the other ticket's overlap event"

git worktree remove --force .claude/worktrees/ticket-15 # merged and cleaned up
WEZTERM_PANE=12 "$ticket" event 12 stage name=review >/dev/null
[ "$(cat "$pane/12.ticket")" = "$(printf '12\treview\t')" ] || fail "overlap kept after the other worktree went: $(cat "$pane/12.ticket")"
[ -z "$("$ticket" overlap)" ] || fail "overlap list not empty"
# ticket base: the branches on origin of the tickets this one hangs on
git init -q --bare "$tmp/origin.git"
git remote add origin "$tmp/origin.git"
for b in main feature/1200-wrzutnia feature/12000-other RM-1190 ticket/1234-own; do git push -q origin "main:refs/heads/$b"; done
printf '#!/bin/sh\nprintf %s "{\\"id\\":\\"$2\\",\\"title\\":\\"t\\",\\"url\\":\\"u\\",\\"related\\":[{\\"id\\":\\"1200\\",\\"relation\\":\\"parent\\"},{\\"id\\":\\"1300\\",\\"relation\\":\\"relates\\"},{\\"id\\":\\"1190\\",\\"relation\\":\\"blocks\\"},{\\"id\\":\\"1234\\",\\"relation\\":\\"mentioned\\"}]}"\n' '%s' > "$fake"
"$ticket" start test-fake 1234 >/dev/null
got="$("$ticket" base 1234)"
[ "$got" = "$(printf 'feature/1200-wrzutnia\tparent #1200\nRM-1190\tblocks #1190')" ] || fail "base: $got"
printf '#!/bin/sh\nprintf "{\\"id\\":\\"%%s\\",\\"title\\":\\"t\\",\\"url\\":\\"u\\"}" "$2"\n' > "$fake"
"$ticket" start test-fake 1252 >/dev/null
[ -z "$("$ticket" base 1252)" ] || fail "base without related tickets"
echo "ticket overlaps: ok"
