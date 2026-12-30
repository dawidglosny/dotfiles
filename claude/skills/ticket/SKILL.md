---
name: ticket
description: Take a ticket from the issue tracker (GitHub Issues, Easy Redmine…) from reading to a draft pull/merge request ready for human review - clarify it with the user, implement it in its own worktree and branch, have an independent reviewer agent check it, fix what it finds, open a draft PR/MR. Use when the user says "/ticket 123", "take ticket 123", "do issue #45", "zrób ticket 123" or pastes a ticket link and asks to implement it.
argument-hint: "<ticket id or URL> [base=<branch>]"
---

# /ticket: from a ticket to a draft PR/MR

You take one ticket through seven stages and log every step, so the user can follow it (WezTerm tab, dashboard)
and review it afterwards. The user reviews and merges; you never merge.

The helper script is `bin/ticket` in this skill's directory (the base directory is given when the skill loads);
below it is called `ticket`. Run it by its full path. `ticket help` lists its commands.

## Hard rules

- Never merge, never push to the base branch, never force-push, never close the ticket.
- A PR/MR is always opened as a **draft**.
- Posting anything to the tracker (questions, the PR link) only after the user says yes to that exact text. The
  go-ahead in step 2 covers the move to in progress, the yes in step 6 the comment shown there and the move to review.
- Log every stage change and every notable step with `ticket event` (see "Events"). The log is the record the user
  reviews from; a step that is not logged did not happen as far as they can see.
- Another open ticket may change the same files in its own worktree. `ticket` checks that after every commit,
  branch and stage event and prints `ticket: WARNING ticket <id> and ticket <other> change the same files: ...`.
  When you see it: tell the user, re-read those files before editing them further, and keep the change to them
  minimal. Never edit the other ticket's worktree.
- Run `ticket` from the ticket's repository (its main checkout or your worktree), never from another directory: the
  tracker is the repository's. It refuses a ticket that was started in another repository with another tracker;
  then change to that repository, do not work around it.
- Check once, after your first `cd` into the worktree (step 3), that the shell stays there: `git rev-parse
  --show-toplevel` in a call of its own must print the worktree path. If it does not (a shell that goes back to its
  start folder after every call, as a subagent's does), name the directory in every command that must run there,
  for the whole run: `ticket -C <worktree> …`, `git -C <worktree> commit …`, and
  `gh … -R <owner>/<repo>` or `glab … -R <group>/<project>` (from `git remote get-url origin`); tests and lint as
  `cd <worktree> && <command>`. Wherever the steps below say "on its own, from the worktree", this is the form.
  The push is the exception: a permission rule may deny `git push`, and `git -C … push` would slip past it (step 6).
- Do every step yourself (worktree, commit, push, the draft MR, `ticket` commands); try it before saying it cannot
  be done. When the Bash sandbox blocks one, retrying it outside the sandbox is the user's call: tell them what
  failed and that `ticket sandbox`, run by them in their own terminal, adds what /ticket needs to their Claude Code
  settings (never run it yourself: it asks them), and give them the command for that step only, then go on.
- A command refused by a permission rule (a `deny`, often set by the user's company) is not a sandbox problem and
  `ticket sandbox` does not help. Never reach the same result another way (`git -C … push`, an alias, a script, the
  API): give the user the command to run and go on when they have.
- If you are stuck (tests you cannot fix, missing access, a contradiction in the ticket): log
  `ticket event <id> stage name=blocked reason="..."`, tell the user what you need, and stop.

## 0. Setup

Run `ticket config`: it prints the repository's configuration as JSON, its own `.claude/ticket.json` over the
user's global settings (by the repository's name and the host of its origin). Do not read those files yourself.
Every field is optional:

```json
{
  "tracker": "github",
  "base": "main",
  "branch": "{type}/{id}",
  "test": "npm test",
  "lint": "npm run lint",
  "commit_ref": "refs #{id}",
  "statuses": {"review": "Code review", "test": "Do testu"}
}
```

Defaults when a field is missing:
- `tracker`: `github` when `git remote get-url origin` is on github.com (`ticket config` already says so);
  otherwise ask the user which tracker, and tell them it can be set for good in `claude/ticket.local.json` in
  their dotfiles (`claude/ticket.example.json` shows how). Adapters available: the `trackers/` directory.
- `base`: the remote's default branch: `git symbolic-ref --short refs/remotes/origin/HEAD` without `origin/`, or,
  when that is not set, the `ref: refs/heads/<name>` line of `git ls-remote --symref origin HEAD`.
- `branch`: the project's own rule when it has one: a branch-name check in its git hooks (`.husky/`, the
  directory `git config core.hooksPath` names, `.git/hooks`, lefthook or pre-commit configs), or the
  `validate-branch-name` / `branchlint` settings in `package.json` or their rc files. Read it and pick a name it
  accepts, with the ticket's id in it (`fix/<id>` style: the `{type}` below). With no rule: `ticket/{id}-{slug}`.
  `branch` in the configuration wins over both. In the template, `{id}` is the ticket's id, `{slug}` 3 to 5 lowercase words from
  the title joined with `-`, in ASCII only (`ą`→`a`, `ł`→`l`, `ś`→`s`, `ü`→`u`, `ß`→`ss`…), and `{type}` one of `feat`, `fix`, `chore`, `refactor`: `fix` for a bug (a tracker
  label or category saying so, or a ticket that describes something broken), `chore` or `refactor` when the ticket
  is plainly that, else `feat`. Say the branch name in the plan; if a hook still refuses it, use the name the hook asks for.
- `test` / `lint`: from CLAUDE.md, README, package.json, Cargo.toml, Makefile and the like. If none can be found,
  ask the user in the clarify stage.
- `commit_ref`: `#{id}` for GitHub, `refs #{id}` for Redmine.
- `statuses`: how `ticket status <id> <status>` names todo, in_progress, review, test and done in the tracker;
  unmapped ones go as they are (GitHub: labels; `done` closes the issue).

A ticket URL: take the id from it, and the tracker from its form: `github.com/<owner>/<repo>/issues/<n>` is
`github`, `<host>/issues/<n>` on any other host is `redmine` (with `REDMINE_URL` = `https://<host>` unless it is set).

For `redmine` the adapter needs the address (`redmine_url` in the configuration, or `REDMINE_URL`) and an API key (`REDMINE_API_KEY`, or the macOS Keychain); its
header comment says how. If they are missing it says so: pass that on to the user, never ask for the key in chat.

## 1. Intake

```sh
ticket start <tracker> <id>        # prints the ticket JSON and logs stage intake
```

Then `ticket handoff <id>`: if it prints a note, the user worked on the ticket before handing it over (the dashboard's
`g` asks for one). It says what they did and what is left: take it as their words, it outranks your own reading of
the ticket where they differ, and step 3 continues their branch.

Then `ticket past <id>`: the events of earlier runs on this ticket (an empty output: there were none). Their `plan`,
`answer`, `note`, `branch` and `mr` lines are what was decided and done before: an answer given then still holds, do not
ask it again; the branch and the PR/MR are where step 3 and step 6 continue.

Pick the base branch of this ticket first; everything below that says `<base>` means it:
- `base=<branch>` after the id in the request (`/ticket 123 base=feature/4567`), or a branch the handoff note
  (`ticket handoff <id>`, above) says the change goes to (`base feature/4567`, `na feature/4567`): that one.
- Else `ticket base <id>`: branches on origin of the tickets this one hangs on, `<branch> TAB <relation> #<other>`
  (its parent, related tickets, tickets its description names). A fix or a follow-up to a feature still on its own
  branch (named after the main ticket, with its own test environment) goes there, not to the default base. One
  line: propose it; several: ask which, or the configured base. Either way it is the user's call: put it in the
  plan as a question with the configured base as the other option, never decide it silently.
- Else `base` from the configuration (below).

Look for work done on it before: `git log --oneline origin/<base> --grep=<id>` (after `git fetch origin`),
`ticket branches <id>` (step 3) and the PR/MR of each branch it lists: `gh pr list --head <branch> --state all --json
url,state` or `glab mr list --source-branch <branch> --all`. If there is some, the ticket is a follow-up: what the description asked for is likely
done, and what is left is in the comments newer than the last work on it: the latest of the last of those commits
(`git log -1 --format=%cI`), the last commit of a ticket branch that is not merged, and the last `mr` or `comment`
line of `ticket past` (its `ts`). A comment that an earlier plan, note or comment in `ticket past` already
answers is not new, whatever its date says (the tracker's clock may differ from yours). Lead the
plan with them, the newest first, and check the rest of the ticket against the code only to say what is done.

When `ticket branches <id>` shows a branch of the user's that step 3 continues and it is `dirty` or checked out in
their checkout, ask now, before the plan, in one question: to commit those changes and to switch that checkout to
another branch (step 3 says why). Read their branch once they have, so the plan says what is already done.

Read the ticket: title, description, comments, labels. Attachments are listed by name and URL; if one matters
(a screenshot, a spec), tell the user, since downloading it needs the tracker's credentials. Then read CLAUDE.md and the code the ticket is about
until you know where the change goes and how the area is tested.

## 2. Clarify

`ticket event <id> stage name=clarify`

Write a short plan for the user:
- **Goal**: one sentence.
- **Acceptance criteria**: from the ticket; where it has none, your proposal, marked as such.
- **Base**: the branch you start from and the PR/MR goes to, and why when it is not the configured one. Always
  there: the user may name another branch with the go-ahead, and then that one it is.
- **Approach**: which files and why, in a few bullets. Then `ticket touching <id> <file>…` with those files: each line
  is another open ticket whose branch changes them already, with its base. Put it under Risks; when it has your
  base (another fix on the same feature branch), read its change to those files
  (`git diff origin/<base>...<its branch> -- <file>`) and plan around it: the two MRs land on one branch.
- **Tests**: what you add or change, and the commands you will run.
- **Risks / out of scope**.

Ask about real ambiguities only, with the question tool when you have it (several questions at once are fine).
Log each one: `ticket event <id> question text="..."`, and each answer: `ticket event <id> answer text="..."`.
Then ask for a go-ahead on the plan and wait for it. Log it as `ticket event <id> plan text="<the plan, short>"`.
When the ticket is not in progress yet (its status: `.status` of `ticket view <id>`; earlier than in progress means
New, a reopened status such as Ponownie otwarty / Reopened / Feedback, or one `ticket statuses <id>` does not list at
all), say in that same question that you will move it to in progress, and on the yes run
`ticket status <id> in_progress` as a command of its own.

If the ticket itself is unclear in a way the author should settle, offer to post the questions as a comment:
show the exact text, and only on a yes write it to a file (with your file tool, not `printf … > file &&`) and
run `ticket comment <id> <file>` as a command of its own; it prints `ticket: comment posted to #<id>`.

## 3. Branch

`ticket event <id> stage name=branch`

Work in a separate worktree, so other tickets and the user's checkout are untouched.

First look for work already done on the ticket: `ticket branches <id>` (it fetches origin) lists the branches with
the id in their name, one a line: `<branch> TAB local,remote [TAB checkout=<path> [TAB dirty]]`, or, when there are
none, `(none) TAB checkout=<main checkout> [TAB dirty]`. `dirty` means that checkout has uncommitted changes.
A branch is merged when its PR/MR is merged (intake, above) or `git log origin/<base>..<branch>` is empty.

- A branch checked out in `.claude/worktrees/ticket-<id>`: an earlier run of this skill.
  - Not merged: work there; when it has an open PR/MR, step 6 pushes to it. If a branch of the user is listed too
    and has commits yours lacks (`git log <yours>..<theirs>`), ask before merging them.
  - Merged: this is a new round (the ticket came back). Keep the worktree, start a new branch in it from the base:
    `git -C <worktree> switch --no-track -c <branch>-2 origin/<base>` (after `git fetch origin`; `-3` and on when that name is
    taken, locally or on origin), never on the merged branch again. If the worktree has uncommitted changes, show
    `git -C <worktree> status --short` and ask first.
- One other branch, not merged: the user's. Continue on that branch itself, not on a second one: the PR/MR goes from
  it, and a test environment built from its name keeps working.
  - These asks come before the plan (intake, below), in one question: commit, and switch the checkout.
  - If it is `dirty`, stop: ask them to commit those changes (a WIP commit is fine) and to tell you when, since a
    worktree does not see them; never stash, reset or commit them yourself. Log that ask as
    `ticket event <id> question text="..."`, so the dashboard shows it while you wait.
  - If it is checked out (`checkout=<path>`), git will not check it out a second time: ask them to switch that
    checkout to another branch (`git -C <path> switch <base>`) and tell you when. If they would rather keep it there,
    make your own branch from theirs instead: `git worktree add --no-track .claude/worktrees/ticket-<id> -b <branch> <their branch>`.
  - Then `git worktree add .claude/worktrees/ticket-<id> <their branch>` (only `remote`:
    `git worktree add --track -b <their branch> .claude/worktrees/ticket-<id> origin/<their branch>`). Read
    `git log --oneline origin/<base>..<their branch>` and its diff before planning, say in the plan what is already
    done, and tell the user that you commit to their branch now, so they pull before they commit to it themselves.
    When it has an open PR/MR, step 6 pushes to it.
- A branch of the user's that is merged: start fresh from the base, not from it.
- Several of the user's: ask which one.
- `(none)` and `dirty` while the handoff note says they worked on it: the work may be in those uncommitted changes.
  Show `git -C <main checkout> status --short` and ask; if they belong to the ticket, ask the user to put them on a
  branch with the id (`git switch -c feature/<id>-<slug>`, then commit) and run `ticket branches <id>` again.
- `(none)` otherwise: start fresh.

Starting fresh:
- `git worktree add --no-track .claude/worktrees/ticket-<id> -b <branch> origin/<base>` (after `git fetch origin`),
  run in the ticket's repository, and work in that directory. `--no-track`: without it the branch tracks the base,
  and a plain `git push` would go to the base (a feature branch, too). A worktree tool of the session
  (EnterWorktree) only when the session runs in the ticket's repository and the base is its default branch: it
  makes the worktree in the session's own repository, from the default branch; rename the branch after it
  (`git branch -m <branch>`).
- Whatever the case above, if `git check-ignore -q .claude/worktrees/x` fails, append `.claude/worktrees/` to the file that
  `git rev-parse --git-path info/exclude` names (local, never committed), so the worktree does not show up as an
  untracked directory in the main checkout.

Log `ticket event <id> branch name=<branch> base=<base> path=<worktree path>` (plus `from=<their branch>` when you
continue the user's work).

## 4. Implement

`ticket event <id> stage name=implement`

- Follow the repository's conventions (CLAUDE.md, the code around the change).
- Small commits, each message ending with the `commit_ref`, e.g. `Translate the merge group label #12`. Before the
  first one, look up the repository's rules for commit messages (CLAUDE.md, CONTRIBUTING, a commit-msg hook, the
  recent `git log`): language, mood, prefix. Write the message in them, not in the ticket title's words.
  Commit with plain `git commit -m …` on its own, with the worktree as the working directory (a `cd <worktree>`
  in a call of its own before it), not `git -C … commit` and never after `cd … &&` (see step 6: only a command that
  starts with `git commit` leaves the sandbox, where a hook running lint-staged or the linter may fail); in a shell
  that does not keep its `cd` (Hard rules), `git -C <worktree> commit -m …`. `ticket event <id> commit` warns when the
  commit is not on the ticket's branch: then tell the user where it went and do not move it yourself. If a hook still fails only for the sandbox,
  say so with `ticket sandbox` (see above); never `--no-verify`.
  After each: `ticket event <id> commit sha=<short sha> message="<subject>"`. A commit that is not pushed yet may be
  amended (a finding, a message that breaks the rules); log it again with the old sha: `ticket event <id> commit
  sha=<new> replaces=<old> message="…"`. Never amend a pushed commit. Then tell the user in a line or two
  what changed where: `app/exports/order_csv.rb: prices with a decimal comma, through the locale helper`.
  They follow the work from these lines, without reading the diff.
- Never commit changeset files (`.changeset/*.md`) or similar files in tool folders that only accompany the change,
  even when `.gitignore` does not list them and even when the repository's instructions or a hook ask for one. Stage
  the files you changed by name, never `git add -A` or `git add .`, and check `git diff --cached --name-only` before
  the commit. If one was created, leave it uncommitted and tell the user; if CI requires it, that is theirs to decide.
- Make sure the tests run **the worktree's code**, not an installed or linked copy (a config symlinked from
  `~/.config`, a globally installed package, a running dev server from the main checkout). If the test command
  would pick up such a copy, point it at the worktree (an environment variable, a path argument) and say so.
- Run the tests and the lint. Log every run:
  `ticket event <id> test command="<cmd>" result=pass|fail summary="<e.g. 41 passed, 2 failed: test_x, test_y>"`.
- Repeat until they pass. Tests that already failed on the base branch: check that with a run on the base, log it
  as `ticket event <id> note text="pre-existing failure: ..."` and tell the user. A run whose only failures are
  those is `result=pass known_fail="<test names>"`.
- Once they pass, run `ticket overlap <id>`: an overlap that another ticket's agent found is logged on your ticket
  too, but printed only to that agent. Handle each line as the overlap warning above says.

## 5. Review

`ticket event <id> stage name=review`

Start an independent reviewer: a subagent with a fresh context (general-purpose), not you. Give it the prompt in
`reviewer.md` from this skill's directory, filled in with: the path of the ticket JSON (`ticket dir <id>` +
`/ticket.json`), the acceptance criteria from the plan, the worktree path, the base branch, the test command, and
the other open tickets that change the same files: the lines of `ticket overlap <id>` (with their branches), or
"none".
Do not give it your reasoning or your summary of the change: it judges the diff and the ticket on its own.

For every finding it returns:
1. Log it: `ticket event <id> finding fid=F1 severity=high|medium|low file="path:line" summary="..."`.
2. Answer it: fix it (a commit, logged as above) or reject it with a concrete reason. Log the answer:
   `ticket event <id> finding_answer fid=F1 outcome=fixed|rejected reason="..."`.
   Every finding gets an answer; none is dropped silently.

Run the tests again after the fixes. If something high or medium was fixed, run a second review round (round=2)
limited to the new commits. At most two rounds; whatever is still open you tell the user (step 7).
Log rounds as `ticket event <id> review round=1 findings=<n>`.

## 6. PR / MR

`ticket event <id> stage name=mr`

First one stop for the user: what changed, a line per file (what and why), `git diff --stat origin/<base>...`, the
tests and the review's outcome, the worktree path if they want to look at the diff themselves, and the exact comment
for the ticket (the PR/MR link, shown as `<link>` until it exists, and one or two sentences on what now works). Ask
once: push, open the draft PR/MR, post this comment and move the ticket to review? When the branch has an open PR/MR
already (an earlier round, or the user's branch), there is none to open: ask about pushing to it (its link) instead,
and the comment carries that link. On a yes do all of it, below and
in step 7, without asking again; on changes asked for, make them, commit and ask again. Log the question and the answer (`question`, `answer`).

Run `ticket overlap <id>`: each line is another open ticket, the files both change and its branch, with `conflicts: <files>`
when the two branches would not merge cleanly. Tell the user (step 7): the merge order matters, and with conflicts
the one merged second needs them resolved.

Run the commit, the push and the `gh`/`glab` command each on its own, from the worktree as the working directory
(or naming it, in a shell that does not keep its `cd`: Hard rules), never chained after `cd … &&`: the sandbox lets a command out only when every part of
it is allowed, so a chain stays inside even where the user allowed `git push` and `glab`. The same goes for
`ticket` itself: run it alone, by its full path (with `-C <worktree>` where the shell does not keep its `cd`).

Push: `git push -u origin <branch>`, in exactly this form, never `git -C … push`: worktrees share their branches, so
naming the branch pushes the right one from any directory of the repository, also in a shell that does not keep its
`cd`. If that shell starts outside the repository, or a permission rule denies the push, do not try another form:
give the user one line, `! git -C <worktree> push -u origin <branch>`, and end your turn; the yes above still
holds, so once the push is through (`git ls-remote origin <branch>` or their output shows your last commit) do the
rest without asking again. If SSH refuses the key (`Permission denied (publickey)`), the key has a
passphrase and is not in the SSH agent, and you cannot type it: ask the user to load it once in their own
terminal (on macOS `ssh-add --apple-use-keychain <key>`; the dotfiles' `claude/README.md` shows how to keep it
loaded), then push again yourself.

Then look for an open PR/MR of the branch: `gh pr list --head <branch> --state open --json url` or
`glab mr list --source-branch <branch>`. If there is one, the push has updated it: open no second one, update its
description only when it no longer fits (step 7), and log its link (`mr url=…`). Otherwise open a draft, depending
on `git remote get-url origin`:
- GitHub: `gh pr create --draft --base <base> --title "<title>" --body-file <file>`
- GitLab: `glab mr create --draft -s <branch> -b <base> -t "<title>" --description-file <file> --yes`
  (glab older than 1.115 has no `--description-file`: use `-d "$(cat <file>)"`). Never `--fill`, it pushes by itself.
  A self-hosted GitLab needs `glab auth login --hostname <host>` once; if glab is not logged in, tell the user.
- Anything else: stop after the push and give the user the branch name.

Title: the ticket title, with the ticket reference (`#12`, `refs #1234`). Body: short and plain, like a commit
message, for the colleague who reviews it: the ticket link, then in one to three sentences what now works and
where the change is, in the language of the repository's recent commits. No headings, no test report, no review findings, no open points: those are for the user, in
step 7.

```markdown
Ticket: <url>

The order export now writes prices with a decimal comma, as Excel expects: `OrderCsv` formats them through the
locale helper instead of `to_s`.
```

Log `ticket event <id> mr url=<url>`.

Then, only once the PR/MR exists, each as a command of its own:
1. `ticket comment <id> <file>`: the comment agreed on above, with the real link in place of `<link>`. If the text
   has to change in any other way, show it and ask again.
2. `ticket status <id> review`, without asking: opening the PR/MR moves the ticket to review. If the user agreed to
   the PR/MR but not to the comment, still do this. If the tracker refuses the status, say so and list what
   `ticket statuses <id>` allows; do not pick another one yourself.

## 7. Done

`ticket event <id> stage name=done`

Tell the user, briefly: the PR/MR link, what to look at first in the review, the open points (findings left open, other tickets
changing the same files, tests that failed before), and the worktree
path (they can remove it with `git worktree remove <path>` once the PR/MR is merged).

Changes the user asks for after the PR/MR is open: make them, run the tests, commit, push as in step 6, and update the
PR/MR description when it no longer fits (`gh pr edit --body-file <file>`, `glab mr update <id> --description …`). A
new comment on the ticket still needs a yes to its text; once it is posted, run `ticket status <id> review` again
unless the ticket is in review already or further on (`ticket statuses <id>` marks the current one).

## Events

`ticket event <id> <type> key=value ...` appends one JSON line to the ticket's `events.jsonl`. Values are free text
(quote them in the shell). Types used above:

| type | keys |
|---|---|
| `stage` | `name` = intake, clarify, branch, implement, review, mr, done, blocked; `reason` for blocked |
| `question`, `answer`, `plan`, `note` | `text` |
| `handoff` | `text` (logged by `ticket handoff <id>`) |
| `branch` | `name`, `base`, `path` |
| `commit` | `sha`, `message` |
| `test` | `command`, `result` (pass / fail), `summary` |
| `review` | `round`, `findings` |
| `finding` | `fid`, `severity`, `file`, `summary` |
| `finding_answer` | `fid`, `outcome` (fixed / rejected), `reason` |
| `mr` | `url` |
