#!/usr/bin/env python3
"""ticket.dash in the terminal (`ticket dash`, Ctrl+a t in WezTerm): the same data as the web page (server.snapshot),
drawn with curses in the terminal's own colors, so in WezTerm it has the zenbones palette of Neovim.

  ┌[1] needs you┐┌[2] building┐┌[3] agent review┐┌[4] your review┐   tickets by who has the next move
  ┌[5] ticket #1234 ─ stages, event log (replay) ┐┌[6] review [7] diff [8] tests┐
   NORMAL │ shop │ #1234 review                                   keys

Keys: j/k ticket, [ ] step through the log, r live, d the full diff in less, o ticket, p PR/MR, f repository,
a merged tickets, w the web page, q quit. `--once WxH` prints one frame as plain text (for tests).

frame() builds the screen as rows of (text, style) segments and does not touch curses, so it is testable;
ui() only paints them.
"""

import os
import subprocess
import sys
import time
import webbrowser
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from server import snapshot  # noqa: E402

REFRESH = 2.0
COLUMNS = [("you", "needs you", "waiting"), ("building", "building", "working"),
           ("review", "agent review", "working"), ("yours", "your review", "done")]
ICON = {"working": "○", "waiting": "●", "done": "✓", "blocked": "✗", "idle": "·"}
STYLE_OF_STATE = {"working": "blue", "waiting": "orange", "done": "green", "blocked": "red", "idle": "dim"}
STYLE_OF_TYPE = {"stage": "fg", "question": "orange", "answer": "orange", "plan": "fg", "note": "dim",
                 "branch": "purple", "commit": "purple", "test": "green", "overlap": "red", "review": "blue",
                 "finding": "orange", "finding_answer": "green", "mr": "green", "start": "blue", "comment": "fg"}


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
    return e.get("text") or " ".join(f"{k}={v}" for k, v in e.items()
                                     if k not in ("ts", "repo", "ticket", "type", "pane"))


class View:
    """What the user picked: the ticket, the repository filter, archived on/off, the replay position."""

    def __init__(self):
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


def frame(snap, view, width, height):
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

    # Board: four columns (two rows of two on a narrow terminal), each a box of cards
    per_row = 4 if width >= 96 else 2
    col_w = width // per_row
    body_h = height - len(rows) - 1  # the footer
    board_cap = max(6, int(body_h * (0.42 if per_row == 4 else 0.5)) // (4 // per_row))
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
    foot = [(f" {mode} ", "mode"), (f" {sel['repo'] if sel else '-'} ", "seg"),
            (f" #{sel['id']} {sel['stage']} " if sel else "", "bar")]
    keys = view.message or "j/k move · [ ] replay · r live · d diff · o ticket · p pr · f repo · a archived · w web · q quit"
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


def ui(screen, args):
    import curses
    curses.curs_set(0)
    attrs = styles(curses)
    screen.timeout(200)
    view = View()
    snap, fetched = None, 0.0
    while True:
        if time.monotonic() - fetched >= REFRESH:
            snap, fetched = snapshot(), time.monotonic()
        height, width = screen.getmaxyx()
        screen.erase()
        for y, row in enumerate(frame(snap, view, width, height)):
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
        if ch in ("q", "\x1b"):
            return
        if (ch == "j" or key == curses.KEY_DOWN) and vs:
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
        for row in frame(snapshot(), view, width, height):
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
