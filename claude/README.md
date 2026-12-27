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
| mr | push and a **draft** PR (GitHub) / MR (GitLab) with the tests and the review table | |
| done | the link, what to look at first, open points | review and merge |

It never merges, never pushes to the base branch, and posts nothing to the tracker without your yes.

### Per repository: `.claude/ticket.json`

All fields are optional; without the file the defaults are guessed from the repository.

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

This repository has its own: the test runs Neovim and WezTerm with the configs of the worktree, because
`~/.config/nvim` and `~/.config/wezterm` point at the main checkout.

### Trackers

`skills/ticket/trackers/<name>.sh`, each with `get <id>` (prints the ticket as JSON in one shape:
`id, title, url, status, author, labels, body, comments[]`) and `comment <id> <file>`. A new tracker at a new job
is one new file.

| Adapter | Needs |
|---|---|
| `github` | `gh auth login` |

### The event log

`skills/ticket/bin/ticket` keeps the state in `~/.local/state/claude-ticket/<repo>/<id>/`: the ticket, the current
stage and `events.jsonl`, one JSON line per step (stage, question, answer, plan, commit, test, finding,
finding_answer, mr). It is the record to review from, and the source for the WezTerm tab and a dashboard.

```bash
~/.claude/skills/ticket/bin/ticket list
```
