#!/bin/sh
# Tracker adapter: Redmine and Easy Redmine (Easy8), through the REST API (curl + jq). Easy Redmine has the same
# /issues/<id>.json API; its own docs are at <your instance>/easy_swagger.
#
#   redmine.sh get <id>             the issue as normalized JSON (the same shape for every adapter):
#                                   {"id","title","url","status","author","labels":[],"body","comments":[{"author","date","body"}]}
#                                     plus "attachments":[{"name","url"}] (downloading one needs the API key too)
#   redmine.sh comment <id> <file>  adds the file as a note (comment) to the issue
#
# Configuration:
#   REDMINE_URL       the address, e.g. https://redmine.example.com (or "redmine_url" in .claude/ticket.json)
#   REDMINE_API_KEY   your API key: My account -> API access key (Show). The REST API must be enabled by an admin
#                     (Administration -> Settings -> API). On macOS the key can live in the Keychain instead:
#                       security add-generic-password -a "$USER" -s claude-ticket-redmine -w
#                     (it asks for the key, so it does not end up in the shell history)
#   REDMINE_CURL_OPTS extra curl options, e.g. "--cacert /path/to/company-ca.pem" for a company certificate
set -eu

die() { printf 'redmine.sh: %s\n' "$*" >&2; exit 1; }
command -v curl >/dev/null || die "curl is missing"
command -v jq >/dev/null || die "jq is missing (macOS: brew install jq, Windows: winget install jqlang.jq)"

url="${REDMINE_URL:-}"
if [ -z "$url" ] && [ -f .claude/ticket.json ]; then
  url="$(jq -r '.redmine_url // empty' .claude/ticket.json)"
fi
[ -n "$url" ] || die "set REDMINE_URL (e.g. export REDMINE_URL=https://redmine.example.com) or redmine_url in .claude/ticket.json"
url="${url%/}"

key="${REDMINE_API_KEY:-}"
if [ -z "$key" ] && command -v security >/dev/null; then
  key="$(security find-generic-password -s claude-ticket-redmine -w 2>/dev/null || true)"
fi
[ -n "$key" ] || die "no API key: set REDMINE_API_KEY, or on macOS: security add-generic-password -a \"\$USER\" -s claude-ticket-redmine -w"

case "${2:-}" in '' | *[!0-9]*) die "the issue id must be a number, got: ${2:-}" ;; esac

# The key goes in a header (never in the URL, where it would land in logs); -f fails on HTTP errors
api() {
  # shellcheck disable=SC2086 # REDMINE_CURL_OPTS is meant to split into options
  curl -sS -f ${REDMINE_CURL_OPTS:-} -H "X-Redmine-API-Key: $key" -H 'Content-Type: application/json' "$@"
}

case "${1:-}" in
  get)
    # --retry: Easy Redmine limits the API (150 reads a minute) and answers 429 above that
    response="$(api --retry 3 --retry-delay 5 "$url/issues/$2.json?include=journals,attachments")" \
      || die "could not read issue $2 from $url (wrong id, no access, or the REST API is off)"
    # Journals without notes are field changes (status, assignee…); private notes are left out of the ticket
    printf '%s' "$response" | jq -c --arg url "$url/issues/$2" '.issue | {
      id: (.id | tostring), title: .subject, url: $url, status: (.status.name // ""),
      author: (.author.name // ""), labels: ([.tracker.name, .priority.name, .category.name] | map(select(. != null))),
      body: (.description // ""),
      comments: [(.journals // [])[] | select((.notes // "") != "" and (.private_notes // false) == false)
        | {author: (.user.name // ""), date: .created_on, body: .notes}],
      attachments: [(.attachments // [])[] | {name: .filename, url: .content_url}]
    }'
    ;;
  comment)
    [ -f "${3:-}" ] || die "no such file: ${3:-}"
    jq -n --rawfile notes "$3" '{issue: {notes: $notes}}' \
      | api -X PUT --data-binary @- "$url/issues/$2.json" >/dev/null \
      || die "could not add the note to issue $2"
    ;;
  *)
    die "usage: redmine.sh get <id> | comment <id> <file>"
    ;;
esac
