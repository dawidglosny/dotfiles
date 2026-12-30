#!/usr/bin/env python3
"""What changed in a ticket since it was last read or worked on, one JSON object a line, for bin/ticket.

  news.py <old ticket.json> <new ticket.json> <events.jsonl>

Prints {"type":"new_comment","author","date","text"} for every comment that is not in the old file, and
{"type":"changed","field","text"} for a new title, description or status, {"type":"new_attachment","name","url"}. Compared by content, not by date: the
tracker's clock may differ, and a comment can arrive while the agent works. The comments the agent posted itself
(logged with their text) and the status it set are left out.
"""

import json
import sys


def load(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def plain(text):
    return " ".join((text or "").split())


def posted(path):
    texts, status = set(), ""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                if isinstance(event, dict) and event.get("type") == "comment" and event.get("text"):
                    texts.add(plain(event["text"]))
                if isinstance(event, dict) and event.get("type") == "status":
                    status = event.get("name") or ""
    except OSError:
        pass
    return texts, status


def main():
    old, new = load(sys.argv[1]), load(sys.argv[2])
    own, status = posted(sys.argv[3])
    if not old or not new:
        return
    say = lambda **line: print(json.dumps(line, ensure_ascii=False))  # noqa: E731
    known = {(c.get("author"), c.get("date"), plain(c.get("body"))) for c in old.get("comments") or []}
    for c in new.get("comments") or []:
        if (c.get("author"), c.get("date"), plain(c.get("body"))) not in known and plain(c.get("body")) not in own:
            say(type="new_comment", author=c.get("author"), date=c.get("date"), text=c.get("body"))
    for field, name in (("title", "title"), ("body", "description"), ("status", "status")):
        if field == "status" and plain(new.get(field)).lower() == plain(status).lower():
            continue
        if plain(old.get(field)) != plain(new.get(field)):
            say(type="changed", field=name, text=new.get(field) or "")
    had = {a.get("url") for a in old.get("attachments") or []}
    for a in new.get("attachments") or []:
        if a.get("url") not in had:
            say(type="new_attachment", name=a.get("name"), url=a.get("url"))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit("usage: news.py <old ticket.json> <new ticket.json> <events.jsonl>")
    sys.stdout.reconfigure(encoding="utf-8")
    main()
