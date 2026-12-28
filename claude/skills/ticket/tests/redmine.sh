#!/bin/sh
# Tests trackers/redmine.sh against a fake Redmine API (redmine_mock.py, plain Python). Run from anywhere:
#   claude/skills/ticket/tests/redmine.sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
adapter="$here/../trackers/redmine.sh"
tmp="$(mktemp -d)"
port=8765
python3 -I "$here/redmine_mock.py" "$port" "$tmp/put.json" &
pid=$!
trap 'kill $pid 2>/dev/null; wait $pid 2>/dev/null || true; rm -rf "$tmp"' EXIT
sleep 1
export REDMINE_URL="http://127.0.0.1:$port/" REDMINE_API_KEY=test-key-123
fail() { echo "FAIL: $*" >&2; exit 1; }

got="$(sh "$adapter" get 1234)"
printf "%s" "$got" | jq -e '.id == "1234" and .title == "Dodać \"eksport\" zamówień do CSV" and .status == "New"' >/dev/null || fail "fields: $got"
printf "%s" "$got" | jq -e '.comments | length == 1 and .[0].body == "Separator: średnik"' >/dev/null || fail "only public notes with text: $got"
printf "%s" "$got" | jq -e '.attachments[0].name == "mockup.png" and .url == "http://127.0.0.1:'$port'/issues/1234"' >/dev/null || fail "attachments / url: $got"

printf 'Pytanie: "średnik"?\nDruga linia' > "$tmp/note.txt"
sh "$adapter" comment 1234 "$tmp/note.txt" || fail "comment"
jq -e '.issue.notes == "Pytanie: \"średnik\"?\nDruga linia"' "$tmp/put.json" >/dev/null || fail "comment body: $(cat "$tmp/put.json")"

mine="$(sh "$adapter" mine)"
[ "$(printf '%s\n' "$mine" | wc -l | tr -d ' ')" = 2 ] || fail "mine: $mine"
printf '%s\n' "$mine" | head -n 1 | jq -e '.id == "1234" and .status == "New" and .url == "http://127.0.0.1:'$port'/issues/1234"' >/dev/null || fail "mine fields: $mine"

sh "$adapter" status 1234 "do testu" || fail "status by name, any case"
jq -e '.issue.status_id == 3' "$tmp/put.json" >/dev/null || fail "status body: $(cat "$tmp/put.json")"
sh "$adapter" get 1234 | jq -e '.status == "Do testu"' >/dev/null || fail "status not changed"
sh "$adapter" status 1234 Odrzucony 2>/dev/null && fail "a status the workflow skips should fail"
err="$(sh "$adapter" status 1234 Nieznany 2>&1)" && fail "an unknown status should fail"
printf '%s' "$err" | grep -q 'there are: New, W toku, Do testu' || fail "unknown status message: $err"

REDMINE_API_KEY=wrong sh "$adapter" get 1234 2>/dev/null && fail "a wrong key should fail"
sh "$adapter" get 99 2>/dev/null && fail "a missing issue should fail"
sh "$adapter" get abc 2>/dev/null && fail "a non-numeric id should fail"
echo "redmine adapter: ok"
