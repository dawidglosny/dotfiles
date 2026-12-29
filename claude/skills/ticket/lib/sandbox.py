#!/usr/bin/env python3
"""`ticket sandbox`: adds to Claude Code's settings what /ticket needs when Bash runs in the sandbox, after the user
says y in the terminal: write access to the ticket state, and the commands that must run outside the sandbox
(the ticket helper for the Redmine key in the Keychain, git commit for the repository's hooks (lint-staged reads
~/.npmrc), git push over SSH, gh/glab for TLS). Entries already there
are kept; the file is backed up first. Commands outside the sandbox still go through the permission rules.

sandbox.py [--settings <file>]   (default ~/.claude/settings.json)

`git push *` is left out when a permission rule denies git push (e.g. the company's settings): a deny wins anyway.

The answer is read from the terminal (/dev/tty), not from stdin: an agent cannot say yes for the user.
"""

import json
import os
import shutil
import sys
import time

WRITE = ["~/.local/state/claude-ticket", "~/.cache/wezterm-claude"]
SKILL = "~/.claude/skills/ticket"
COMMANDS = [f"{SKILL}/bin/ticket *", os.path.expanduser(SKILL) + "/bin/ticket *", "git commit *", "git push *", "glab *",
            "gh *"]
# Settings the company manages, beside the user's own: remote ones are cached next to settings.json
MANAGED = ["/Library/Application Support/ClaudeCode/managed-settings.json", "/etc/claude-code/managed-settings.json"]


def push_denied(path):
    for name in [path, os.path.join(os.path.dirname(path), "remote-settings.json"), *MANAGED]:
        try:
            with open(name, encoding="utf-8") as f:
                deny = json.load(f).get("permissions", {}).get("deny", [])
        except (OSError, ValueError, AttributeError):
            continue
        if any(rule.startswith("Bash(git push") for rule in deny):
            return name
    return None


def main():
    args = sys.argv[1:]
    path = os.path.expanduser(args[args.index("--settings") + 1] if "--settings" in args else "~/.claude/settings.json")
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
        settings = json.loads(text) if text.strip() else {}
    except FileNotFoundError:
        settings = {}
    except ValueError as error:
        sys.exit(f"ticket sandbox: {path} is not valid JSON ({error}); nothing changed")

    sandbox = settings.setdefault("sandbox", {})
    fs = sandbox.setdefault("filesystem", {})
    new_write = [p for p in WRITE if p not in fs.get("allowWrite", [])]
    denied = push_denied(path)
    if denied:
        print(f"ticket sandbox: {denied} denies git push, so the agent will give you the push command to run")
    new_cmds = [c for c in dict.fromkeys(COMMANDS) if c not in sandbox.get("excludedCommands", [])
                and not (denied and c == "git push *")]
    if not (new_write or new_cmds):
        print(f"ticket sandbox: {path} has all of it already")
        return

    print(f"ticket sandbox: to add to {path}")
    for p in new_write:
        print(f"  sandbox.filesystem.allowWrite    {p}")
    for c in new_cmds:
        print(f"  sandbox.excludedCommands         {c}")
    print("Those commands run outside the sandbox and still ask for permission as your rules say.")
    try:
        with open("/dev/tty", "w", encoding="utf-8") as out, open("/dev/tty", encoding="utf-8") as tty:
            out.write("Add them? y/N ")
            out.flush()
            answer = tty.readline().strip().lower()
    except OSError:
        sys.exit("ticket sandbox: no terminal to ask in; run it yourself in a terminal")
    if answer != "y":
        print("ticket sandbox: nothing changed")
        return

    fs["allowWrite"] = fs.get("allowWrite", []) + new_write
    sandbox["excludedCommands"] = sandbox.get("excludedCommands", []) + new_cmds
    for p in new_write:
        os.makedirs(os.path.expanduser(p), exist_ok=True)  # Linux needs the directory to exist
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        backup = f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
        shutil.copy2(path, backup)
        print(f"ticket sandbox: backup {backup}")
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(path + ".tmp", path)
    print(f"ticket sandbox: added; start a new Claude Code session (/sandbox there shows what applies)")


if __name__ == "__main__":
    main()
