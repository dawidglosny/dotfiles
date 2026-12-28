# WezTerm

WezTerm instead of tmux, one config for macOS and Windows: a project list like ThePrimeagen's tmux-sessionizer,
ready-made window layouts for projects, seamless navigation with Neovim and Claude Code in a pane next to the code.

Setup is in the [main README](../README.md), keymaps are in the [cheat sheet](../CHEATSHEET.md).

## Files

| File | Responsible for |
|---|---|
| `wezterm.lua` | entry point: global options and wiring the modules together |
| `platform.lua` | **all macOS / Windows differences**: shell, font size, Alt key, running commands with the full PATH |
| `appearance.lua` | the custom theme: zenbones dark stark with silver text (same as in Neovim), tab bar at the bottom like tmux, project name and leader indicator, sticker in the bottom right corner |
| `stickers/` | sticker images (local only, not in the repo) and `cut.py`, which turns artwork on a solid background into a sticker, see [Sticker](#sticker) |
| `keys.lua` | `Ctrl+a` leader, keymaps, navigation with Neovim, devtop on `Ctrl+a m`, btop on `Ctrl+a M`, the /ticket dashboard on `Ctrl+a t` |
| `devtop.py` | a monitor for developer things only, grouped: project processes (by the `PROJECT_ROOTS` directories) with ports, editors, browsers, Docker, other ports. macOS and Windows, plain Python (on Windows plus windows-curses) |
| `attention.lua` | a `/ticket` session shows its ticket and stage on the tab (`#12 review`), `⚠` and a notification when two open tickets change the same files; Claude's state in the tab bar: the tab turns blue `○` while Claude works, orange `●` when it waits for you, green `✓` when it finished and you have not looked yet; counts on the right side of the bar; a notification when it finishes or waits while you look elsewhere |
| `claude-notify.sh`, `claude-notify.ps1` | Claude Code hook that writes the state (working / waiting / done) to `~/.cache/wezterm-claude/<pane id>`; `install.sh` / `install.ps1` add it to `~/.claude/settings.json` for SessionStart/End, UserPromptSubmit, PostToolUse, PermissionRequest, AskUserQuestion, Notification and Stop |
| `projects.lua` | project list (`Ctrl+a f`), picking and building layouts |
| `layouts.lua` | layout templates: `tauri`, `rust`, `node`, `default` |
| `projects/*.lua` | optional overrides for single projects (the directory does not exist by default) |

## Projects

`Ctrl+a f` lists every subdirectory of `PROJECT_ROOTS` in `projects.lua`
(`~/own/Projects`, `~/projects`, `~/work`; directories missing on a given machine are skipped).

A project opens as its own **workspace** in its directory. `●` in the list marks a project that is already open:
picking it switches to it instead of opening it again. A workspace is the equivalent of a tmux session.
Closed projects show the layout they will open with in brackets, e.g. `○ my-app  [tauri]`.

### Project layouts

The layout is picked automatically from the files in the project. The first match in `layouts.lua` wins:

| Layout | When | Tabs |
|---|---|---|
| `tauri` | `src-tauri/` or `tauri.conf.json` exists | **code** (Neovim + Claude next to it), **dev** (`npm run tauri dev`), **shell** |
| `rust` | `Cargo.toml` exists | code, dev (`cargo run`), shell |
| `node` | `package.json` exists | code, dev (first existing script: `dev`, `dev:*`, `dev-*`, `serve`, `start`), shell |
| `default` | anything else | code, shell |

- In the **dev** tab the command is **typed in but not run**. Enter starts it, so opening a project just to read
  something does not kick off a build.
- `npm` becomes `pnpm`, `yarn` or `bun` if the project has their lockfile.
- The dev tab script comes from the project's `package.json`. Development scripts (`dev:dc`, `dev-server`) take
  precedence over `start`, because `start` is often the production version. With several `dev:*` scripts the
  alphabetically first one is used; with no matching script the dev tab is an empty shell. To use a different
  script permanently, override it in `projects/<name>.lua` (below).
- If the project has `.nvmrc`, the Neovim, dev and shell panes run `nvm use` first (not on Windows,
  because nvm-windows does not read `.nvmrc`). This way Vite, LSP and prettierd run on the right Node version.

A new project type (e.g. Python, Go) is a new entry in `layouts.lua`: a name, a `detect` condition and tabs.
The comment at the top of the file describes all pane options.

### Overriding a single project

A `projects/<project-name>.lua` file takes precedence over detection. It can pick another template,
custom tabs or a directory outside `PROJECT_ROOTS`:

```lua
return {
  cwd = '~/somewhere/else/api', -- optional if the directory is in PROJECT_ROOTS
  layout = 'rust',              -- a different template than the detected one
  -- or completely custom tabs:
  -- tabs = {
  --   { title = 'code', panes = { { cmd = 'nvim .' }, { cmd = 'claude', split = 'Right', size = 0.4 } } },
  --   { title = 'db', panes = { { cmd = 'docker compose up', run = false } } },
  -- },
}
```

Commands are typed into the shell, not run instead of it. When a command ends
(or after `Ctrl+c`) the pane stays open with a shell in the project directory.

## Navigation with Neovim

`Ctrl+h j k l` works like [vim-tmux-navigator](https://github.com/christoomey/vim-tmux-navigator):

1. If the pane runs **Neovim** or **fzf**, the key goes to the program. Neovim moves between
   its windows and switches the WezTerm pane itself at the edge (the smart-splits plugin, see the
   [Neovim README](../nvim/README.md#integrations)).
2. If there is **another pane** in that direction, WezTerm moves to it.
3. If there is **no** pane in that direction, the key goes to the program.

Point 3 is the difference from vim-tmux-navigator: in the shell or in Claude on the right,
`Ctrl+l` (clear screen), `Ctrl+k` (kill to end of line) and `Ctrl+j` (newline) keep working,
and only `Ctrl+h` moves to the code.

## Claude Code in a pane

`Ctrl+a a` opens Claude Code on the right, in the directory of the current pane, and works as a toggle:

| Where you are | `Ctrl+a a` |
|---|---|
| in the code, no Claude | opens it on the right |
| in the code, Claude is there | moves to it (and shows it first if it was hidden) |
| in Claude | hides it: goes back to the pane you came from and zooms it to the whole tab (like `Ctrl+a z`) |

A hidden Claude keeps running with the whole conversation. The key never opens a second Claude in the same tab.
Claude is recognised by its process (the native installer runs `.../claude/versions/<version>`), and focus
is changed with the `ActivatePaneByIndex` window action, because `pane:activate()` does not redraw the window.
The command goes through `platform.shell_command`, i.e. through a login shell (`zsh -lc` / `pwsh -Command`).
This way Claude works even in WezTerm started from the Dock, which only has the system PATH. Such a shell reads
`~/.zprofile` and `~/.zshenv`, but **not** `~/.zshrc`. Paths needed by layout commands therefore have to
be in those two files.

## Sticker

In the bottom right corner, above the Neovim statusline, there is a dimmed sticker like in Doki Theme. It is a
WezTerm background layer, and Neovim has a transparent background, so it also shows under the code.

**The images are not in the repo** (`stickers/*.png` is in `.gitignore`), because they are usually third-party
artwork and the repo is public. On a new machine, put your own PNGs in `wezterm/stickers/`; without them WezTerm
shows only the background.

By default **every window draws its own sticker** from `stickers/*.png`, different from the other open windows
when possible (with two stickers and three windows one repeats). A window keeps it until it closes; a config
reload does not change it. It works by overriding the window config (`window:set_config_overrides`),
which is set on the first status update of a new window.

**Changing the sticker** in Neovim: `:Sticker` (or `:sticker`) shows a list: random, "no sticker" and the
`stickers/*.png` files. `:Sticker cat` pins a specific one in all windows (Tab completes names),
`:Sticker random` goes back to per-window random and immediately picks a different one in the window you call it from,
`:Sticker none` turns it off. `:Sticker wallpaper` shows the sticker big, slightly right of the center, sized to the window,
`:Sticker corner` moves it back; the place applies to every sticker, also a random one. Neovim sends the
name to WezTerm as the user variable `sticker` (OSC 1337, like `IS_NVIM` from smart-splits), and WezTerm
saves the choice to `stickers/.current` (outside git) and reloads its config. The change applies to every
window right away and survives a restart.

The options are in the `STICKER` table in `appearance.lua`:

| Field | Meaning |
|---|---|
| `default` | used until `:Sticker` picks something: `'random'` or a file name, e.g. `'cat.png'` |
| `height` | height in pixels; the width follows the image proportions |
| `opacity` | 0.2 subtle, 1.0 full colors |
| `wallpaper_size` | part of the window the wallpaper takes, 1.0 = as big as fits |
| `wallpaper_shift` | how far right of the center, as a part of the window width (0 = centered) |
| `wallpaper_opacity` | opacity after `:Sticker wallpaper` |
| `bottom_offset` | rows above the bottom of the window (3 = above the Neovim statusline) |
| `right_offset` | columns from the right edge of the window (3 = within the statusline) |

`STICKER = nil` turns stickers off completely (`:Sticker` then changes nothing). After a change: `Ctrl+a R`.

A new sticker must be a PNG with a transparent background. Such files can be dropped into `stickers/`
and appear in the `:Sticker` list right away. A bigger, sharper version for `:Sticker wallpaper` can go to
`stickers/wallpaper/` under the same name (also outside git).
Artwork on a solid background (e.g. a character on a gray background) is turned into a sticker by a script:

```sh
python3 wezterm/stickers/cut.py image.png wezterm/stickers/new.png    # Windows: py -3 instead of python3
```

The script detects the background color, removes it from the edges (background-colored areas inside the character
stay), smooths the edges, crops the image to the character and shrinks it to 450 px on the longer side. It needs
no libraries, but only reads 8-bit RGB/RGBA PNG (convert a JPG first, e.g.
`sips -s format png image.jpg --out image.png`) and does not work for photos.

## Changed defaults

| What | Default | Here |
|---|---|---|
| `Ctrl+a` in the shell | beginning of line | leader. Reaches the program as `Ctrl+a Ctrl+a` |
| `Ctrl+h j k l` in the shell | Backspace, newline, kill to end of line, clear screen | move to a pane if there is one in that direction |
| left Option on a Mac | types special characters | works as `Alt` (Neovim keymaps). Polish characters are typed with the right one |
| `Cmd` + mouse drag | nothing | moves the window from anywhere, not only by the title bar (Windows: `Alt`) |
| new window size | 80 x 24 cells | 150 x 42 (`initial_cols` / `initial_rows` in `appearance.lua`) |

## Limitations

- Workspaces do not survive quitting WezTerm, unlike tmux sessions.
- Pasting images into Claude Code (`Ctrl+v`) has not been tested in practice yet.
