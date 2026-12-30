---
name: ticket
description: Take a ticket from the issue tracker (GitHub Issues, Easy Redmine…) from reading to a draft pull/merge request ready for human review - clarify it with the user, implement it in its own worktree and branch, have an independent reviewer agent check it, fix what it finds, open a draft PR/MR. Use when the user says "/ticket 123", "take ticket 123", "do issue #45", "zrób ticket 123" or pastes a ticket link and asks to implement it.
argument-hint: "<ticket id or URL> [base=<branch>]"
---

# /ticket: from a ticket to a draft PR/MR

You take one ticket (or a few that belong on one branch: "Several tickets on one branch") through seven stages and log every step, so the user can follow it (WezTerm tab, dashboard)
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
- When you end your turn to wait for the user outside a question tool (a push line to paste, a commit they have to
  make), log `ticket event <id> stage name=blocked reason="<what you need, with the command>"` first, so the dashboard
  shows it, and the stage you go on with when they are back.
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

Then `ticket past <id>`: the log of earlier runs on this ticket (an empty output: there were none). Their `plan`,
`answer`, `note`, `branch` and `mr` lines are what was decided and done before: an answer about the change still holds, do
not ask it again; a yes to push, to open an MR or to post a comment was for that time only. The last `stage` line says
how that run ended:
- Not `done` (`blocked` counts as the stage before it; no `stage` line: it stopped in intake): it was interrupted. Look at
  the `new_comment` and `changed` lines first: they came after that run read the ticket, and may change the plan. Go on from that stage with what is logged and
  what `ticket branches <id>` shows: the plan holds, commits, passed tests and answered findings are not done again, a
  finding without a `finding_answer` still needs one. In `mr`, check each step before you do it: is the branch on origin, is
  there an open PR/MR, is there a `comment` line, a `status` line? Do only what is missing.
- `done`: the ticket came back, or its MR got review comments. `new_comment` and `changed` lines are what the tracker has
  since the last MR: start from them. Read the discussion of an open MR too (`glab mr view <id> --comments`,
  `gh pr view <url> --comments`).

Pick the base branch of this ticket first; everything below that says `<base>` means it:
- `base=<branch>` after the id in the request (`/ticket 123 base=feature/4567`), or a branch the handoff note
  (`ticket handoff <id>`, above) says the change goes to (`base feature/4567`, `na feature/4567`): that one.
- Else `ticket base <id>`, one branch a line:
  - `<branch> TAB earlier run`: the base of the earlier run on this ticket. Use it again, for a resumed run and for a new
    round, unless the line ends in `gone from origin` or `nothing beyond <default base>` (the feature was merged): then
    propose the branch it was merged into, usually the configured base.
  - `<branch> TAB <relation> #<other>`: branches of the tickets this one hangs on (its parent, related tickets, tickets
    its description names). A fix or a follow-up to a feature still on its own branch (named after the main ticket, with
    its own test environment) goes there, not to the default base. One line: propose it; several: ask which, or the
    configured base. It is the user's call: put it in the plan as a question with the configured base as the other
    option, never decide it silently. `nothing beyond <default base>` at the end: merged already
    (also squashed), or no commits yet; its PR/MR tells which. Do not propose a merged one.
- Else the target of the open PR/MR of the user's branch that step 3 continues, or the branch it is `on-top-of` (step 3).
- Else `base` from the configuration (below).

Look for work done on it before: `git log --oneline -E --grep='(^|[^0-9.])<id>([^0-9.]|$)' origin/<base>` (after `git
fetch origin`; read the hits, a number may be something else), `ticket branches <id>` (step 3) and the PR/MR of each
branch it lists: `gh pr list --head <branch> --state all --json url,state,baseRefName` or `glab mr list --source-branch
<branch> --all`. If there is some, the ticket is a follow-up: what the description asked for is likely done, and what is
left is in the newer comments. `ticket past` marks them (`new_comment`) when an earlier run of this skill opened the MR; without
such a run take the comments after the last commit on the ticket, and read the ones shortly before it too (the clocks may
differ, and a comment may have come while that work went on). Lead the plan with them, the newest first, and check the
rest of the ticket against the code only to say what is done.

When `ticket branches <id>` shows a branch of the user's that step 3 continues and it is `dirty`, `rebasing` or checked
out in their checkout, or a `(main checkout)` line with work that may belong to the ticket, ask now, before the plan, in
one question (step 3 says what). Read their branch once they have answered, so the plan says what is already done.

Read the ticket: title, description, comments, labels. Attachments are listed by name and URL; if one matters
(a screenshot, a spec), ask the user to paste it here, since downloading it needs the tracker's credentials. Then read CLAUDE.md and the code the ticket is about
until you know where the change goes and how the area is tested.

**A Figma link** (`figma.com/design/…`, `/file/…`) in the description, a comment or the handoff note is part of the ticket: read
it before the plan. A seat without editing rights gets about 20 reads a month, so read each element once, and in a later run take
what the logged `plan` says about it, unless a newer comment says the design changed.
1. Read the element with `get_node` of the `figma-components` MCP server (`depth` 1 first, then deeper; its tools may have to be
   loaded with ToolSearch): the component, the values set on it, the texts, the sizes. For a variant or a prop also
   `get_component_props`. When colors, spacing or the look matter, one `get_design_context` or `get_screenshot` of the
   official Figma server on the same element. Without `figma-components`, that server alone.
2. Find the component in the code: search for the node id in both forms (`1-23`, `1:23`), since Storybook docs often link to Figma;
   then for the name of the component Figma gives, then of its parts. Two candidates: ask which.
3. In the plan name the component and its file, what it does now and what the design wants, value by value, and put those values into
   the acceptance criteria: the reviewer checks against them and does not open Figma. Design tokens of the repository, not raw
   values; a value without a token is a question.
4. No such component yet: follow the `figma-build-component` skill; the files and its questions go into the plan.

Ask, never guess, when the link has no `node-id` or points to a whole page (they copy one with "Copy link to selection"), when the
design and the description disagree, when the ticket says "as in the design" without a link, and when Figma does not answer
(no access, 429: the limit is used up; do not try again, ask for a screenshot).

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
Then ask for a go-ahead on the plan and wait for it. Log it as `ticket event <id> plan text="<the plan, short>"`,
with what you read from Figma (the link, the date, the values), so that a later run does not have to read it again.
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

First look for work already done on the ticket: `ticket branches <id>` (it fetches origin) lists the branches of the
ticket, one a line: `<branch> TAB local,remote`, then what applies: `ahead=N`, `behind=N` (against origin), `tickets=<ids>`, `maybe`,
`no-commits`, `on-top-of=<branch>`, `stash=N`, `checkout=<path>` with `dirty`, `rebasing` or `missing`. A last line `(main
checkout) TAB on=<branch>` shows work left in the user's checkout outside these branches (`unpushed=N` commits, `dirty`; with `rebasing=<branch>` they finish or abort that rebase before anything else);
without any branch it is `(none) TAB checkout=<path>` with the same. A warning that origin cannot be reached means the
list may be old: say so.

A branch is **merged** when its PR/MR is merged, or, without a PR/MR, when it has `no-commits` and the `git log --grep` of the
intake finds its commits on the base. `no-commits` alone means *not started*: the work may be there, uncommitted. Never treat
such a branch as merged, and never leave out a `dirty` one without asking.

Before you continue any branch, bring it level with origin (in its worktree):
- `behind=N` only: `git merge --ff-only origin/<branch>`.
- `ahead` and `behind`: someone committed on both sides. `git merge origin/<branch>`, run the tests; on a conflict ask.
- In a branch checked out by the user, that is theirs to do: ask.

Which branch:
- A branch checked out in `.claude/worktrees/ticket-<id>`: an earlier run of this skill.
  - Not merged: work there; when it has an open PR/MR, step 6 pushes to it. If a branch of the user is listed too
    and has commits yours lacks (`git log <yours>..<theirs>`), ask before merging them. Its PR/MR was closed without a
    merge: ask whether to carry on (a new PR/MR from this branch) or to start again (a new round, below).
  - Merged: a new round. Keep the worktree and start a new branch in it (`git -C <worktree> switch --no-track -c <new
    branch> origin/<base>`; "Starting fresh" says how it is called), never go on with the merged one. Commits made after
    the merge or never pushed stay on the old branch: list them (`git log --oneline origin/<old branch>..<old branch>`, or
    against the MR's last commit) and `git cherry-pick` them onto the new one. If the worktree has
    uncommitted changes, show `git -C <worktree> status --short` and ask first.
- `checkout=<path>` with `missing`: that directory is gone. When `.claude/worktrees/ticket-<id>` is there all the same, the
  repository was moved: `git worktree repair <main checkout>/.claude/worktrees/ticket-<id>`, never a prune, which would
  cut it off with the work in it. Otherwise it was deleted: `git worktree prune`, then go on as if it were not
  checked out (`git worktree add .claude/worktrees/ticket-<id> <branch>`).
- A branch with `tickets=<ids>`: it carries other tickets too. Never take it for this ticket's own without asking: this
  ticket may be done there together with the others ("Several tickets on one branch"), or it is a fix named after both
  this ticket and its own (`bugfix/<this>-<other>`), which is the other's.
- `maybe`: the number is in the name, but may be something else (`fix/404-page-1235`). Look at its commits and ask whether
  the branch is for this ticket; also when a short id is not the first thing in the name (`feature/checkout-4`).
- One other branch, not merged: the user's. Continue on that branch itself, not on a second one: the PR/MR goes from
  it, and a test environment built from its name keeps working.
  - These asks come before the plan (intake, above), in one question: commit, finish the rebase, switch the checkout.
  - If it is `dirty`, stop: ask them to commit those changes (a WIP commit is fine) and to tell you when, since a
    worktree does not see them; never stash, reset or commit them yourself. `rebasing`: ask them to finish or abort it.
    `stash=N`: ask whether the stash belongs to the work. Log that ask as `ticket event <id> question text="..."`, so the
    dashboard shows it while you wait.
  - If it is checked out (`checkout=<path>`), git will not check it out a second time: ask them to leave it there
    (`git -C <path> switch <base>`, or `git -C <path> switch --detach` when that branch is checked out elsewhere; a
    separate worktree they no longer need: `git worktree remove <path>`) and to tell you when. When `<path>` is another
    ticket's `.claude/worktrees/ticket-<n>`, an agent works there: do not ask for that; see "Several tickets on one
    branch". If they would rather keep it, make your own branch from theirs instead: `git worktree add --no-track
    .claude/worktrees/ticket-<id> -b <branch> <their branch>`; if theirs has an open PR/MR, ask in the plan whether yours
    gets one of its own (then with their branch as its base) or they take your commits over.
  - Then `git worktree add .claude/worktrees/ticket-<id> <their branch>` (only `remote`:
    `git worktree add --track -b <their branch> .claude/worktrees/ticket-<id> origin/<their branch>`). Read
    `git log --oneline origin/<base>..<their branch>` and its diff before planning, say in the plan what is already
    done, and tell the user that the branch now lives in that worktree: git will not let them switch to it in their
    checkout, so a commit of theirs goes into the worktree, or on origin from another computer (you merge it, step 6).
    When it has an open PR/MR, step 6 pushes to it.
  - `on-top-of=<other branch>`: it was started from a feature that is not merged, and a PR/MR to the default base would
    carry that feature too. Say so in the plan and propose `<other branch>` as the base.
- A branch of the user's that is merged: start fresh from the base, not from it.
- Several of the user's: ask which one.
- A `(main checkout)` or `(none)` line with `dirty` or `unpushed=N`: work outside the ticket's branches. When the handoff
  note says they worked on it, or the checkout is on the base branch or `detached`, show `git -C <main checkout> status
  --short` and `git -C <main checkout> log --oneline -5` and ask whether it belongs to the ticket. If it does, ask the user
  to put it on a branch with the id (`git switch -c feature/<id>-<slug>`, then commit) and run `ticket branches <id>` again.
- `(none)` otherwise: start fresh.

Starting fresh:
- The branch name must be free, here and on origin (`git ls-remote --heads origin <branch>`): a merged or dropped round
  leaves its branch behind. When it is taken, add `-2`, `-3` and on; never reset or delete the old one.
- `git worktree add --no-track .claude/worktrees/ticket-<id> -b <branch> origin/<base>` (after `git fetch origin`; without
  an origin from the local `<base>`, and step 6 ends with telling the user the branch name),
  run in the ticket's repository, and work in that directory. `--no-track`: without it the branch tracks the base,
  and a plain `git push` would go to the base (a feature branch, too). A worktree tool of the session
  (EnterWorktree) only when the session runs in the ticket's repository and the base is its default branch: it
  makes the worktree in the session's own repository, from the default branch; rename the branch after it
  (`git branch -m <branch>`).
- Whatever the case above, if `git check-ignore -q .claude/worktrees/x` fails, append `.claude/worktrees/` to the file that
  `git rev-parse --git-path info/exclude` names (local, never committed), so the worktree does not show up as an
  untracked directory in the main checkout.

Make the worktree ready; it has only what git tracks:
- Install the dependencies the way the project documents (`npm ci`, `bundle install`, a virtualenv…).
- Hooks: `git rev-parse --git-path hooks` from the worktree must exist there. husky and the like generate that directory
  at install time (`.husky/_`), and without it git skips every hook in silence: run the project's install step first.
- Files git ignores that the tests need (`.env`, a local config): do not read or copy them yourself, ask the user to
  (`cp <main checkout>/.env <worktree>/`).

Log `ticket event <id> branch name=<branch> base=<base> path=<absolute worktree path>` (plus `from=<their branch>` when you
continue the user's work). Log it again whenever one of them changes: a renamed branch, another base, a new round.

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
  sha=<new> replaces=<old> message="…"`. Never amend a pushed commit; the user may have pasted the push line by now, so
  look first (`git ls-remote origin <branch>`). Then tell the user in a line or two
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
- A failure over something missing (a module, `.env`, a build output) is about the worktree's setup (step 3), not a test
  that failed before.
- Repeat until they pass. Tests that already failed on the base branch: check that with a run on the base in a worktree
  of its own, never in the user's checkout: `git worktree add --detach .claude/worktrees/base-<id> origin/<base>`, the same
  setup as yours, the tests, then `git worktree remove .claude/worktrees/base-<id>`. Log it as `ticket event <id> note text="pre-existing failure: ..."` and tell the user. A run whose only failures are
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
1. Log it: `ticket event <id> finding fid=F1 severity=high|medium|low file="path:line" summary="..."`. The numbers go on in
   the second round (after F3 comes F4), whatever the reviewer calls them.
2. Answer it: fix it (a commit, logged as above) or reject it with a concrete reason. Log the answer:
   `ticket event <id> finding_answer fid=F1 outcome=fixed|rejected reason="..."`.
   Every finding gets an answer; none is dropped silently.

Run the tests again after the fixes. If something high or medium was fixed, run a second review round (round=2)
limited to the new commits. At most two rounds; whatever is still open you tell the user (step 7).
Log rounds as `ticket event <id> review round=1 findings=<n>`.

## 6. PR / MR

`ticket event <id> stage name=mr`

Before you ask, see what moved while you worked:
- `ticket news <id>`: comments and changes in the ticket since you read it (once: it remembers them as read). Show them to
  the user; what belongs to this change you do now, the rest goes into the open points.
- `ticket overlap <id>` (it fetches origin). A `(base)` line first: `conflicts: <files>` means another change was merged
  into the base and yours no longer merges: `git merge origin/<base>` in the worktree, solve it, run the tests, commit (never
  a rebase of a pushed branch; ask when the right result is not obvious). `gone`: the base was merged and deleted; ask where
  the change goes now, bring the branch there the same way and log `branch` again. `nothing beyond <default base>` with a
  merged PR/MR of that base: the same, though the branch is still there. The other lines are open tickets, the
  files both change and their branch, `conflicts: <files>` when the two would not merge cleanly, `uncommitted` when one of
  them has changes that this cannot see yet.
- The branch itself: after `git fetch origin`, `git log --oneline <branch>..origin/<branch>` shows commits others added to
  it (an applied suggestion, the user's). Merge `origin/<branch>` in the worktree and run the tests before you push.
- The state of its PR/MR, when it has one: merged in the meantime means a new round (step 3), not a push to that branch.

Then one stop for the user: what changed, a line per file (what and why), `git diff --stat origin/<base>...`, the
tests and the review's outcome, the worktree path if they want to look at the diff themselves, and the exact comment
for the ticket (the PR/MR link, shown as `<link>` until it exists, and one or two sentences on what now works). Ask
once: push, open the draft PR/MR, post this comment and move the ticket to review? When the branch has an open PR/MR
already (an earlier round, or the user's branch), there is none to open: ask about pushing to it (its link) instead,
and the comment carries that link. On a yes do all of it, below and
in step 7, without asking again; on changes asked for, make them, commit and ask again. Log the question and the answer (`question`, `answer`).

Tell the user about the overlaps with other tickets (step 7): the merge order matters, and with conflicts the one merged
second needs them resolved.

Run the commit, the push and the `gh`/`glab` command each on its own, from the worktree as the working directory
(or naming it, in a shell that does not keep its `cd`: Hard rules), never chained after `cd … &&`: the sandbox lets a command out only when every part of
it is allowed, so a chain stays inside even where the user allowed `git push` and `glab`. The same goes for
`ticket` itself: run it alone, by its full path (with `-C <worktree>` where the shell does not keep its `cd`).

Push: `git push -u origin <branch>`, in exactly this form, never `git -C … push`: worktrees share their branches, so
naming the branch pushes the right one from any directory of the repository, also in a shell that does not keep its
`cd`. If that shell starts outside the repository, or a permission rule denies the push, do not try another form:
give the user one line, `! git -C <worktree> push -u origin <branch>`, log it (`ticket event <id> stage name=blocked
reason="paste: git -C <worktree> push -u origin <branch>"`) and end your turn; the yes above still
holds, so once the push is through (`git ls-remote origin <branch>` or their output shows your last commit) log
`stage name=mr` and do the rest without asking again.

A push that origin rejects: `non-fast-forward` / `fetch first` means someone pushed to the branch meanwhile: fetch, merge
`origin/<branch>` in the worktree, run the tests, push again (or give the line again). A failing pre-push hook: fix what
it reports. A protected branch: tell the user. Never force, never another branch name without asking.

If SSH refuses the key (`Permission denied (publickey)`), the key has a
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

Changes the user asks for after the PR/MR is open: first look whether it still is (`glab mr list --source-branch <branch>
--all`, `gh pr view <url> --json state`). Merged: that is a new round, on a new branch from the base (step 3) with a
PR/MR of its own. Open: log `ticket event <id> stage name=implement`, bring the branch level with origin (step 3), make them,
run the tests, commit, push as in step 6, log `stage name=done` again, and update the PR/MR description when it no longer fits (`gh pr edit --body-file <file>`, `glab mr update <id> --description …`). A
new comment on the ticket still needs a yes to its text; once it is posted, run `ticket status <id> review` again
unless the ticket is in review already or further on (`ticket statuses <id>` marks the current one).

## Several tickets on one branch

When the user wants a few tickets fixed together (the handoff note, the request, an answer to the plan), or a branch says
so (`tickets=201,202`): one worktree, one branch, one PR/MR, but every ticket keeps its own log, comment and status.
Propose it yourself only when their changes cannot be told apart; else a branch per ticket is easier to review.

- `ticket start` each of them that you have not started in this session, then `ticket past` and `ticket handoff` for each.
  The tab shows the one started last.
  A ticket that has its own branch or an agent at work already: ask first.
- One plan with the acceptance criteria per ticket, and one go-ahead that names all the tickets.
- The worktree is the main ticket's (`ticket-<main id>`); the branch name carries all the ids (`fix/201-202-cart`), so
  `/ticket 202` finds it later.
- Log what is true for all on all at once: `ticket event 201,202 plan …`, `… branch …`, `… stage name=implement`, `… test …`, `… mr
  url=…`. The `branch` event must be on each of them: that is how `ticket` knows they belong together, does not warn about
  one overlapping the other, and keeps the worktree while one is open. A commit, a question or a finding goes to the ticket
  it is about.
- A commit per ticket where the change allows it, each with its own `commit_ref`; one that serves several names them all.
- The reviewer gets every ticket's JSON and criteria. The PR/MR title and body name all the tickets with their links.
- In step 6 run `ticket news` for each ticket, and `ticket overlap` for one (they share the branch). Show the comment for each ticket (what now works for *that* one) and ask once for all. Then for each ticket:
  `ticket comment <id> <file>`, `ticket status <id> review`. If one fails, do the others and say which is left.

`/ticket 202` in another session, when 202 is on a branch in the worktree of 201 (`ticket list` shows the stage of 201):
- 201 is `done`: nobody works there. Go on in that worktree and push to its open MR; when that is merged, 202 gets a new
  branch and a worktree of its own from the base.
- Otherwise an agent may be at work: do not touch that worktree. Ask: leave it to that session, or a branch of its own. When
  they leave it, log the stage 202 had before your `ticket start` again (the last `stage` line of `ticket past 202`).

The user wants the fix directly on the feature branch (no branch of its own for the bug): that branch is then your branch, and
the base is the target of its open PR/MR, not the feature branch itself; the yes in step 6 names that branch. Git
checks a branch out only once, so a second ticket on it waits for the first, or gets a branch from it with the feature
branch as its base.

## Events

`ticket event <id> <type> key=value ...` appends one JSON line to the ticket's `events.jsonl`. Values are free text
(quote them in the shell). Types used above:

| type | keys |
|---|---|
| `stage` | `name` = intake, clarify, branch, implement, review, mr, done, blocked; `reason` for blocked |
| `question`, `answer`, `plan`, `note` | `text` |
| `handoff` | `text` (logged by `ticket handoff <id>`) |
| `branch` | `name`, `base`, `path` (absolute), `from` |
| `commit` | `sha`, `message`, `replaces` |
| `test` | `command`, `result` (pass / fail), `summary`, `known_fail` |
| `review` | `round`, `findings` |
| `finding` | `fid`, `severity`, `file`, `summary` |
| `finding_answer` | `fid`, `outcome` (fixed / rejected), `reason` |
| `mr` | `url` |
