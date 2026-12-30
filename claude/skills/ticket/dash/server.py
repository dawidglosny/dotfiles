#!/usr/bin/env python3
"""ticket.dash: a local, read-only dashboard of the /ticket event logs (started by `ticket dash`).

Reads ${XDG_STATE_HOME:-~/.local/state}/claude-ticket/<repo>/<id>/ (events.jsonl, stage, ticket.json, overlap), the
WezTerm pane states in ~/.cache/wezterm-claude/<pane> and `git diff --numstat` of each open ticket's worktree, and
serves them as JSON to dash/index.html, which polls it every 2 seconds.

Listens on 127.0.0.1 only and answers only requests whose Host is localhost, so other sites cannot read it through
DNS rebinding. Nothing here changes a ticket, a branch or the tracker. Standard library only.
"""

import argparse
import json
import os
import subprocess
import sys
import threading
import time
import urllib.request
import webbrowser
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
STAGES = ["intake", "clarify", "branch", "implement", "review", "mr", "done"]
PANE_DIR = Path.home() / ".cache" / "wezterm-claude"
# Who has the next move, by stage: the board's columns
COLUMN = {"intake": "building", "clarify": "you", "blocked": "you", "branch": "building", "implement": "building",
          "review": "review", "mr": "review", "done": "yours"}

_diff_cache = {}  # (worktree, HEAD sha, base) -> files
_diff_lock = threading.Lock()


def state_root():
    base = os.environ.get("XDG_STATE_HOME") or str(Path.home() / ".local" / "state")
    return Path(base) / "claude-ticket"


def read_text(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def read_events(path):
    events = []
    for line in read_text(path).split("\n"):  # not splitlines(): it also splits at U+2028 and the like inside a text
        line = line.strip()
        if not line:
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue  # a line being written right now, or damaged: skip it
        if isinstance(event, dict):
            events.append(event)
    return events


def parse_ts(ts):
    try:
        return datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()
    except (TypeError, ValueError):
        return None


def git(*args, cwd):
    try:
        out = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    return out.stdout if out.returncode == 0 else None


def changed_files(worktree, base):
    """`git diff --numstat` of the worktree's branch against its base (origin/<base> when it exists), cached per HEAD."""
    head = git("rev-parse", "HEAD", cwd=worktree)
    if head is None:
        return []
    key = (worktree, head.strip(), base)
    with _diff_lock:
        if key in _diff_cache:
            return _diff_cache[key]
    ref = base
    for name in (f"origin/{base}", base, "origin/HEAD"):  # the default branch when the base was merged and deleted
        if git("rev-parse", "-q", "--verify", name, cwd=worktree) is not None:
            ref = name
            break
    out = git("-c", "core.quotepath=off", "diff", "--numstat", f"{ref}...HEAD", cwd=worktree) or ""
    files = []
    for line in out.splitlines():
        parts = line.split("\t", 2)
        if len(parts) == 3:
            add, delete, path = parts
            files.append({"path": path, "add": add, "del": delete})  # "-" for binary files
    with _diff_lock:
        _diff_cache[key] = files
    return files


def from_this_wezterm(path):
    """Was the pane's file written since WezTerm started (its socket is created then)? Closed with a session in it, it
    leaves the file behind, and after a start it numbers the panes from 0 again: the number is another tab's now."""
    socket = os.environ.get("WEZTERM_UNIX_SOCKET")
    try:
        return not socket or os.stat(path).st_mtime >= os.stat(socket).st_mtime
    except OSError:
        return True


def pane_state(pane):
    """working / waiting / done from the Claude Code hooks (wezterm/claude-notify.sh), or None without a session."""
    if not pane or not pane.isdigit():
        return None
    words = read_text(PANE_DIR / pane).split() if from_this_wezterm(PANE_DIR / pane) else []
    return words[0] if words else None


def turn_is_yours(stage, agent):
    """Does the agent wait for you? It asks something, or it ended its turn before the end: the line for a denied push
    to paste, a question in plain text. Not in review: there it may only wait for the reviewer it started."""
    return agent == "waiting" or (agent == "done" and stage not in ("done", "review"))


def this_round(events):
    """The events of the ticket's current round: from the start that came after a finished one. A run that was
    interrupted and started again is still the same round."""
    begin, stage = 0, ""
    for i, event in enumerate(events):
        if event.get("type") == "stage":
            stage = event.get("name")
        elif event.get("type") == "start" and stage == "done" and not event.get("resumed"):
            begin = i
    return events[begin:]


def load_ticket(repo, tdir, now):
    log = read_events(tdir / "events.jsonl")
    if not log:
        return None
    events = this_round(log)
    info = {}
    try:
        info = json.loads(read_text(tdir / "ticket.json") or "{}")
    except ValueError:
        pass
    last = {event.get("type"): event for event in events}
    ever = {event.get("type"): event for event in log}
    start = {**ever.get("start", {}), **last.get("start", {})}
    stage = read_text(tdir / "stage").strip() or "intake"

    # Time per stage, from the stage events (the current one runs until now)
    durations = {}
    stage_events = [(parse_ts(e.get("ts")), e.get("name")) for e in events if e.get("type") == "stage"]
    for i, (ts, name) in enumerate(stage_events):
        if ts is None or not name or name == "done":  # after the end the ticket waits, nobody works
            continue
        end = stage_events[i + 1][0] if i + 1 < len(stage_events) else now
        if end is None:
            continue
        durations[name] = durations.get(name, 0) + max(0, end - ts)

    branch = ever.get("branch", {})
    worktree = branch.get("path") or ""
    is_open = bool(worktree) and Path(worktree).is_dir()
    files = changed_files(worktree, branch.get("base") or "main") if is_open else []

    overlaps = []
    for line in read_text(tdir / "overlap").splitlines():
        other, _, shared = line.partition("\t")
        if other:
            overlaps.append({"ticket": other, "files": [f.strip() for f in shared.split(",") if f.strip()]})

    panes = [e["pane"] for e in log if e.get("pane")]
    agent = pane_state(panes[-1]) if panes else None
    sessions = [e["session"] for e in log if e.get("session")]

    findings, by_fid = [], {}  # a second review round may number from F1 again: that is another finding
    for event in events:
        fid = event.get("fid")
        if event.get("type") == "finding" and fid:
            by_fid[fid] = {"fid": fid, "severity": event.get("severity", ""), "file": event.get("file", ""),
                           "summary": event.get("summary", ""), "outcome": "", "reason": ""}
            findings.append(by_fid[fid])
        elif event.get("type") == "finding_answer" and fid in by_fid:
            by_fid[fid]["outcome"] = event.get("outcome", "")
            by_fid[fid]["reason"] = event.get("reason", "")
    reviews = [e for e in events if e.get("type") == "review"]

    column = COLUMN.get(stage, "building")
    if turn_is_yours(stage, agent):
        column = "you"
    # Off the board: done and its worktree removed (merged), or closed with x on the dashboard after its last stage
    last_stage = max((i for i, e in enumerate(events) if e.get("type") in ("stage", "start")), default=-1)
    closed = any(e.get("type") == "closed" for e in events[last_stage + 1:])
    archived = stage == "done" and (not is_open or closed)

    return {
        "key": f"{repo}/{tdir.name}",
        "repo": repo,
        "id": tdir.name,
        "title": info.get("title") or start.get("title") or "",
        "url": info.get("url") or start.get("url") or "",
        "tracker": start.get("tracker", ""),
        "stage": stage,
        "column": column,
        "archived": archived,
        "agent": agent,
        "pane": panes[-1] if panes else "",
        "session": sessions[-1] if sessions else "",
        "started": parse_ts(start.get("ts")) or parse_ts(events[0].get("ts")),
        "updated": parse_ts(events[-1].get("ts")),
        "durations": durations,
        "branch": branch.get("name", ""),
        "worktree": worktree if is_open else "",
        "base": branch.get("base", ""),
        "mr": last.get("mr", {}).get("url", ""),
        "blocked_reason": last.get("stage", {}).get("reason", "") if stage == "blocked" else "",
        "overlaps": overlaps,
        "files": files,
        "tests": [e for e in events if e.get("type") == "test"][-6:],
        "review_rounds": len(reviews),
        "findings": findings,
        "events": log,
    }


def repo_roots(root):
    """Where each repository is: the "root" file that `ticket start` / `ticket mine` write, else the main worktree
    of a ticket's worktree that still exists. The terminal dashboard asks these repositories' trackers for your
    tickets."""
    roots = {}
    if not root.is_dir():
        return roots
    for repo_dir in sorted(p for p in root.iterdir() if p.is_dir()):
        path = read_text(repo_dir / "root").strip()
        if not (path and Path(path).is_dir()):
            path = ""
            for events in repo_dir.glob("*/events.jsonl"):
                worktrees = [e.get("path") for e in read_events(events) if e.get("type") == "branch" and e.get("path")]
                if worktrees and Path(worktrees[-1]).is_dir():
                    common = git("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=worktrees[-1])
                    if common and common.strip().endswith("/.git"):
                        path = str(Path(common.strip()).parent)
                        break
        if path:
            roots[repo_dir.name] = path
    return roots


def snapshot():
    now = time.time()
    tickets = []
    root = state_root()
    if root.is_dir():
        for repo_dir in sorted(p for p in root.iterdir() if p.is_dir()):
            for tdir in sorted(p for p in repo_dir.iterdir() if p.is_dir()):
                try:
                    ticket = load_ticket(repo_dir.name, tdir, now)
                except Exception as error:  # one broken ticket must not take the board down
                    print(f"ticket.dash: skipping {tdir}: {error}", file=sys.stderr)
                    continue
                if ticket:
                    tickets.append(ticket)
    tickets.sort(key=lambda t: t["updated"] or 0, reverse=True)
    return {"now": now, "root": str(root), "stages": STAGES, "tickets": tickets, "roots": repo_roots(root)}


class Handler(BaseHTTPRequestHandler):
    server_version = "ticket.dash"

    def do_GET(self):
        host = (self.headers.get("Host") or "").rsplit(":", 1)[0]
        if host not in ("127.0.0.1", "localhost", "[::1]"):
            self.send_error(403, "localhost only")
            return
        path = self.path.split("?", 1)[0]
        if path == "/api/state":
            body = json.dumps(snapshot()).encode()
            kind = "application/json"
        elif path in ("/", "/index.html"):
            body = (HERE / "index.html").read_bytes()
            kind = "text/html; charset=utf-8"
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass  # quiet: it polls every 2 seconds


def main():
    parser = argparse.ArgumentParser(description="Local dashboard of the /ticket event logs")
    parser.add_argument("--port", type=int, default=int(os.environ.get("TICKET_DASH_PORT", "7341")))
    parser.add_argument("--no-open", action="store_true", help="do not open the browser")
    parser.add_argument("--dump", action="store_true", help="print the state JSON and exit")
    args = parser.parse_args()
    if args.dump:
        json.dump(snapshot(), sys.stdout, indent=1)
        print()
        return
    try:
        server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    except OSError:
        # Already running (another `ticket dash`, or Ctrl+a t in WezTerm): just open it
        url = f"http://127.0.0.1:{args.port}/"
        try:
            with urllib.request.urlopen(url + "api/state", timeout=2) as res:
                running = res.status == 200 and b'"tickets"' in res.read()
        except (OSError, ValueError):
            running = False
        if running:
            print(f"ticket.dash is already running on {url}")
            if not args.no_open:
                webbrowser.open(url)
            return
        print(f"ticket.dash: port {args.port} is taken by another program (another port: ticket dash --port N)",
              file=sys.stderr)
        sys.exit(1)
    url = f"http://127.0.0.1:{server.server_address[1]}/"
    print(f"ticket.dash on {url} (Ctrl+C to stop)", flush=True)
    if not args.no_open:
        threading.Timer(0.3, webbrowser.open, (url,)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
