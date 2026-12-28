#!/bin/sh
# Tracker adapter: GitHub Issues of the current repository, through the gh CLI (gh auth login).
#
#   github.sh get <id>             the issue as normalized JSON (the same shape for every adapter):
#                                  {"id","title","url","status","author","labels":[],"body","comments":[{"author","date","body"}]}
#   github.sh comment <id> <file>  posts the file as a comment
#   github.sh mine [--all]         open issues assigned to you, one JSON object a line: {"id","title","url","status","updated"};
#                                  --all: in every repository (one search), with "project": the repository's name
#   github.sh status <id> <status> GitHub has only open and closed, so the other statuses are labels:
#                                    closed / done   closes the issue
#                                    open / todo     reopens it and takes the status labels off
#                                    anything else   the label of that name (created when missing); the other status
#                                                    labels (TICKET_STATUS_LABELS, one a line) come off
#   github.sh assignees <id>       who the issue can be assigned to, one JSON object a line: {"id","name"} (logins)
#   github.sh assign <id> <who>    makes <who> (a login, "me" or "none") the only assignee
set -eu

command -v gh >/dev/null || { echo "github.sh: gh is missing (brew install gh, then gh auth login)" >&2; exit 1; }

case "${1:-}" in
  get)
    # -c: compact, one line; the ticket script reads the title and url from it
    gh issue view "$2" --json number,title,url,state,author,assignees,labels,body,comments --jq '{
      id: (.number | tostring), title, url, status: .state, author: .author.login,
      assignee: ([.assignees[].login] | join(", ")),
      labels: [.labels[].name], body,
      comments: [.comments[] | {author: .author.login, date: .createdAt, body}]
    } | tojson'
    ;;
  comment)
    gh issue comment "$2" --body-file "$3"
    ;;
  mine)
    if [ "${2:-}" = --all ]; then
      gh search issues --assignee @me --state open --limit 100 --json number,title,url,repository,labels,updatedAt --jq '.[] | {
        id: (.number | tostring), title, url, project: .repository.name,
        status: ([.labels[].name] | if length > 0 then join(", ") else "open" end), updated: .updatedAt
      } | tojson'
      exit 0
    fi
    gh issue list --assignee @me --state open --limit 100 --json number,title,url,labels,updatedAt --jq '.[] | {
      id: (.number | tostring), title, url,
      status: ([.labels[].name] | if length > 0 then join(", ") else "open" end), updated: .updatedAt
    } | tojson'
    ;;
  status)
    id="$2" target="$3"
    case "$target" in
      closed | done) gh issue close "$id" >/dev/null; exit 0 ;;
      open | todo) gh issue reopen "$id" >/dev/null 2>&1 || true; target="" ;;
    esac
    current="$(gh issue view "$id" --json labels --jq '.labels[].name')"
    remove="$(printf '%s\n' "${TICKET_STATUS_LABELS:-}" | awk '!seen[$0]++' | while IFS= read -r label; do
      [ -n "$label" ] && [ "$label" != "$target" ] && printf '%s\n' "$current" | grep -qxF -- "$label" && printf '%s,' "$label"
    done || true)"
    set -- issue edit "$id"
    [ -n "$remove" ] && set -- "$@" --remove-label "${remove%,}"
    if [ -n "$target" ]; then
      gh label create "$target" >/dev/null 2>&1 || true  # fails when it exists already, which is fine
      set -- "$@" --add-label "$target"
    fi
    [ $# -gt 3 ] || exit 0
    gh "$@" >/dev/null
    ;;
  assignees)
    # {owner}/{repo}: gh fills in the repository of the current directory
    gh api --paginate 'repos/{owner}/{repo}/assignees' --jq '.[] | {id: .login, name: .login} | tojson'
    ;;
  assign)
    id="$2" who="${3:-}"
    [ -n "$who" ] || { echo "github.sh: usage: assign <id> <login|me|none>" >&2; exit 1; }
    [ "$who" = me ] && who="$(gh api user --jq .login)"
    set -- issue edit "$id"
    for login in $(gh issue view "$id" --json assignees --jq '.assignees[].login'); do
      [ "$login" = "$who" ] || set -- "$@" --remove-assignee "$login"
    done
    [ "$who" = none ] || set -- "$@" --add-assignee "$who"
    [ $# -gt 3 ] || exit 0
    gh "$@" >/dev/null
    ;;
  *)
    echo "usage: github.sh get <id> | comment <id> <file> | mine [--all] | status <id> <status> | assignees <id> | assign <id> <who>" >&2
    exit 1
    ;;
esac
