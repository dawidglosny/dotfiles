#!/usr/bin/env python3
"""ticket.dash in the terminal (`ticket dash`, Ctrl+a t in WezTerm): the same data as the web page (server.snapshot),
drawn with curses in the terminal's own colors, so in WezTerm it has the zenbones palette of Neovim.

  ┌[0] my tickets ─ assigned to you in the trackers of your repositories ┐
  ┌[1] needs you┐┌[2] building┐┌[3] agent review┐┌[4] your review┐   tickets by who has the next move
  ┌[5] ticket #1234 ─ stages, event log (replay) ┐┌[6] review [7] diff [8] tests┐
   NORMAL │ shop │ #1234 review                                   keys

Keys: Tab my tickets / the board, j/k ticket, s status, c comment (in $EDITOR, posted after y), g /ticket in a new
WezTerm tab, u reload my tickets, [ ] step through the log, r live, d the full diff in less, o ticket, p PR/MR,
f repository, a merged tickets, w the web page, q quit. Status and comment go to the tracker only after you say y.
`--once WxH [--focus mine]` prints one frame as plain text (for tests).

frame() builds the screen as rows of (text, style) segments and does not touch curses, so it is testable;
ui() only paints them.
"""

import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import webbrowser
from datetime import datetime

sys.dont_write_bytecode = True  # no __pycache__ next to the skill
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lib"))
from server import snapshot  # noqa: E402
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
    if t["agent"] == "waiting" or t["stage"] == "clarify":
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
    if kind == "start":
        return join(e.get("title"), e.get("url"))
    if kind == "stage":
        return join(e.get("name"), e.get("reason"))
    if kind == "branch":
        return e.get("name", "") + (" from " + e["base"] if e.get("base") else "")
    if kind == "commit":
        return " ".join(x for x in (e.get("sha"), e.get("message")) if x)
    if kind == "test":
        return f"{e.get('result', '')} · {e.get('command', '')}" + (f": {e['summary']}" if e.get("summary") else "")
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
                                     if k not in ("ts", "repo", "ticket", "type", "pane"))


def run_ticket(root, *args, timeout=60):
    """bin/ticket in the repository root: (ok, the last line it printed)."""
    try:
        out = subprocess.run(["sh", TICKET, *args], cwd=root, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError) as error:
        return False, str(error)
    lines = (out.stdout if out.returncode == 0 else out.stderr or out.stdout).strip().splitlines()
    return out.returncode == 0, lines[-1] if lines else ""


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
    one search, and one call per Redmine (every repository on it would list the same tickets)."""

    def __init__(self):
        self.items, self.errors, self.untracked = [], [], []
        self.loading, self.fetched = False, None
        self._lock = threading.Lock()

    def fetch(self, roots):
        groups, untracked = {}, []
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
        items, errors, seen = [], [], set()
        for tracker, repo, root in groups.values():
            try:
                out = subprocess.run(["sh", TICKET, "mine", "--all", "--json"], cwd=root, capture_output=True,
                                     text=True, timeout=60)
            except (OSError, subprocess.SubprocessError) as error:
                errors.append(f"{tracker} ({repo}): {error}")
                continue
            if out.returncode != 0:
                errors.append(f"{tracker} ({repo}): " + (out.stderr.strip().splitlines() or ["failed"])[-1])
                continue
            for line in out.stdout.splitlines():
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
                items.append({**item, "repo": item_repo, "root": item_root, "label": project or repo, "key": key})
        items.sort(key=lambda m: m.get("updated") or "", reverse=True)
        with self._lock:
            self.items, self.errors, self.untracked = items, errors, untracked
            self.loading, self.fetched = False, time.time()

    def refresh(self, roots):
        with self._lock:
            if self.loading:
                return
            self.loading = True
        threading.Thread(target=self.fetch, args=(roots,), daemon=True).start()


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
        return [m for m in mine.items if self.repo == "all" or m["repo"] == self.repo]

    def mine_selected(self, mine):
        ms = self.mine_visible(mine)
        for m in ms:
            if m["key"] == self.mine_sel:
                return m
        return ms[0] if ms else None

    def target(self, snap, mine):
        """The ticket the keys s, c, g and o act on: (repository root, id, repository name, url) or None."""
        if self.focus == "mine":
            m = self.mine_selected(mine)
            return (m["root"], m["id"], m["repo"], m.get("url", "")) if m and m["root"] else None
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


def boxed(title, lines, width, height, scroll_to=None, title_style="hi"):
    """A box of width × height with the title in its top border and lines (segment rows) inside, scrolled so that
    the line scroll_to is visible."""
    inner_w, inner_h = width - 2, max(0, height - 2)
    start = 0
    if scroll_to is not None and scroll_to >= inner_h:
        start = scroll_to - inner_h + 1
    top = [("┌─", "line")] + clip(title, inner_w - 2) + [("", "line")]
    top.append(("─" * max(0, width - 1 - length(top)) + "┐", "line"))
    rows = [top]
    for line in lines[start:start + inner_h]:
        body = clip(line, inner_w - 1)
        rows.append([("│", "line"), (" ", None)] + body + [(" " * (inner_w - 1 - length(body)), None), ("│", "line")])
    while len(rows) < height - 1:
        rows.append([("│", "line"), (" " * inner_w, None), ("│", "line")])
    rows.append([("└" + "─" * inner_w + "┘", "line")])
    return rows


def side_by_side(*blocks):
    """Joins blocks (lists of rows) left to right; they have the same height."""
    return [sum((block[i] for block in blocks), []) for i in range(len(blocks[0]))]


def card(t, now, selected):
    st = state(t)
    meta = (t["stage"] == "blocked" and t["blocked_reason"]) \
        or (t["review_rounds"] and f"round {t['review_rounds']} · {len(t['findings'])} findings") \
        or (t["mr"] and "draft " + ("MR" if "merge_requests" in t["mr"] else "PR")) \
        or (t["files"] and f"{len(t['files'])} files") or (t["archived"] and "archived") or t["tracker"]
    sel = "sel" if selected else None
    lines = [
        [("> " if selected else "  ", "hi"), (f"{ICON[st]} #{t['id']} {t['stage']}", STYLE_OF_STATE[st]),
         (f" · {ago(now - (t['updated'] or now))}", "dim")],
        [("  " + (t["title"] or "(no title)"), "hi")],
        [(f"  {t['repo']} · {meta}", "dim")],
    ] + [[(f"  ⚠ shares files with #{o['ticket']}", "red")] for o in t["overlaps"]]
    return [[(text, f"{style}+sel" if sel and style else ("sel" if sel else style)) for text, style in line]
            for line in lines]


def stage_bar(t, stages, width):
    total = sum(t["durations"].values()) or 1
    st = state(t)
    reached = [s for s in stages if s in t["durations"] or s == t["stage"]]
    usable = max(0, width - 3 * len(stages))  # every stage gets 2 cells and a space, the rest by its time
    bar = []
    for s in stages:
        on = s in reached
        n = 2 + (int(t["durations"].get(s, 0) / total * usable) if on else 0)
        style = "line" if not on else (STYLE_OF_STATE[st] if s == t["stage"] and s != "done" else "dim")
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
    lines += [[], [("stages", "dim"), (f"  total {total}", "dim")], bar, legend]
    return lines


def side_lines(t):
    lines = [[("── [6] agent review", "hi")]]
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
    lines += [[], [("── [7] git diff --stat", "hi"), ("   d: full diff" if t["worktree"] else "", "dim")]]
    shared = {f: "#" + o["ticket"] for o in t["overlaps"] for f in o["files"]}
    if not t["files"]:
        lines.append([("no branch yet" if not t["branch"] else
                       "worktree removed (merged?)" if t["archived"] else "no changes yet", "dim")])
    for f in t["files"]:
        lines.append([(f"+{f['add']:<4}", "green"), (f"-{f['del']:<4}", "red"), (f["path"], "hi"),
                      (f"  {shared[f['path']]}" if f["path"] in shared else "", "red")])
    lines += [[], [("── [8] tests", "hi")]]
    if not t["tests"]:
        lines.append([("no test runs logged", "dim")])
    for x in t["tests"]:
        ok = x.get("result") == "pass"
        lines.append([("[ok] " if ok else "[x]  ", "green" if ok else "red"), (f"$ {x.get('command', '')}", "hi")])
        if x.get("summary"):
            lines.append([("     " + x["summary"], "dim")])
    return lines


def mine_box(snap, view, mine, width, cap):
    now = snap["now"]
    focused = view.focus == "mine"
    ms = view.mine_visible(mine)
    sel = view.mine_selected(mine)
    view.mine_sel = sel["key"] if sel else None
    agents = {t["key"]: t for t in snap["tickets"] if not t["archived"]}
    status_w = min(18, max([len(m.get("status") or "") for m in ms] + [6]))
    lines, scroll_to = [], None
    for m in ms:
        on = focused and m is sel
        if on:
            scroll_to = len(lines)
        line = [("> " if on else "  ", "hi"), (f"#{m.get('id', ''):<7}", "blue"),
                (f"{(m.get('status') or '')[:status_w]:<{status_w}}  ", "orange"), (m.get("title") or "", "hi"),
                (f"  {m['label']}", "dim")]
        agent = agents.get(f"{m['repo']}/{m.get('id')}")
        if agent:
            st = state(agent)
            line.append((f"  {ICON[st]} agent: {agent['stage']}", STYLE_OF_STATE[st]))
        lines.append([(text, f"{style}+sel" if on else style) for text, style in line])
    if not ms:
        lines.append([("  loading…" if mine.loading or mine.fetched is None else
                       "  -- nothing assigned to you --", "dim")])
        if mine.untracked and not mine.loading:
            names = ", ".join(mine.untracked[:6]) + (" …" if len(mine.untracked) > 6 else "")
            lines.append([(f"  no tracker set for {names}: claude/ticket.local.json in the dotfiles (see ticket.example.json)",
                           "orange")])
    for error in mine.errors[:2]:
        lines.append([("  ✗ " + error, "red")])
    info = ("loading…" if mine.loading else f"{ago(now - mine.fetched)} ago" if mine.fetched else "")
    title = [("[0] ", "hi"), ("my tickets", ("blue" if focused else "fg") + "+bold"), (f" ({len(ms)})", "dim"),
             (f" · {info}" if info else "", "dim")]
    return boxed(title, lines, width, min(cap, len(lines) + 2), scroll_to)


def frame(snap, view, width, height, mine=None):
    """The whole screen: rows of (text, style) segments, height rows of at most width columns."""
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
    head += [(f"○ {work} working  ", "blue")] if work else []
    head += [(f"⚠ {p}  ", "red") for p in pairs]
    if not (need or work or pairs):
        head.append(("nothing open", "dim"))
    right = [(f"repo: {view.repo}" + ("  +archived" if view.archived else "") + "   ", "dim"),
             (time.strftime("%H:%M", time.localtime(now)), "hi")]
    head = clip(head, width - length(right) - 1)
    rows = [head + [(" " * (width - length(head) - length(right)), None)] + right, []]

    # My tickets in the trackers, above the board
    if mine is not None:
        rows += mine_box(snap, view, mine, width, max(3, (height - 3) // 4))

    # Board: four columns (two rows of two on a narrow terminal), each a box of cards
    per_row = 4 if width >= 96 else 2
    col_w = width // per_row
    body_h = height - len(rows) - 1  # the footer
    board_cap = max(6, int(body_h * (0.5 if per_row == 4 else 0.55)) // (4 // per_row))
    groups = []
    for i, (key, title, style) in enumerate(COLUMNS):
        cards, scroll_to = [], None
        for t in tickets:
            if ("yours" if t["archived"] else t["column"]) != key:
                continue
            if t["key"] == view.sel:
                scroll_to = len(cards) + 2
            cards += card(t, now, t["key"] == view.sel)
        if not cards:
            cards = [[(" -- empty --", "dim")]]
        groups.append(([(f"[{i + 1}] ", "hi"), (title, STYLE_OF_STATE[style] + "+bold"),
                        (f" ({sum(1 for t in tickets if ('yours' if t['archived'] else t['column']) == key)})", "dim")],
                       cards, scroll_to))
    box_h = min(board_cap, max(len(g[1]) for g in groups) + 2)
    for start in range(0, 4, per_row):
        row_groups = groups[start:start + per_row]
        widths = [col_w] * (per_row - 1) + [width - col_w * (per_row - 1)]
        rows += side_by_side(*(boxed(title, cards, w, box_h, scroll_to)
                               for (title, cards, scroll_to), w in zip(row_groups, widths)))

    # The selected ticket: header, stages and log on the left; review, diff and tests on the right
    detail_h = height - len(rows) - 1
    if detail_h >= 4:
        if not sel:
            rows += boxed([("[5] ticket", "hi")], [[("No tickets yet. In a repository: ", "dim"),
                                                    ("/ticket 123", "hi"), (" in Claude Code.", "dim")]],
                          width, detail_h)
        else:
            wide = width >= 110
            left_w = width - (max(44, width * 2 // 5) if wide else 0)
            events = sel["events"]
            last = len(events) - 1
            cursor = last if view.cursor is None else min(view.cursor, last)
            left = head_lines(sel, snap["stages"], left_w - 4)
            left += [[], [("── event log", "hi"),
                          (f"   {'live' if view.cursor is None else 'REPLAY'} ▶ {cursor + 1}/{len(events)}", "dim")]]
            log_start = len(left)
            for i, e in enumerate(events):
                future = i > cursor
                left.append([(hhmm(e.get("ts")) + " ", "dim"),
                             (f"{e.get('type', ''):<15}", "dim" if future else STYLE_OF_TYPE.get(e.get("type"), "dim")),
                             (event_text(e), "dim" if future else "fg")])
            if not wide:
                left += [[]] + side_lines(sel)  # under the log, so the ticket's head stays in view
            title = [(f"[5] ticket #{sel['id']}", "hi")]
            left_box = boxed(title, left, left_w, detail_h, scroll_to=log_start + cursor)
            if wide:
                right_box = boxed([("[6-8] review · diff · tests", "hi")], side_lines(sel), width - left_w, detail_h)
                rows += side_by_side(left_box, right_box)
            else:
                rows += left_box

    # Footer like lualine: mode, repository, ticket, keys
    mode = "NORMAL" if view.cursor is None else "REPLAY"
    if mine is not None and view.focus == "mine":
        m = view.mine_selected(mine)
        foot = [(" TICKETS ", "mode"), (f" {m['repo'] if m else '-'} ", "seg"),
                (f" #{m['id']} {m.get('status', '')} " if m else "", "bar")]
        keys = view.message or "j/k move · s status · c comment · g /ticket · o open · u reload · f repo · tab board · q quit"
    else:
        foot = [(f" {mode} ", "mode"), (f" {sel['repo'] if sel else '-'} ", "seg"),
                (f" #{sel['id']} {sel['stage']} " if sel else "", "bar")]
        keys = view.message or ("j/k move · s status · c comment · [ ] replay · r live · d diff · o ticket · p pr · "
                                "f repo · a archived · w web · tab my tickets · q quit")
    keys = clip([(f" {keys} ", "bar-dim")], width - length(foot))
    rows = rows[:height - 1] + [[] for _ in range(max(0, height - 1 - len(rows)))]
    rows.append(foot + [(" " * max(0, width - length(foot) - length(keys)), "bar")] + keys)
    return [clip(r, width) for r in rows]


# ─── curses ───

def styles(curses):
    curses.use_default_colors()
    many = curses.COLORS >= 16
    # The terminal's own palette (wezterm/appearance.lua): bright variants where the terminal has them
    palette = {"blue": 12 if many else curses.COLOR_BLUE, "orange": 11 if many else curses.COLOR_YELLOW,
               "green": 10 if many else curses.COLOR_GREEN, "red": 9 if many else curses.COLOR_RED,
               "purple": 13 if many else curses.COLOR_MAGENTA, "line": 8 if many else curses.COLOR_WHITE,
               "dim": 8 if many else -1, "fg": -1, "hi": curses.COLOR_WHITE + (8 if many else 0)}
    sel_bg = 8 if many else -1
    attrs, n = {}, 0
    for name, color in palette.items():
        for selected in (False, True):
            n += 1
            curses.init_pair(n, color, sel_bg if selected else -1)
            attr = curses.color_pair(n)
            if name == "dim" and not many:
                attr |= curses.A_DIM
            if selected and not many:
                attr |= curses.A_REVERSE
            attrs[name + ("+sel" if selected else "")] = attr
    n += 1
    curses.init_pair(n, -1, sel_bg)
    attrs["sel"] = curses.color_pair(n) | (0 if many else curses.A_REVERSE)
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
    curses.endwin()
    subprocess.run(["git", "-C", t["worktree"], "-c", "core.pager=less -R", "diff",
                    f"{'origin/' if has_origin else ''}{base}...HEAD"])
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


def set_status(target, screen, attrs, curses):
    root, tid, repo, _ = target
    name = ask(screen, attrs, curses, f"status of #{tid} (todo, in_progress, review, test, done or the tracker's): ")
    if not name:
        return "cancelled"
    if (ask(screen, attrs, curses, f"set #{tid} ({repo}) to \"{name}\" in the tracker? y/N ") or "").lower() != "y":
        return "cancelled"
    ok, line = run_ticket(root, "status", tid, name)
    return line if ok else f"✗ {line}"


def write_comment(target, curses, screen):
    """The comment is written in $EDITOR, shown once more and posted only after y."""
    root, tid, repo, _ = target
    editor = os.environ.get("VISUAL") or os.environ.get("EDITOR") or ("nvim" if shutil.which("nvim") else "vi")
    fd, path = tempfile.mkstemp(prefix=f"ticket-{tid}-", suffix=".md")
    os.close(fd)
    curses.endwin()
    try:
        subprocess.run(shlex.split(editor) + [path])
        with open(path, encoding="utf-8") as f:
            text = f.read().strip()
        if not text:
            return "cancelled: the comment is empty"
        print(f"\n── comment for #{tid} ({repo}) ──\n{text}\n")
        if input("Post it to the tracker? [y/N] ").strip().lower() != "y":
            return "cancelled"
        ok, line = run_ticket(root, "comment", tid, path)
        return f"comment posted to #{tid}" if ok else f"✗ {line}"
    except (OSError, EOFError, KeyboardInterrupt) as error:
        return f"✗ {error or 'cancelled'}"
    finally:
        os.unlink(path)
        screen.refresh()


def start_ticket(target):
    """/ticket <id> in Claude Code, in a new WezTerm tab in the repository."""
    root, tid, _, _ = target
    if not all(c.isalnum() or c in "-_" for c in tid):
        return f"✗ odd ticket id: {tid}"
    if not (os.environ.get("WEZTERM_PANE") and shutil.which("wezterm")):
        return f"not in WezTerm: run  cd {root} && claude '/ticket {tid}'"
    shell = os.environ.get("SHELL")
    command = [shell, "-lc", f"claude '/ticket {tid}'"] if shell else ["claude", f"/ticket {tid}"]
    try:
        subprocess.run(["wezterm", "cli", "spawn", "--cwd", root, "--", *command], capture_output=True, timeout=10,
                       check=True)
    except (OSError, subprocess.SubprocessError) as error:
        return f"✗ wezterm: {error}"
    return f"/ticket {tid} started in a new tab"


def all_roots(snap):
    """The repositories to ask: those of the global configuration and projects_dirs, those /ticket worked in, and
    the one the dashboard started in."""
    roots = ticket_config.roots()
    roots.update(snap.get("roots", {}))
    here = repo_of_cwd()
    if here:
        roots.setdefault(*here)
    return roots


def ui(screen, args):
    import curses
    curses.curs_set(0)
    attrs = styles(curses)
    screen.timeout(200)
    view = View()
    mine = Mine()
    snap, fetched = None, 0.0
    while True:
        # snap is None: the first pass. monotonic() can start near 0 (macOS, Python 3.9), so the clock alone is not enough
        if snap is None or time.monotonic() - fetched >= REFRESH:
            snap, fetched = snapshot(), time.monotonic()
        if not mine.loading and (mine.fetched is None or time.time() - mine.fetched >= MINE_REFRESH):
            mine.refresh(all_roots(snap))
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
        key = screen.getch()
        if key == -1:
            continue
        view.message = ""
        vs = view.visible(snap)
        t = view.selected(snap)
        i = next((n for n, x in enumerate(vs) if t and x["key"] == t["key"]), 0)
        ch = chr(key) if 0 <= key < 256 else ""
        target = view.target(snap, mine)
        ms = view.mine_visible(mine)
        m = view.mine_selected(mine)
        mi = next((n for n, x in enumerate(ms) if m and x["key"] == m["key"]), 0)
        if ch in ("q", "\x1b"):
            return
        if ch == "\t":
            view.focus = "board" if view.focus == "mine" else "mine"
        elif view.focus == "mine" and (ch == "j" or key == curses.KEY_DOWN) and ms:
            view.mine_sel = ms[min(mi + 1, len(ms) - 1)]["key"]
        elif view.focus == "mine" and (ch == "k" or key == curses.KEY_UP) and ms:
            view.mine_sel = ms[max(mi - 1, 0)]["key"]
        elif ch in ("s", "c", "g") and not target:
            view.message = ("no ticket picked" if view.focus == "mine" and not m else
                            "its repository is not cloned here (or not in projects_dirs)" if view.focus == "mine" else
                            "this repository's folder is not known")
        elif ch == "s":
            view.message = set_status(target, screen, attrs, curses)
            mine.refresh(all_roots(snap))
        elif ch == "c":
            view.message = write_comment(target, curses, screen)
            fetched = 0.0
        elif ch == "g":
            view.message = start_ticket(target)
        elif ch == "u":
            mine.refresh(all_roots(snap))
        elif ch == "o" and view.focus == "mine":
            if target and target[3].startswith(("http://", "https://")):
                webbrowser.open(target[3])
        elif (ch == "j" or key == curses.KEY_DOWN) and vs:
            view.sel, view.cursor = vs[min(i + 1, len(vs) - 1)]["key"], None
        elif (ch == "k" or key == curses.KEY_UP) and vs:
            view.sel, view.cursor = vs[max(i - 1, 0)]["key"], None
        elif ch == "[" and t:
            view.cursor = max((len(t["events"]) - 1 if view.cursor is None else view.cursor) - 1, 0)
        elif ch == "]" and t and view.cursor is not None:
            view.cursor = None if view.cursor + 1 >= len(t["events"]) - 1 else view.cursor + 1
        elif ch == "r":
            view.cursor = None
        elif ch == "d":
            view.message = show_diff(t, curses, screen)
        elif ch == "o" and t and t["url"].startswith(("http://", "https://")):
            webbrowser.open(t["url"])
        elif ch == "p" and t and t["mr"].startswith(("http://", "https://")):
            webbrowser.open(t["mr"])
        elif ch == "f":
            repos = ["all"] + sorted({x["repo"] for x in snap["tickets"]})
            view.repo = repos[(repos.index(view.repo) + 1) % len(repos)] if view.repo in repos else "all"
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
        if "--select" in args:
            view.sel = args[args.index("--select") + 1]
        if "--focus" in args:
            view.focus = args[args.index("--focus") + 1]
        snap, mine = snapshot(), Mine()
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
