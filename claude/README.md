# Claude Code: status line and /ticket

| File | Responsible for |
|---|---|
| `statusline.sh`, `statusline.ps1` | the status line at the bottom of Claude: model (effort), context, 5-hour limit with the time to reset, weekly limit from 50% |
| `skills/ticket/` | the `/ticket` skill, linked as `~/.claude/skills/ticket` by `install.sh` / `install.ps1` |

## /ticket: from a ticket to a draft PR/MR

```
/ticket 123
```

Claude takes the ticket through seven stages and logs each step:

| Stage | What happens | Your part |
|---|---|---|
| intake | fetches the ticket, reads CLAUDE.md and the code it is about | |
| clarify | a plan (goal, acceptance criteria, approach, tests) and questions | answer, say go |
| branch | its own worktree in `.claude/worktrees/ticket-<id>` and a branch | |
| implement | code, small commits with the ticket reference, tests and lint until green | |
| review | a separate agent with a fresh context reviews the diff against the ticket; every finding is fixed or rejected with a reason, at most two rounds | |
| mr | push and a **draft** PR (`gh`, GitHub) / MR (`glab`, GitLab) with the tests and the review table | |
| done | the link, what to look at first, open points | review and merge |

It never merges, never pushes to the base branch, and posts nothing to the tracker without your yes.

### Several tickets at once

Each ticket gets its own session, worktree and branch, so they never touch each other's files, but two branches
that change the same file will conflict when the second one is merged. After every commit `ticket` compares the
branches of all open tickets of the repository (those whose worktree still exists):

- the agent gets a warning in its output and mentions it in the PR/MR;
- both tickets log an `overlap` event;
- in WezTerm the tabs show `⚠`, the bar `⚠ #12↔#15`, and a notification names the files.

The tab of a `/ticket` session shows `#12 review` (the ticket and its stage) instead of the title, with the usual
colors: blue working, orange waiting for you, green finished.

### Configuration: once in the dotfiles, or per repository

Your settings for all repositories go in **`claude/ticket.local.json`** in the dotfiles. Git ignores it, because
the dotfiles are public and it holds company addresses; copy
[`claude/ticket.example.json`](ticket.example.json) and fill it in. A repository gets, each layer over the one
before: `defaults`, `hosts["<host of its origin>"]` (one entry covers every repository on your company's GitLab),
`repos["<its folder name>"]`, and finally its own **`.claude/ticket.json`** (for settings the team shares through
the repository). `"tracker": "none"` marks a repository without tickets. `projects_dirs` (default: the folders of
`Ctrl+a f`) and `repos[…].path` tell the dashboard where your repositories are. Nothing of it goes into Claude's
context by itself: the skill runs `ticket config`, which prints what applies in the current repository:

```bash
~/.claude/skills/ticket/bin/ticket config
```

The fields (all optional; without them the defaults are guessed from the repository):

```json
{
  "tracker": "github",
  "base": "main",
  "branch": "feature/{id}-{slug}",
  "test": "npm test",
  "lint": "npm run lint",
  "commit_ref": "refs #{id}"
}
```

`redmine_url` (the Redmine address) and `statuses` (see below) can be set the same way. This repository has its
own `.claude/ticket.json`: the test runs Neovim and WezTerm with the configs of the worktree, because
`~/.config/nvim` and `~/.config/wezterm` point at the main checkout.

### Trackers

`skills/ticket/trackers/<name>.sh`, each with `get <id>` (prints the ticket as JSON in one shape:
`id, title, url, status, author, labels, body, comments[]`) and `comment <id> <file>`. A new tracker at a new job
is one new file.

| Adapter | Needs |
|---|---|
| `github` | `gh auth login` |
| `redmine` | Redmine or Easy Redmine with the REST API on (an admin enables it), `REDMINE_URL` and your API key; curl, jq |

`tests/redmine.sh` checks the Redmine adapter against a fake API and `tests/overlap.sh` the overlap warnings on
two tickets in a scratch repository (CI runs both).

### At work: Easy Redmine + GitLab

1. The API key: in Easy Redmine, *My account* → API access key. Keep it in the Keychain, not in a file:
   ```bash
   security add-generic-password -a "$USER" -s claude-ticket-redmine -w
   ```
   (it asks for the key). On Windows: the `REDMINE_API_KEY` user environment variable.
2. In `claude/ticket.local.json` in the dotfiles, one entry for your company's GitLab, so every repository on
   it uses Redmine (plus the branch naming and statuses your team uses; `claude/ticket.example.json` has one):
   ```json
   {"hosts": {"gitlab.your-company.com": {"tracker": "redmine", "redmine_url": "https://redmine.your-company.com"}},
    "projects_dirs": ["~/work"]}
   ```
   (An exported `REDMINE_URL` still works and wins.) `ticket config` in a project shows the result.
3. GitLab, once: `glab auth login --hostname gitlab.your-company.com`
4. Per project, only what differs: a test command in `repos["<name>"]`, or a `.claude/ticket.json` in the
   project if the team wants it there.
5. A check before the first ticket: `~/.claude/skills/ticket/trackers/redmine.sh get <a ticket number>` prints it
   as JSON. A company certificate the system does not know: `export REDMINE_CURL_OPTS="--cacert /path/ca.pem"`.

Ask first whether your company allows sending its code and tickets to Claude.

### The event log

`skills/ticket/bin/ticket` keeps the state in `~/.local/state/claude-ticket/<repo>/<id>/`: the ticket, the current
stage and `events.jsonl`, one JSON line per step (stage, question, answer, plan, commit, test, finding,
finding_answer, mr). It is the record to review from, and the source for the WezTerm tab and the dashboard.

```bash
~/.claude/skills/ticket/bin/ticket list
```

### Your tickets from the terminal

The same commands for every tracker (in a repository; the tracker as `/ticket` picks it):

```bash
ticket mine                 # the open tickets assigned to you
ticket status 1234 test     # todo, in_progress, review, test, done, or the tracker's own status name
ticket comment 1234 note.md # posts the file as a comment
ticket view 1234            # the ticket as the tracker has it now (JSON): text, comments, assignee
ticket assignees 1234       # who it can be assigned to (Redmine: the project's members; GitHub: logins)
ticket assign 1234 5        # an id from assignees, me, or none
```

`ticket` is `~/.claude/skills/ticket/bin/ticket`. The statuses map to the tracker in the configuration:
`"statuses": {"test": "Do testu", "review": "Code review"}`. Redmine takes the name of a status (any case) and
reports when its workflow does not allow the change. GitHub has only open and closed: `done` closes, `todo` reopens,
the others are labels (created when missing; setting one takes the other status labels off). `tests/mine.sh` checks
this against a fake `gh` and a fake Redmine, and the dashboard's keys in a pseudo-terminal.

### The dashboard

`Ctrl+a t` in WezTerm (a tab `ticket.dash`, like devtop), or in any terminal:

```bash
~/.claude/skills/ticket/bin/ticket dash
```

The tickets of all repositories, in the terminal's colors (zenbones in WezTerm):

- **my tickets**: the open tickets assigned to you in the trackers of your repositories (those in `projects_dirs`
  and `repos[…].path`, those `/ticket` or `ticket mine` ran in, the one the dashboard started in), with the agent's
  stage next to those it works on. One question per tracker: all your GitHub issues in one search, one call per
  Redmine. In the background every 3 minutes (`u`: now). Repositories without a tracker are named in orange;
- a board by who has the next move: **needs you** (questions, blocked, or Claude waiting for a permission),
  **building**, **agent review**, **your review** (a draft PR/MR is open);
- the selected ticket: time per stage, the event log, the reviewer's findings and their answers, `git diff --stat`
  of its worktree with the files another ticket changes too, and the test runs.

Keys: `Tab` switches between my tickets and the board, `j`/`k` move, `Enter` opens the ticket window over the board,
like Telescope in Neovim: my tickets on the left (`j`/`k` move, `/` filters as you type), the selected ticket on the
right (its text, attachments and comments, fresh from the tracker; Easy Redmine's HTML as plain text; `ctrl-d`/`ctrl-u`
scroll it, `r` reloads), and the **activity** below. `s` sets the status in the tracker, `c` writes a comment in
`$EDITOR`, `A` assigns it (a list of the project's people to filter by typing, plus "me" and "nobody"), `g` starts
`/ticket <id>` in a new WezTerm tab in the repository; on the board and in the window alike. `s`, `c` and `A` show
what they will send and change the tracker only after `y`; then it runs in the background and the activity shows it:
`⋯` while it runs, `✓` with the result, or `✗` with the tracker's error; the ticket on the right reloads, so a new
comment or assignee shows at once. Outside the window the footer shows the last step for a few seconds. `[` `]` step back and forth through the log (replay), `r` back to live, `d` the full diff in
`less`, `o` opens the ticket and `p` the PR/MR in the browser, `f` the next repository, `a` shows merged tickets
(done, worktree removed), `w` the web version, `q` quits. It refreshes itself every 2 seconds.

The web version, `ticket dash --web`, shows the same in the browser (a slider for the replay, clickable links).
Its `dash/server.py` (Python 3, standard library) only reads: the logs, the WezTerm pane states and `git diff` of the
worktrees. It listens on `127.0.0.1:7341` only (another port: `--port N`) and the page loads nothing from the
internet, so nothing about the tickets leaves the computer. `--no-open` does not open the browser, `--dump` prints
the state as JSON. The terminal version (`dash/tui.py`) uses the same data. `tests/dash.sh` checks both on made-up
tickets (CI runs it); `KEEP=1 tests/dash.sh` leaves the web version running for a look.
