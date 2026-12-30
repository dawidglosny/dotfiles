#!/bin/sh
# Tests `ticket mine`, `ticket status` and `ticket comment` without a started ticket, on a GitHub repository (a fake
# gh that logs its arguments) and a Redmine one (redmine_mock.py), the "statuses" mapping in .claude/ticket.json, a
# worktree finding the main checkout's config, the global configuration (claude/ticket.local.json: hosts, repos,
# projects_dirs) under the repository's own, and the "my tickets" panel of the terminal dashboard.
set -eu

here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
port=8766
pid=""
cleanup() {
  [ -n "$pid" ] && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null || true; }
  rm -rf "$tmp"
}
trap cleanup EXIT
fail() { printf 'mine test: FAIL %s\n' "$*" >&2; exit 1; }
ticket="$here/bin/ticket"
export XDG_STATE_HOME="$tmp/state" HOME="$tmp/home" TICKET_GLOBAL_CONFIG="$tmp/global.json"
unset WEZTERM_PANE WEZTERM_UNIX_SOCKET CLAUDE_CODE_SESSION_ID CLAUDE_CONFIG_DIR REDMINE_URL REDMINE_API_KEY || true

# A fake gh: logs every call to gh.log, answers the list and the labels of issue 5
mkdir -p "$tmp/bin" "$HOME"
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in
  "search issues") printf '%s\n' '{"id":"5","title":"Dark \"mode\"","url":"https://github.com/me/site/issues/5","project":"site","status":"test","updated":"2026-12-27T10:00:00Z"}' \
    '{"id":"9","title":"Elsewhere","url":"https://github.com/me/other/issues/9","project":"other","status":"open","updated":"2026-12-20T10:00:00Z"}' ;;
  "issue list") printf '%s\n' '{"id":"5","title":"Dark \"mode\"","url":"https://github.com/me/site/issues/5","status":"test","updated":"2026-12-27T10:00:00Z"}' \
    '{"id":"7","title":"Footer","url":"https://github.com/me/site/issues/7","status":"open","updated":"2026-12-26T10:00:00Z"}' ;;
  "issue view") case "$*" in
      *state,labels*) printf '%s\n' '{"state":"OPEN","labels":["test","bug"]}' ;;
      *) printf 'test\nbug\n' ;;
    esac ;;
esac
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" GH_LOG="$tmp/gh.log"

# site: on GitHub, "review" mapped to the label "needs review"
git init -q -b main "$tmp/site"
git -C "$tmp/site" remote add origin git@github.com:me/site.git
mkdir -p "$tmp/site/.claude"
printf '{\n  "tracker": "github",\n  "statuses": {\n    "review": "needs review",\n    "test": "test"\n  }\n}\n' \
  > "$tmp/site/.claude/ticket.json"
git -C "$tmp/site" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
git -C "$tmp/site" worktree add -q -b ticket/5-dark "$tmp/site/.claude/worktrees/ticket-5"

cd "$tmp/site"
out="$("$ticket" mine)"
printf '%s\n' "$out" | grep -q '^#5        test             Dark "mode"$' || fail "mine table: $out"
[ "$(cat "$XDG_STATE_HOME/claude-ticket/site/root")" = "$(cd "$tmp/site" && pwd -P)" ] || fail "mine should remember the repository"

: > "$GH_LOG"
cd "$tmp/site/.claude/worktrees/ticket-5" # from the worktree: the config of the main checkout
"$ticket" status 5 review > /dev/null || fail "status review"
grep -qx 'issue edit 5 --remove-label test --add-label needs review' "$GH_LOG" || fail "review should swap the labels: $(cat "$GH_LOG")"
: > "$GH_LOG"
"$ticket" status 5 done > /dev/null
grep -qx 'issue close 5' "$GH_LOG" || fail "done should close: $(cat "$GH_LOG")"
: > "$GH_LOG"
"$ticket" status 5 todo > /dev/null
grep -qx 'issue edit 5 --remove-label test' "$GH_LOG" || fail "todo should take the status labels off: $(cat "$GH_LOG")"
"$ticket" status 5 'a"b' 2>/dev/null && fail "a status with a quote should be refused"
sts="$("$ticket" statuses 5)"
[ "$(printf '%s\n' "$sts" | jq -sc 'map(.name + (if .current then "*" else "" end))')" = \
  '["open","needs review","test*","in progress","review","closed"]' ] || fail "github statuses: $sts"
printf 'Ready for a look\n' > "$tmp/note.md"
said="$("$ticket" comment 5 "$tmp/note.md")" || fail "comment without a started ticket"
[ "$said" = "ticket: comment posted to #5" ] || fail "comment says: $said"
grep -q "^issue comment 5 --body-file $tmp/note.md" "$GH_LOG" || fail "comment: $(cat "$GH_LOG")"

# ticket branches: work already done on a ticket, for /ticket's branch step. A clean ticket: none; the user's branch
# once, though it is local and on origin; decoys with the id inside another number are not it
cd "$tmp/site"
git init -q --bare "$tmp/site-origin.git"
git remote set-url origin "$tmp/site-origin.git"
git push -q origin main 2>/dev/null
printf '.claude/\n' >> "$(git rev-parse --git-path info/exclude)"  # the config and worktrees: not the user's work
[ "$("$ticket" branches 77)" = "(none)	checkout=$(pwd -P)" ] || fail "branches of a clean ticket: $("$ticket" branches 77)"
git checkout -q -b feature/77-export
printf 'half\n' > export.txt && git add export.txt && git -c user.name=t -c user.email=t@t commit -q -m "export: half"
git push -q -u origin feature/77-export 2>/dev/null
git branch -q feature/770-other; git branch -q fix-177; git branch -q release/77.1; git branch -q hotfix/2026-77-1
out="$("$ticket" branches 77)"
[ "$out" = "feature/77-export	local,remote	checkout=$(pwd -P)" ] || fail "branches of a started ticket: $out"
printf 'more\n' >> export.txt
"$ticket" branches 77 | grep -q '	dirty$' || fail "branches should see uncommitted changes: $("$ticket" branches 77)"
git checkout -q export.txt
# the agent continues from the user's last commit on a branch of its own; then both are listed
git worktree add -q .claude/worktrees/ticket-77 -b ticket/77-export feature/77-export
[ "$(git -C .claude/worktrees/ticket-77 log -1 --format=%s)" = "export: half" ] || fail "the agent's branch should start at the user's commit"
out="$("$ticket" branches 77)"
printf '%s\n' "$out" | grep -q "^ticket/77-export	local	checkout=$(pwd -P)/.claude/worktrees/ticket-77$" \
  && [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 2 ] || fail "branches after the hand-over: $out"
RM_OUT="$(git branch -q RM-88-login && "$ticket" branches 88)"
printf '%s\n' "$RM_OUT" | grep -q '^RM-88-login	local	on-top-of=feature/77-export$' || fail "a tracker prefix: $RM_OUT"
"$ticket" branches '1;x' 2>/dev/null && fail "branches should refuse an odd id"
git worktree remove --force .claude/worktrees/ticket-77
git checkout -q main
git remote set-url origin git@github.com:me/site.git

# g refuses a second agent on a ticket one works on or waits for you on; a finished or stopped one can be resumed
python3 - "$here/dash" <<'PY' || fail "g with an agent on the ticket"
import sys; sys.path.insert(0, sys.argv[1]); sys.argv = sys.argv[:1]
from tui import hand_over
target = ("/nowhere", "77", "site", "")
busy = {"stage": "implement", "agent": "waiting", "pane": "3"}
said = hand_over(target, None, None, None, busy)
assert said.startswith("an agent is on #77 already (waiting, implement)") and "Enter" in said, said
stopped = dict(busy, agent=None)
try:
    hand_over(target, None, None, None, stopped)  # goes on to ask for the note: there is no screen here
except AttributeError:
    pass
else:
    raise AssertionError("a stopped agent should be resumable")
PY

# A ticket handed to an agent is on the board at once, with the new tab's pane, before the agent logs anything (a
# sandbox may keep it from writing the state); the agent's state comes from the pane: waiting -> needs you
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/wezterm.log"\necho 42\n' "$tmp" > "$tmp/bin/wezterm"
chmod +x "$tmp/bin/wezterm"
mkdir -p "$HOME/.cache/wezterm-claude" && printf 'waiting 1\n' > "$HOME/.cache/wezterm-claude/42"
WEZTERM_PANE=9 python3 - "$here/dash" "$PWD" <<'PY' || fail "a handed ticket on the board"
import sys; sys.path.insert(0, sys.argv[1]); root = sys.argv[2]; sys.argv = sys.argv[:1]
from tui import start_ticket
from server import snapshot
said = start_ticket((root, "91", "site", "https://github.com/me/site/issues/91"), "Eksport do PDF")
assert said == "/ticket 91 started in a new tab", said
t = {x["key"]: x for x in snapshot()["tickets"]}["site/91"]
assert (t["title"], t["pane"], t["agent"], t["column"], t["stage"]) == \
    ("Eksport do PDF", "42", "waiting", "you", "intake"), t
PY
grep -q "spawn --cwd $PWD -- .*claude '/ticket 91'" "$tmp/wezterm.log" || fail "spawn: $(cat "$tmp/wezterm.log")"
grep -q '^91	intake' "$HOME/.cache/wezterm-claude/42.ticket" || fail "the pane's ticket for the tab"
# Enter: the tab while its session is open; after it was closed the same conversation in a new tab, from the folder it
# belongs to (or the repository when that is gone); a run without a known session says so
rm -f "$HOME/.cache/wezterm-claude/42" "$HOME/.cache/wezterm-claude/42.ticket"
mkdir -p "$HOME/.claude/projects"
WEZTERM_PANE=9 python3 - "$here/dash" "$PWD" "$tmp/wezterm.log" <<'PY' || fail "a closed session"
import json, os, re, sys; sys.path.insert(0, sys.argv[1]); root, log = sys.argv[2:]; sys.argv = sys.argv[:1]
import tui
os.environ.pop("CLAUDE_CONFIG_DIR", None)
run = lambda: {x["key"]: x for x in tui.snapshot()["tickets"]}["site/91"]  # noqa: E731
t = run()
assert re.fullmatch(r"[0-9a-f-]{36}", t["session"]) and not tui.tab_open(t), t
assert "session is closed" in tui.next_step(t, "New", 0)[0], tui.next_step(t, "New", 0)
assert "no longer has the conversation" in tui.go_to_agent(t, root)
for cwd, folder in ((root, root), (root + "/gone", root)):
    d = os.path.join(os.path.expanduser("~/.claude/projects"), re.sub(r"[^A-Za-z0-9]", "-", cwd))
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, t["session"] + ".jsonl")
    with open(path, "w") as f:
        f.write('{"type":"summary"}\n' + json.dumps({"cwd": cwd}) + "\n")
    said = tui.go_to_agent(t, root)
    assert said == "the session of #91 opened again in a new tab", said
    last = open(log).read().strip().splitlines()[-1]
    assert f"spawn --cwd {folder} -- " in last and f"claude --resume {t['session']}" in last, last
    os.unlink(path)
    again = run()
    assert again["session"] == t["session"] and again["title"] == "Eksport do PDF" and tui.tab_open(again), again
    assert tui.go_to_agent(again, root) == "" and "activate-pane --pane-id 42" in open(log).read()
    os.unlink(tui.PANE_DIR / "42.ticket")
# WezTerm closed with the agent at work, then started again: the files left behind are not about its new panes
for name, body in (("42", "working 1"), ("42.ticket", "91\tintake\t")):
    (tui.PANE_DIR / name).write_text(body + "\n")
t = run()
assert tui.tab_open(t) and t["agent"] == "working", t
socket = log + ".sock"
open(socket, "w").close()
os.utime(socket, (2e9, 2e9))
os.environ["WEZTERM_UNIX_SOCKET"] = socket
t = run()
assert not tui.tab_open(t) and t["agent"] is None, t
assert "enter opens it again" in tui.next_step(t, "New", 0)[0]
del os.environ["WEZTERM_UNIX_SOCKET"]
for name in ("42", "42.ticket"):
    os.unlink(tui.PANE_DIR / name)
assert "older run" in tui.go_to_agent(dict(t, session=""), root)
assert "PR" not in tui.next_step(dict(t, stage="done", mr="http://x"), "Review", 0)[0]
assert "waits for your review" in tui.next_step(dict(t, stage="done", mr="http://x"), "Review", 0)[0]
PY
"$ticket" handed 91 'x;y' 2>/dev/null && fail "handed should refuse an odd pane"
rm -rf "$XDG_STATE_HOME/claude-ticket/site/91" "$tmp/bin/wezterm"

# The global configuration: repositories on gitlab.firma.test use the fake Redmine; "shop" is told to use github
# there, but its own .claude/ticket.json (redmine) wins; repos.work adds a status; projects_dirs is $tmp
cat > "$TICKET_GLOBAL_CONFIG" <<EOF
{"defaults": {"base": "develop"},
 "hosts": {"gitlab.firma.test": {"tracker": "redmine", "redmine_url": "http://127.0.0.1:$port", "statuses": {"test": "Do testu"}}},
 "repos": {"shop": {"tracker": "github"}, "work": {"statuses": {"review": "Code review"}}, "loose": {"tracker": "none"}},
 "projects_dirs": ["$tmp"]}
EOF
git init -q -b main "$tmp/work"
git -C "$tmp/work" remote add origin git@gitlab.firma.test:team/work.git
git init -q -b main "$tmp/loose"
cd "$tmp/work"
cfg="$("$ticket" config)"
printf '%s' "$cfg" | jq -e '.tracker == "redmine" and .base == "develop" and .statuses == {"test": "Do testu", "review": "Code review"}' \
  > /dev/null || fail "global config by host and name: $cfg"
cd "$tmp/site"
"$ticket" config | jq -e '.tracker == "github" and .base == "develop" and .statuses.review == "needs review"' > /dev/null \
  || fail "the repository's own file over the global one: $("$ticket" config)"

# shop: on Redmine, "test" mapped to "Do testu"
python3 -I "$here/tests/redmine_mock.py" "$port" "$tmp/put.json" &
pid=$!
sleep 1
git init -q -b main "$tmp/shop"
mkdir -p "$tmp/shop/.claude"
printf '{"tracker": "redmine", "redmine_url": "http://127.0.0.1:%s", "statuses": {"test": "Do testu"}}\n' "$port" \
  > "$tmp/shop/.claude/ticket.json"
cd "$tmp/shop"
"$ticket" config | jq -e '.tracker == "redmine"' > /dev/null || fail "the repository's tracker over repos.shop"
export REDMINE_API_KEY=test-key-123
cd "$tmp/work" # no file of its own: tracker and address from hosts
"$ticket" mine | grep -q '^#1260 ' || fail "mine through the global config: $("$ticket" mine 2>&1)"
cd "$tmp/shop"
"$ticket" mine | grep -q '^#1260     W toku           Błąd logowania$' || fail "redmine mine: $("$ticket" mine 2>&1)"
"$ticket" status 1234 test | grep -q 'ticket: #1234 -> Do testu' || fail "redmine status"
jq -e '.issue.status_id == 3' "$tmp/put.json" > /dev/null || fail "redmine status body: $(cat "$tmp/put.json")"

# view, assignees and assign without a started ticket; the preview of the dashboard
"$ticket" view 1234 | jq -e '.id == "1234" and .assignee == "Jan Kowalski"' > /dev/null || fail "view: $("$ticket" view 1234 2>&1)"
[ "$("$ticket" assignees 1234 | wc -l | tr -d ' ')" = 3 ] || fail "assignees: $("$ticket" assignees 1234 2>&1)"
"$ticket" assign 1234 5 | grep -q 'ticket: #1234 assigned to 5' || fail "assign"
"$ticket" assign 1234 2>/dev/null && fail "assign without who should fail"
screen="$(python3 "$here/dash/tui.py" --once 120x34 --ticket 1234)"
for want in '#1234 · shop' 'Dodać "eksport" zamówień do CSV' 'status   Do testu' 's → W toku · Zamknięty' \
  'assignee Anna Nowak' 'A → change' 'author   Anna Nowak' 'labels   Feature · Normal' 'Klient chce eksport.' \
  'Kolumny: id, data, kwota.' '+ attachment mockup.png' '── agent' 'no agent on it · g hands it to one' \
  'history  ◆ tracker  ● agent' '◆ Anna Nowak commented' 'Separator: średnik' '◆ status: New → W toku  Jan Kowalski' \
  '◆ assignee: Anna Nowak → Jan Kowalski' ' TICKET ' 's status · c comment · g hand to agent'; do
  printf '%s\n' "$screen" | grep -qF -- "$want" || fail "the ticket screen has no '$want':
$screen"
done
printf '%s\n' "$screen" | grep -qF 'Tajne' && fail "the ticket screen shows a private note"
printf '%s\n' "$screen" | grep -qF 'my tickets' && fail "the ticket screen should show one ticket, not a list"
[ "$(printf '%s\n' "$screen" | wc -l | tr -d ' ')" = 34 ] || fail "the ticket screen should fill 34 rows"
narrow="$(python3 "$here/dash/tui.py" --once 80x40 --ticket 1234)"
printf '%s\n' "$narrow" | grep -qF 'Separator: średnik' && printf '%s\n' "$narrow" | grep -qF '── description' \
  || fail "narrow: the history under the ticket: $narrow"

# A note for the agent: kept until /ticket reads it once, then logged
printf 'Zrobiłem eksport, zostały testy\n' > "$tmp/handoff.md"
"$ticket" handoff 1234 "$tmp/handoff.md" | grep -q 'a note for the agent on #1234' || fail "handoff with a file"
[ -z "$("$ticket" handoff 1260)" ] || fail "handoff without a note should print nothing"
# Easy Redmine keeps the description as HTML
python3 - "$here/dash" <<'PY' || fail "HTML of Easy Redmine as text"
import sys; sys.path.insert(0, sys.argv[1]); sys.argv = sys.argv[:1]
from tui import as_text
got = as_text("<p>Kroki:</p><ul><li>otw&oacute;rz <strong>stron&#281;</strong></li><li>kliknij</li></ul><p>a&nbsp;potem<br/>koniec</p>")
want = "Kroki:\n\n• otwórz stronę\n• kliknij\n\na potem\nkoniec"
assert got == want, repr(got)
assert as_text("plain *markdown* <not a tag>") == "plain *markdown* <not a tag>"
PY

# A started ticket logs the status change
mkdir -p "$XDG_STATE_HOME/claude-ticket/shop/1234"
printf '{"ts":"2026-12-27T10:00:00Z","repo":"shop","ticket":"1234","type":"start","tracker":"redmine"}\n' \
  > "$XDG_STATE_HOME/claude-ticket/shop/1234/events.jsonl"
printf 'redmine\n' > "$XDG_STATE_HOME/claude-ticket/shop/1234/tracker"
printf 'implement\n' > "$XDG_STATE_HOME/claude-ticket/shop/1234/stage"
"$ticket" status 1234 in_progress 2>/dev/null && fail "in_progress has no Redmine status here, it should fail"
"$ticket" status 1234 "w toku" > /dev/null || fail "status by the tracker's own name"
tail -n 1 "$XDG_STATE_HOME/claude-ticket/shop/1234/events.jsonl" | grep -q '"type":"status","name":"w toku"' \
  || fail "status event: $(tail -n 1 "$XDG_STATE_HOME/claude-ticket/shop/1234/events.jsonl")"
"$ticket" handoff 1234 | grep -q 'Zrobiłem eksport, zostały testy' || fail "handoff should print the note"
tail -n 1 "$XDG_STATE_HOME/claude-ticket/shop/1234/events.jsonl" | grep -q '"type":"handoff","text":"Zrobiłem eksport' \
  || fail "handoff event: $(tail -n 1 "$XDG_STATE_HOME/claude-ticket/shop/1234/events.jsonl")"
[ -z "$("$ticket" handoff 1234)" ] || fail "the note is read once"
# The ticket screen shows the agent working on it and its steps in the history (the status it set comes from the
# tracker, not twice)
screen="$(python3 "$here/dash/tui.py" --once 120x34 --ticket 1234)"
for want in '· implement · last step' '● start' '● handoff   Zrobiłem eksport'; do
  printf '%s\n' "$screen" | grep -qF -- "$want" || fail "the ticket screen has no '$want':
$screen"
done
printf '%s\n' "$screen" | grep -qF '● status' && fail "a status change shows twice"

# The dashboard: one search for all GitHub issues (#9 of a repository not cloned here too), one call for the
# Redmine of shop and work, the agent's stage next to #1234; loose (tracker none) is not asked
: > "$GH_LOG"
cd "$tmp"
frame="$(python3 "$here/dash/tui.py" --once 140x30 --focus mine)"
[ "$(grep -c '^search issues' "$GH_LOG")" = 1 ] && ! grep -q '^issue list' "$GH_LOG" || fail "GitHub asked more than once: $(cat "$GH_LOG")"
for want in '─my tickets (4)' '#5      test' 'Dark "mode"  site' 'Elsewhere  other' 'Błąd logowania  Shop' \
  '· implement' \
  ' TICKETS '; do
  printf '%s\n' "$frame" | grep -qF -- "$want" || fail "dashboard has no '$want':
$frame"
done
# shop and work share the Redmine: its tickets do not say which repository they are worked in. #1260 carries both
# and is not settled (g asks); #1234 is, by its agent in shop; a GitHub issue has its own repository
python3 - "$here/dash" <<'PY' || fail "the repository of a Redmine ticket (see above)"
import sys
sys.path.insert(0, sys.argv[1])
sys.argv = sys.argv[:1]
import tui
snap = tui.snapshot()
mine = tui.Mine()
mine.fetch(tui.all_roots(snap))
by = {m["id"]: m for m in mine.items}
assert sorted(r for r, _ in by["1260"]["repos"]) == ["shop", "work"], by["1260"]
assert tui.View.work_repo(by["1260"], snap) is None, "#1260 has no agent: only the user can tell its repository"
assert tui.View.work_repo(by["1234"], snap)[0] == "shop", "#1234: the repository its agent works in"
assert "repos" not in by["5"] and tui.View.work_repo(by["5"], snap)[0] == "site", by["5"]
assert tui.project_key(by["1260"]).endswith("127.0.0.1:8766|Shop"), tui.project_key(by["1260"])
# The right side follows my tickets: the run on the picked one, or what the list says when no agent is on it
view = tui.View()
view.focus = "mine"
screen = lambda: "\n".join("".join(t for t, _ in r) for r in tui.frame(snap, view, 140, 40, mine))  # noqa: E731
view.mine_sel = by["1234"]["key"]
assert view.shown(snap, mine)["id"] == "1234" and "live ▶" in screen(), screen()
view.mine_sel = by["1260"]["key"]
assert view.shown(snap, mine) is None and "no agent on it" in screen() and "live ▶" not in screen(), screen()
mine.items = [dict(by["1260"], key=str(n), status=s) for n, s in enumerate(["New", "Review", "In progress", "Review"])]
view = tui.View()
assert [m["key"] for m in view.mine_visible(mine)] == ["2", "1", "3", "0"], "my tickets by status"
box = lambda: "".join(t for t, _ in tui.mine_box(snap, view, mine, 100, 4)[0])  # noqa: E731
assert "1–2 of 4" in box(), box()
view.mine_sel = "0"
assert "3–4 of 4" in box(), box()
mine.items = list(by.values())
view.focus, view.mine_sel = "mine", by["1260"]["key"]
foot = "".join(t for t, _ in tui.frame(snap, view, 140, 30, mine)[-1])
assert " Shop " in foot and " shop " not in foot and " work " not in foot, foot
PY
# In a pseudo-terminal: Tab to my tickets, j j to #1234 (New: after the ones in work and in test), s, "test", Enter, y, Enter sets the status in Redmine
# then c writes a comment in $EDITOR (here a script) and y posts it
cd "$tmp/shop"
EDITOR="sh -c 'printf \"Gotowe do testu\" > \"\$1\"' editor" TERM=xterm-256color python3 - "$here/dash/tui.py" <<'PY' || fail "status from the dashboard (see above)"
import fcntl, os, pty, re, select, struct, sys, termios, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.executable, [sys.executable, sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 140, 0, 0))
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
read(3)
for keys in (b"\t", b"j", b"j", b"s", "test".encode(), b"\r", b"y", b"\r"):
    os.write(fd, keys)
    read(0.5)
read(1.5)
os.write(fd, b"c")
read(1.5)
os.write(fd, b"y\r")
read(2)
os.write(fd, b"q")
read(1)
_, status = os.waitpid(pid, 0)
text = re.sub(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-Za-z]|\x1b[=>]", b"", out).decode("utf-8", "replace")
missing = [w for w in ("TICKETS", "status of #1234", "in the tracker? y/N", "#1234 -> Do testu",
                                   "Gotowe do testu", "comment posted to #1234") if w not in text]
assert not missing and status == 0, (missing, status)
PY
jq -e '.issue.notes == "Gotowe do testu"' "$tmp/put.json" > /dev/null || fail "the dashboard did not post the comment: $(cat "$tmp/put.json")"

# Enter opens the ticket screen; A lists the project's people, "front" filters them to the group, Enter and y assign
# it and the screen reloads; g asks for a note for the agent and keeps it (outside WezTerm it says how to start
# /ticket); Esc goes back to the board and q quits
TERM=xterm-256color python3 - "$here/dash/tui.py" <<'PY' || fail "preview and assign from the dashboard (see above)"
import fcntl, os, pty, re, select, struct, sys, termios, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.executable, [sys.executable, sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 140, 0, 0))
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
read(3)
for keys, wait in ((b"\t", 0.5), (b"j", 0.5), (b"j", 0.5), (b"\r", 2), (b"A", 2), (b"front", 0.5), (b"\r", 0.5), (b"y", 0.3), (b"\r", 2),
                   (b"g", 0.5), ("Testy zostały".encode(), 0.3), (b"\r", 1), (b"\x1b", 0.5), (b"q", 1)):
    os.write(fd, keys)
    read(wait)
_, status = os.waitpid(pid, 0)
text = re.sub(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-Za-z]|\x1b[=>]", b"", out).decode("utf-8", "replace")
missing = [w for w in ("history  ◆ tracker", "Separator: średnik", "assign #1234 to", "Jan Kowalski",
                       "assign #1234 (shop) to Frontend in the tracker? y/N", "#1234 assigned to Frontend",
                       " TICKET ", "TICKETS", "note for the agent on #1234", "not in WezTerm: run") if w not in text]
assert not missing and status == 0, (missing, status)
PY
jq -e '.issue.assigned_to_id == "40"' "$tmp/put.json" > /dev/null || fail "the dashboard did not assign: $(cat "$tmp/put.json")"
grep -qx 'Testy zostały' "$XDG_STATE_HOME/claude-ticket/shop/1234/handoff.md" || fail "g should leave a note for the agent"
# (curses redraws only the cells that change, so the new assignee is checked in a frame of its own)
python3 "$here/dash/tui.py" --once 120x34 --ticket 1234 | grep -qF 'assignee Frontend' || fail "the assignee after A"
# ticket sandbox: what /ticket needs in the sandbox settings, added only after y typed in a terminal; the other
# settings and entries stay, a backup is made, a second run adds nothing; without a terminal (an agent) it refuses
printf '{"hooks": {"Stop": []}, "sandbox": {"excludedCommands": ["docker *"]}}\n' > "$tmp/settings.json"
python3 - "$ticket" "$tmp/settings.json" <<'PY' || fail "ticket sandbox (see above)"
import json, os, pty, subprocess, sys, time
ticket, path = sys.argv[1:]
def run(answer):
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp("sh", ["sh", ticket, "sandbox", "--settings", path])
    out, sent = b"", False
    while True:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
        if not sent and b"y/N" in out:
            os.write(fd, answer.encode() + b"\n"); sent = True
    os.waitpid(pid, 0)
    return out.decode()
said = run("n")
assert "glab *" in said and "nothing changed" in said, said
assert json.load(open(path))["sandbox"] == {"excludedCommands": ["docker *"]}
said = run("y")
s = json.load(open(path))
home = os.path.expanduser("~")
assert s["hooks"] == {"Stop": []}, s
assert s["sandbox"]["excludedCommands"] == ["docker *", "~/.claude/skills/ticket/bin/ticket *",
    f"{home}/.claude/skills/ticket/bin/ticket *", "git commit *", "git push *", "glab *", "gh *"], s
assert s["sandbox"]["filesystem"]["allowWrite"] == ["~/.local/state/claude-ticket", "~/.cache/wezterm-claude"], s
assert [f for f in os.listdir(os.path.dirname(path)) if f.startswith("settings.json.bak-")], "no backup"
assert "has all of it already" in run("y")
# the company's settings deny git push: no exception for it, and it says so
managed = os.path.join(os.path.dirname(path), "remote-settings.json")
json.dump({"permissions": {"deny": ["Bash(git push:*)"]}}, open(managed, "w"))
json.dump({}, open(path, "w"))
said = run("y")
assert "denies git push" in said, said
cmds = json.load(open(path))["sandbox"]["excludedCommands"]
assert "git push *" not in cmds and "git commit *" in cmds, cmds
os.remove(managed)
os.remove(path)
p = subprocess.run(["sh", ticket, "sandbox", "--settings", path], capture_output=True, text=True,
                   start_new_session=True, stdin=subprocess.DEVNULL)
assert p.returncode != 0 and "no terminal" in p.stderr and not os.path.exists(path), (p.returncode, p.stderr)
PY
echo "ticket mine/status: ok"
