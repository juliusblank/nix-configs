#!/usr/bin/env bash
# Unit checks for zse-ci.jq (no gh, no network, no zse state).
# Run: bash home/modules/zse_ci_test.sh   (needs jq on PATH or $JQ)

set -uo pipefail
JQ=${JQ:-jq}
here=$(cd "$(dirname "$0")" && pwd)
fails=0

check() {
  if [[ $2 == "$3" ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1: got '$2', want '$3'"
    fails=$((fails + 1))
  fi
}

# A PR: my approval at c1 (day 1, 10:00), a new commit c2 (11:00), a comment
# by the author (12:00).
pr='{
  "url": "https://github.com/o/r/pull/7", "state": "OPEN", "title": "t",
  "author": {"login": "ann", "name": "Ann B"},
  "commits": [
    {"oid": "c1aaaaaaaa", "committedDate": "2026-12-01T09:00:00Z", "messageHeadline": "one"},
    {"oid": "c2bbbbbbbb", "committedDate": "2026-12-01T11:00:00Z", "messageHeadline": "two"}],
  "reviews": [
    {"author": {"login": "me"}, "state": "APPROVED", "submittedAt": "2026-12-01T10:00:00Z", "commit": {"oid": "c1aaaaaaaa"}, "body": ""}],
  "comments": [
    {"author": {"login": "ann"}, "createdAt": "2026-12-01T12:00:00Z", "body": "done"}]
}'

# run MARKER FILTER — zse-ci.jq over $pr with the marker, then FILTER.
run() {
  printf '%s' "$pr" | "$JQ" --arg me me --argjson local "$1" -f "$here/zse-ci.jq" | "$JQ" -r "$2"
}
sum='[.review_state, (.new_commits | length), (.new_others | length), .local, .my_review] | map(tostring) | join(" ")'

check "no marker"            "$(run null "$sum")" "new 1 1 false approved"
check "marker not posted"    "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"local","event":""}' "$sum")" \
  "approved 0 0 true approved"
check "marker base kind"     "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"local","event":""}' .base.kind)" \
  "local review"
check "comment after marker" "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T11:30:00Z","outcome":"local","event":""}' "$sum")" \
  "new 0 1 true approved"
check "marker older than gh" "$(run '{"head":"c1aaaaaaaa","at":"2026-12-01T09:30:00Z","outcome":"local","event":""}' "$sum")" \
  "new 1 1 false approved"
check "marker head rebased"  "$(run '{"head":"zzzzzzzzzz","at":"2026-12-01T10:30:00Z","outcome":"local","event":""}' "$sum")" \
  "new 1 1 true approved"
check "marker event comment" "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"local","event":"COMMENT"}' "$sum")" \
  "submitted 0 0 true commented"
check "marker event changes" "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"local","event":"REQUEST_CHANGES"}' .my_review)" \
  "changes requested"
check "marker posted"        "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"posted","event":"APPROVE"}' "$sum")" \
  "approved 0 0 false approved"
check "marker without at"    "$(run '{"head":"c2bbbbbbbb"}' "$sum")" "new 1 1 false approved"

echo
if ((fails)); then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
