# Claude Code: status line and /ticket

| File | Responsible for |
|---|---|
| `statusline.sh`, `statusline.ps1` | the status line at the bottom of Claude: model (effort), context, 5-hour limit with the time to reset, weekly limit from 50% |
| `skills/ticket/` | the `/ticket` skill, linked as `~/.claude/skills/ticket` by `install.sh` / `install.ps1` |
| `skills/figma-build-component/` | the skill that builds a React component from a Figma link, linked the same way. Its `references/` (what it knows about your components) stay out of git: copy them by hand to another computer |
| `mcp/figma-components/` | the MCP server that reads Figma for both skills; needs your token, see [its README](mcp/figma-components/README.md) |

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

A Figma link in the ticket (or in your note) is read before the plan: the plan names the component in the code, what it
is like now and what the design wants, and the reviewer checks the change against that. It needs the link to one element
(in Figma: right click → Copy link to selection). A screenshot attached to the ticket you have to paste into the session.

It never merges, never pushes to the base branch, and posts nothing to the tracker without your yes.

### Several tickets at once

Each ticket gets its own session, worktree and branch, so they never touch each other's files, but two branches
that change the same file will conflict when the second one is merged. After every commit `ticket` compares the
branches of all open tickets of the repository (those whose worktree still exists):

- the agent gets a warning in its output and mentions it in the PR/MR;
- both tickets log an `overlap` event;
- in WezTerm the tabs show `⚠`, the bar `⚠ #12↔#15`, and a notification names the files.

Before the first commit the plan already names them: `ticket touching <id> <files>` lists the open tickets whose
branches change the files the plan is about, with their base, so two fixes for one feature branch know of each
other from the start. Before the MR, `ticket overlap <id>` also says whether the two branches would conflict, and
whether yours still merges into its base after another fix was merged there.

### Several tickets on one branch

`/ticket 201`, and in the plan or the hand-over note: "fix 201, 202 and 203 together". One worktree, one branch with all
the ids in its name (`fix/201-202-203-cart`) and one MR; each ticket keeps its own log, commits, comment and status.
`/ticket 202` later finds that branch by the second id too. A bug fixed on the branch of a feature gets a branch of its
own, based on the feature's, unless you say it goes on the feature branch itself.

### When a ticket comes back

`/ticket 123` again, in a new session or the same one, carries on where the last run left off: `ticket past <id>`
gives it the earlier plan, answers and branch, so it does not ask the same questions again. With the earlier MR still
open it pushes to it instead of opening a second one; with that MR merged it starts `<branch>-2` from the same base as
before. A run that was interrupted goes on from the stage it stopped in. Comments that came since the last MR are listed
as new, by content and not by date, and the ticket is read once more before the MR (`ticket news`), so one written while
the agent works is not missed.

On a branch you started yourself it keeps committing to that branch, so its MR and test environment stay. It asks first
when it sees work that is not on it: uncommitted changes, a stash, commits only on origin, something left on `main`. The
branch then lives in the ticket's worktree (`.claude/worktrees/ticket-<id>`): git does not let you switch to it in your
own checkout, so add your commits there.

The tab of a `/ticket` session shows `#12 review` (the ticket and its stage) instead of the title, with the usual
colors: blue working, orange waiting for you, green finished.

### Configuration: once in the dotfiles, or per repository

Your settings for all repositories go in **`claude/ticket.local.json`** in the dotfiles. Git ignores it, because
the dotfiles are public and it holds company addresses; copy
[`claude/ticket.example.json`](ticket.example.json) and fill it in. A repository gets, each layer over the one
before: `defaults`, `hosts["<host of its origin>"]` (one entry covers every repository on your company's GitLab),
`repos["<its folder name>"]`, and finally its own **`.claude/ticket.json`** (for settings the team shares through
the repository; in a worktree that has one, that one). Two repositories in folders of the same name are kept apart: the
second one is `<name>@<parent folder>` in the log and on the dashboard. `"tracker": "none"` marks a repository without tickets. `projects_dirs` (default: the folders of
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
  "branch": "{type}/{id}",
  "test": "npm test",
  "lint": "npm run lint",
  "commit_ref": "refs #{id}"
}
```

`branch` is a template: `{id}`, `{slug}` (a few words of the title) and `{type}` (`feat`, `fix`, `chore` or
`refactor`, which the agent picks from the ticket). Without it the agent follows the project's own rule (a
branch-name check in its husky or other git hooks, `validate-branch-name` in `package.json`), and only with none
`ticket/{id}-{slug}`.

`base` is the default only. A fix for a feature that still lives on its own branch (named after the main ticket,
with its own test environment) goes to that branch: the agent looks for branches on origin of the ticket's parent,
related tickets (Redmine) or tickets its description names (`#12`, GitHub) and proposes one in the plan, for you to
confirm. `/ticket 123 base=feature/4567` sets it outright; from the dashboard (`g`), write `base feature/4567` in the
note it asks for. The plan always names the base, so you can also change it there with the go-ahead. The worktree starts from that branch and the draft MR
goes to it.

`redmine_url` (the Redmine address) and `statuses` (see below) can be set the same way. This repository has its
own `.claude/ticket.json`: the test runs Neovim and WezTerm with the configs of the worktree, because
`~/.config/nvim` and `~/.config/wezterm` point at the main checkout.

### Trackers

`skills/ticket/trackers/<name>.sh`, each with `get <id>` (prints the ticket as JSON in one shape:
`id, title, url, status, author, labels, body, comments[]`, plus `related[]` for the base above) and `comment <id> <file>`. A new tracker at a new job
is one new file.

| Adapter | Needs |
|---|---|
| `github` | `gh auth login` |
| `redmine` | Redmine or Easy Redmine with the REST API on (an admin enables it), `REDMINE_URL` and your API key; curl, jq |

`tests/redmine.sh` checks the Redmine adapter against a fake API, `tests/overlap.sh` the overlap warnings on two tickets
in a scratch repository, and `tests/cases.sh` the awkward cases: several tickets on one branch, unfinished work of yours,
a base that moved on, a ticket that comes back, two repositories with one name (CI runs them all).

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

### Pushing over SSH

The agent pushes and opens the MR itself, then posts the comment you agreed to and moves the ticket to review. If your
company's settings deny `git push` to Claude (`permissions.deny`), it gives you that one command (`! git -C … push`)
and does the rest after it. It cannot type a key's passphrase. On macOS keep the key in the
SSH agent with the passphrase in the Keychain, so no push asks for it again (yours and the agent's). Once:

```bash
ssh-add --apple-use-keychain ~/.ssh/id_ed25519
```

and in `~/.ssh/config`:

```
Host *
  UseKeychain yes
  AddKeysToAgent yes
```

### Sandbox

When Claude Code runs Bash in its sandbox, `/ticket` cannot write its event log (the dashboard shows nothing, or
only `intake`), read the Redmine key from the Keychain, commit where a hook runs the linter (lint-staged cannot read
`~/.npmrc`), push over SSH or open the MR. Let only those through, in
your own terminal:

```bash
~/.claude/skills/ticket/bin/ticket sandbox
```

It shows what it adds to `~/.claude/settings.json` and asks y/N (an agent cannot answer for you); entries already
there stay, and it makes a backup. It adds:

```json
{
  "sandbox": {
    "filesystem": {"allowWrite": ["~/.local/state/claude-ticket", "~/.cache/wezterm-claude"]},
    "excludedCommands": ["~/.claude/skills/ticket/bin/ticket *", "/Users/<you>/.claude/skills/ticket/bin/ticket *",
                         "git commit *", "git push *", "glab *", "gh *"]
  }
}
```

The commands in `excludedCommands` run outside the sandbox and still ask as your permission rules say. Then start a
new Claude Code session.

`glab` and `gh` also need to be out of the sandbox for TLS: inside it they fail with `x509: OSStatus -26276`.
A command leaves the sandbox only when every part of it matches, so `cd x && git commit` stays inside; the skill
runs them on their own, from the worktree. `git push *` is left out when a permission rule denies it: a deny wins. Settings your company manages can
override these; `/sandbox` in Claude Code shows what applies. Without them the agent gives you the command of each
blocked step to run yourself (`! <command>` in its prompt).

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
ticket history 1234         # comments and changes (status, assignee…) in the tracker, oldest first
ticket statuses 1234        # where it can move (Redmine 5+: what the workflow allows you)
ticket handoff 1234 note.md # a note for the agent that takes it over: what you did, what is left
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

The tickets of all repositories, in the terminal's colors (zenbones in WezTerm). On the left you pick (the agents'
runs, under them my tickets), on the right you read the picked one; under 110 columns everything is stacked:

- **flow**, at the top, only while an agent works or needs you: each such ticket a lane through the stages (intake → … → done), its marker where it is: `●`
  the agent at work, pulsing, with a wave running on to the next stage; `?` it waits for you, blinking; `✗`
  blocked. Under the lanes the newest events of all tickets (`●` the agent, `◆` the tracker, `?` a
  question). Those that need you come first; on a short terminal two lanes and one event, on a small one none;
- **my tickets**: the open tickets assigned to you in the trackers of your repositories (those in `projects_dirs`
  and `repos[…].path`, those `/ticket` or `ticket mine` ran in, the one the dashboard started in), with the agent's
  stage next to those it works on, by status: in work, review, test, not started, finished. One question per tracker: all your GitHub issues in one search, one call per
  Redmine. In the background every 3 minutes (`u`: now), and at once when an agent changed a ticket in the tracker. Repositories without a tracker are named in orange;
- **agents**, the runs by who has the next move: **needs you** (questions, blocked, or Claude waiting for a permission),
  **building**, **agent review**, **your review** (a draft PR/MR is open);
- the selected ticket (one of mine without an agent: its status, project and address): time per stage, the event log, the reviewer's findings and their answers, `git diff --stat`
  of its worktree with the files another ticket changes too, and the test runs.

Keys: `Tab` switches between my tickets and the board, `j`/`k` move, `Enter` opens the **ticket screen** in a floating
window over the board (dimmed behind it; on a terminal under 90 columns it takes the screen): one
ticket, fresh from the tracker. On the left its status with the statuses it can move to, the assignee, the agent
working on it (stage, branch, review, draft PR; `?` when it waits for you, with its question) and the text
(Easy Redmine's HTML as plain text). On the right its **history**: the tracker's comments and changes (`◆`) with
the agent's steps (`●`: plan, commits, tests, review), which never go to the tracker, under a heading per stage; a
bot's comment takes one line. Above both, on a terminal of 32 rows or more, the **flow** of the run: every stage it
went through with its time and what happened in it, also the ways back (`↺`) and the time blocked (`✗`). `Tab` switches between the
two, `j`/`k` and `ctrl-d`/`ctrl-u` scroll, `h`/`l` go
through the flow stage by stage, `r` reloads, `Esc` back. The first line on the left says what is up to you now.

`Enter` on the ticket screen goes to the agent's session: its WezTerm tab, or, when you closed it (or the whole terminal), the same
conversation in a new tab (`claude --resume`; nothing is sent until you type). The log keeps the session's id for
that; runs from before it did, and conversations Claude Code has deleted, can only be started anew. `g` always
starts a new agent: it knows the ticket, the log, the branch and your note, not the earlier conversation.

On the board and on the ticket screen alike: `s` sets the status (picked from the allowed ones), `c` writes a
comment in `$EDITOR`, `A` assigns it (the project's people, filtered by typing, plus "me" and "nobody"), and `g`
hands it to an agent: it asks for a note on what you did and what is left, then starts `/ticket <id>` in a new
WezTerm tab. The ticket is on the board at once, with that tab's state (working, or needs you while Claude asks
something or waits for a permission), also before the agent logs anything itself. A Redmine ticket does not say which repository it belongs to: when several repositories share the
Redmine and no agent works on the ticket yet, `g` first asks which one (filter by typing; the last pick for the same
Redmine project comes first, kept in `~/.local/state/claude-ticket/repos.json`), and until then the dashboard shows
the project, not a guessed repository. The agent reads the note and continues your branch (one with the id in its name) from your last
commit; uncommitted changes it asks you to commit first. `s`, `c` and `A` show what they will send and change the
tracker only after `y`, in the background; the footer shows `⋯` while it runs, then `✓` or `✗` with the tracker's
error. `x` closes a run and takes it off the board, on the board, in my tickets or on the ticket screen: a ticket
whose MR waits for review or is merged, one you dropped, or one stuck because the agent could not log (a sandbox).
It is marked done and closed from the dashboard (the tracker is not touched; `a` still shows it, `g` starts it
again), and its worktree is removed after a second `y`, only when that loses nothing: no uncommitted changes, its
commits in `origin/<base>` (also squashed) or pushed, and no other open ticket working in it. Files git ignores (a local
config, notes) are named in that question, since they go with it. On the board `[` `]` step back and forth through the log (replay), `r` back to live, `d` the full diff in
`less`, `o` opens the ticket and `p` the PR/MR in the browser, `f` the next repository, `a` shows merged tickets
(done, worktree removed), `w` the web version, `?` lists all the keys, `q` quits. It refreshes itself every 2 seconds.

The web version, `ticket dash --web`, shows the same in the browser (a slider for the replay, clickable links).
Its `dash/server.py` (Python 3, standard library) only reads: the logs, the WezTerm pane states and `git diff` of the
worktrees. It listens on `127.0.0.1:7341` only (another port: `--port N`) and the page loads nothing from the
internet, so nothing about the tickets leaves the computer. `--no-open` does not open the browser, `--dump` prints
the state as JSON. The terminal version (`dash/tui.py`) uses the same data. `tests/dash.sh` checks both on made-up
tickets (CI runs it); `KEEP=1 tests/dash.sh` leaves the web version running for a look.
