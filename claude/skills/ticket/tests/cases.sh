#!/bin/sh
# Tests the awkward cases of /ticket on scratch repositories: several tickets on one branch, the user's unfinished work,
# branches that moved on or were deleted, a ticket that comes back, two repositories with one name, and closing runs
# without losing files. Run from anywhere: claude/skills/ticket/tests/cases.sh
set -eu
skill="$(cd "$(dirname "$0")/.." && pwd)"
made="$(mktemp -d)" && [ -n "$made" ] && [ -d "$made" ] || { echo "FAIL: no temporary directory" >&2; exit 1; }
tmp="$(cd "$made" && pwd -P)" # deleted at the end: never let it be anything but the directory just made
fake="$skill/trackers/test-cases.sh"
trap 'rm -rf "${tmp:?}" "${fake:?}"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
is() { [ "$2" = "$3" ] || fail "$1
  got:      $2
  expected: $3"; }
has() { printf '%s\n' "$2" | grep -qF -- "$3" || fail "$1: no '$3' in: $2"; }
hasnt() { if printf '%s\n' "$2" | grep -qF -- "$3"; then fail "$1: '$3' in: $2"; fi; }
T="$(printf '\t')"

export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" TICKET_GLOBAL_CONFIG="$tmp/no-global.json" FAKE="$tmp/tracker"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_GLOBAL="$tmp/gitconfig" PYTHONDONTWRITEBYTECODE=1
unset WEZTERM_PANE WEZTERM_UNIX_SOCKET CLAUDE_CODE_SESSION_ID || true
mkdir -p "$HOME" "$FAKE"; : > "$GIT_CONFIG_GLOBAL"
# The tracker: $FAKE/<id>.json; comment and status only leave a trace in $FAKE/log
cat > "$fake" <<'X'
#!/bin/sh
case "$1" in get) cat "$FAKE/$2.json" ;; *) echo "$*" >> "$FAKE/log" ;; esac
X
issue() { # <id> [<related id>] [<comments JSON>]
  parent=""; if [ -n "${2:-}" ]; then parent="{\"id\":\"$2\",\"relation\":\"parent\"}"; fi
  printf '{"id":"%s","title":"Bug %s","url":"u","status":"New","body":"b","comments":[%s],"related":[%s]}\n' \
    "$1" "$1" "${3:-}" "$parent" > "$FAKE/$1.json"
}
ticket() { sh "$skill/bin/ticket" "$@"; }
start() { ticket start test-cases "$1" > /dev/null; }
repo() { # <dir>: a clone of a bare origin with one commit
  git init -q -b main "$tmp/seed"; printf 'a\nb\nc\n' > "$tmp/seed/cart.py"; echo x > "$tmp/seed/fmt.py"
  git -C "$tmp/seed" add cart.py fmt.py; git -C "$tmp/seed" commit -qm init
  mkdir -p "$(dirname "$1")"; git clone -q --bare "$tmp/seed" "$1-origin.git"; rm -rf "${tmp:?}/seed"
  git clone -q "$1-origin.git" "$1"
}
publish() { git --git-dir="$PWD-origin.git" fetch -q "$PWD" "+refs/heads/$1:refs/heads/$1"; git fetch -q origin; }
drop() { git --git-dir="$PWD-origin.git" update-ref -d "refs/heads/$1"; }
save() { git -C "$1" add "$2"; git -C "$1" commit -qm "${3:-change}"; }
log_of() { cat "$XDG_STATE_HOME/claude-ticket/shop/$1/events.jsonl"; }
for i in 1 12 100 201 202 203 300; do issue $i; done

# ── The ids in a branch name
repo "$tmp/names"; cd "$tmp/names"
found() { ticket branches "$1" 2>/dev/null | cut -f 1 | tr '\n' ' '; }
for b in fix/201-202-cart fix/301_302 fix/RM-401-RM-402 feature/oauth2-login-501 feature/export-v2-502 feature/RM503-x \
  hotfix/2026-1-7 release/1.2 dependabot/npm/node-12 revert-12-feature/99-x feature/2012-x; do git branch "$b"; done
is "the first id" "$(found 201)" "fix/201-202-cart "
is "the second id" "$(found 202)" "fix/201-202-cart "
is "the second id after _" "$(found 302)" "fix/301_302 "
is "the second id with a prefix" "$(found 402)" "fix/RM-401-RM-402 "
is "a word with a digit before the id" "$(found 501)$(found 502)$(found 503)" "feature/oauth2-login-501 feature/export-v2-502 feature/RM503-x "
is "dates, versions, bots, reverts, longer ids" "$(found 1)$(found 2)$(found 7)$(found 12)" "(none) (none) (none) (none) "
for b in fix/revert-discount-1234 fix/404-page-1235 rm1239-x fix/1236-500-error sprint-12/1238-x fix/9-2 feature/2-factor-auth-1240; do git branch "$b"; done
line() { ticket branches "$1" | cut -f 1,3 | sed "s/$T*no-commits//; s/$T$//" | tr '\n' ' '; }
is "a word that is no revert" "$(line 1234)" "fix/revert-discount-1234 "
is "another number first" "$(line 1235)$(line 1240)$(line 1239)" "fix/404-page-1235${T}maybe feature/2-factor-auth-1240${T}maybe rm1239-x${T}maybe "
is "a number in the title is no ticket" "$(line 1236)$(line 1238)" "fix/1236-500-error sprint-12/1238-x "
is "the -2 of a second round" "$(line 9)$(line 2)" "fix/9-2 feature/2-factor-auth-1240 "
has "several tickets are named" "$(ticket branches 202)" "${T}tickets=201,202"

# ── A bug's branch is not the base of the bug, nor the branch of its parent alone
issue 201 100
git branch -q bugfix/100-201; publish bugfix/100-201; git branch -q feature/100-cart; publish feature/100-cart
start 201
is "base without the ticket's own branch" "$(ticket base 201)" "feature/100-cart${T}parent #100${T}nothing beyond main"
has "the parent sees that the branch is shared" "$(ticket branches 100)" "bugfix/100-201${T}local,remote${T}tickets=100,201"
drop feature/100-cart
is "a branch deleted on origin is no base" "$(ticket base 201)" ""
issue 201

# ── The user's work
repo "$tmp/shop"; cd "$tmp/shop"; shop="$PWD"
git switch -qc feature/201-comma; echo wip >> cart.py
is "only uncommitted work" "$(ticket branches 201)" "feature/201-comma${T}local${T}no-commits${T}checkout=$shop${T}dirty"
git stash -q
has "a stash" "$(ticket branches 201)" "${T}stash=1${T}checkout=$shop"
git stash pop -q; save . cart.py; publish feature/201-comma; git switch -q main
git clone -q "$shop-origin.git" "$tmp/laptop"; git -C "$tmp/laptop" switch -q feature/201-comma
echo laptop >> "$tmp/laptop/fmt.py"; save "$tmp/laptop" fmt.py
git --git-dir="$shop-origin.git" fetch -q "$tmp/laptop" feature/201-comma:feature/201-comma
is "commits only on origin" "$(ticket branches 201)" "feature/201-comma${T}local,remote${T}behind=1"
echo other >> fmt.py
has "work left on main next to a branch" "$(ticket branches 201)" "(main checkout)${T}on=main${T}dirty"
save . fmt.py
has "commits left on main" "$(ticket branches 201)" "(main checkout)${T}on=main${T}unpushed=1"
is "commits left on main, no branch" "$(ticket branches 300)" "(none)${T}checkout=$shop${T}unpushed=1"
git reset -q --hard origin/main
git switch -q --detach; echo x >> fmt.py
has "a detached checkout" "$(ticket branches 201)" "(main checkout)${T}on=detached${T}dirty"
git checkout -q fmt.py; git switch -q main
# in the middle of a rebase; a worktree deleted by hand
git switch -qc fix/300-x; sed -i.bak 's/^a$/A/' cart.py; rm -f cart.py.bak; save . cart.py
git switch -qc tmp-base main; sed -i.bak 's/^a$/Z/' cart.py; rm -f cart.py.bak; save . cart.py; git switch -q fix/300-x
git rebase -q tmp-base >/dev/null 2>&1 && fail "the rebase should stop"
has "a rebase in progress" "$(ticket branches 300)" "checkout=$shop${T}rebasing"
git rebase --abort; git switch -q main; git branch -qD tmp-base
git worktree add -q "$tmp/gone" fix/300-x; rm -rf "${tmp:?}/gone"
has "a worktree deleted by hand" "$(ticket branches 300)" "checkout=$tmp/gone${T}missing"
git worktree prune; git branch -qD fix/300-x
# started from another feature branch
git switch -qc feature/800-export; echo e > export.py; save . export.py; publish feature/800-export
git switch -qc feature/300-b; echo f >> export.py; save . export.py; git switch -q main
has "a branch on top of another" "$(ticket branches 300)" "${T}on-top-of=feature/800-export"
git merge -q --squash feature/800-export > /dev/null; git commit -qm squashed; publish main
hasnt "not when that is squashed into main" "$(ticket branches 300)" on-top-of
git branch -qD feature/300-b
# origin out of reach: said, not hidden
git remote set-url origin "$tmp/nowhere.git"
has "origin out of reach" "$(ticket branches 201 2>&1)" "WARNING origin cannot be reached"
git remote set-url origin "$shop-origin.git"
# the agent's own branch, whatever its name
start 300; git worktree add -q --no-track .claude/worktrees/ticket-300 -b fix/no-number origin/main
has "the branch in the ticket's worktree" "$(ticket branches 300)" "fix/no-number${T}local${T}no-commits${T}checkout=$shop/.claude/worktrees/ticket-300"
git worktree remove .claude/worktrees/ticket-300
ticket event 300 branch name=fix/no-number base=main path=.claude/worktrees/ticket-300
has "the branch in the log" "$(ticket branches 300)" "fix/no-number${T}local"

# ── Three tickets on one branch, next to a fourth
for i in 201 202 203 12; do start $i; done
git worktree add -q --no-track .claude/worktrees/ticket-201 -b fix/201-202-203-cart origin/main
git worktree add -q --no-track .claude/worktrees/ticket-12 -b fix/12-x origin/main
both="$shop/.claude/worktrees/ticket-201"
out="$(ticket event 201,202,203 branch name=fix/201-202-203-cart base=main path=.claude/worktrees/ticket-201)"
for i in 201 202 203; do has "the event on #$i" "$(log_of $i)" "\"path\":\"$both\""; done
ticket event 12 branch name=fix/12-x base=main path="$shop/.claude/worktrees/ticket-12"
sed -i.bak 's/^b$/B/' "$both/cart.py"; rm -f "$both/cart.py.bak"; save "$both" cart.py
is "no warning about each other" "$out$(ticket event 201,202,203 commit sha=x message=m)" ""
is "touching: not the tickets on the same branch" "$(ticket touching 201 cart.py)" ""
is "touching: each of them for another ticket" "$(ticket touching 12 "$shop/.claude/worktrees/ticket-12/cart.py" | cut -f 1 | tr '\n' ' ')" "201 202 203 "
w12="$shop/.claude/worktrees/ticket-12"
sed -i.bak 's/^b$/12/' "$w12/cart.py"; rm -f "$w12/cart.py.bak"
has "an overlap not committed yet" "$(ticket overlap 12)" "201${T}cart.py${T}branch=fix/201-202-203-cart${T}uncommitted"
save "$w12" cart.py
is "an overlap from inside a worktree" "$(ticket -C "$w12" overlap 12 | head -n 1)" "201${T}cart.py${T}branch=fix/201-202-203-cart${T}conflicts: cart.py"
ticket event 12 commit sha=x message=m > /dev/null
echo y >> "$w12/fmt.py"; echo y2 >> "$both/fmt.py"; save "$both" fmt.py; save "$w12" fmt.py
has "another file joins the overlap" "$(ticket event 12 commit sha=x message=m)" "change the same files: cart.py, fmt.py"
ticket event 201 finding type=bug 2>/dev/null && fail "a reserved key should be refused"

# x: the shared worktree stays while another ticket works in it; ignored files are named; the user's own stays
publish fix/201-202-203-cart; git -C "$both" branch -q -u origin/fix/201-202-203-cart
echo notes.local >> "$(git rev-parse --git-path info/exclude)"; echo secret > "$both/notes.local"
ticket event 201 stage name=done
python3 - "$skill/dash" "$shop" <<'PY' || fail "x (see above)"
import subprocess, sys; sys.path.insert(0, sys.argv[1]); root = sys.argv[2]; sys.argv = sys.argv[:1]
import os, tui
t = lambda tid: {x["key"]: x for x in tui.snapshot()["tickets"]}["shop/" + tid]  # noqa: E731
asked = []
yes = lambda q: asked.append(q) or True  # noqa: E731
said = tui.close_run(t("201"), root, yes)
assert "#202, #203 works in it too" in said and os.path.isdir(t("202")["worktree"]), said
said = tui.close_run(t("202"), root, yes)
assert "#203 works in it too" in said, said
no_second = lambda q: asked.append(q) or "remove its worktree" not in q  # noqa: E731
said = tui.close_run(t("203"), root, no_second)
assert "DELETES files git ignores: notes.local" in asked[-1] and "worktree kept" in said, (asked[-1], said)
own = root + "/../own"
subprocess.run(["git", "-C", root, "worktree", "add", "-q", own, "-b", "mine", "origin/main"], check=True)
assert tui.keep_reason(own, "main") == "it is not one of /ticket's"
subprocess.run(["git", "-C", own, "config", "status.showUntrackedFiles", "no"], check=True)
wt = root + "/.claude/worktrees/ticket-12"
open(wt + "/new.py", "w").close()
assert tui.keep_reason(wt, "main") == "uncommitted changes"
os.unlink(wt + "/new.py")
with open(root + "/.git/info/exclude", "a") as f:
    f.write("local.json\n*.log\nnode_modules\n")
os.makedirs(wt + "/build"); os.makedirs(wt + "/node_modules/x")
for name in ("local.json", "findings.log", "build/local.json", "node_modules/x/y"):
    open(wt + "/" + name, "w").close()
assert sorted(tui.ignored_files(wt)) == ["build/local.json", "findings.log", "local.json"], tui.ignored_files(wt)
subprocess.run(["git", "-C", wt, "update-index", "--skip-worktree", "fmt.py"], check=True)
assert "overlook" in tui.keep_reason(wt, "main")
subprocess.run(["git", "-C", wt, "update-index", "--no-skip-worktree", "fmt.py"], check=True)
PY
git config --unset status.showUntrackedFiles

# ── The base moves on: the first fix is squashed into it, the second one is told
git worktree remove --force "$both"
git switch -q main; git merge -q --squash fix/201-202-203-cart >/dev/null; git commit -qm squashed; publish main
has "a conflict with the base" "$(ticket overlap 12)" "(base)${T}origin/main${T}conflicts: cart.py, fmt.py"
git worktree add -q .claude/worktrees/ticket-201 fix/201-202-203-cart
hasnt "a squashed ticket no longer overlaps" "$(ticket overlap 12)" "201${T}"
# 201 comes back alone, in the same worktree on a new branch: 202 and 203 do not edit there any more
git -C .claude/worktrees/ticket-201 switch -q --no-track -c fix/201-again origin/main
ticket event 201 branch name=fix/201-again base=main path="$both" > /dev/null
echo again >> "$both/fmt.py"
is "a new round in a worktree that was shared" "$({ ticket event 201 stage name=implement; ticket overlap 201; } | grep '^20[23]\|ticket 20[23]' || true)" ""
git -C "$both" checkout -q fmt.py
git worktree remove .claude/worktrees/ticket-201
git branch -q feature/77; publish feature/77
git worktree add -q --no-track .claude/worktrees/ticket-1 -b fix/1-y origin/feature/77
ticket event 1 branch name=x 2>/dev/null && fail "ticket 1 is not started"
start 1; ticket event 1 branch name=fix/1-y base=feature/77 path="$shop/.claude/worktrees/ticket-1"
is "a base without anything of its own" "$(ticket overlap 1)" "(base)${T}feature/77${T}nothing beyond main"
w1="$shop/.claude/worktrees/ticket-1"; mkdir "$w1/src"; echo z > "$w1/src/zażółć gęślą.py"; git -C "$w1" mv cart.py basket.py
git -C "$w1" add src; git -C "$w1" commit -qm move
drop feature/77; git fetch -q --prune origin
out="$(ticket overlap 1)"
has "the base is gone" "$out" "(base)${T}feature/77${T}gone"
has "overlaps without the base; a rename has both names" "$out" "12${T}cart.py${T}"
is "Polish letters" "$(ticket touching 12 'src/zażółć gęślą.py')" "1${T}src/zażółć gęślą.py${T}base=feature/77"

# ── A ticket that comes back
start 100; publish main; git branch -q feature/900-f; git switch -q feature/900-f; echo i > inv.py; save . inv.py; publish feature/900-f; git switch -q main
ticket event 100 branch name=fix/100-z base=feature/900-f path=/nowhere
ticket event 100 commit sha=x message=m > /dev/null
printf 'Done: see the MR\n' > "$tmp/c.md"; printf '  \n' > "$tmp/empty.md"
ticket comment 100 "$tmp/empty.md" 2>/dev/null && fail "an empty comment"
ticket event 100 mr url=http://mr/1; ticket comment 100 "$tmp/c.md" > /dev/null
own='{"author":"me","date":"2026-01-01T10:00:00Z","body":"Done: see the MR\r\n"}'
late='{"author":"QA","date":"2020-01-01T00:00:00Z","body":"Still \"broken\""}'
issue 100 "" "$own"; is "news: not the agent's own comment" "$(ticket news 100)" ""
issue 100 "" "$own,$late"
printf 'x%.0s' $(seq 400) > "$tmp/note.md"; echo THE-END >> "$tmp/note.md"
ticket handoff 100 "$tmp/note.md" > /dev/null; ticket handoff 100 > /dev/null
start 100
is "the base of the earlier run" "$(ticket base 100)" "feature/900-f${T}earlier run"
out="$(ticket past 100)"
for want in '"type":"commit"' '"text":"Done: see the MR"' THE-END '{"type": "new_comment", "author": "QA", "date": "2020-01-01T00:00:00Z", "text": "Still \"broken\""}'; do
  has "past" "$out" "$want"; done
[ "$(printf '%s\n' "$out" | grep -c new_comment)" = 1 ] || fail "past: only the new comment: $out"
issue 100 "" "$own,$late,{\"author\":\"QA\",\"date\":\"2020-01-01T00:00:01Z\",\"body\":\"And cap it\"}"
is "a comment that comes while the agent works" "$(ticket news 100)" '{"type": "new_comment", "author": "QA", "date": "2020-01-01T00:00:01Z", "text": "And cap it"}'
is "news once" "$(ticket news 100)" ""
start 100
has "a run that died after the news: the next one still sees it" "$(ticket past 100)" "And cap it"
issue 7; start 7; ticket event 7 plan text=p; issue 7 "" "$late"; start 7
has "a comment after a first run that never got to an MR" "$(ticket past 7)" "new_comment"
echo l > l.txt; git add l.txt; git commit -qm l; git switch -qc fix/pushed; publish fix/pushed
has "amending a pushed commit" "$(ticket event 100 commit sha=x replaces="$(git rev-parse HEAD)" message=m)" "is on origin already"
git switch -q main

# ── The log: always JSON, control characters gone; a line cut off does not take the next one with it
esc="$(printf '\033[32m41 passed\033[0m \014 zażółć "q" \\ 🎉')"
ticket event 100 test result=pass summary="$(printf 'latin \351 one')" || fail "a byte that is not UTF-8"
ticket event 100 test result=pass summary="$esc"
printf '{"ts":"2026' >> "$XDG_STATE_HOME/claude-ticket/shop/100/events.jsonl"
ticket event 100 note text=after
log_of 100 > "$tmp/log"
python3 - "$tmp/log" <<'PY' || fail "the log is not JSON (see above)"
import json, sys
bad, good = 0, []
for line in open(sys.argv[1], encoding="utf-8", errors="replace").read().split("\n"):
    try: good.append(json.loads(line))
    except ValueError: bad += line != ""
assert bad == 1 and good[-1]["text"] == "after", (bad, good[-1])
assert good[-2]["summary"] == '41 passed  zażółć "q" \\ 🎉', good[-2]
PY

# ── The dashboard: a second round starts clean; findings numbered again are not lost; a turn that ended is yours
mkdir -p "$HOME/.cache/wezterm-claude"
WEZTERM_PANE=5; export WEZTERM_PANE
start 12; printf 'done 1\n' > "$HOME/.cache/wezterm-claude/5"
for r in 1 2; do ticket event 12 finding fid=F1 severity=high file=a summary="round $r"; ticket event 12 finding_answer fid=F1 outcome=fixed; done
ticket event 12 stage name=mr
python3 - "$skill/dash" <<'PY' || fail "the board (see above)"
import sys; sys.path.insert(0, sys.argv[1]); sys.argv = sys.argv[:1]
import json, tui
from server import state_root
get = lambda: {x["key"]: x for x in tui.snapshot()["tickets"]}["shop/12"]  # noqa: E731
t = get()
assert [f["summary"] for f in t["findings"]] == ["round 1", "round 2"], t["findings"]
assert t["column"] == "you" and tui.state(t) == "waiting", (t["column"], tui.state(t))
assert tui.state(dict(t, stage="review")) == "working"
log = state_root() / "shop/12/events.jsonl"
with open(log, "a") as f:
    for e in ({"type": "mr", "url": "http://old"}, {"type": "stage", "name": "done", "ts": "2026-01-01T00:00:00Z"},
              {"type": "start", "ts": "2026-02-01T00:00:00Z"}, {"type": "stage", "name": "intake", "ts": "2026-02-01T00:00:00Z"},
              {"type": "note", "text": "a\u2028b"}):
        f.write(json.dumps(e, ensure_ascii=False) + "\n")
t = get()
assert t["mr"] == "" and t["findings"] == [] and "done" not in t["durations"] and t["branch"] == "fix/12-x", t
assert t["events"][-1]["text"] == "a\u2028b"
PY
# moved to another tab: the old one no longer shows it
WEZTERM_PANE=6; start 12; unset WEZTERM_PANE
[ ! -f "$HOME/.cache/wezterm-claude/5.ticket" ] && [ -f "$HOME/.cache/wezterm-claude/6.ticket" ] || fail "the ticket shows in two tabs"

# ── Many at once: no lost or broken line, no error, each overlap logged once
n="$(log_of 12 | wc -l)"
( for i in $(seq 20); do ticket event 12 stage name=implement > /dev/null 2>> "$tmp/err" & done; wait )
[ ! -s "$tmp/err" ] || fail "parallel events: $(cat "$tmp/err")"
[ "$(log_of 12 | grep -c '"name":"implement"')" = 20 ] || fail "parallel events lost"
[ ! -e "$XDG_STATE_HOME/claude-ticket/shop/.lock" ] || fail "a lock left behind"

# ── Two repositories named shop; a start that failed; a folder renamed
repo "$tmp/other/shop"; cd "$tmp/other/shop"
is "another repository's past" "$(ticket past 201)" ""
ticket event 201 note text=x 2>/dev/null && fail "an event for the other repository's ticket"
ticket start test-cases 999 2>/dev/null && fail "ticket 999 does not exist"
ticket event 999 note text=x 2>/dev/null && fail "an event after a failed start"
ticket start test-cases '#201' 2>/dev/null && fail "an id with #"
start 201; ticket event 201 note text=second
[ -f "$XDG_STATE_HOME/claude-ticket/shop@other/201/events.jsonl" ] || fail "the second shop: $(ls "$XDG_STATE_HOME/claude-ticket")"
hasnt "the first shop's log" "$(log_of 201)" second
[ "$(ticket dir 201)" = "$(git worktree add -q ../wt -b w && cd ../wt && ticket dir 201)" ] || fail "another name in a worktree"
mv "$shop" "$shop-old"; is "still its own log when the other shop is gone" "$(ticket past 201; ticket list | cut -c 1-4)" "201 "
mv "$shop-old" "$shop"
for i in 1 2 3; do
  repo "$tmp/a$i/twin"; repo "$tmp/b$i/twin"
  (cd "$tmp/a$i/twin" && ticket start test-cases 1 > /dev/null) & (cd "$tmp/b$i/twin" && ticket start test-cases 12 > /dev/null) & wait
  is "two shops at the same moment" "$(cd "$tmp/a$i/twin" && ticket list | wc -l | tr -d ' ')$(cd "$tmp/b$i/twin" && ticket list | wc -l | tr -d ' ')" 11
done
# a bare repository with worktrees, a submodule: their own name and settings in every worktree
git clone -q --bare "$shop-origin.git" "$tmp/proj/.bare"; git -C "$tmp/proj/.bare" worktree add -q ../main main; cd "$tmp/proj/main"
printf '{"repos":{"proj":{"base":"trunk"},"sub":{"base":"stem"}}}' > "$tmp/global.json"; TICKET_GLOBAL_CONFIG="$tmp/global.json"
start 1; [ -d "$XDG_STATE_HOME/claude-ticket/proj/1" ] || fail "the name of a bare repository"
has "the settings of a bare repository" "$(ticket config)" trunk
git -C "$tmp/other/shop" -c protocol.file.allow=always submodule --quiet add "$shop-origin.git" sub
cd "$tmp/other/shop/sub"; git worktree add -q "$tmp/subwt" -b subwt
has "the settings of a submodule's worktree" "$(ticket -C "$tmp/subwt" config)" stem
start 1; is "the root of a submodule" "$(cat "$XDG_STATE_HOME/claude-ticket/sub/root")" "$tmp/other/shop/sub"
TICKET_GLOBAL_CONFIG="$tmp/no-global.json"
repo "$tmp/gam"; cd "$tmp/gam"; issue 555; start 555; cd ..; mv gam gamma; cd gamma
has "a renamed repository" "$(ticket event 555 note text=x 2>&1 || true)" "a folder that is gone"
# the configuration of the worktree, not of whatever the main checkout has now
cd "$shop"; mkdir -p "$w12/.claude"; echo '{"base":"develop"}' > "$w12/.claude/ticket.json"
has "the worktree's configuration" "$(ticket -C "$w12" config)" develop
hasnt "the main checkout's configuration" "$(ticket config)" develop
echo "ticket cases: ok"
