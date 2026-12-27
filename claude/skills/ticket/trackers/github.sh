#!/bin/sh
# Tracker adapter: GitHub Issues of the current repository, through the gh CLI (gh auth login).
#
#   github.sh get <id>             the issue as normalized JSON (the same shape for every adapter):
#                                  {"id","title","url","status","author","labels":[],"body","comments":[{"author","date","body"}]}
#   github.sh comment <id> <file>  posts the file as a comment
set -eu

command -v gh >/dev/null || { echo "github.sh: gh is missing (brew install gh, then gh auth login)" >&2; exit 1; }

case "${1:-}" in
  get)
    # -c: compact, one line; the ticket script reads the title and url from it
    gh issue view "$2" --json number,title,url,state,author,labels,body,comments --jq '{
      id: (.number | tostring), title, url, status: .state, author: .author.login,
      labels: [.labels[].name], body,
      comments: [.comments[] | {author: .author.login, date: .createdAt, body}]
    } | tojson'
    ;;
  comment)
    gh issue comment "$2" --body-file "$3"
    ;;
  *)
    echo "usage: github.sh get <id> | comment <id> <file>" >&2
    exit 1
    ;;
esac
