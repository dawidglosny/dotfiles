# Cheat sheet

Two leaders:
- **`Ctrl+a`** is the WezTerm leader (panes, tabs, projects). Press and release it, then the second key.
- **`space`** is the Neovim leader. Press space and wait a second, and which-key shows every keymap.
  The same works after `g`, `z`, `[`, `]`, `Ctrl+w` and after `d` / `y` / `c` (it suggests motions, e.g. `iw`, `i"`).
- **`space ?`** opens this cheat sheet in Neovim on the right, at the Neovim section. `q` or `space ?` again closes it.

`Alt` is the **left** Option key on a Mac. The right one still types Polish characters.

---

## Code ↔ Claude: the daily flow

```
┌──────────── tab "code" ─────────────────┐
│  Neovim               │  Claude Code    │
│                       │                 │
│      Ctrl+h  ◄────────┼────────► Ctrl+l │
└─────────────────────────────────────────┘
```

| I want to… | Keys |
|---|---|
| open Claude next to the code | `Ctrl+a a` (the first time in a session, type `/ide` in it) |
| hide Claude and show it again | `Ctrl+a a` in Claude hides it (code full screen, the conversation keeps running), `Ctrl+a a` in the code shows it |
| **go from the code to Claude** | `Esc`, then `Ctrl+l` |
| **go back from Claude to the code** | `Ctrl+h` |
| zoom the current pane to full screen and back | `Ctrl+a z` |
| send selected code to Claude | `V` (select lines), then `space c s` |
| add the whole file to the conversation | `space c b` |
| accept / reject a change from Claude (diff in Neovim) | `space c a` / `space c d` |
| close the Claude pane | `/exit` in Claude or `Ctrl+a x` |

> **Why does `Ctrl+l` not work?** In insert mode (`-- INSERT --` at the bottom) Neovim takes
> `Ctrl+h` (signature help). Press `Esc` first, then `Ctrl+h/j/k/l`.

### In Claude Code itself

| Keys | What it does |
|---|---|
| `@file-name` | points to a file in the message |
| `Esc` | interrupts Claude mid-answer |
| `Esc` `Esc` | goes back to an earlier message |
| `Shift+Tab` | switches mode (normal / accept edits / plan) |
| `Shift+Enter` | new line without sending |
| `Ctrl+v` | pastes an image (screenshot) |
| `!command` | runs a command in the shell |
| `/ide`, `/clear`, `/help` | connects to Neovim, clears the conversation, shows help |
| `/ticket 123` | takes ticket 123 to a draft PR/MR: plan and questions, worktree, code and tests, review by a second agent; its tab shows `#123 review`, `⚠` = another ticket changes the same files ([claude/README.md](claude/README.md)) |
| `Ctrl+a t` or `~/.claude/skills/ticket/bin/ticket dash` | your tickets from the tracker and all `/ticket` sessions in the terminal: the flow of the agents' work across the stages, board, stage times, event log with replay, findings, diff (`--web`: in the browser). `Enter` one ticket: data, agent, allowed statuses, history (tracker ◆ + agent ●), `s` status, `c` comment, `A` assignee, `g` hand it to an agent (with a note; it continues your branch), `x` close a run (done; its worktree removed if merged or pushed) |
| `ticket mine` · `ticket status 123 test` · `ticket comment 123 file` · `ticket assign 123 me` · `ticket history 123` | your open tickets, set a status (`ticket statuses 123`: the allowed ones), post a comment, assign (an id from `ticket assignees 123`, me, none), what happened to it; any tracker |

---

## WezTerm (`Ctrl+a`, then…)

### Projects

| Key | What it does |
|---|---|
| `f` | **project list**: type the name, Enter. `●` marks an open project, the layout is in brackets |
| | an opened project has the tabs **code** (Neovim + Claude), **dev** (command typed in, Enter runs it) and **shell** |
| `s` | list of open projects (workspaces) |
| `Tab` | next open project |

### Panes

| Key | What it does |
|---|---|
| `Ctrl+h j k l` (no leader) | move to the pane left / down / up / right. With no pane in that direction the key goes to the program, so in the shell and in Claude on the right `Ctrl+l` (clear screen), `Ctrl+k` (kill to end of line) and `Ctrl+j` (newline) work |
| `h j k l` | move to the pane left / down / up / right (always WezTerm, also from inside Neovim) |
| `\` / `-` | vertical split (pane beside) / horizontal split (pane below) |
| `z` | zoom the pane |
| `r`, then `h j k l`, finally `Esc` | resize |
| `{` / `}` | rotate panes |
| `x` | close the pane |
| `a` | Claude Code in a pane on the right: opens it, moves to it, and hides it when you are in it (it keeps running). Its tab shows what it does: blue `○` working, orange `●` waiting for you, green `✓` finished (until you look); the counts for all Claudes are on the right of the bar, and a notification comes when it finishes or waits while you are elsewhere. At the bottom of Claude: model (effort), context `ctx`, 5-hour limit with the time to reset (`⇡` = using it faster than time passes), weekly limit from 50% |

### Tabs

| Key | What it does |
|---|---|
| `c` | new tab |
| `1`…`9` | the tab with that number |
| `n` / `p` | next / previous |
| `,` | rename |
| `&` | close |

### Text on the screen

| Key | What it does |
|---|---|
| `[` | copy mode: Vim motions, `v` select, `y` copy, `/` search, `Esc` exit |
| `]` | paste from the clipboard |
| `/` | search the terminal history |
| `q` | quick select: paths, hashes and numbers on the screen get letters, pressing a letter copies |
| `u` | pick a URL on the screen and open it in the browser |

### Other

| Key | What it does |
|---|---|
| `m` | **devtop**: which developer things are running and how much they use. Projects (npm run dev, tauri dev with ports, Neovim + LSP, Claude), editors, browsers, Docker. ⚠ = a process without a terminal (a forgotten server); `x` kills the selected one, `q` quits |
| `M` | full resource monitor (btop; Task Manager on Windows); `q` closes |
| `t` | **ticket.dash**: all `/ticket` sessions in a tab, by who has the next move; stage times, event log, findings, diff. `Tab` my tickets / board, `j`/`k` move, `s` status, `c` comment, `g` `/ticket` in a new tab, `x` close a run, `[` `]` replay, `d` diff, `o`/`p` ticket/PR in the browser, `w` web version, `q` quits |
| `:` | command palette |
| `R` | reload the config |
| `Cmd` + mouse drag (without `Ctrl+a`) | move the WezTerm window (Windows: `Alt`) |
| `Ctrl+a` | send `Ctrl+a` to the program |

---

## Neovim

### Files and search

| Keys | What it does | VS Code |
|---|---|---|
| `Ctrl+p` | files in git | `Cmd+P` |
| `space p f` | all files (without hidden and gitignored ones) | |
| `space p e` | `.env*` files (including hidden and gitignored ones) | |
| `space p g` | live text search | `Cmd+Shift+F` |
| `space p s` | search for a given word | |
| `space p w` | search for the word under the cursor in the whole project | |
| `space p r` | back to the last search (same text and position) | |
| `space p o` | recently opened files | Open Recent |
| `space p b` | open files (buffers) | |
| `space p d` | all errors and warnings, with a preview | |
| `space p k` | **search keymaps** by description, e.g. "harpoon", "git" | `Cmd+K Cmd+S` |
| `space v h` | search Neovim help | |
| `Ctrl+n` | file tree (show / hide) | Explorer |
| `space e` | focus the tree | |
| `-` / `space p v` | directory of the current file in oil (`nvim .` opens the same), details below | |
| `space b f` | open files (buffers) | |
| `space g t` | files changed in git | |

In the search window: `Ctrl+n` / `Ctrl+p` next / previous result, `Enter` open,
`Ctrl+v` / `Ctrl+x` open beside / below, `Ctrl+u` / `Ctrl+d` scroll the preview,
**`Ctrl+q` sends all results to the quickfix list** (then `]q` / `[q`), `Esc` normal mode, a second `Esc` closes.

### Harpoon: 4 files at hand

| Keys | What it does |
|---|---|
| `space a` / `space A` | pin the current file at the end / at the start |
| `Alt+1` … `Alt+4` | jump to a pinned file |
| `Ctrl+e` | list of pinned files (editable like text, `dd` removes) |

### oil: files edited as text

Opens with `nvim .`, `-` and `space p v`. You edit the text, and `:w` applies the changes on disk
(it shows the list of changes to confirm first; until then `u` undoes).

| I want to… | In oil |
|---|---|
| open a file / enter a directory | `Enter` |
| go up a directory | `-` |
| rename | edit the line, e.g. `ciw` new-name, then `:w` |
| delete | `dd`, then `:w` |
| new file / directory | `o` name (a trailing `/` makes a directory), then `:w` |
| move | `dd`, enter another directory, `p`, then `:w` |
| open beside | `Ctrl+s` |
| preview without opening / refresh | `gp` / `gr` |
| show / hide hidden files | `g.` |
| all keys | `g?` |

### Code (LSP)

| Keys | What it does | VS Code |
|---|---|---|
| `gd` | definition | F12 |
| `Ctrl+o` / `Ctrl+i` | back / forward through jumps | `Ctrl+-` |
| `K` | documentation under the cursor | hover |
| `space v r r` | references | Shift+F12 |
| `space v r n` | rename | F2 |
| `space v c a` | quick fix | `Cmd+.` |
| `space v d` | show the diagnostic under the cursor | |
| `space v w s` | search symbols in the whole project | `Cmd+T` |
| `]d` / `[d` | next / previous diagnostic, right away with a float showing the full message | F8 |
| `space x x` | list of all diagnostics (Trouble) | Problems |
| `space x q` | quickfix list in Trouble | |
| `space f` | format (it also formats on save) | |
| `Ctrl+h` (in insert mode) | signature help | |
| `Ctrl+Space`, `Ctrl+n/p`, `Ctrl+y` | completion: open, select, accept | |

### Editing

| Keys | What it does |
|---|---|
| `daf` / `dif` | delete a function / its body (`c` changes, `v` selects, `y` copies) |
| `dac` / `dic` | the same for a class |
| `daa` / `dia` | a function argument with / without the comma |
| `J` / `K` in visual mode | move the selected lines down / up |
| `space y` / `space Y` | copy to the system clipboard / copy the whole line to it |
| `space p` in visual mode | paste without losing what was in the register |
| `space d` | delete without overwriting the register |
| `space s` | replace the word under the cursor in the whole file |
| `space r i` in visual mode | inline the selected variable (refactoring) |
| `gsaiw"` | surround a word with quotes (`gsa` + text object + character, e.g. `gsaiw)`; in visual mode `gsa"`) |
| `gsd"` / `gsr"'` | delete surrounding quotes / replace `"` with `'` (also works with `)`, `]`, `}`, `t` for tags) |
| `space u` | undo history tree (undotree) |
| `Ctrl+c` | leave insert mode (like `Esc`) |

### Open files (tabs) and windows

Every opened file stays in the background and shows up in the bar at the top (`●` = unsaved changes).

| Keys | What it does | VS Code |
|---|---|---|
| `Ctrl+6` | previous file and back (`:b#` if `Ctrl+6` does not work) | `Ctrl+Tab` |
| `]b` / `[b` | next / previous file in the bar | |
| `space p b` | list of open files with search | |
| `space b d` | close the file (refuses with unsaved changes) | `Cmd+W` |
| `Ctrl+w v` / `:vsplit file` | split: a second file beside (`Ctrl+v` in telescope, `Ctrl+s` in oil) | Split Editor |
| `Ctrl+w q` | close the window (the file stays open in the background) | |

### Windows and the rest

| Keys | What it does |
|---|---|
| `Ctrl+h j k l` | between Neovim windows and WezTerm panes |
| `Alt+h j k l` | resize the window |
| `space g s` | git status (fugitive): `s` stages, `cc` commits |
| `]h` / `[h` | next / previous change in the file (markers next to the line numbers) |
| `space g p` / `space g r` | preview / reset the change under the cursor |
| `space g a` | stage the change under the cursor (again: unstage) |
| `space g b` | who changed this line and when (blame) |
| `space g B` | blame the whole file: a column with author and date next to every line; Enter shows the commit, `q` closes |
| `space g h` | file history: commits on the left (the one that created the file at the bottom), changed lines on the right; Enter opens that version beside in diff mode |
| `space g h` in visual mode | history of the selected lines only |
| `space g R` | reset all changes in the file to the last commit (only in the buffer: `u` restores, `:w` writes) |
| `space g q` | list of all changes in the repo, including unopened files; Enter jumps, `]q` / `[q` move on |
| `space g d` | **review all changes** (diffview): files on the left, side-by-side diff; `Tab` / `Shift+Tab` next / previous file, `s` stages, `q` closes |
| `space g H` | history of the whole repo in diffview (`Enter` on a commit shows its changes) |
| `]x` / `[x` | next / previous conflict after a merge or rebase (the upper and lower versions are highlighted) |
| `space m o` / `space m t` | conflict: keep ours (upper) / take theirs (lower). During a rebase "ours" is `main`, "theirs" are your commits |
| `space m b` / `space m 0` | conflict: keep both / delete both |
| `space m l` | all conflicts in the repo in a list (quickfix); after resolving, `:w` and `git add` |
| `]q` / `[q` or `space q n` / `space q p` | next / previous quickfix item |
| `space k` / `space j` | next / previous location list item |
| `space t c` | hide / show values in `.env` (visible by default; hide them before sharing the screen) |
| `space x` | make the current file executable (`chmod +x`) |
| `space v p p` | open the config's plugin directory |
| `space space` | reload (`:source`) the current file |
| `nvim` (without a file) | start screen: type a few letters or a Harpoon digit, Enter opens; Tickets: the repository's open `/ticket` tickets (Enter: files of its worktree) |
| `:Fidget history` | earlier notifications (the popups in the top right corner disappear after a few seconds) |
| `:Hardtime toggle` | turn hints for shorter motions off / on (e.g. "Use D instead of d$") |
| `:Doctor` | check the whole config |
| `:Sticker` | change the sticker in the bottom right corner of WezTerm (random by default, separate in every window); `:Sticker cat` pins one in all windows (Tab completes), `:Sticker random` picks another in this window, `:Sticker none` turns it off. `:Sticker wallpaper` shows it big, slightly right of the center, `:Sticker corner` moves it back |
| `:FormatToggle` | turn format on save off / on |
| `:Mason`, `:Lazy` | LSP servers, plugins |
