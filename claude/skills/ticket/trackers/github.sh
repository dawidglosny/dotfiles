#!/bin/sh
# Tracker adapter: GitHub Issues of the current repository, through the gh CLI (gh auth login).
#
#   github.sh get <id>             the issue as normalized JSON (the same shape for every adapter):
#                                  {"id","title","url","status","author","labels":[],"body","comments":[{"author","date","body"}]}
#                                  plus "related":[{"id","relation":"mentioned"}]: the issues its description names (#12)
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
#   github.sh history <id>         what happened to the issue (its timeline), oldest first, one JSON object a line:
#                                  {"date","author","kind":"comment"|"change","text"}
#   github.sh statuses <id>        the statuses to pick from: open, the status labels (TICKET_STATUS_LABELS) and closed,
#                                  one JSON object a line: {"id","name","current"}
set -eu

command -v gh >/dev/null || { echo "github.sh: gh is missing (brew install gh, then gh auth login)" >&2; exit 1; }

case "${1:-}" in
  get)
    # -c: compact, one line; the ticket script reads the title and url from it
    gh issue view "$2" --json number,title,url,state,author,assignees,labels,body,comments --jq '{
      id: (.number | tostring), title, url, status: .state, author: .author.login,
      assignee: ([.assignees[].login] | join(", ")),
      labels: [.labels[].name], body,
      related: ([.number as $me | (.body // "") | scan("(?:^|[^\\w/])#([0-9]+)") | .[0]
        | select(. != ($me | tostring))] | unique | map({id: ., relation: "mentioned"})),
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
  history)
    gh issue view "$2" --json createdAt,author --jq '{date: .createdAt, author: .author.login, kind: "change", text: "opened"} | tojson'
    # {owner}/{repo}: gh fills in the repository of the current directory
    gh api --paginate "repos/{owner}/{repo}/issues/$2/timeline?per_page=100" --jq '.[]
      | (.actor.login // .user.login // "") as $who | (.created_at // .submitted_at) as $at
      | if .event == "commented" then {date: $at, author: $who, kind: "comment", text: .body}
        elif .event == "labeled" then {date: $at, author: $who, kind: "change", text: "label + \(.label.name)"}
        elif .event == "unlabeled" then {date: $at, author: $who, kind: "change", text: "label - \(.label.name)"}
        elif .event == "assigned" then {date: $at, author: $who, kind: "change", text: "assignee + \(.assignee.login)"}
        elif .event == "unassigned" then {date: $at, author: $who, kind: "change", text: "assignee - \(.assignee.login)"}
        elif .event == "closed" or .event == "reopened" then {date: $at, author: $who, kind: "change", text: .event}
        elif .event == "renamed" then {date: $at, author: $who, kind: "change", text: "title: \(.rename.from) → \(.rename.to)"}
        elif .event == "cross-referenced" then {date: $at, author: $who, kind: "change",
          text: "mentioned in \(.source.issue.html_url // "another issue")"}
        else empty end | tojson'
    ;;
  statuses)
    # The current one: closed, else the status label the issue has, else open
    gh issue view "$2" --json state,labels --jq '{state, labels: [.labels[].name]} | tojson' \
      | jq -c --arg names "${TICKET_STATUS_LABELS:-}" '
          def uniq: reduce .[] as $n ([]; if index([$n]) then . else . + [$n] end);
          ([$names | split("\n")[] | select(. != "" and . != "open" and . != "closed")] | uniq) as $labels
          | ([$labels[] as $l | select(.labels | index([$l])) | $l] | first) as $label
          | (if .state == "CLOSED" then "closed" elif $label then $label else "open" end) as $cur
          | (["open"] + $labels + ["closed"])[] | {id: ., name: ., current: (. == $cur)}'
    ;;
  *)
    echo "usage: github.sh get <id> | comment <id> <file> | mine [--all] | status <id> <status> | assignees <id> | assign <id> <who> | history <id> | statuses <id>" >&2
    exit 1
    ;;
esac
