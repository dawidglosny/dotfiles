#!/usr/bin/env python3
"""ticket.dash in the terminal (`ticket dash`, Ctrl+a t in WezTerm): the same data as the web page (server.snapshot),
drawn with curses in the terminal's own colors, so in WezTerm it has the zenbones palette of Neovim.

  ╭ flow ─ a lane per open ticket through the stages, ● the agent at work ≈, ? waits for you; the newest events ╮
  ┌ agents ─ the runs by who has the next move ┐┌ ticket #1234 ─ the selected one: stages, event log (replay) ┐
  ┌ my tickets ─ assigned to you, by status ───┐┌ review · diff · tests ──────────────────────────────────────┐
   NORMAL │ shop │ #1234 review                                   keys

  Enter: ╭ flow ─ the way of the run: ✓ stages with their time, ↺ back in one, ✗ blocked ╮   one ticket, Esc back
         ╭ ticket: data, agent, description ╮╭ history ◆ tracker ● agent, by stage ╮

The flow is there only while an agent works or needs you. Under 110 columns everything is stacked, the runs in columns.

Keys: Tab my tickets / the board, j/k ticket, Enter the ticket screen (one ticket: its data, the agent working on
it and the statuses it can move to on the left; its history on the right, the tracker's comments and changes ◆ with
the agent's steps ●; Tab switches, j/k ctrl-d/u scroll, Enter goes to the agent's session, also a closed one, h/l stage by stage, Esc back), s status (picked
from those allowed), c comment (in $EDITOR, posted after y), A assignee (picked from the project's members), g hand
it to an agent (a note on what you did, then /ticket in a new WezTerm tab; it continues your branch), x close a run
(done, logged here; then its worktree removed if it is merged or pushed and clean), u reload my tickets, [ ] step through the log, r live, d the full diff in less, o ticket, p PR/MR, f repository, a merged
tickets, w the web page, ? all the keys, q quit. Status, comment and assignee go to the tracker only after you say y, in the
background; the footer shows each step (⋯ running, ✓ done, ✗ the tracker's error).
`--once WxH [--focus mine] [--ticket <id>]` prints one frame as plain text (for tests); --ticket: the ticket screen of
that ticket of the repository in the current directory.

frame() builds the screen as rows of (text, style) segments and does not touch curses, so it is testable;
ui() only paints them.
"""

import html
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import uuid
import textwrap
from urllib.parse import urlsplit
import threading
import time
import webbrowser
from datetime import datetime
from pathlib import Path

sys.dont_write_bytecode = True  # no __pycache__ next to the skill
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lib"))
from server import PANE_DIR, from_this_wezterm, snapshot, state_root, turn_is_yours  # noqa: E402
import config as ticket_config  # noqa: E402

REFRESH = 2.0
MINE_REFRESH = 180.0  # the trackers are asked for your tickets every 3 minutes (u: now)
TICKET = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "bin", "ticket")
COLUMNS = [("you", "needs you", "waiting"), ("building", "building", "working"),
           ("review", "agent review", "working"), ("yours", "your review", "done")]
ICON = {"working": "○", "waiting": "●", "done": "✓", "blocked": "✗", "idle": "·"}
STYLE_OF_STATE = {"working": "blue", "waiting": "orange", "done": "green", "blocked": "red", "idle": "dim"}
STYLE_OF_TYPE = {"stage": "fg", "question": "orange", "answer": "orange", "plan": "fg", "note": "dim",
                 "branch": "purple", "commit": "purple", "test": "green", "overlap": "red", "review": "blue",
                 "finding": "orange", "finding_answer": "green", "mr": "green", "start": "blue", "comment": "fg", "status": "blue"}


# ─── Data, as in index.html ───

def state(t):
    if t["stage"] == "blocked":
        return "blocked"
    if t["stage"] == "done":
        return "done"
    if turn_is_yours(t["stage"], t["agent"]) or t["stage"] == "clarify":
        return "waiting"
    return "working" if t["agent"] else "idle"


def ago(seconds):
    if seconds is None:
        return ""
    s = max(0, seconds)
    if s < 60:
        return f"{round(s)}s"
    if s < 3600:
        return f"{round(s / 60)}m"
    if s < 86400:
        return f"{int(s // 3600)}h{round((s % 3600) / 60):02d}"
    return f"{int(s // 86400)}d"


def hhmm(ts):
    try:
        return datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=__import__("datetime").timezone.utc).astimezone().strftime("%H:%M")
    except (TypeError, ValueError):
        return "--:--"


def event_text(e):
    kind = e.get("type")
    join = lambda *xs: " · ".join(x for x in xs if x)  # noqa: E731
    if kind == "start" and e.get("resumed"):
        return "the session opened again"
    if kind == "start":
        return join(e.get("title"), e.get("url"))
    if kind == "stage":
        return join(e.get("name"), e.get("reason"))
    if kind == "branch":
        return e.get("name", "") + (" from " + e["base"] if e.get("base") else "")
    if kind == "commit":
        return " ".join(x for x in (e.get("sha"), e.get("replaces") and f"(replaces {e['replaces']})", e.get("message")) if x)
    if kind == "test":
        return f"{e.get('result', '')} · {e.get('command', '')}" + (f": {e['summary']}" if e.get("summary") else "") \
            + (f" (failed on the base too: {e['known_fail']})" if e.get("known_fail") else "")
    if kind == "review":
        return f"round {e.get('round', '?')} · {e.get('findings', '0')} findings"
    if kind == "finding":
        return join(e.get("fid"), e.get("severity"), e.get("file"), e.get("summary"))
    if kind == "finding_answer":
        return join(e.get("fid"), e.get("outcome"), e.get("reason"))
    if kind == "overlap":
        return f"with #{e.get('with', '')}: {e.get('files', '')}"
    if kind == "mr":
        return e.get("url", "")
    if kind == "comment":
        return "posted to the tracker"
    if kind == "status":
        return f"set to {e.get('name', '')} in the tracker"
    return e.get("text") or " ".join(f"{k}={v}" for k, v in e.items()
                                     if k not in ("ts", "repo", "ticket", "type", "pane", "session"))


def ticket_env():
    """The environment for bin/ticket: without WEZTERM_PANE and the Claude Code session, or an event logged from the
    dashboard would name the dashboard's own as those the agent works in."""
    return {k: v for k, v in os.environ.items() if k not in ("WEZTERM_PANE", "CLAUDE_CODE_SESSION_ID")}


def run_ticket(root, *args, timeout=60):
    """bin/ticket in the repository root: (ok, the last line it printed)."""
    try:
        out = subprocess.run(["sh", TICKET, *args], cwd=root, capture_output=True, text=True, timeout=timeout,
                             env=ticket_env())
    except (OSError, subprocess.SubprocessError) as error:
        return False, str(error)
    lines = (out.stdout if out.returncode == 0 else out.stderr or out.stdout).strip().splitlines()
    return out.returncode == 0, lines[-1] if lines else ""


def run_ticket_json(root, *args, timeout=60):
    """bin/ticket printing JSON (one object, or one a line): (list of objects, None) or (None, the error)."""
    try:
        out = subprocess.run(["sh", TICKET, *args], cwd=root, capture_output=True, text=True, timeout=timeout,
                             env=ticket_env())
    except (OSError, subprocess.SubprocessError) as error:
        return None, str(error)
    if out.returncode != 0:
        lines = (out.stderr or out.stdout).strip().splitlines()
        return None, lines[-1] if lines else "failed"
    items = []
    for line in out.stdout.split("\n"):  # not splitlines(): a text may have U+2028 in it
        try:
            item = json.loads(line)
        except ValueError:
            continue
        if isinstance(item, dict):
            items.append(item)
    return items, None


def as_text(body):
    """A ticket's text for the terminal: Easy Redmine keeps HTML (its editor), GitHub and Redmine Markdown/Textile."""
    body = (body or "").replace("\r\n", "\n")
    if re.search(r"</?(p|br|div|li|ul|ol|h[1-6]|strong|em|span|table|tr|td|a)\b", body, re.I):
        body = re.sub(r"(?i)<br\s*/?>", "\n", body)
        body = re.sub(r"(?i)<li\b[^>]*>", "\n• ", body)
        body = re.sub(r"(?i)</tr>", "\n", body)
        body = re.sub(r"(?i)</(p|div|h[1-6]|ul|ol|table)>", "\n\n", body)
        body = re.sub(r"(?i)<(td|th)\b[^>]*>", " ", body)
        body = re.sub(r"<[^>]+>", "", body)
        body = html.unescape(body).replace("\xa0", " ")
        body = re.sub(r"\n[ \t]+", "\n", body)
    return re.sub(r"\n{3,}", "\n\n", body).strip()


def wrapped(text, width, style="fg", indent=""):
    """Rows of one segment: text wrapped to width, paragraphs and empty lines kept."""
    rows = []
    for para in text.split("\n"):
        lines = textwrap.wrap(para, max(10, width - len(indent)), break_long_words=True, break_on_hyphens=False)
        rows += [[(indent + line, style)] for line in lines] or [[]]
    return rows


def local_time(ts):
    """2026-12-21T09:00:00Z (or with an offset) as 21.12.2026 10:00 in local time."""
    try:
        when = datetime.fromisoformat((ts or "").replace("Z", "+00:00"))
        return when.astimezone().strftime("%d.%m.%Y %H:%M")
    except ValueError:
        return ts or ""


def epoch(ts):
    """An ISO time (2026-12-21T09:00:00Z, or with an offset) as seconds, 0 when it does not parse."""
    try:
        return datetime.fromisoformat((ts or "").replace("Z", "+00:00")).timestamp()
    except ValueError:
        return 0.0


class Ticket:
    """One ticket as the tracker has it now, fetched in the background: `ticket view` (the text), `ticket history`
    (comments and changes) and `ticket statuses` (where it can move). Each part shows as soon as it is there."""

    def __init__(self, target):
        self.target = target  # (root, id, repo, url)
        self.data, self.history, self.statuses = None, None, None
        self.errors = {}
        self.loading = False

    def fetch(self):
        root, tid = self.target[0], self.target[1]
        for part in ("view", "history", "statuses"):
            items, error = run_ticket_json(root, part, tid)
            if error:
                self.errors[part] = error
                continue
            self.errors.pop(part, None)
            if part == "view":
                self.data = items[0] if items else self.data
            elif part == "history":
                self.history = items
            else:
                self.statuses = items
        self.loading = False

    def load(self):
        if self.loading:
            return
        if not self.target[0]:
            self.errors["view"] = "its repository is not cloned here (or not in projects_dirs)"
            return
        self.loading = True
        threading.Thread(target=self.fetch, daemon=True).start()

    def status_names(self):
        """The statuses to offer, the current one left out; None while they are not known."""
        if self.statuses is None:
            return None
        return [x.get("name") for x in self.statuses if x.get("name") and not x.get("current")]


class Activity:
    """What the dashboard does for you, newest last: a step runs in the background with ⋯, then shows ✓ or ✗ and
    the tracker's answer. The footer shows the last one for a few seconds; the ticket's history the running and the
    failed ones."""

    def __init__(self):
        self.entries = []

    def note(self, icon, text, tid=None):
        self.entries.append({"ts": time.time(), "icon": icon, "text": text, "tid": tid})
        del self.entries[:-50]

    def run(self, text, work, after=None, tid=None):
        """work() returns (ok, message); after() runs when it is done (reloads what it changed)."""
        self.note("⋯", text, tid)
        entry = self.entries[-1]

        def go():
            try:
                ok, message = work()
            except Exception as error:  # noqa: BLE001 - shown to the user instead of a crash
                ok, message = False, str(error)
            entry.update(icon="✓" if ok else "✗", text=message or ("done" if ok else "failed"), ts=time.time())
            if after:
                after()
        threading.Thread(target=go, daemon=True).start()

    def recent(self, seconds=8):
        last = self.entries[-1] if self.entries else None
        if last and (last["icon"] == "⋯" or time.time() - last["ts"] < seconds):
            return f"{last['icon']} {last['text']}"
        return ""


class Detail:
    """The ticket screen: one ticket, its data and the agent on the left, its history on the right. Tab moves the
    focus between the two; the history starts at its newest end."""

    def __init__(self, target, item=None):
        self.item = item  # the ticket in my tickets, when it was opened from there (g needs its "repos")
        self.ticket = Ticket(target)
        self.focus = "right"
        self.scroll = {"left": 0, "right": None}  # right None: stick to the newest
        self.step = None  # h/l: the visit of the flow (visits) the history is scrolled to
        self.anchors = []  # the history's line of each visit, from the last frame
        self.shown = {}  # name -> (first line shown, the last possible first line, lines shown), from the last frame

    def step_by(self, n):
        if self.anchors:
            last = len(self.anchors) - 1
            self.step = max(0, min(last, (last if self.step is None else self.step) + (0 if self.step is None and n > 0 else n)))
            self.focus = "right"

    def scroll_by(self, n):
        self.step = None
        first, top, _ = self.shown.get(self.focus, (0, 0, 1))
        new = max(0, first + n)
        self.scroll[self.focus] = None if self.focus == "right" and new >= top else min(new, top)

    def page(self):
        return max(1, self.shown.get(self.focus, (0, 0, 2))[2] - 1)

    @property
    def target(self):
        return self.ticket.target


def repo_of_cwd():
    """(name, root) of the repository the dashboard was started in, as bin/ticket names it, or None."""
    try:
        common = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
                                capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None
    if not common.endswith("/.git"):
        return None
    root = os.path.dirname(common)
    return os.path.basename(root), root


class Mine:
    """Your tickets from the trackers of the known repositories, fetched in the background: a tracker behind a VPN
    must not freeze the screen. One `ticket mine --all` per tracker, not per repository: all your GitHub issues in
    one search, and one call per Redmine (every repository on it would list the same tickets).

    A Redmine ticket does not say which repository it is worked in: when several repositories share the tracker, its
    item carries them all in "repos" ([name, root] pairs) and "root" is only the one the tracker was asked from (good
    for status, comment, assignee and the ticket's data, never for an agent). View.work_repo() and g settle it."""

    def __init__(self):
        self.items, self.errors, self.untracked = [], [], []
        self.loading, self.fetched = False, None
        self.asked = 0.0  # when the last fetch started
        self._lock = threading.Lock()

    def fetch(self, roots):
        groups, members, untracked = {}, {}, []
        for repo, root in sorted(roots.items()):
            config = ticket_config.effective(root)
            tracker = config.get("tracker")
            if tracker == "none":  # a repository without tickets, set so on purpose
                continue
            if not tracker:
                untracked.append(repo)
                continue
            if tracker == "github":
                key = ("github",)
            elif tracker == "redmine":
                key = ("redmine", os.environ.get("REDMINE_URL") or config.get("redmine_url", ""))
            else:
                key = (tracker, root)
            groups.setdefault(key, (tracker, repo, root))
            members.setdefault(key, []).append([repo, root])
        items, errors, seen = [], [], set()
        for group, (tracker, repo, root) in groups.items():
            try:
                out = subprocess.run(["sh", TICKET, "mine", "--all", "--json"], cwd=root, capture_output=True,
                                     text=True, timeout=60)
            except (OSError, subprocess.SubprocessError) as error:
                errors.append(f"{tracker} ({repo}): {error}")
                continue
            if out.returncode != 0:
                errors.append(f"{tracker} ({repo}): " + (out.stderr.strip().splitlines() or ["failed"])[-1])
                continue
            for line in out.stdout.split("\n"):
                try:
                    item = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(item, dict):
                    continue
                key = item.get("url") or f"{root}#{item.get('id')}"
                if key in seen:
                    continue
                seen.add(key)
                project = item.get("project") or ""
                if tracker == "github":  # the issue's own repository, when it is cloned here
                    item_repo, item_root = project or repo, roots.get(project) if project else root
                else:
                    item_repo, item_root = repo, root
                extra = {"repos": members[group]} if tracker != "github" and len(members[group]) > 1 else {}
                items.append({**item, "repo": item_repo, "root": item_root, "label": project or repo, "key": key, **extra})
        items.sort(key=lambda m: m.get("updated") or "", reverse=True)
        with self._lock:
            self.items, self.errors, self.untracked = items, errors, untracked
            self.loading, self.fetched = False, time.time()

    def refresh(self, roots):
        with self._lock:
            if self.loading:
                return
            self.loading, self.asked = True, time.time()
        threading.Thread(target=self.fetch, args=(roots,), daemon=True).start()


# The names of statuses differ between trackers: the words of those in work, then review, test, the unknown ones, not
# started and finished
STATUS_ORDER = [(0, ("progress", "toku", "realiz", "doing")), (1, ("review",)), (2, ("test", "qa")),
                (5, ("resolved", "closed", "done", "rozwi", "zamkni")), (4, ("new", "now", "todo", "to do", "open"))]


def status_rank(status):
    """What my tickets are sorted by: the place of the status, then its name, so one status stays together."""
    name = (status or "").lower()
    return next((rank for rank, words in STATUS_ORDER if any(w in name for w in words)), 3), name


class View:
    """What the user picked: the ticket, the repository filter, archived on/off, the replay position, and whether
    j/k move in my tickets or on the board."""

    def __init__(self):
        self.focus = "board"
        self.mine_sel = None
        self.sel = None
        self.repo = "all"
        self.archived = False
        self.cursor = None  # None = live (the whole log)
        self.message = ""
        self.detail = None  # the ticket screen (Detail) while it is open
        self.activity = Activity()
        self.help = False  # ? shows all the keys
        self.phase = None  # the step of the flow's animation (None: from the clock; --once: 0)

    def visible(self, snap):
        ts = [t for t in snap["tickets"]
              if (self.repo == "all" or t["repo"] == self.repo) and (self.archived or not t["archived"])]
        col = lambda t: "yours" if t["archived"] else t["column"]  # noqa: E731
        return [t for key, _, _ in COLUMNS for t in ts if col(t) == key]

    def selected(self, snap):
        vs = self.visible(snap)
        for t in vs:
            if t["key"] == self.sel:
                return t
        return vs[0] if vs else None

    def mine_visible(self, mine):
        """My tickets by status (status_rank), the newest first in each."""
        ms = [m for m in mine.items if self.repo == "all" or m["repo"] == self.repo]
        return sorted(ms, key=lambda m: status_rank(m.get("status")))

    def mine_selected(self, mine):
        ms = self.mine_visible(mine)
        for m in ms:
            if m["key"] == self.mine_sel:
                return m
        return ms[0] if ms else None

    def shown(self, snap, mine):
        """The run whose log, diff and tests are on the screen: the one picked on the board, or the one on the picked
        ticket of mine (None without an agent on it)."""
        if self.focus != "mine" or mine is None:
            return self.selected(snap)
        m = self.mine_selected(mine)
        where = m and self.work_repo(m, snap)
        run = self.agent_of(snap, where[0], str(m.get("id"))) if where else None
        return run if run and not run["archived"] else None

    def agent_of(self, snap, repo, tid):
        """The /ticket session of that ticket on the board, if there is one (the open one before a merged one)."""
        found = [t for t in snap["tickets"] if t["repo"] == repo and t["id"] == tid]
        return next((t for t in found if not t["archived"]), found[0] if found else None)

    @staticmethod
    def work_repo(m, snap):
        """(name, root) of the repository a ticket of mine is worked in, or None when only the user can tell: its
        tracker serves several repositories and no /ticket session of it runs in one of them."""
        if not m.get("repos"):
            return (m["repo"], m["root"]) if m.get("root") else None
        roots = dict(m["repos"])
        found = [t for t in snap["tickets"] if t["id"] == m.get("id") and t["repo"] in roots]
        agent = next((t for t in found if not t["archived"]), found[0] if found else None)
        return (agent["repo"], roots[agent["repo"]]) if agent else None

    def target(self, snap, mine):
        """The ticket the keys s, c, g and o act on: (repository root, id, repository name, url) or None. For a
        ticket whose repository is not settled the root is the tracker's (see Mine); g asks for the right one."""
        if self.focus == "mine":
            m = self.mine_selected(mine)
            if not (m and m["root"]):
                return None
            repo, root = self.work_repo(m, snap) or (m["repo"], m["root"])
            return root, m["id"], repo, m.get("url", "")
        t = self.selected(snap)
        root = t and snap.get("roots", {}).get(t["repo"])
        return (root, t["id"], t["repo"], t["url"]) if t and root else None


# ─── Layout: rows of (text, style) segments ───

def clip(segments, width):
    """Cuts a row of segments to width columns (one column per character: the text here has no wide characters)."""
    out, used = [], 0
    for text, style in segments:
        if used >= width:
            break
        if used + len(text) > width:
            text = text[:max(0, width - used - 1)] + "…"
        out.append((text, style))
        used += len(text)
    return out


def length(segments):
    return sum(len(t) for t, _ in segments)


def boxed(title, lines, width, height, scroll_to=None, title_style="hi", corners="┌┐└┘", pinned=0):
    """A box of width × height with the title in its top border and lines (segment rows) inside, scrolled so that
    the line scroll_to is visible. The first `pinned` lines do not scroll away (fewer of them in a low box: the rest
    keeps at least 5 rows). A selected line is selected across the whole box. corners="╭╮╰╯": rounded boxes of the
    ticket screen."""
    inner_w, inner_h = width - 2, max(0, height - 2)
    pinned = max(0, min(pinned, inner_h - 5))
    start = pinned
    if scroll_to is not None and scroll_to >= inner_h:
        start = scroll_to - (inner_h - pinned) + 1
    top = [(corners[0] + "─", "line")] + clip(title, inner_w - 2) + [("", "line")]
    top.append(("─" * max(0, width - 1 - length(top)) + corners[1], "line"))
    rows = [top]
    for line in lines[:pinned] + lines[start:start + inner_h - pinned]:
        body = clip(line, inner_w - 1)
        fill = "sel" if any("sel" in (style or "").split("+") for _, style in body) else None
        rows.append([("│", "line"), (" ", fill)] + body + [(" " * (inner_w - 1 - length(body)), fill), ("│", "line")])
    while len(rows) < height - 1:
        rows.append([("│", "line"), (" " * inner_w, None), ("│", "line")])
    rows.append([(corners[2] + "─" * inner_w + corners[3], "line")])
    return rows


def cut(segments, start, end):
    """The columns start..end of a row of segments, padded with spaces when the row is shorter."""
    out, x = [], 0
    for text, style in segments:
        a, b = max(start, x), min(end, x + len(text))
        if a < b:
            out.append((text[a - x:b - x], style))
        x += len(text)
    if x < end:
        out.append((" " * (end - max(start, x)), None))
    return out


def overlay(rows, block, top, left):
    """rows with block (rows of equal width) laid over them at (top, left)."""
    out = list(rows)
    for i, row in enumerate(block):
        y = top + i
        if 0 <= y < len(out):
            w = length(row)
            out[y] = cut(out[y], 0, left) + row + cut(out[y], left + w, left + w + max(0, length(out[y]) - left - w))
    return out


def side_by_side(*blocks):
    """Joins blocks (lists of rows) left to right; they have the same height."""
    return [sum((block[i] for block in blocks), []) for i in range(len(blocks[0]))]


def card(t, now, selected, focused=True):
    st = state(t)
    meta = (t["stage"] == "blocked" and t["blocked_reason"]) \
        or (t["review_rounds"] and f"round {t['review_rounds']} · {len(t['findings'])} findings") \
        or (t["mr"] and "draft " + ("MR" if "merge_requests" in t["mr"] else "PR")) \
        or (t["files"] and f"{len(t['files'])} files") or (t["archived"] and "archived") or t["tracker"]
    sel = "sel" if selected and focused else None  # j/k move in my tickets: only the > stays
    lines = [
        [("> " if selected else "  ", "hi"), (f"{ICON[st]} #{t['id']} {t['stage']}", STYLE_OF_STATE[st]),
         (f" · {ago(now - (t['updated'] or now))}", "dim")],
        [("  " + (t["title"] or "(no title)"), "hi")],
        [(f"  {t['repo']} · {meta}", "dim")],
    ] + [[(f"  ⚠ shares files with #{o['ticket']}", "red")] for o in t["overlaps"]]
    return [[(text, f"{style}+sel" if sel and style else ("sel" if sel else style)) for text, style in line]
            for line in lines]


def stage_bar(t, stages, width):
    total = sum(t["durations"].get(s, 0) for s in stages) or 1  # without the time blocked, which is no stage
    st = state(t)
    reached = [s for s in stages if s in t["durations"] or s == t["stage"]]
    usable = max(0, width - 3 * len(stages))  # every stage gets 2 cells and a space, the rest by its time
    bar = []
    for s in stages:
        on = s in reached
        n = 2 + (int(t["durations"].get(s, 0) / total * usable) if on else 0)
        style = STYLE_OF_STATE[st] if on and s == t["stage"] and s != "done" else "line"
        bar.append((("█" if on else "░") * n + " ", style))
    legend = "  →  ".join(f"{s} {ago(t['durations'].get(s, 0))}" for s in reached)
    return clip(bar, width), [(legend, "dim")], ago(sum(t["durations"].values()))


def head_lines(t, stages, width):
    st = state(t)
    lines = [
        [(f"{ICON[st]} {t['stage']}", STYLE_OF_STATE[st]),
         (f" · {t['repo']} · {t['tracker']}" + (f" · claude {t['agent']}" if t["agent"] else ""), "dim")],
        [(t["title"] or "(no title)", "bold")],
        [("branch: ", "dim"), (t["branch"] or "(not created yet)", "purple"),
         (f" ← {t['base']}" if t["base"] else "", "dim")],
    ]
    if t["stage"] == "blocked":
        lines.append([("!! BLOCKED ", "red+bold"), (t["blocked_reason"] or "the agent needs you", "fg")])
    for o in t["overlaps"]:
        lines.append([("!! WARNING ", "red+bold"),
                      (f"#{o['ticket']} changes the same files: {', '.join(o['files'])}", "fg")])
    bar, legend, total = stage_bar(t, stages, width)
    blocked = t["durations"].get("blocked", 0)
    lines += [[], [("stages", "dim"), (f"  total {total}", "dim"),
                   (f" · blocked {ago(blocked)} of it" if blocked else "", "orange")], bar, legend]
    return lines


def side_lines(t):
    lines = [[("── agent review", "hi")]]
    if not t["findings"]:
        lines.append([(f"{t['review_rounds']} rounds · no findings" if t["review_rounds"] else "not reviewed yet",
                       "dim")])
    for f in t["findings"]:
        sev = {"high": "red", "medium": "orange"}.get(f["severity"], "dim")
        answer = (f["outcome"] or "open") + (f": {f['reason']}" if f["reason"] else "")
        lines.append([(f"{f['fid']:<4}", sev), (f["summary"], "hi")])
        lines.append([("    ", None), (f"{f['severity']} · {f['file']}", "dim")])
        lines.append([("    → ", "dim"), (answer, "green" if f["outcome"] == "fixed" else
                                           "orange" if f["outcome"] else "dim")])
    lines += [[], [("── git diff --stat", "hi"), ("   d: full diff" if t["worktree"] else "", "dim")]]
    shared = {f: "#" + o["ticket"] for o in t["overlaps"] for f in o["files"]}
    if not t["files"]:
        lines.append([("no branch yet" if not t["branch"] else
                       "worktree removed (merged?)" if t["archived"] else "no changes yet", "dim")])
    for f in t["files"]:
        lines.append([(f"+{f['add']:<4}", "green"), (f"-{f['del']:<4}", "red"), (f["path"], "hi"),
                      (f"  {shared[f['path']]}" if f["path"] in shared else "", "red")])
    lines += [[], [("── tests", "hi")]]
    if not t["tests"]:
        lines.append([("no test runs logged", "dim")])
    for x in t["tests"]:
        ok = x.get("result") == "pass"
        lines.append([("[ok] " if ok else "[x]  ", "green" if ok else "red"), (f"$ {x.get('command', '')}", "hi")])
        if x.get("summary"):
            lines.append([("     " + x["summary"], "dim")])
        if x.get("known_fail"):
            lines.append([("     failed on the base too: " + x["known_fail"], "dim")])
    return lines


WAVE = "≈∼~∼"


def flow_strip(snap, view, width, height):
    """The flow above the board: every open ticket a lane through the stages, its marker where it is (● the agent
    at work, pulsing, with a wave running to the next stage; ? it waits for you, blinking; ✗ blocked; ✓ done), and
    the newest events of all tickets flowing under it. [] when there is no room or no agent works or needs you."""
    tickets = [t for t in view.visible(snap) if not t["archived"] and state(t) in ("waiting", "blocked", "working")]
    if not tickets or height < 26 or width < 60:
        return []
    order = {"waiting": 0, "blocked": 1, "working": 2, "idle": 3, "done": 4}
    tickets.sort(key=lambda t: (order[state(t)], -(t["updated"] or 0)))
    tall = height >= 46  # a short terminal: two lanes and the newest event, so the board keeps its room
    lanes = tickets[:4 if tall else 2]
    feed_n = 3 if tall else 1
    phase = int(time.time() * 4) if view.phase is None else view.phase
    now, stages = snap["now"], snap["stages"]
    inner = width - 4
    label_w = min(46, inner * 2 // 5)
    track_w = inner - label_w - 2
    xs = [round(i * (track_w - 1) / (len(stages) - 1)) for i in range(len(stages))]

    names = [" "] * track_w
    for i, s in enumerate(stages):  # each name starts at its stage (the last one ends there), cut before the next
        start = min(xs[i], track_w - len(s))
        room = (xs[i + 1] - start - 1) if i + 1 < len(stages) else track_w - start
        for j, ch in enumerate(s[:max(0, room)]):
            names[start + j] = ch
    lines = [[("".join(names), "dim")]]

    for t in lanes:
        st = state(t)
        k = stages.index(t["stage"]) if t["stage"] in stages else \
            max([stages.index(s) for s in t["durations"] if s in stages] or [0])
        cells = [(" ", None)] * track_w
        for x in range(xs[k] + 1):
            cells[x] = ("·", "dim") if x in xs else ("─", "line")
        pulse = phase % 2 == 0
        mark = {"working": ("●" if pulse else "○", "blue+bold"), "waiting": ("?", "orange+bold" if pulse else "orange"),
                "blocked": ("✗", "red+bold"), "done": ("✓", "green+bold"), "idle": ("○", "dim")}[st]
        cells[xs[k]] = mark
        if st == "working" and k + 1 < len(stages):  # the work flowing on to the next stage
            for x in range(xs[k] + 1, xs[k + 1]):
                cells[x] = (WAVE[(x - phase) % len(WAVE)], "blue")
        track = []
        for ch, style in cells:  # neighbours of one style as one segment
            if track and track[-1][1] == style:
                track[-1] = (track[-1][0] + ch, style)
            else:
                track.append((ch, style))
        sel = t["key"] == view.sel
        age = ago(now - (t["updated"] or now))
        what = {"waiting": "needs you", "blocked": "blocked", "done": "done", "working": age,
                "idle": f"idle {age}"}[st]
        label = clip([("> " if sel else "  ", "hi"), (f"#{t['id']} ", STYLE_OF_STATE[st]),
                      (t["title"] or "(no title)", "hi" if sel else "fg")], label_w - len(what) - 2)
        label += [(" " * (label_w - length(label) - len(what)), None), (what, STYLE_OF_STATE[st])]
        lines.append(track + [("  ", None)] + label)

    seen = {t["key"]: t for t in tickets}
    id_w = max(len(t["id"]) for t in tickets) + 3
    feed = sorted(((e.get("ts") or "", t, e) for t in seen.values() for e in t["events"]
                   if e.get("type") not in ("stage",)), key=lambda x: x[0], reverse=True)[:feed_n]
    if feed and tall:
        lines.append([("─" * inner, "line")])
    for ts, t, e in feed:
        kind = e.get("type", "")
        icon, style = ("?", "orange") if kind in ("question", "answer") else \
            ("◆", "blue") if kind in ("status", "comment", "assign") else ("●", STYLE_OF_TYPE.get(kind, "dim"))
        lines.append([(hhmm(ts) + "  ", "dim"), (f"#{t['id']}".ljust(id_w), "fg"), (icon + " ", style),
                      (f"{kind:<14} ", style), (event_text(e), "dim")])
    more = len(tickets) - len(lanes)
    title = [("flow", "hi"), (f" · {len(tickets)} active" + (f", {more} more on the board" if more > 0 else ""), "dim")]
    return boxed(title, lines, width, len(lines) + 2, corners="╭╮╰╯")


def mine_box(snap, view, mine, width, cap, fill=False):
    """My tickets in at most cap rows (fill: exactly cap)."""
    now = snap["now"]
    focused = view.focus == "mine"
    ms = view.mine_visible(mine)
    sel = view.mine_selected(mine)
    view.mine_sel = sel["key"] if sel else None
    agents = {t["key"]: t for t in snap["tickets"] if not t["archived"]}
    status_w = min(18, max([len(m.get("status") or "") for m in ms] + [6]))
    lines, scroll_to, previous = [], None, None
    for m in ms:
        on = focused and m is sel
        if m is sel:
            scroll_to = len(lines)
        status = m.get("status") or ""
        first = status.lower() != previous  # the first of its status names the group, the others repeat it dimmed
        previous = status.lower()
        where = view.work_repo(m, snap)
        agent = agents.get(f"{where[0]}/{m.get('id')}") if where else None
        line = [("> " if on else "  ", "hi"), (f"#{m.get('id', ''):<7}", "blue"),
                (f"{status[:status_w]:<{status_w}}  ", "hi+bold" if first else "dim")]
        run = [(f"  {ICON[state(agent)]} {agent['stage']}", STYLE_OF_STATE[state(agent)])] if agent else []
        room = width - 3 - length(line) - length(run)  # the title gives way to the agent, the project to both
        title = clip([(m.get("title") or "", "hi")], room)
        label = [(f"  {m['label']}", "dim")]
        line += title + (label if length(title + label) <= room else []) + run
        lines.append([(text, f"{style}+sel" if on else style) for text, style in line])
    if not ms:
        lines.append([("  loading…" if mine.loading or mine.fetched is None else
                       "  -- nothing assigned to you --", "dim")])
        if mine.untracked and not mine.loading:
            names = ", ".join(mine.untracked[:6]) + (" …" if len(mine.untracked) > 6 else "")
            lines += wrapped(f"no tracker set for {names}: claude/ticket.local.json in the dotfiles (see ticket.example.json)",
                             width - 4, "orange", indent="  ")
    for error in mine.errors[:2]:
        lines += wrapped("✗ " + error, width - 4, "red", indent="  ")
    info = ("loading…" if mine.loading else f"{ago(now - mine.fetched)} ago" if mine.fetched else "")
    height = cap if fill else min(cap, len(lines) + 2)
    room = height - 2
    start = max(0, (scroll_to or 0) - room + 1)  # as boxed scrolls
    count = f" ({len(ms)})" if len(ms) <= room else f" {start + 1}–{min(start + room, len(ms))} of {len(ms)}"
    title = [("my tickets", ("blue" if focused else "fg") + "+bold"), (count, "dim"),
             (f" · {info}" if info else "", "dim")]
    return boxed(title, lines, width, height, scroll_to)


def short_time(ts):
    """Seconds as 21.12 10:00 in local time."""
    return time.strftime("%d.%m %H:%M", time.localtime(ts)) if ts else "--.-- --:--"


def next_step(agent, status, now):
    """What is up to you now, on the first line of the ticket screen: (text, style)."""
    if not agent or agent["archived"]:
        return "no agent on it · g hands it to one", "dim"
    st, back = state(agent), "enter: its session"
    if st == "done":
        if status_rank(status)[0] == 5:
            return "finished · x takes it off the board", "green"
        if agent["mr"]:
            return "the draft waits for your review · p opens it, d the diff", "green"
        return "the agent is done, without a PR/MR · d: the diff", "green"
    if st == "blocked":
        return f"blocked, it needs you · {back}", "red"
    if agent["agent"] == "waiting":
        return f"the agent waits for your answer · {back}", "orange"
    if agent["agent"] == "working":
        in_stage = agent["durations"].get(agent["stage"], 0)
        return f"nothing, the agent works: {agent['stage']}" + (f", {ago(in_stage)}" if in_stage else ""), "blue"
    if agent["agent"]:
        return f"the agent ended its turn in {agent['stage']} · {back}", "orange"
    return f"stopped in {agent['stage']}, its session is closed · enter opens it again", "orange"


def ticket_lines(tk, agent, now, width):
    """The left side of the ticket screen: the head with what s and A can change, the agent, the text."""
    inner = width - 4
    d = tk.data
    if d is None:
        error = tk.errors.get("view")
        return [[(f"✗ {error}", "red")]] if error else [[("loading…", "dim")]]
    step, style = next_step(agent, d.get("status"), now)
    lines = [[("→ ", style + "+bold")] + line if n == 0 else [("  ", None)] + line
             for n, line in enumerate(wrapped(step, inner - 2, style))]
    lines += [[]] + wrapped(d.get("title") or "(no title)", inner, "bold") + [[]]
    names = tk.status_names()
    if names is None:
        options = "s: …" if not tk.errors.get("statuses") else "s: type one"
    else:
        options = "s → " + " · ".join(names) if names else "s: no other status allowed"
    status = d.get("status") or "-"
    lines.append([("status   ", "dim"), (f"{status:<14} ", "orange"), (options, "dim")])
    who = d.get("assignee") or "nobody"
    lines.append([("assignee ", "dim"), (f"{who:<14} ", "green" if d.get("assignee") else "dim"), ("A → change", "dim")])
    lines.append([("author   ", "dim"), (d.get("author") or "-", "fg")])
    if d.get("labels"):
        lines.append([("labels   ", "dim"), (" · ".join(d["labels"]), "purple")])
    lines.append([(d.get("url") or "", "dim")])
    for part, error in sorted(tk.errors.items()):  # a reload failed: what was there stays, with the error
        lines.append([(f"✗ {part}: {error}", "red")])

    lines += [[], [("── agent", "hi")]]
    if not agent:
        lines.append([("no agent on it · ", "dim"), ("g", "hi"), (" hands it to one (in a new tab)", "dim")])
    else:
        st = state(agent)
        in_stage = agent["durations"].get(agent["stage"], 0)
        lines.append([(f"{ICON[st]} {agent['stage']}", STYLE_OF_STATE[st]),
                      (f" · {ago(in_stage)} in it" if in_stage else "", "dim"),
                      (f" · last step {ago(now - (agent['updated'] or now))} ago", "dim")])
        if agent["branch"]:
            lines.append([("  branch ", "dim"), (agent["branch"], "purple"),
                          (f" ← {agent['base']}" if agent["base"] else "", "dim")])
        if agent["stage"] == "blocked":
            lines.append([("  ✗ blocked: ", "red+bold"), (agent["blocked_reason"] or "it needs you", "fg")])
        if agent["agent"] == "waiting":
            asked = [e for e in agent["events"] if e.get("type") == "question"]
            lines.append([("  ? waiting for you", "orange+bold"),
                          (" · enter: its session", "dim")])
            if asked:
                lines += wrapped(f"\u201e{asked[-1].get('text', '')}\u201d", inner, "orange", indent="    ")
        elif agent["agent"] == "working" and agent.get("pane"):
            lines.append([("  working · enter: its session", "dim")])
        if agent["findings"]:
            fixed = sum(f["outcome"] == "fixed" for f in agent["findings"])
            lines.append([("  review ", "dim"), (f"{len(agent['findings'])} findings, {fixed} fixed", "fg")])
        if agent["mr"]:
            lines.append([("  draft ", "dim"), (agent["mr"], "green"), ("  p", "hi")])
        for o in agent["overlaps"]:
            lines.append([(f"  ⚠ shares files with #{o['ticket']}", "red")])

    lines += [[], [("── description", "hi")]]
    body = as_text(d.get("body"))
    lines += wrapped(body, inner) if body else [[("(empty)", "dim")]]
    for a in d.get("attachments") or []:
        lines.append([("+ attachment ", "dim"), (a.get("name") or "", "fg")])
    return lines


def visits(agent, now):
    """The way of a run through the stages, in order, also back and into blocked: {name, seconds, events, ts}. A stage
    logged twice in a row is one visit; the last one runs until now, or has no time when it is done."""
    out = []
    for e in agent["events"]:
        if e.get("type") == "stage":
            if not out or out[-1]["name"] != e.get("name"):
                out.append({"name": e.get("name") or "?", "ts": epoch(e.get("ts")), "events": []})
        elif out:
            out[-1]["events"].append(e)
    for v, after in zip(out, out[1:] + [None]):
        v["seconds"] = after["ts"] - v["ts"] if after else now - v["ts"]
        if v["name"] == "done":
            v["seconds"] = None
    return out


def visit_note(v):
    """What happened in a stage, in a few words: ["1 commit", "2 tests"]."""
    count = lambda kind: sum(e.get("type") == kind and not e.get("replaces") for e in v["events"])  # noqa: E731
    return [f"{n} {word}{'s' if n > 1 else ''}" for word, n in
            ((w, count(w)) for w in ("question", "commit", "test", "finding")) if n]


def flow_path(agent, stages, now, width, phase, max_rows=2, step=None):
    """The flow on the ticket screen: the visits joined by a line (✓ passed, ↺ back in a stage, ✗ blocked, the
    current one as in the flow of the dashboard), under each its time and what happened, then the stages ahead, dim.
    Goes on in the next row when the width ends; of a long way the last max_rows rows, or those with step, the visit
    picked with h/l."""
    way = visits(agent, now)
    if not way:
        return []
    st, pulse, seen, nodes = state(agent), phase % 2 == 0, set(), []
    for i, v in enumerate(way):
        name = v["name"]
        if i == len(way) - 1:
            icon, style = {"working": ("●" if pulse else "○", "blue+bold"), "waiting": ("?", "orange+bold"),
                           "blocked": ("✗", "red+bold"), "done": ("✓", "green+bold")}.get(st, ("○", "fg"))
        else:
            icon, style = ("✗", "red") if name == "blocked" else ("↺", "orange") if name in seen else ("✓", "green")
        seen.add(name)
        when = ago(v["seconds"]) if v["seconds"] is not None else time.strftime("%H:%M", time.localtime(v["ts"]))
        nodes.append((icon, name, style, when, visit_note(v)))
    reached = [stages.index(v["name"]) for v in way if v["name"] in stages]
    now_at = len(nodes) - 1
    if st != "done":
        nodes += [("·", name, "dim", "", []) for name in stages[(reached[-1] if reached else -1) + 1:]]
    rows, row, used = [], [], 0
    for n, node in enumerate(nodes):
        need = max(len(text) for text in [node[1], node[3]] + node[4]) + 6
        if row and used + need > width:
            rows.append(row)
            row, used = [], 0
        row.append((n, node, need))
        used += need
    rows.append(row)
    lines, cut_rows = [], max(0, len(rows) - max_rows)
    if step is not None:
        cut_rows = min(cut_rows, next(i for i, row in enumerate(rows) if any(n == step for n, _, _ in row)))
    if cut_rows:
        lines.append([(f"… {sum(len(x) for x in rows[:cut_rows])} steps before", "dim")])
    for row in rows[cut_rows:cut_rows + max_rows]:
        spare = min(8, (width - sum(need for _, _, need in row)) // len(row))  # room shared between the lines
        top, times, notes = [], [], []
        for n, (icon, name, style, when, note), need in row:
            cell = need + spare
            top += [(icon + " ", style), (name, "hi+bold+sel" if n == step else style if n == now_at else
                                          "dim" if n > now_at else "hi"), (" ", None)]
            gap = cell - len(name) - 3
            if n == len(nodes) - 1:
                top.append((" " * gap, None))
            elif n == now_at and st == "working":
                top.append(("".join(WAVE[(x - phase) % len(WAVE)] for x in range(gap - 1)) + " ", "blue"))
            else:
                top.append(("─" * (gap - 1) + " ", "line"))
            times.append((f"  {when}".ljust(cell), "dim"))
            notes.append((note, cell))
        under = [[(f"  {note[i] if i < len(note) else ''}".ljust(cell), "dim") for note, cell in notes]
                 for i in range(max(len(note) for note, _ in notes))]
        lines += ([[]] if lines else []) + [top, times] + under
    return lines


# Agent events the tracker's history shows itself (the agent or the dashboard changed the ticket there)
MIRRORED = {"status", "comment", "assign"}


def history_lines(tk, agent, activity, width, now, anchors=None, step=None):
    """The right side: the tracker's comments and changes (◆), the agent's steps (●) and the dashboard's own steps
    that run or failed (◇), oldest first; each stage of the agent is a heading. A bot's comment takes one line.
    anchors: a list that gets the line of each stage's heading; step: the one picked with h/l."""
    inner = width - 4
    entries, times, started = [], {}, False
    if agent:  # the time of each visit, for its heading
        times = {(v["name"], v["ts"]): v["seconds"] for v in visits(agent, now)}
    for h in tk.history or []:
        entries.append((epoch(h.get("date")), "tracker", h))
    for e in (agent or {}).get("events", []):
        if e.get("type") not in MIRRORED:
            entries.append((epoch(e.get("ts")), "agent", e))
    for e in activity.entries:
        if e.get("tid") == tk.target[1] and e["icon"] in ("⋯", "✗"):
            entries.append((e["ts"], "you", e))
    entries.sort(key=lambda x: x[0])
    if not entries:
        error = tk.errors.get("history")
        return [[(f"✗ {error}", "red")]] if error else [[("loading…" if tk.history is None else "nothing yet", "dim")]]
    lines = []
    for ts, source, e in entries:
        when = (short_time(ts) + " ", "dim")
        if source == "tracker":
            if e.get("kind") == "comment" and re.search(r"\bbot\b", e.get("author") or "", re.I):
                text = " · ".join(x.strip() for x in as_text(e.get("text")).splitlines() if x.strip())
                lines.append([when, ("◆ ", "dim"), (f"{e['author']}: {text}", "dim")])
            elif e.get("kind") == "comment":
                lines += [[], [when, ("◆ ", "blue"), (e.get("author") or "?", "blue+bold"), (" commented", "dim")]]
                lines += wrapped(as_text(e.get("text")), inner, indent="    ")
                lines.append([])
            else:
                lines.append([when, ("◆ ", "blue"), (e.get("text") or "", "fg"),
                              (f"  {e.get('author')}" if e.get("author") else "", "dim")])
        elif source == "agent":
            kind = e.get("type", "")
            if kind == "start":
                if started and not e.get("resumed"):  # /ticket run again on the same ticket
                    continue
                started = True
            if kind == "stage":
                name = e.get("name") or "?"
                style = "red+bold" if name == "blocked" else "green+bold" if name == "done" else "blue+bold"
                if (name, ts) in times:  # not when it is logged again in the same visit
                    spent = f" · {ago(times[name, ts])}" if times[name, ts] is not None else ""
                    head = [when, ("── ", "line"), (name, style), (spent + " ", "dim")]
                    head.append(("─" * max(0, inner - length(head)), "line"))
                    if anchors is not None:
                        if step == len(anchors):
                            head = [(text, (style or "fg") + "+sel") for text, style in head]
                        anchors.append(len(lines) + 1)
                    lines += [[], head]
                if e.get("reason"):
                    lines += wrapped(e["reason"], inner, indent=" " * 14)
                continue
            texts = wrapped(event_text(e), inner - 24) or [[]]
            lines.append([when, ("● ", "purple"), (f"{'reply' if kind == 'finding_answer' else kind:<9} ",
                                                   STYLE_OF_TYPE.get(kind, "dim"))] + texts[0])
            lines += [[(" " * 24, None)] + line for line in texts[1:]]
        else:
            lines.append([when, ("◇ ", "red" if e["icon"] == "✗" else "dim"), (f"{e['icon']} {e['text']}",
                                                                              "red" if e["icon"] == "✗" else "fg")])
    return lines


def detail_frame(snap, view, width, height, foot_w=None):
    """The ticket screen: rows of segments, like board_frame. foot_w: the footer's width, when the screen is drawn
    in a window (ticket_window) and its keys go across the whole screen."""
    foot_w = foot_w or width
    dt = view.detail
    tk = dt.ticket
    root, tid, repo, url = dt.target
    agent = view.agent_of(snap, repo, tid)
    d = tk.data or {}
    if dt.item and dt.item.get("repos") and not view.work_repo(dt.item, snap):
        repo = dt.item["label"]  # the repository is not settled yet: the project, not a guess
    head = [("░▒▓ ", "bold"), (f"#{tid} · {repo}", "bold"), (" ▓▒░  ", "bold"), (d.get("title") or "", "hi")]
    right = [("reloading…  " if tk.loading and tk.data else "", "dim"), ("esc back   ", "dim"),
             (time.strftime("%H:%M", time.localtime(snap["now"])), "hi")]
    head = clip(head, width - length(right) - 1)
    rows = [head + [(" " * (width - length(head) - length(right)), None)] + right]

    if agent and height >= 30:
        phase = int(time.time() * 4) if view.phase is None else view.phase
        path = flow_path(agent, snap["stages"], snap["now"], width - 4, phase, max_rows=2 if height >= 45 else 1,
                         step=dt.step)
        if path:
            total = ago(sum(v["seconds"] or 0 for v in visits(agent, snap["now"])))
            rows += boxed([(" flow ", "hi"), (f"· {total} ", "dim")], path, width, len(path) + 2, corners="╭╮╰╯")
    body_h = height - len(rows) - 1  # the header, the flow and the footer
    wide = width >= 100
    left_w = max(40, width * 9 // 20) if wide else width
    left = ticket_lines(tk, agent, snap["now"], left_w)
    right_w = width - left_w if wide else width
    dt.anchors = []
    hist = history_lines(tk, agent, view.activity, right_w, snap["now"], dt.anchors, dt.step)
    if dt.step is not None and dt.step < len(dt.anchors):
        dt.scroll["right"] = dt.anchors[dt.step]
    left_h, right_h = (body_h, body_h) if wide else (body_h // 2, body_h - body_h // 2)

    def box(name, title, lines, w, h):
        inner_h = h - 2
        top = max(0, len(lines) - inner_h)
        scroll = dt.scroll[name]
        scroll = top if scroll is None else max(0, min(scroll, top))
        if name == "left" or dt.scroll[name] is not None:
            dt.scroll[name] = scroll
        dt.shown[name] = (scroll, top, inner_h)
        more_up, more_down = scroll, len(lines) - scroll - inner_h
        style = "blue+bold" if dt.focus == name else "hi"
        title = [(title, style)] + ([(f" ↑{more_up}", "dim")] if more_up > 0 else []) + \
            ([(f" ↓{more_down}", "dim")] if more_down > 0 else [])
        return boxed([(" ", None)] + title + [(" ", None)], lines[scroll:], w, h, corners="╭╮╰╯")

    left_box = box("left", "ticket", left, left_w, left_h)
    right_box = box("right", "history  ◆ tracker  ● agent", hist, right_w, right_h)
    rows += side_by_side(left_box, right_box) if wide else left_box + right_box

    foot = [(" TICKET ", "mode"), (f" {repo} ", "seg"), (f" #{tid} {d.get('status') or ''} ", "bar")]
    keys = view.message or view.activity.recent() or (
        "? all keys · s status · c comment · " + ("enter its session · " if agent and (agent.get("pane") or agent.get("session")) else "g hand to agent · ")
        + "h/l stage · j/k scroll · tab ticket/history · esc back")
    keys = clip([(f" {keys} ", "bar-dim")], foot_w - length(foot))
    rows = [clip(r, width) for r in rows[:height - 1]] + [[] for _ in range(max(0, height - 1 - len(rows)))]
    rows.append(clip(foot + [(" " * max(0, foot_w - length(foot) - length(keys)), "bar")] + keys, foot_w))
    return rows


def frame(snap, view, width, height, mine=None):
    """The whole screen: rows of (text, style) segments, height rows of at most width columns."""
    rows = board_frame(snap, view, width, height, mine)
    if view.detail is not None:
        rows = ticket_window(rows, snap, view, width, height)
    return help_window(rows, view, width, height) if view.help else rows


KEYS_TICKET = [("s", "set the status"), ("c", "write a comment"), ("A", "assign"), ("g", "hand it to an agent"),
               ("x", "close the agent's run"), None]
KEYS_BOARD = [("j / k", "move"), ("tab", "my tickets / the board"), ("enter", "open the ticket"), None] + KEYS_TICKET + [
    ("o", "the ticket in the browser"), ("p", "the PR/MR in the browser"), ("d", "the full diff"),
    ("[ / ]", "step through the log"), ("r", "the log back to live"), None,
    ("f", "next repository"), ("a", "merged tickets on / off"), ("u", "reload my tickets"), ("w", "the web page"),
    ("q", "quit")]
KEYS_DETAIL = [("tab", "the ticket / its history"), ("j / k", "scroll"), ("h / l", "stage by stage"), ("^d / ^u", "scroll by half a page"),
               ("G", "to the end"), None] + KEYS_TICKET + [
    ("enter", "the agent's session, also closed"), ("o", "the ticket in the browser"), ("p", "the PR/MR in the browser"),
    ("d", "the full diff"), ("r", "reload"), ("esc", "back")]


def help_window(rows, view, width, height):
    """All the keys of the current screen (?), over it; without the empty lines when the terminal is low."""
    keys = KEYS_BOARD if view.detail is None else KEYS_DETAIL
    if len(keys) + 2 > height - 1:
        keys = [k for k in keys if k]
    lines = [[(f" {k[0]:<9}", "blue+bold"), (k[1], "fg")] if k else [] for k in keys]
    box_w, box_h = min(width, 46), min(height - 1, len(lines) + 2)
    block = boxed([(" keys ", "bold"), ("· any key closes ", "dim")], lines, box_w, box_h, corners="╭╮╰╯")
    return overlay(rows, block, (height - 1 - box_h) // 2, (width - box_w) // 2)


TITLE_BAR = {None: "sel", "bold": "hi+sel+bold", "hi": "hi+sel", "dim": "dim+sel"}


def ticket_window(board, snap, view, width, height):
    """The ticket screen as a floating window over the board, which stays dimmed behind it: the ticket's title bar,
    its two panels, and its keys in the footer of the screen."""
    if width < 90 or height < 20:  # no room for a window: the ticket takes the screen
        return detail_frame(snap, view, width, height)
    box_w = width - 4 if width < 160 else min(width * 9 // 10, 220)  # 2 columns of the board on each side, or 90%
    box_h = height - 1 - 2  # a row of the board above and below
    inner = detail_frame(snap, view, box_w, box_h + 1, foot_w=width)  # the title bar, the panels, then its footer
    bar = [(text, TITLE_BAR.get(style, (style or "") + "+sel")) for text, style in inner[0]]
    window = [bar] + inner[1:box_h]
    dimmed = [[(text, None if style is None else "line") for text, style in row] for row in board[:height - 1]]
    rows = overlay(dimmed, window, 1, (width - box_w) // 2)
    return rows + [inner[-1]]


def agents_box(tickets, view, now, width, cap, fill=False):
    """The runs as one list, under who has the next move; only the groups that have any. At most cap rows."""
    lines, scroll_to = [], None
    for key, title, style in COLUMNS:
        group = [t for t in tickets if ("yours" if t["archived"] else t["column"]) == key]
        if not group:
            continue
        lines += ([[]] if lines else []) + [[(title, STYLE_OF_STATE[style] + "+bold"), (f" ({len(group)})", "dim")]]
        for t in group:
            lines += card(t, now, t["key"] == view.sel, view.focus == "board")
            if t["key"] == view.sel:
                scroll_to = len(lines) - 1
    if not lines:
        lines = [[("no agent runs · ", "dim"), ("g", "hi"), (" on a ticket starts one", "dim")]]
    title = [("agents", ("blue" if view.focus == "board" else "fg") + "+bold"), (f" ({len(tickets)})", "dim")]
    return boxed(title, lines, width, cap if fill else min(cap, len(lines) + 2), scroll_to)


def board_columns(tickets, view, now, width, body_h):
    """The runs on a narrow terminal: four columns (or two rows of two), each a box of cards."""
    per_row = 4 if width >= 96 else 2
    col_w = width // per_row
    board_cap = max(6, int(body_h * (0.5 if per_row == 4 else 0.55)) // (4 // per_row))
    rows, groups = [], []
    for key, title, style in COLUMNS:
        cards, scroll_to = [], None
        for t in tickets:
            if ("yours" if t["archived"] else t["column"]) != key:
                continue
            if t["key"] == view.sel:
                scroll_to = len(cards) + 2
            cards += card(t, now, t["key"] == view.sel, view.focus == "board")
        if not cards:
            cards = [[(" -- empty --", "dim")]]
        groups.append(([(title, STYLE_OF_STATE[style] + "+bold"),
                        (f" ({sum(1 for t in tickets if ('yours' if t['archived'] else t['column']) == key)})", "dim")],
                       cards, scroll_to))
    box_h = min(board_cap, max(len(g[1]) for g in groups) + 2)
    for start in range(0, 4, per_row):
        row_groups = groups[start:start + per_row]
        widths = [col_w] * (per_row - 1) + [width - col_w * (per_row - 1)]
        rows += side_by_side(*(boxed(title, cards, w, box_h, scroll_to)
                               for (title, cards, scroll_to), w in zip(row_groups, widths)))
    return rows


def detail_boxes(sel, snap, view, mine, width, height, split=True):
    """The selected ticket: its head, stages and log, and under them the review, the diff and the tests (split: in a
    box of their own). A ticket of mine without an agent: what the tracker's list says about it."""
    if not sel:
        m = view.mine_selected(mine) if mine is not None and view.focus == "mine" else None
        if not m:
            return boxed([("ticket", "hi")], [[("No tickets yet. In a repository: ", "dim"), ("/ticket 123", "hi"),
                                               (" in Claude Code.", "dim")]], width, height)
        lines = wrapped(m.get("title") or "(no title)", width - 4, "bold") + [
            [("status   ", "dim"), (m.get("status") or "-", "fg")], [("project  ", "dim"), (m["label"], "fg")],
            [(m.get("url") or "", "dim")], [], [("no agent on it", "dim")], [],
            [("enter ", "blue+bold"), ("its text and history", "dim")],
            [("g     ", "blue+bold"), ("hand it to an agent", "dim")]]
        return boxed([(f"ticket #{m.get('id')}", "hi")], lines, width, height)
    side = side_lines(sel)
    # The log gets what the review, the diff and the tests leave, but at least a half
    if split and len(side) + 2 > height // 2:
        side = [line for line in side if line]
    side_h = min(len(side) + 2, height // 2) if split else 0
    cut_off = len(side) + 2 - side_h
    events = sel["events"]
    last = len(events) - 1
    cursor = last if view.cursor is None else min(view.cursor, last)
    left = head_lines(sel, snap["stages"], width - 4)
    left.append([])
    log_start = shown = len(left)
    for i, e in enumerate(events):
        future = i > cursor
        step = e.get("type") == "stage" and not e.get("reason")  # a mere step: quieter than the rest
        texts = [event_text(e)]
        if e.get("type") in ("question", "answer") or e.get("reason"):  # to be read whole
            texts = ["".join(text for text, _ in line) for line in wrapped(event_text(e), width - 3 - 21)]
        for n, text in enumerate(texts):
            lead = [(hhmm(e.get("ts")) + " ", "dim"),
                    (f"{e.get('type', ''):<15}",
                     "dim" if future or step else STYLE_OF_TYPE.get(e.get("type"), "dim"))]
            left.append((lead if n == 0 else [(" " * 21, None)]) + [(text, "dim" if future or step else "fg")])
        if i == cursor:
            shown = len(left) - 1
    if not split:
        left += [[]] + side  # under the log, so the ticket's head stays in view
    title = [(f"ticket #{sel['id']}", "hi"),
             (f" · {'live' if view.cursor is None else 'REPLAY'} ▶ {cursor + 1}/{len(events)}", "dim")]
    box = boxed(title, left, width, height - side_h, scroll_to=shown, pinned=log_start)
    return box + (boxed([("review · diff · tests", "hi"), (f" ↓{cut_off}" if cut_off > 0 else "", "dim")],
                        side, width, side_h) if split else [])


def board_frame(snap, view, width, height, mine=None):
    now = snap["now"]
    tickets = view.visible(snap)
    sel = view.selected(snap)
    view.sel = sel["key"] if sel else None
    open_ts = [t for t in snap["tickets"] if not t["archived"]]

    # Header: name, counts, overlap pairs, filter, clock
    need = sum(state(t) in ("waiting", "blocked") for t in open_ts)
    work = sum(state(t) == "working" for t in open_ts)
    pairs = sorted({"↔".join("#" + x for x in sorted((t["id"], o["ticket"]))) for t in open_ts for o in t["overlaps"]})
    head = [("░▒▓ ticket.dash ▓▒░", "bold"), ("   ", None)]
    head += [(f"● {need} need you  ", "orange")] if need else []
    yours = sum(t["column"] == "yours" for t in open_ts)
    head += [(f"✓ {yours} for your review  ", "green")] if yours else []
    head += [(f"○ {work} working  ", "blue")] if work else []
    head += [(f"⚠ {p}  ", "red") for p in pairs]
    if not (need or work):
        head.append(("no agent at work", "dim"))
    right = [(f"repo: {view.repo}" + ("  +archived" if view.archived else "") + "   ", "dim"),
             (time.strftime("%H:%M", time.localtime(now)), "hi")]
    head = clip(head, width - length(right) - 1)
    rows = [head + [(" " * (width - length(head) - length(right)), None)] + right, []]

    # The flow of the agents' work, above the board
    rows += flow_strip(snap, view, width, height)

    shown = view.shown(snap, mine)
    body_h = height - len(rows) - 1  # the footer
    if width >= 110 and body_h >= 12:
        # Pick on the left, read on the right
        left_w = max(56, min(width * 2 // 5, 110))
        # The runs get half of the height, or more when my tickets do not need theirs
        cap = body_h if mine is None else max(body_h // 2, body_h - max(8, len(view.mine_visible(mine)) + 2))
        left = agents_box(tickets, view, now, left_w, cap, mine is None)
        if mine is not None:
            left += mine_box(snap, view, mine, left_w, body_h - len(left), fill=True)
        rows += side_by_side(left, detail_boxes(shown, snap, view, mine, width - left_w, body_h))
    else:
        if mine is not None:
            rows += mine_box(snap, view, mine, width, max(3, (height - 3) // 4))
        rows += board_columns(tickets, view, now, width, height - len(rows) - 1)
        if height - len(rows) - 1 >= 4:
            rows += detail_boxes(shown, snap, view, mine, width, height - len(rows) - 1, split=False)

    # Footer like lualine: mode, repository, ticket, keys
    mode = "NORMAL" if view.cursor is None else "REPLAY"
    if mine is not None and view.focus == "mine":
        m = view.mine_selected(mine)
        where = m and view.work_repo(m, snap)
        foot = [(" TICKETS ", "mode"), (f" {where[0] if where else m['label'] if m else '-'} ", "seg"),
                (f" #{m['id']} {m.get('status', '')} " if m else "", "bar")]
        keys = view.message or view.activity.recent() or \
            "? all keys · j/k move · enter open · s status · g hand to agent · tab board · q quit"
    else:
        foot = [(f" {mode} ", "mode"), (f" {sel['repo'] if sel else '-'} ", "seg"),
                (f" #{sel['id']} {sel['stage']} " if sel else "", "bar")]
        keys = view.message or view.activity.recent() or \
            "? all keys · j/k move · enter open · p pr · d diff · s status · tab my tickets · q quit"
    keys = clip([(f" {keys} ", "bar-dim")], width - length(foot))
    rows = rows[:height - 1] + [[] for _ in range(max(0, height - 1 - len(rows)))]
    rows.append(foot + [(" " * max(0, width - length(foot) - length(keys)), "bar")] + keys)
    return [clip(r, width) for r in rows]


# ─── curses ───

def styles(curses):
    curses.use_default_colors()
    many = curses.COLORS >= 16
    # The terminal's own palette (wezterm/appearance.lua): bright variants where the terminal has them. Two grays come
    # from the 256 colors, because the palette has none that fits: "dim" is text to read (about 6:1 on the background,
    # 4:1 on a selected line), so it must be neither the color of the borders ("line") nor of the selection.
    grays = curses.COLORS >= 256
    palette = {"blue": 12 if many else curses.COLOR_BLUE, "orange": 11 if many else curses.COLOR_YELLOW,
               "green": 10 if many else curses.COLOR_GREEN, "red": 9 if many else curses.COLOR_RED,
               "purple": 13 if many else curses.COLOR_MAGENTA, "line": 8 if many else curses.COLOR_WHITE,
               "dim": 246 if grays else 8 if many else -1, "fg": -1, "hi": -1}
    sel_bg = 236 if grays else -1  # without the grays a selected line is in reverse
    attrs, n = {}, 0
    for name, color in palette.items():
        for selected in (False, True):
            n += 1
            curses.init_pair(n, color, sel_bg if selected else -1)
            attr = curses.color_pair(n)
            if name == "dim" and not many:
                attr |= curses.A_DIM
            if selected and not grays:
                attr |= curses.A_REVERSE
            attrs[name + ("+sel" if selected else "")] = attr
    n += 1
    curses.init_pair(n, -1, sel_bg)
    attrs["sel"] = curses.color_pair(n) | (0 if grays else curses.A_REVERSE)
    attrs["bar"] = attrs["bar-dim"] = attrs["sel"]
    attrs["seg"] = attrs["hi+sel"] | curses.A_BOLD
    attrs["mode"] = curses.A_REVERSE | curses.A_BOLD
    attrs["bold"] = curses.A_BOLD | attrs["hi"]
    attrs[None] = curses.A_NORMAL
    return attrs


def attr_of(attrs, style, curses):
    if style in attrs:
        return attrs[style]
    base, *flags = style.split("+")
    attr = attrs.get(base + ("+sel" if "sel" in flags else ""), curses.A_NORMAL)
    return attr | (curses.A_BOLD if "bold" in flags else 0)


def show_diff(t, curses, screen):
    if not t or not t["worktree"]:
        return "no worktree to diff"
    base = t["base"] or "main"
    has_origin = subprocess.run(["git", "-C", t["worktree"], "rev-parse", "-q", "--verify", f"refs/remotes/origin/{base}"],
                                capture_output=True).returncode == 0
    span = f"{'origin/' if has_origin else ''}{base}...HEAD"
    check = subprocess.run(["git", "-C", t["worktree"], "diff", "--quiet", span], capture_output=True, text=True)
    if check.returncode == 0:
        return f"no commits that differ from {base} yet"
    if check.returncode != 1:
        return "✗ git diff: " + ((check.stderr.strip().splitlines() or ["failed"])[-1])
    curses.endwin()
    # -+F: git tells less to quit when the diff fits on the screen, so a short one would only flash; -+X: on a screen
    # of its own, as the dashboard
    subprocess.run(["git", "-C", t["worktree"], "-c", "core.pager=less -R -+F -+X", "diff", span])
    screen.refresh()
    return ""


def ask(screen, attrs, curses, question):
    """A line typed at the bottom of the screen; None after Esc."""
    answer = ""
    screen.timeout(-1)
    curses.curs_set(1)
    try:
        while True:
            height, width = screen.getmaxyx()
            text = f" {question}{answer}"
            screen.move(height - 1, 0)
            screen.clrtoeol()
            screen.addnstr(height - 1, 0, text, width - 1, attrs["bold"])
            screen.refresh()
            key = screen.get_wch()
            if key in ("\n", "\r", curses.KEY_ENTER):
                return answer.strip()
            if key == "\x1b":
                return None
            if key in ("\x7f", "\b", curses.KEY_BACKSPACE):
                answer = answer[:-1]
            elif isinstance(key, str) and key.isprintable():
                answer += key
    finally:
        curses.curs_set(0)
        screen.timeout(200)


def ask_status(target, screen, attrs, curses, activity, paint, names=None):
    """s: the status picked from those the ticket can move to (typed when the tracker does not say), then a y;
    None when cancelled."""
    root, tid, repo, _ = target
    if names is None:
        activity.note("⋯", f"reading the statuses of #{tid}…", tid)
        paint()
        items, error = run_ticket_json(root, "statuses", tid)
        activity.entries[-1].update(icon="✗" if error else "✓", ts=time.time(),
                                    text=error or f"#{tid} can move to {len(items)} statuses")
        names = None if error else [x.get("name") for x in items if x.get("name") and not x.get("current")]
    if names:
        name = pick(screen, attrs, curses, f"status of #{tid}", [(n, n) for n in names])
    else:
        name = ask(screen, attrs, curses, f"status of #{tid} (todo, in_progress, review, test, done or the tracker's): ")
    if not name:
        return None
    if (ask(screen, attrs, curses, f"set #{tid} ({repo}) to \"{name}\" in the tracker? y/N ") or "").lower() != "y":
        return None
    return name


def pick(screen, attrs, curses, title, items):
    """A list over the screen: typing filters it, ↑/↓ (or Ctrl+n/Ctrl+p) move, Enter picks, Esc cancels.
    items: (label, value) pairs; returns the value or None."""
    query, index = "", 0
    screen.timeout(-1)
    try:
        while True:
            height, width = screen.getmaxyx()
            words = query.lower().split()
            shown = [it for it in items if all(w in it[0].lower() for w in words)]
            index = max(0, min(index, len(shown) - 1))
            box_w, box_h = min(width - 4, 60), min(height - 4, len(shown) + 4)
            top, left = max(0, (height - box_h) // 2), max(0, (width - box_w) // 2)
            start = max(0, index - (box_h - 5))
            lines = [[("> ", "orange"), (query + "▏", "bold")], [("─" * (box_w - 4), "line")]]
            for n, (label, _) in enumerate(shown[start:start + box_h - 4], start):
                on = n == index
                lines.append([("> " if on else "  ", "hi+sel" if on else "hi"), (label, "hi+sel" if on else "fg")])
            if not shown:
                lines.append([("  nothing matches", "dim")])
            for y, row in enumerate(boxed([(f" {title} ", "hi")], lines, box_w, max(box_h, 5), corners="╭╮╰╯")):
                x = left
                for text, style in row:
                    try:
                        screen.addnstr(top + y, x, text, max(0, width - x), attr_of(attrs, style or "fg", curses))
                    except curses.error:
                        pass
                    x += len(text)
            screen.refresh()
            key = screen.get_wch()
            if key in ("\n", "\r", curses.KEY_ENTER):
                return shown[index][1] if shown else None
            if key == "\x1b":
                return None
            if key in (curses.KEY_DOWN, "\x0e"):
                index += 1
            elif key in (curses.KEY_UP, "\x10"):
                index -= 1
            elif key in ("\x7f", "\b", curses.KEY_BACKSPACE):
                query, index = query[:-1], 0
            elif isinstance(key, str) and key.isprintable():
                query, index = query + key, 0
    finally:
        screen.timeout(200)


def ask_assignee(target, screen, attrs, curses, activity, paint):
    """A: the people of the ticket's project in a list, then a y; (who, name) or None."""
    root, tid, repo, _ = target
    activity.note("⋯", f"reading who #{tid} can be assigned to…")
    paint()
    people, error = run_ticket_json(root, "assignees", tid)
    activity.entries[-1].update(icon="✗" if error else "✓", ts=time.time(),
                                text=error or f"{len(people)} people can take #{tid}")
    if error:
        return None
    items = [("me", "me"), ("nobody (unassigned)", "none")] + [(p.get("name") or p.get("id"), p.get("id"))
                                                               for p in people if p.get("id")]
    who = pick(screen, attrs, curses, f"assign #{tid} to", items)
    if who is None:
        return None
    name = next(label for label, value in items if value == who)
    if (ask(screen, attrs, curses, f"assign #{tid} ({repo}) to {name} in the tracker? y/N ") or "").lower() != "y":
        return None
    return who, name


def edit_comment(target, curses, screen):
    """c: the comment written in $EDITOR, shown once more; the file to post after y, else None (and why)."""
    _, tid, repo, _ = target
    editor = os.environ.get("VISUAL") or os.environ.get("EDITOR") or ("nvim" if shutil.which("nvim") else "vi")
    fd, path = tempfile.mkstemp(prefix=f"ticket-{tid}-", suffix=".md")
    os.close(fd)
    curses.endwin()
    keep = False
    try:
        subprocess.run(shlex.split(editor) + [path])
        with open(path, encoding="utf-8") as f:
            text = f.read().strip()
        if not text:
            return None, "the comment is empty"
        print(f"\n── comment for #{tid} ({repo}) ──\n{text}\n")
        if input("Post it to the tracker? [y/N] ").strip().lower() != "y":
            return None, "not posted"
        keep = True
        return path, text
    except (OSError, EOFError, KeyboardInterrupt) as error:
        return None, str(error) or "cancelled"
    finally:
        if not keep:
            os.unlink(path)
        screen.refresh()


def act(ch, target, view, screen, attrs, curses, paint, after):
    """s, c or A on a ticket: the questions here, the tracker in the background (shown in the footer and the
    ticket's history)."""
    root, tid, _, _ = target
    log = view.activity
    if ch == "s":
        names = view.detail.ticket.status_names() if view.detail is not None else None
        name = ask_status(target, screen, attrs, curses, log, paint, names)
        if name is None:
            return log.note("·", f"status of #{tid}: cancelled", tid)
        log.run(f"setting #{tid} to {name}…", lambda: run_ticket(root, "status", tid, name), after, tid)
    elif ch == "A":
        picked = ask_assignee(target, screen, attrs, curses, log, paint)
        if picked is None:
            if log.entries and log.entries[-1]["icon"] != "✗":
                log.note("·", f"assignee of #{tid}: cancelled", tid)
            return None
        who, name = picked

        def assign():
            ok, line = run_ticket(root, "assign", tid, who)
            return ok, f"#{tid} assigned to {name}" if ok else line
        log.run(f"assigning #{tid} to {name}…", assign, after, tid)
    elif ch == "c":
        path, text = edit_comment(target, curses, screen)
        if path is None:
            return log.note("·", f"comment on #{tid}: {text}", tid)

        def post():
            try:
                ok, line = run_ticket(root, "comment", tid, path)
            finally:
                os.unlink(path)
            first = text.splitlines()[0]
            return ok, f"comment posted to #{tid}: {first[:60]}" if ok else line
        log.run(f"posting the comment to #{tid}…", post, after, tid)
    return None


def remembered_repos():
    path = state_root() / "repos.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def project_key(item):
    """The tracker and the project of a ticket, e.g. projects.example.pl|Sensownik: what the last pick is kept by."""
    return f"{urlsplit(item.get('url') or '').netloc}|{item.get('project') or item.get('label') or ''}"


def work_target(item, target, view, snap, screen, attrs, curses):
    """g: the target in the repository the ticket is worked in. When that is not settled (its tracker serves several
    repositories and no agent works on it yet), a list of them; the last pick for its project comes first, so it is
    usually Enter. None when cancelled."""
    if not item or not item.get("repos"):
        return target
    settled = view.work_repo(item, snap)
    if settled:
        return settled[1], target[1], settled[0], target[3]
    roots, last = dict(item["repos"]), remembered_repos().get(project_key(item))
    words = re.findall(r"\w+", f"{item.get('project', '')} {item.get('title', '')}".lower())
    order = sorted(roots, key=lambda r: (r != last, not any(w in r.lower() for w in words if len(w) > 3), r.lower()))
    home = os.path.expanduser("~")
    items = [(f"{r}   {roots[r].replace(home, '~', 1)}" + ("   (last time)" if r == last else ""), r) for r in order]
    repo = pick(screen, attrs, curses, f"#{target[1]} ({item.get('label')}): work in which repository?", items)
    if repo is None:
        return None
    memory = remembered_repos()
    memory[project_key(item)] = repo
    try:
        state_root().mkdir(parents=True, exist_ok=True)
        tmp = state_root() / "repos.json.tmp"
        tmp.write_text(json.dumps(memory, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        tmp.replace(state_root() / "repos.json")
    except OSError:
        pass  # only the next preselection is lost
    return roots[repo], target[1], repo, target[3]


def hand_over(target, screen, attrs, curses, agent=None, title=""):
    """g: a note for the agent (what you did, what is left; it reads it with `ticket handoff`), then /ticket in a
    new tab. The agent continues your branch if there is one with the id in its name (`ticket branches`), or its
    own worktree from an earlier run. Not while an agent works on the ticket or waits for you: that would be two."""
    root, tid, _, _ = target
    if agent and agent["stage"] != "done" and agent["agent"] in ("working", "waiting"):
        return f"an agent is on #{tid} already ({agent['agent']}, {agent['stage']})" + \
            (": Enter on the ticket goes to its tab" if agent.get("pane") else "")
    note = ask(screen, attrs, curses, f"note for the agent on #{tid} (what you did, what is left; Enter: none): ")
    if note is None:
        return "hand-over cancelled"
    if note:
        fd, path = tempfile.mkstemp(prefix=f"ticket-{tid}-handoff-", suffix=".md")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(note + "\n")
        try:
            ok, line = run_ticket(root, "handoff", tid, path)
        finally:
            os.unlink(path)
        if not ok:
            return f"✗ {line}"
    return start_ticket(target, title)


# Files git ignores that a tool makes again: not worth a word before a worktree goes
MADE_AGAIN = {"node_modules", "__pycache__", ".venv", "venv", "dist", "build", "target", "coverage", ".next", ".turbo",
              ".cache", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".parcel-cache", ".eslintcache", ".DS_Store"}


def ignored_files(worktree):
    """The files git ignores in the worktree (a local config, notes): `git worktree remove` deletes them without a word."""
    out = subprocess.run(["git", "-C", worktree, "-c", "core.quotepath=off", "status", "--porcelain",
                          "--ignored=matching", "--untracked-files=all"],
                         capture_output=True, text=True, timeout=20)
    names = [line[3:].strip('"').rstrip("/") for line in out.stdout.split("\n") if line.startswith("!! ")]
    return [n for n in names if n.split("/")[-1] not in MADE_AGAIN and not n.endswith(".pyc")]


def overlooked(worktree):
    """Does the worktree have files git was told not to look at (skip-worktree, assume-unchanged)? Edits in them do
    not show as changes, neither here nor to `git worktree remove`."""
    out = subprocess.run(["git", "-C", worktree, "ls-files", "-v", "-z"], capture_output=True, text=True, timeout=20)
    return any((line[0] == "S" or line[0].islower()) and os.path.exists(os.path.join(worktree, line[2:]))
               for line in out.stdout.split("\0") if line)


def sharing(t):
    """The other open tickets that work in this ticket's worktree (several done together on one branch)."""
    here = os.path.realpath(t["worktree"])
    return [x["id"] for x in snapshot()["tickets"]
            if x["key"] != t["key"] and not x["archived"] and x["worktree"] and os.path.realpath(x["worktree"]) == here]


def keep_reason(worktree, base):
    """Why a closed run's worktree must stay, or None when removing it loses nothing: made by /ticket, no uncommitted
    changes, and its commits are in origin/<base> (merged, also squashed) or pushed to its upstream."""
    if "/.claude/worktrees/" not in worktree.replace(os.sep, "/"):
        return "it is not one of /ticket's"
    git = lambda *a: subprocess.run(["git", "-C", worktree, *a], capture_output=True, text=True, timeout=20)  # noqa: E731
    try:
        if git("status", "--porcelain", "--untracked-files=all").stdout.strip():
            return "uncommitted changes"
        if overlooked(worktree):
            return "it has files git is told to overlook (skip-worktree), maybe with your changes"
        if git("merge-base", "--is-ancestor", "HEAD", f"origin/{base or 'main'}").returncode == 0:
            return None
        merged = git("merge-tree", "--write-tree", f"origin/{base or 'main'}", "HEAD")  # squashed: nothing left to merge
        if merged.returncode == 0 and merged.stdout.strip() == git("rev-parse", f"origin/{base or 'main'}^{{tree}}").stdout.strip():
            return None
        ahead = git("rev-list", "--count", "@{u}..HEAD")
        if ahead.returncode == 0 and ahead.stdout.strip() == "0":
            return None
    except (OSError, subprocess.SubprocessError) as error:
        return str(error)
    return "commits not pushed"


def close_run(t, root, confirm):
    """x: the run is over (merged, waiting for its MR's review, dropped, or stuck where the agent could not log): it
    is marked done and closed from here, so the board files it under merged (a); then its worktree is removed after
    a second y, only if that loses nothing. The tracker is not touched. confirm(question) -> bool."""
    if not t:
        return "no run picked"
    if not root:
        return "this repository's folder is not known"
    tid = t["id"]
    if t["stage"] != "done":
        busy = f"an agent is on it ({t['agent']}); " if t["agent"] in ("working", "waiting") else ""
        question = f"close the run of #{tid} ({t['repo']}, {t['stage']})? {busy}the tracker stays as it is. y/N "
    else:
        question = f"take #{tid} off the board? (its run is done; the tracker stays as it is) y/N "
    if not confirm(question):
        return "close cancelled"
    if t["stage"] != "done":
        ok, line = run_ticket(root, "event", tid, "stage", "name=done", "by=dashboard")
        if not ok:
            return f"✗ {line}"
    ok, line = run_ticket(root, "event", tid, "closed", "by=dashboard")
    if not ok:
        return f"✗ {line}"
    wt = t["worktree"]
    if not wt:
        return f"#{tid} closed"
    others = sharing(t)
    why = ("#" + ", #".join(others) + " works in it too") if others else keep_reason(wt, t["base"])
    if why:
        return f"#{tid} closed; its worktree stays: {why} ({wt})"
    lost = ignored_files(wt)
    also = f"DELETES files git ignores: {', '.join(lost[:4])}{' …' if len(lost) > 4 else ''}; " if lost else ""
    if not confirm(f"remove its worktree {wt}? ({also}the branch {t['branch'] or '-'} stays) y/N "):
        return f"#{tid} closed; worktree kept ({wt})"
    out = subprocess.run(["git", "-C", root, "worktree", "remove", wt], capture_output=True, text=True, timeout=30)
    if out.returncode != 0:
        return f"#{tid} closed; ✗ git worktree remove: {((out.stderr or out.stdout).strip().splitlines() or ['failed'])[-1]}"
    return f"#{tid} closed and its worktree removed"


def tab_open(agent):
    """Is the agent's session still open in its WezTerm pane? The pane's .ticket file says so: it goes when the
    session ends or the pane closes, and names another ticket when the pane's number was given out again."""
    pane = (agent or {}).get("pane") or ""
    if not pane.isdigit():
        return False
    file = PANE_DIR / f"{pane}.ticket"
    try:
        return from_this_wezterm(file) and file.read_text(encoding="utf-8").split("\t")[0].strip() == agent["id"]
    except OSError:
        return bool(agent["agent"])  # no such file, but the hooks report a session there


def transcript(session):
    """The file Claude Code keeps the conversation of a session in, or None (it deletes old ones)."""
    if not re.fullmatch(r"[A-Za-z0-9-]+", session or ""):
        return None
    home = Path(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"))
    return next(iter((home / "projects").glob(f"*/{session}.jsonl")), None)


def session_folder(path, root):
    """Where to run claude --resume: it finds a session only from the folder it belongs to (its transcript lies in a
    folder named after that path). That one, or the repository when it is gone, like a removed worktree."""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    cwd = json.loads(line).get("cwd") or ""
                except (ValueError, AttributeError):
                    continue
                if cwd and re.sub(r"[^A-Za-z0-9]", "-", cwd) == path.parent.name:
                    return cwd if os.path.isdir(cwd) else root
    except OSError:
        pass
    return root


def spawn_tab(folder, command):
    """A command in a new WezTerm tab, through the login shell (its PATH): (pane, None) or (None, the error)."""
    shell = os.environ.get("SHELL")
    args = [shell, "-lc", command] if shell else shlex.split(command)
    try:
        pane = subprocess.run(["wezterm", "cli", "spawn", "--cwd", folder, "--", *args], capture_output=True,
                              text=True, timeout=10, check=True).stdout.strip()
    except (OSError, subprocess.SubprocessError) as error:
        return None, f"✗ wezterm: {error}"
    return pane, None


def go_to_agent(agent, root=None):
    """Enter on the ticket screen: the WezTerm tab the agent works in; when it was closed, its conversation again in
    a new tab (claude --resume), where nothing is sent until you type."""
    if not agent:
        return "no agent on this ticket (g starts one)"
    if not tab_open(agent):
        return resume(agent, root)
    pane = agent["pane"]
    if not shutil.which("wezterm"):
        return f"the agent runs in WezTerm pane {pane}"
    try:
        subprocess.run(["wezterm", "cli", "activate-pane", "--pane-id", pane], capture_output=True, timeout=10,
                       check=True)
    except (OSError, subprocess.SubprocessError):
        return resume(agent, root)  # the pane is gone, only its file is left
    return ""


def resume(agent, root):
    """The agent's closed conversation in a new tab; the run is logged with the new pane, so the board follows it."""
    tid, session = agent["id"], agent.get("session") or ""
    if not session:
        return "its tab is closed and the log does not know the session (an older run): g starts a new agent"
    path = transcript(session)
    if not path:
        return "its tab is closed and Claude Code no longer has the conversation: g starts a new agent"
    if not root:
        return "this repository's folder is not known"
    folder = session_folder(path, root)
    if not (os.environ.get("WEZTERM_PANE") and shutil.which("wezterm")):
        return f"not in WezTerm: run  cd {shlex.quote(folder)} && claude --resume {session}"
    pane, error = spawn_tab(folder, f"claude --resume {session}")
    if error:
        return error
    if pane.isdigit():
        fields = [f"{k}={agent[k]}" for k in ("title", "url") if agent.get(k)]
        ok, line = run_ticket(root, "handed", tid, pane, "resumed=1", f"session={session}", *fields)
        if not ok:
            return f"the session of #{tid} opened in a new tab, not on the board: {line}"
    return f"the session of #{tid} opened again in a new tab"


def start_ticket(target, title=""):
    """/ticket <id> in Claude Code, in a new WezTerm tab in the repository. The run is logged with the new tab's pane
    (`ticket handed`), so the board shows it at once with the agent's state, also when the agent cannot log."""
    root, tid, _, url = target
    if not all(c.isalnum() or c in "-_" for c in tid):
        return f"✗ odd ticket id: {tid}"
    if not (os.environ.get("WEZTERM_PANE") and shutil.which("wezterm")):
        return f"not in WezTerm: run  cd {root} && claude '/ticket {tid}'"
    session = str(uuid.uuid4())  # given here, so it can be opened again also when the agent cannot log
    pane, error = spawn_tab(root, f"claude '/ticket {tid}' --session-id {session}")
    if error:
        return error
    if pane.isdigit():
        fields = [f"{k}={v}" for k, v in (("title", title), ("url", url), ("session", session)) if v]
        ok, line = run_ticket(root, "handed", tid, pane, *fields)
        if not ok:
            return f"/ticket {tid} started in a new tab, not on the board: {line}"
    return f"/ticket {tid} started in a new tab"


def all_roots(snap):
    """The repositories to ask: those of the global configuration and projects_dirs, those /ticket worked in, and
    the one the dashboard started in."""
    roots = dict(snap.get("roots", {}))  # by the names `ticket` gave them
    here = repo_of_cwd()
    known = {os.path.realpath(path) for path in roots.values()}
    for name, path in list(ticket_config.roots().items()) + ([here] if here else []):
        if os.path.realpath(path) in known:
            continue
        known.add(os.path.realpath(path))
        # Another repository has this name already: as `ticket` will call this one
        roots[name if name not in roots else f"{os.path.basename(path)}@{os.path.basename(os.path.dirname(path))}"] = path
    return roots


def tracker_changed(snap):
    """When a run last changed its ticket in the tracker (the end of that second: the log has whole seconds)."""
    return max((epoch(e.get("ts")) + 1 for t in snap["tickets"] for e in t["events"] if e.get("type") in MIRRORED),
               default=0)


def ui(screen, args):
    import curses
    curses.curs_set(0)
    attrs = styles(curses)
    screen.timeout(200)
    view = View()
    mine = Mine()
    snap, fetched = None, 0.0

    def paint(message=None):
        if message is not None:
            view.message = message
        height, width = screen.getmaxyx()
        screen.erase()
        for y, row in enumerate(frame(snap, view, width, height, mine)):
            x = 0
            for text, style in row:
                if not text:
                    continue
                try:  # the bottom-right cell raises after it is written
                    screen.addnstr(y, x, text, max(0, width - x), attr_of(attrs, style, curses))
                except curses.error:
                    pass
                x += len(text)
        screen.refresh()

    def confirm(question):
        return (ask(screen, attrs, curses, question) or "").lower() == "y"

    def changed():
        """After a step in the tracker: the open ticket again, and my tickets (status or assignee may differ)."""
        if view.detail is not None:
            view.detail.ticket.load()
        mine.refresh(all_roots(snap))

    while True:
        # snap is None: the first pass. monotonic() can start near 0 (macOS, Python 3.9), so the clock alone is not enough
        if snap is None or time.monotonic() - fetched >= REFRESH:
            snap, fetched = snapshot(), time.monotonic()
        if not mine.loading and (mine.fetched is None or time.time() - mine.fetched >= MINE_REFRESH):
            mine.refresh(all_roots(snap))
        elif not mine.loading and tracker_changed(snap) >= mine.asked:  # an agent set a status: do not show the old one
            mine.refresh(all_roots(snap))
        dt = view.detail
        if dt is not None and dt.item:  # an agent started on it (g): its repository from now on
            where = view.work_repo(dt.item, snap)
            if where and where != (dt.target[2], dt.target[0]):
                dt.ticket.target = (where[1], dt.target[1], where[0], dt.target[3])
        paint()
        try:
            wk = screen.get_wch()
        except curses.error:  # no key within the timeout
            continue
        ch, key = (wk, ord(wk) if len(wk) == 1 else -1) if isinstance(wk, str) else ("", wk)
        view.message = ""
        if view.help or ch == "?":  # ? shows the keys, any key closes them
            view.help = not view.help
            continue
        enter = ch in ("\n", "\r") or key == curses.KEY_ENTER

        dt = view.detail
        if dt is not None:
            target = dt.target
            agent = view.agent_of(snap, target[2], target[1])
            if ch in ("q", "\x1b"):
                view.detail = None
            elif ch == "\t":
                dt.focus = "left" if dt.focus == "right" else "right"
            elif ch == "j" or key == curses.KEY_DOWN:
                dt.scroll_by(1)
            elif ch == "k" or key == curses.KEY_UP:
                dt.scroll_by(-1)
            elif ch in ("h", "l") or key in (curses.KEY_LEFT, curses.KEY_RIGHT):
                dt.step_by(-1 if ch == "h" or key == curses.KEY_LEFT else 1)
            elif ch in ("\x04", " ") or key == curses.KEY_NPAGE:
                dt.scroll_by(dt.page())
            elif ch in ("\x15", "b") or key == curses.KEY_PPAGE:
                dt.scroll_by(-dt.page())
            elif ch == "g":
                where = work_target(dt.item, target, view, snap, screen, attrs, curses)
                view.message = hand_over(where, screen, attrs, curses, view.agent_of(snap, where[2], where[1]),
                                         (dt.item or {}).get("title", "")) if where else "hand-over cancelled"
                fetched = 0.0
            elif ch == "G" or key == curses.KEY_END:
                dt.step = None
                dt.scroll[dt.focus] = None if dt.focus == "right" else dt.shown.get("left", (0, 0, 0))[1]
            elif ch in ("s", "c", "A"):
                act(ch, target, view, screen, attrs, curses, paint, changed)
            elif enter:
                view.message = go_to_agent(agent, snap.get("roots", {}).get(agent["repo"]) if agent else None)
            elif ch == "o" and target[3].startswith(("http://", "https://")):
                webbrowser.open(target[3])
            elif ch == "p" and agent and agent["mr"].startswith(("http://", "https://")):
                webbrowser.open(agent["mr"])
            elif ch == "d":
                view.message = show_diff(agent, curses, screen)
            elif ch == "r":
                dt.ticket.load()
            elif ch == "x":
                view.message = close_run(agent, snap.get("roots", {}).get(agent["repo"]) if agent else None, confirm)
                fetched = 0.0
            continue

        vs = view.visible(snap)
        t = view.selected(snap)
        i = next((n for n, x in enumerate(vs) if t and x["key"] == t["key"]), 0)
        target = view.target(snap, mine)
        run = view.shown(snap, mine)  # what [ ] d p are about: the run on the screen
        ms = view.mine_visible(mine)
        m = view.mine_selected(mine)
        mi = next((n for n, x in enumerate(ms) if m and x["key"] == m["key"]), 0)
        if ch == "q":
            return
        if ch == "\x1b":  # one Esc too many (after the ticket screen or a list) must not close the tab
            view.message = "q quits the dashboard"
            continue
        if ch == "\t":
            view.focus, view.cursor = "board" if view.focus == "mine" else "mine", None
        elif enter and not target:
            view.message = ("no ticket picked" if not (m if view.focus == "mine" else t) else
                            "its repository is not cloned here (or not in projects_dirs)")
        elif enter:
            view.detail = Detail(target, m if view.focus == "mine" else None)
            view.detail.ticket.load()
        elif view.focus == "mine" and (ch == "j" or key == curses.KEY_DOWN) and ms:
            view.mine_sel, view.cursor = ms[min(mi + 1, len(ms) - 1)]["key"], None
        elif view.focus == "mine" and (ch == "k" or key == curses.KEY_UP) and ms:
            view.mine_sel, view.cursor = ms[max(mi - 1, 0)]["key"], None
        elif ch in ("s", "c", "g", "A") and not target:
            view.message = ("no ticket picked" if view.focus == "mine" and not m else
                            "its repository is not cloned here (or not in projects_dirs)" if view.focus == "mine" else
                            "this repository's folder is not known")
        elif ch in ("s", "c", "A"):
            act(ch, target, view, screen, attrs, curses, paint, changed)
            fetched = 0.0
        elif ch == "g":
            where = work_target(m if view.focus == "mine" else None, target, view, snap, screen, attrs, curses)
            item = m if view.focus == "mine" else view.selected(snap)
            view.message = hand_over(where, screen, attrs, curses, view.agent_of(snap, where[2], where[1]),
                                     (item or {}).get("title", "")) if where else "hand-over cancelled"
            fetched = 0.0
        elif ch == "u":
            mine.refresh(all_roots(snap))
        elif ch == "o" and view.focus == "mine":
            if target and target[3].startswith(("http://", "https://")):
                webbrowser.open(target[3])
        elif (ch == "j" or key == curses.KEY_DOWN) and vs:
            view.sel, view.cursor = vs[min(i + 1, len(vs) - 1)]["key"], None
        elif (ch == "k" or key == curses.KEY_UP) and vs:
            view.sel, view.cursor = vs[max(i - 1, 0)]["key"], None
        elif ch == "[" and run:
            view.cursor = max((len(run["events"]) - 1 if view.cursor is None else view.cursor) - 1, 0)
        elif ch == "]" and run and view.cursor is not None:
            view.cursor = None if view.cursor + 1 >= len(run["events"]) - 1 else view.cursor + 1
        elif ch == "r":
            view.cursor = None
        elif ch == "d":
            view.message = show_diff(run, curses, screen)
        elif ch == "o" and t and t["url"].startswith(("http://", "https://")):
            webbrowser.open(t["url"])
        elif ch == "p" and run and run["mr"].startswith(("http://", "https://")):
            webbrowser.open(run["mr"])
        elif ch == "f":
            repos = ["all"] + sorted({x["repo"] for x in snap["tickets"]})
            view.repo = repos[(repos.index(view.repo) + 1) % len(repos)] if view.repo in repos else "all"
        elif ch == "x":  # on the board the selected run; in my tickets the run of the selected ticket, if any
            run = t if view.focus == "board" else (view.agent_of(snap, target[2], target[1]) if target else None)
            view.message = close_run(run, snap.get("roots", {}).get(run["repo"]) if run else None, confirm) \
                if run or view.focus == "board" else "no /ticket run on this ticket"
            fetched = 0.0
        elif ch == "a":
            view.archived = not view.archived
        elif ch == "w":
            # The web page: in the background, so it keeps running after q here
            here = os.path.dirname(os.path.abspath(__file__))
            subprocess.Popen([sys.executable, os.path.join(here, "server.py")], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
            view.message = "opening the web page (http://127.0.0.1:7341/)"
        fetched = 0.0 if ch in ("d",) else fetched


def main():
    args = sys.argv[1:]
    if "--once" in args:
        size = args[args.index("--once") + 1] if len(args) > args.index("--once") + 1 else "140x45"
        width, height = (int(n) for n in size.split("x"))
        view = View()
        view.phase = 0
        if "--select" in args:
            view.sel = args[args.index("--select") + 1]
        if "--focus" in args:
            view.focus = args[args.index("--focus") + 1]
        snap, mine = snapshot(), Mine()
        if "--ticket" in args:  # the ticket screen of that ticket of the repository in the current directory
            here = repo_of_cwd()
            if not here:
                sys.exit("ticket dash --ticket: run it in a repository")
            view.detail = Detail((here[1], args[args.index("--ticket") + 1], here[0], ""))
            view.detail.ticket.fetch()
            if "--focus" in args:
                view.detail.focus = args[args.index("--focus") + 1]
        else:
            mine.fetch(all_roots(snap))
        for row in frame(snap, view, width, height, mine):
            print("".join(text for text, _ in row).rstrip())
        return
    unknown = [a for a in args if a.startswith("-")]
    if unknown:
        sys.exit(f"ticket dash: unknown option {unknown[0]} (the web version: ticket dash --web)")
    try:
        import curses
    except ImportError:
        sys.exit("The curses module is missing. On Windows: py -m pip install --user windows-curses (install.ps1 does this)")
    os.environ.setdefault("ESCDELAY", "25")  # Esc quits without the default 1 s wait
    curses.wrapper(ui, args)


if __name__ == "__main__":
    if os.name == "nt":
        sys.stdout.reconfigure(encoding="utf-8")
    main()
