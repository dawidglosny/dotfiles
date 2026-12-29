#!/bin/sh
# Checks `ticket dash` (the terminal version and --web) on made-up state: tickets in the right columns, stage times, findings, the diff of a worktree,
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

export XDG_STATE_HOME="$tmp/state" HOME="$tmp/home" TICKET_GLOBAL_CONFIG="$tmp/no-global.json"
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

"$here/bin/ticket" dash --web --dump > "$tmp/state.json"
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

# The terminal version: one frame as text, then the keys in a pseudo-terminal
frame="$(python3 "$here/dash/tui.py" --once 150x40 --select shop/1234)"
for want in 'ticket.dash' '│ agent review (1)' '> ○ #1234 review' '!! WARNING #1240 changes the same files: orders.rb' \
  '+2   -0   orders.rb  #1240' '→ fixed: 9c1d7aa' 'live ▶ 10/10' ' NORMAL '; do
  printf '%s\n' "$frame" | grep -qF -- "$want" || fail "terminal frame has no '$want':
$frame"
done
[ "$(printf '%s\n' "$frame" | wc -l | tr -d ' ')" = 40 ] || fail "terminal frame is not 40 rows"
python3 "$here/dash/tui.py" --once 70x14 > /dev/null || fail "terminal frame on a small terminal"
# ? lists all the keys over the screen, also on a small terminal; a long question in the log is wrapped, not cut
python3 - "$here/dash" <<'PY' || fail "the keys, a long question (see above)"
import sys
sys.path.insert(0, sys.argv[1])
sys.argv = sys.argv[:1]
import tui
snap, view = tui.snapshot(), tui.View()
view.sel = "shop/1234"
text = lambda w, h: "\n".join("".join(t for t, _ in r) for r in tui.frame(snap, view, w, h))  # noqa: E731
t = next(t for t in snap["tickets"] if t["key"] == view.sel)
t["events"].append({"ts": "2026-01-01T10:00:00Z", "type": "question", "text": "word " * 60 + "THE-END"})
assert "THE-END" in text(150, 45), text(150, 45)
view.archived = True
shown = "\n".join("".join(t for t, _ in r) for r in tui.frame(snap, view, 150, 40, tui.Mine()))
assert "Old one" in shown, shown
view.archived = False
# The ticket screen: the way of the run with the way back and the time blocked, and the stages ahead
at = lambda m, kind, **more: {"ts": f"2026-01-01T10:{m:02d}:00Z", "type": kind, **more}  # noqa: E731
run = dict(t, stage="implement", agent="working", events=[
    at(0, "start"), at(1, "stage", name="implement"), at(2, "test"), at(3, "test"), at(5, "stage", name="blocked", reason="a"),
    at(6, "stage", name="blocked", reason="b"), at(9, "stage", name="implement")])
now = tui.epoch("2026-01-01T10:10:00Z")
assert [(v["name"], v["seconds"]) for v in tui.visits(run, now)] == [("implement", 240), ("blocked", 240), ("implement", 60)]
path = "\n".join("".join(x for x, _ in row) for row in tui.flow_path(run, snap["stages"], now, 120, 0))
for want in ("✓ implement ─", "✗ blocked ─", "● implement ≈", "· review ─", "· done", "2 tests"):
    assert want in path, (want, path)
# h and l go through its visits: the history scrolls to the heading of the picked one
class Tk:
    data, history, errors, loading, target = {}, [], {}, False, ("/x", "1234", "shop", "")
    status_names = lambda self: []  # noqa: E731
run["events"] += [at(9, "note", text=f"note {n}") for n in range(60)]
view.detail = tui.Detail(Tk.target)
view.detail.ticket = Tk()
view.agent_of = lambda *a: run
def top():
    text(150, 45)
    return view.detail.shown["right"][0], view.detail.anchors
assert len(top()[1]) == 3
view.detail.step_by(-1)
first, anchors = top()
assert view.detail.step == 1 and first == anchors[1], (first, anchors)
view.detail.step_by(-5)
assert view.detail.step == 0 and top()[0] == anchors[0]
view.detail.scroll_by(1)
assert view.detail.step is None and top()[0] == anchors[0] + 1
view.detail = None
del view.agent_of
# Once no agent works or needs you, no flow
for x in snap["tickets"]:
    x["stage"], x["agent"] = "done", ""
assert "flow ·" not in text(150, 50), text(150, 50)
view.help = True
for size in ((150, 45), (70, 24)):
    assert "any key closes" in text(*size) and "the web page" in text(*size), text(*size)
PY
# The flow above the board: a lane per open ticket (1251 waits for you, 1234's agent works on towards mr), the
# newest events under it; on a tall terminal all of them, on a short one the newest; none on a small one
tall="$(python3 "$here/dash/tui.py" --once 160x50 --select shop/1234)"
for want in '╭─flow · 2 active' 'intake ' ' done ' '·─────────────────?' '#1251 Walidacja NIP                needs you' \
  '────────●≈∼~∼≈' '> #1234 Eksport' '#1234  ● finding_answer F1 · fixed'; do
  printf '%s\n' "$tall" | grep -qF -- "$want" || fail "the flow has no '$want':
$tall"
done
feed() { printf '%s\n' "$1" | grep -cE '^│ [0-9]{2}:[0-9]{2}  #' || true; }
[ "$(feed "$tall")" = 3 ] && [ "$(feed "$frame")" = 1 ] || fail "the flow's events: $(feed "$tall") tall, $(feed "$frame") short"
python3 "$here/dash/tui.py" --once 70x24 | grep -qF 'flow' && fail "the flow on a small terminal"
TERM=xterm-256color python3 - "$here/dash/tui.py" <<'PY' || fail "terminal keys (see above)"
import fcntl, os, pty, re, select, struct, sys, termios, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.executable, [sys.executable, sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 150, 0, 0))
out = b""
def read(seconds):
    global out
    end = time.time() + seconds
    while time.time() < end:
        if select.select([fd], [], [], 0.1)[0]:
            try:
                out += os.read(fd, 65536)
            except OSError:
                return
read(2)
# d on #1234: its short diff stays in less until q (less quitting by itself would leave that q to the dashboard)
for key in b"jdq[[fa?j":
    os.write(fd, bytes([key]))
    read(1 if key in b"dq" else 0.4)
os.write(fd, b"q")
read(1)
_, status = os.waitpid(pid, 0)
text = re.sub(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-Za-z]|\x1b[=>]", b"", out).decode("utf-8", "replace")
missing = [w for w in ("REPLAY", "repo: shop", "+archived", "Old one") if w not in text]
assert not missing and status == 0, (missing, status)
PY

"$here/bin/ticket" dash --web --port "$port" --no-open > "$tmp/server.log" 2>&1 &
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

# x closes a run: done, logged from the dashboard; its worktree goes only when that loses nothing (merged or
# pushed, nothing uncommitted), and only after a second y; the tracker is not asked
git init -q --bare "$tmp/origin.git"
git -C "$tmp/shop" remote add origin "$tmp/origin.git" && git -C "$tmp/shop" push -q origin main
git -C "$tmp/shop" worktree add -q -b feature/1300-done "$tmp/shop/.claude/worktrees/ticket-1300" main
ev 1300 '"type":"start","tracker":"redmine","title":"Merged one"'
ev 1300 "\"type\":\"branch\",\"name\":\"feature/1300-done\",\"base\":\"main\",\"path\":\"$tmp/shop/.claude/worktrees/ticket-1300\""
echo implement > "$root/1300/stage"
python3 - "$here/dash" "$tmp/shop" <<'PY' || fail "x: closing runs (see above)"
import sys; sys.path.insert(0, sys.argv[1]); root = sys.argv[2]; sys.argv = sys.argv[:1]
from tui import close_run
from server import snapshot
t = lambda tid: {x["id"]: x for x in snapshot()["tickets"]}[tid]  # noqa: E731
asked = []
def yes(q): asked.append(q); return True
def no(q): asked.append(q); return False

assert close_run(t("1251"), root, no) == "close cancelled" and t("1251")["stage"] == "clarify"
said = close_run(t("1251"), root, yes)  # no worktree: done is the end, archived
assert said == "#1251 closed" and t("1251")["archived"], said
assert t("1251")["events"][-1].get("by") == "dashboard" and "pane" not in t("1251")["events"][-1]

said = close_run(t("1234"), root, yes)  # an agent works on it, its commit is not pushed: off the board, worktree stays
assert "an agent is on it (working)" in asked[-1], asked
assert said.startswith("#1234 closed; its worktree stays: commits not pushed"), said
assert t("1234")["stage"] == "done" and t("1234")["archived"] and t("1234")["worktree"]

asked.clear()
said = close_run(t("1300"), root, yes)  # its HEAD is in origin/main: removed after the second y
assert len(asked) == 2 and "remove its worktree" in asked[1] and "feature/1300-done stays" in asked[1], asked
assert said == "#1300 closed and its worktree removed" and t("1300")["archived"], said
PY
# a run that is done but not closed (its MR in review) is taken off the board by x too; a new start brings it back
TS=2026-12-28T10:00:00Z ev 1234 '"type":"start","tracker":"redmine","title":"Eksport zamówień do CSV"'
python3 - "$here/dash" "$tmp/shop" <<'PY' || fail "x: a done run (see above)"
import sys; sys.path.insert(0, sys.argv[1]); root = sys.argv[2]; sys.argv = sys.argv[:1]
from tui import close_run
from server import snapshot
t = lambda tid: {x["id"]: x for x in snapshot()["tickets"]}[tid]  # noqa: E731
assert t("1234")["stage"] == "done" and not t("1234")["archived"], "a new start should bring it back"
asked = []
assert close_run(t("1234"), root, lambda q: asked.append(q) or False) == "close cancelled"
assert asked == ["take #1234 off the board? (its run is done; the tracker stays as it is) y/N "], asked
said = close_run(t("1234"), root, lambda q: True)
assert said.startswith("#1234 closed; its worktree stays") and t("1234")["archived"], said
PY
git -C "$tmp/shop" rev-parse -q --verify feature/1300-done >/dev/null || fail "x removed the branch too"

if [ "${KEEP:-}" = 1 ]; then
  printf 'ticket.dash test server: http://127.0.0.1:%s/ (pid %s, state %s)\n' "$port" "$pid" "$tmp"
else
  printf 'ticket dash: ok\n'
fi
