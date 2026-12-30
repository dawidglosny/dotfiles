#!/usr/bin/env python3
"""The /ticket configuration of a repository, from the repository and from one global file.

  config.py           the effective configuration of the repository in the current directory, as JSON
  config.py --roots   the repositories the dashboard asks for your tickets: "<name><TAB><path>" lines

The global file is claude/ticket.local.json in the dotfiles (next to this skill, found through its real path;
git ignores it, since the dotfiles are public and it holds company addresses), or $TICKET_GLOBAL_CONFIG:

  {
    "defaults": {"base": "main"},
    "hosts":    {"gitlab.example.com": {"tracker": "redmine", "redmine_url": "https://redmine.example.com"}},
    "repos":    {"shop": {"statuses": {"test": "Do testu"}, "path": "~/work/shop"}},
    "projects_dirs": ["~/work"]
  }

For a repository the layers go, each over the one before: defaults, hosts[<host of origin>], repos[<name>] (the
folder of the main checkout, as `ticket` names it) and the repository's own .claude/ticket.json: the one of the
worktree it runs in when there is one, so it does not change when the main checkout switches branches. Objects (like
"statuses") are merged key by key. Without a tracker anywhere, a repository whose origin is on github.com gets
"github".

The dashboard's repositories: every repos[...].path, and the git repositories directly in projects_dirs (by
default those of Ctrl+a f in WezTerm: ~/own/Projects, ~/projects, ~/work).
"""

import json
import os
import re
import subprocess
import sys
from pathlib import Path

SKILL = Path(__file__).resolve().parent.parent  # the real path: claude/skills/ticket in the dotfiles
PROJECTS_DIRS = ["~/own/Projects", "~/projects", "~/work"]


def global_path():
    env = os.environ.get("TICKET_GLOBAL_CONFIG")
    return Path(env).expanduser() if env else SKILL.parent.parent / "ticket.local.json"


def load(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as error:
        print(f"ticket: {path} is not valid JSON, skipped: {error}", file=sys.stderr)
        return {}
    return data if isinstance(data, dict) else {}


def git(args, cwd):
    try:
        out = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    return out.stdout.strip() if out.returncode == 0 else None


def repo_root(cwd):
    """The main checkout (where .claude/ticket.json lives), the same from every worktree; of a submodule its folder, of
    a bare repository that repository itself."""
    common = git(["rev-parse", "--path-format=absolute", "--git-common-dir"], cwd)
    if not common:
        return None
    if common.replace("\\", "/").endswith("/.git"):
        return str(Path(common).parent)
    work = git(["config", "-f", str(Path(common) / "config"), "core.worktree"], cwd)
    return str((Path(common) / work).resolve()) if work else common


def repo_names(root):
    """The names a repository can have in "repos": its folder's (for proj/.bare that of proj), then the one `ticket` gave
    it when another repository has that one too (shop@work)."""
    path = Path(root)
    folder = path.parent.name if path.name == ".bare" else re.sub(r"\.git$", "", path.name)
    return [folder, os.environ.get("TICKET_REPO_NAME", "")]


def host_of(url):
    """github.com from git@github.com:me/x.git, https://user@github.com/me/x or ssh://git@host:22/x."""
    match = re.match(r"^(?:[a-z][a-z0-9+.-]*://)?(?:[^@/]+@)?([^:/]+)", url or "", re.I)
    return match.group(1).lower() if match else ""


def merge(base, over):
    out = dict(base)
    for key, value in over.items():
        out[key] = merge(out[key], value) if isinstance(value, dict) and isinstance(out.get(key), dict) else value
    return out


def effective(cwd):
    glob = load(global_path())
    config = dict(glob.get("defaults") or {})
    root = repo_root(cwd)
    if root:
        host = host_of(git(["remote", "get-url", "origin"], root))
        own = Path(git(["rev-parse", "--show-toplevel"], cwd) or root) / ".claude" / "ticket.json"
        for layer in ((glob.get("hosts") or {}).get(host), *((glob.get("repos") or {}).get(name) for name in dict.fromkeys(repo_names(root)) if name),
                      load(own if own.is_file() else Path(root) / ".claude" / "ticket.json")):
            if isinstance(layer, dict):
                config = merge(config, layer)
        if not config.get("tracker") and host == "github.com":
            config["tracker"] = "github"
    config.pop("path", None)
    return config


def roots():
    glob = load(global_path())
    out = {}
    for name, repo in (glob.get("repos") or {}).items():
        path = isinstance(repo, dict) and repo.get("path")
        if path and Path(path).expanduser().is_dir():
            out[name] = str(Path(path).expanduser())
    for folder in glob.get("projects_dirs") or PROJECTS_DIRS:
        folder = Path(folder).expanduser()
        if not folder.is_dir():
            continue
        for sub in sorted(folder.iterdir()):
            if (sub / ".git").is_dir():  # a main checkout, not a worktree
                name = sub.name if out.get(sub.name, str(sub)) == str(sub) else f"{sub.name}@{folder.name}"
                out.setdefault(name, str(sub))
    return out


def main():
    if sys.argv[1:] == ["--roots"]:
        for name, path in roots().items():
            print(f"{name}\t{path}")
    elif sys.argv[1:]:
        sys.exit("usage: config.py [--roots]")
    else:
        print(json.dumps(effective(os.getcwd()), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    if os.name == "nt":
        sys.stdout.reconfigure(encoding="utf-8")
    main()
