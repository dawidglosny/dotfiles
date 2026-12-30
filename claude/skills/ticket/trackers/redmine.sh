#!/bin/sh
# Tracker adapter: Redmine and Easy Redmine (Easy8), through the REST API (curl + jq). Easy Redmine has the same
# /issues/<id>.json API; its own docs are at <your instance>/easy_swagger.
#
#   redmine.sh get <id>             the issue as normalized JSON (the same shape for every adapter):
#                                   {"id","title","url","status","author","labels":[],"body","comments":[{"author","date","body"}]}
#                                     plus "assignee" (a name, "" for nobody) and "attachments":[{"name","url"}]
#                                     (downloading one needs the API key too), and "related":[{"id","relation"}]: the
#                                     parent ("parent") and the related issues (Redmine's relation type: relates,
#                                     blocks, precedes, copied_to…), for `ticket base`
#   redmine.sh comment <id> <file>  adds the file as a note (comment) to the issue
#   redmine.sh mine [--all]         open issues assigned to you (in every project, so --all changes nothing), one JSON
#                                   object a line: {"id","title","url","status","updated","project"}
#   redmine.sh status <id> <status> sets the status, by its name (any case, e.g. "Do testu") or its number. Redmine
#                                   skips a change the workflow does not allow without an error, so it is read back
#   redmine.sh assignees <id>       who the issue can be assigned to (the members of its project, users and groups),
#                                   one JSON object a line: {"id","name"}
#   redmine.sh assign <id> <who>    assigns the issue: a user id from assignees, "me", or "none" (nobody); read back
#   redmine.sh history <id>         what happened to the issue, oldest first, one JSON object a line:
#                                   {"date","author","kind":"comment"|"change","text"}; a change names the field and its
#                                   old and new value (status and assignee by name), private notes are left out
#   redmine.sh statuses <id>        the statuses the issue can move to for you, one JSON object a line: {"id","name",
#                                   "current"}; Redmine 5+ knows the workflow (allowed_statuses), older ones list them all
#
# Configuration:
#   REDMINE_URL       the address, e.g. https://redmine.example.com (or "redmine_url" in .claude/ticket.json;
#                     the ticket script passes that file as TICKET_CONFIG, so it is found from a worktree too)
#   REDMINE_API_KEY   your API key: My account -> API access key (Show). The REST API must be enabled by an admin
#                     (Administration -> Settings -> API). On macOS the key can live in the Keychain instead:
#                       security add-generic-password -a "$USER" -s claude-ticket-redmine -w
#                     (it asks for the key, so it does not end up in the shell history). Without that entry the
#                     key of erl is used (Keychain: service pl.erl.tracker, account redmine-api-key)
#   REDMINE_CURL_OPTS extra curl options, e.g. "--cacert /path/to/company-ca.pem" for a company certificate
set -eu

die() { printf 'redmine.sh: %s\n' "$*" >&2; exit 1; }
command -v curl >/dev/null || die "curl is missing"
command -v jq >/dev/null || die "jq is missing (macOS: brew install jq, Windows: winget install jqlang.jq)"

url="${REDMINE_URL:-}"
config="${TICKET_CONFIG:-.claude/ticket.json}"
if [ -z "$url" ] && [ -f "$config" ]; then
  url="$(jq -r '.redmine_url // empty' "$config")"
fi
[ -n "$url" ] || die "set REDMINE_URL (e.g. export REDMINE_URL=https://redmine.example.com) or redmine_url in .claude/ticket.json"
url="${url%/}"

key="${REDMINE_API_KEY:-}"
if [ -z "$key" ] && command -v security >/dev/null; then
  key="$(security find-generic-password -s claude-ticket-redmine -w 2>/dev/null || true)"
  # the key erl (Easy Redmine time logging) keeps, so it is not stored twice
  [ -n "$key" ] || key="$(security find-generic-password -s pl.erl.tracker -a redmine-api-key -w 2>/dev/null || true)"
fi
[ -n "$key" ] || die "no API key: set REDMINE_API_KEY, or on macOS: security add-generic-password -a \"\$USER\" -s claude-ticket-redmine -w"

[ "${1:-}" = mine ] || case "${2:-}" in '' | *[!0-9]*) die "the issue id must be a number, got: ${2:-}" ;; esac

# The key goes in a header (never in the URL, where it would land in logs); -f fails on HTTP errors
api() {
  # shellcheck disable=SC2086 # REDMINE_CURL_OPTS is meant to split into options
  curl -sS -f ${REDMINE_CURL_OPTS:-} -H "X-Redmine-API-Key: $key" -H 'Content-Type: application/json' "$@"
}

# All the items of a list, one JSON object a line: pages <address with a ?> <key>. Redmine gives 100 at most at a time
pages() {
  offset=0
  while :; do
    page="$(api --retry 3 --retry-delay 5 "$1&limit=100&offset=$offset")" || return 1
    printf '%s' "$page" | jq -c --arg key "$2" '.[$key][]' || return 1
    offset="$(printf '%s' "$page" | jq --arg key "$2" --argjson from "$offset" \
      '(.[$key] | length) as $n | if $n > 0 and $from + $n < (.total_count // 0) then $from + $n else 0 end')"
    [ "$offset" != 0 ] || break
  done
}

case "${1:-}" in
  get)
    # --retry: Easy Redmine limits the API (150 reads a minute) and answers 429 above that
    response="$(api --retry 3 --retry-delay 5 "$url/issues/$2.json?include=journals,attachments,relations")" \
      || die "could not read issue $2 from $url (wrong id, no access, or the REST API is off)"
    # Journals without notes are field changes (status, assignee…); private notes are left out of the ticket
    printf '%s' "$response" | jq -c --arg url "$url/issues/$2" '.issue | {
      id: (.id | tostring), title: .subject, url: $url, status: (.status.name // ""),
      author: (.author.name // ""), assignee: (.assigned_to.name // ""), labels: ([.tracker.name, .priority.name, .category.name] | map(select(. != null))),
      body: (.description // ""),
      comments: [(.journals // [])[] | select((.notes // "") != "" and (.private_notes // false) == false)
        | {author: (.user.name // ""), date: .created_on, body: .notes}],
      attachments: [(.attachments // [])[] | {name: .filename, url: .content_url}],
      related: ([.parent // empty | {id: (.id | tostring), relation: "parent"}]
        + [.id as $me | (.relations // [])[]
           | {id: ((if .issue_id == $me then .issue_to_id else .issue_id end) | tostring), relation: .relation_type}])
    }'
    ;;
  comment)
    [ -f "${3:-}" ] || die "no such file: ${3:-}"
    jq -n --rawfile notes "$3" '{issue: {notes: $notes}}' \
      | api -X PUT --data-binary @- "$url/issues/$2.json" >/dev/null \
      || die "could not add the note to issue $2"
    ;;
  mine)
    response="$(pages "$url/issues.json?assigned_to_id=me&status_id=open&sort=updated_on:desc" issues)" \
      || die "could not list your issues from $url"
    printf '%s' "$response" | jq -c --arg url "$url" '{
      id: (.id | tostring), title: .subject, url: "\($url)/issues/\(.id)", status: (.status.name // ""), updated: .updated_on,
      project: (.project.name // "")
    }'
    ;;
  status)
    [ -n "${3:-}" ] || die "usage: redmine.sh status <id> <status>"
    statuses="$(api "$url/issue_statuses.json")" || die "could not read the statuses from $url"
    sid="$(printf '%s' "$statuses" | jq -r --arg s "$3" '
      def low: ascii_downcase | reduce (["Ą","ą"],["Ć","ć"],["Ę","ę"],["Ł","ł"],["Ń","ń"],["Ó","ó"],["Ś","ś"],["Ź","ź"],["Ż","ż"]) as $l (.; split($l[0]) | join($l[1]));
      .issue_statuses[] | select((.id | tostring) == $s or (.name | low) == ($s | low)) | .id' | head -n 1)"
    [ -n "$sid" ] || die "no status \"$3\" in Redmine; there are: $(printf '%s' "$statuses" | jq -r '[.issue_statuses[].name] | join(", ")')"
    jq -n --argjson sid "$sid" '{issue: {status_id: $sid}}' \
      | api -X PUT --data-binary @- "$url/issues/$2.json" >/dev/null \
      || die "Redmine refused to change the status of issue $2"
    now="$(api "$url/issues/$2.json" | jq -r '.issue.status.id')" || die "could not read issue $2 back"
    [ "$now" = "$sid" ] || die "Redmine kept the old status of issue $2: the workflow does not allow \"$3\" from it for you"
    ;;
  assignees)
    pid="$(api "$url/issues/$2.json" | jq -r '.issue.project.id')" || die "could not read issue $2"
    members="$(pages "$url/projects/$pid/memberships.json?" memberships)" \
      || die "could not read the members of the project of issue $2 (no permission to see them?)"
    printf '%s' "$members" | jq -sc '[.[] | (.user // .group) | select(. != null) | {id: (.id | tostring), name}]
          | unique_by(.id) | sort_by(.name | ascii_downcase) | .[]'
    ;;
  assign)
    [ -n "${3:-}" ] || die "usage: redmine.sh assign <id> <user id|me|none>"
    case "$3" in
      me) who="$(api "$url/users/current.json" | jq -r '.user.id')" || die "could not read who you are" ;;
      none) who="" ;;
      *[!0-9]*) die "assign takes a user id (redmine.sh assignees $2), me or none; got: $3" ;;
      *) who="$3" ;;
    esac
    jq -n --arg who "$who" '{issue: {assigned_to_id: $who}}' \
      | api -X PUT --data-binary @- "$url/issues/$2.json" >/dev/null \
      || die "Redmine refused to assign issue $2 (is that person a member of its project?)"
    now="$(api "$url/issues/$2.json" | jq -r '.issue.assigned_to.id // "" | tostring')" || die "could not read issue $2 back"
    [ "$now" = "$who" ] || die "Redmine kept the old assignee of issue $2"
    ;;
  history)
    issue="$(api --retry 3 --retry-delay 5 "$url/issues/$2.json?include=journals,attachments")" || die "could not fetch issue $2"
    # Names for the ids in the changes: statuses, and the people of the project (best effort: without the right
    # to see them, an id stays an id)
    statuses="$(api "$url/issue_statuses.json" 2>/dev/null | jq -c '[.issue_statuses[] | {key: (.id | tostring), value: .name}] | from_entries' 2>/dev/null || echo '{}')"
    pid="$(printf '%s' "$issue" | jq -r '.issue.project.id')"
    people="$(pages "$url/projects/$pid/memberships.json?" memberships 2>/dev/null \
      | jq -sc '[.[] | (.user // .group) | select(. != null) | {key: (.id | tostring), value: .name}] | from_entries' 2>/dev/null || echo '{}')"
    [ -n "$statuses" ] || statuses='{}'
    [ -n "$people" ] || people='{}'
    printf '%s' "$issue" | jq -c --argjson st "$statuses" --argjson pp "$people" '
      def name(map; v): if v == null or v == "" then "-" else (map[v | tostring] // ("#" + (v | tostring))) end;
      def field(d):
        if d.property == "attr" then
          if d.name == "status_id" then "status: \(name($st; d.old_value)) → \(name($st; d.new_value))"
          elif d.name == "assigned_to_id" then "assignee: \(name($pp; d.old_value)) → \(name($pp; d.new_value))"
          elif d.name == "done_ratio" then "done: \(d.old_value // 0)% → \(d.new_value // 0)%"
          elif d.name == "description" then "description changed"
          else "\(d.name | sub("_id$"; "") | gsub("_"; " ")): \(d.old_value // "-") → \(d.new_value // "-")" end
        elif d.property == "attachment" then
          (if d.new_value then "attachment added: \(d.new_value)" else "attachment removed: \(d.old_value)" end)
        elif d.property == "cf" then "custom field: \(d.old_value // "-") → \(d.new_value // "-")"
        else "\(d.property) \(d.name // "")" end;
      .issue as $i
      | {date: $i.created_on, author: ($i.author.name // ""), kind: "change", text: "created"},
        ($i.journals // [] | .[] | . as $j
          | ((.details // [])[] | {date: $j.created_on, author: ($j.user.name // ""), kind: "change", text: field(.)}),
            (select((.notes // "") != "" and (.private_notes // false) == false)
              | {date: .created_on, author: (.user.name // ""), kind: "comment", text: .notes}))'
    ;;
  statuses)
    issue="$(api "$url/issues/$2.json?include=allowed_statuses")" || die "could not fetch issue $2"
    current="$(printf '%s' "$issue" | jq -r '.issue.status.id')"
    if printf '%s' "$issue" | jq -e '.issue.allowed_statuses' >/dev/null; then
      list="$(printf '%s' "$issue" | jq -c '.issue.allowed_statuses')"
    else
      list="$(api "$url/issue_statuses.json" | jq -c '.issue_statuses')" || die "could not read the statuses"
    fi
    printf '%s' "$list" | jq -c --arg cur "$current" '.[] | {id: (.id | tostring), name, current: ((.id | tostring) == $cur)}'
    ;;
  *)
    die "usage: redmine.sh get <id> | comment <id> <file> | mine | status <id> <status> | assignees <id> | assign <id> <who> | history <id> | statuses <id>"
    ;;
esac
