#!/usr/bin/env bash
# Unit checks for zse-ci.jq (no gh, no network, no zse state).
# Run: bash home/modules/zse_ci_test.sh   (needs jq on PATH or $JQ)

set -uo pipefail
JQ=${JQ:-jq}
# The work settings that zse-ci.sh reads from the work file.
export ZSE_NAME_AFFIX=example ZSE_BOT_LOGIN_RE=example-bot ZSE_BOT_NAME=Botty \
  ZSE_QUIET_LOGIN_RE='^example-bot$|^example-automation$'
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
  "url": "https://github.com/o/r/pull/7", "state": "OPEN", "title": "t", "createdAt": "2026-11-30T08:00:00Z",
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
  "approved 0 1 true approved"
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

# NEW counts and the wait (picker columns)
# Approved, then only a comment: approved (no attention), the comment counted.
appr='{"head":"c2bbbbbbbb","at":"2026-12-01T11:30:00Z","outcome":"posted","event":"APPROVE"}'
check "approved + comment"   "$(run "$appr" "$sum")" "approved 0 1 false approved"
# A bot's PR comment is not news; a bot review is.
botpr=$(printf '%s' "$pr" | "$JQ" -c '.comments = [{author: {login: "example-bot"}, createdAt: "2026-12-01T12:00:00Z", body: "Factory review held"}, {author: {login: "github-actions"}, createdAt: "2026-12-01T12:01:00Z", body: "plan"}]')
check "bot comments ignored" "$(printf '%s' "$botpr" | "$JQ" --arg me me --argjson local "$appr" -f "$here/zse-ci.jq" | "$JQ" -r "$sum")" "approved 0 0 false approved"
botrv=$(printf '%s' "$pr" | "$JQ" -c '.comments = [] | .reviews += [{author: {login: "example-bot"}, state: "COMMENTED", submittedAt: "2026-12-01T12:00:00Z", commit: {oid: "c2bbbbbbbb"}, body: "fixed"}]')
check "bot review counts"    "$(printf '%s' "$botrv" | "$JQ" --arg me me --argjson local "$appr" -f "$here/zse-ci.jq" | "$JQ" -r "$sum")" "new 0 1 false approved"
check "counts"               "$(run null '[.counts.commits, .counts.comments, .counts.reviews] | join(" ")')" "1 1 0"
check "wait new commit"      "$(run null .wait_since)" "2026-12-01T11:00:00Z"
check "wait reset"           "$(run '{"head":"c2bbbbbbbb","at":"2026-12-01T13:00:00Z","outcome":"local","event":""}' '.wait_since')" "null"
# A comment after my (non-approving) review: the author waits since then.
prc=$(printf '%s' "$pr" | "$JQ" -c '.reviews[0].state = "COMMENTED"')
check "wait comment only"    "$(printf '%s' "$prc" | "$JQ" --arg me me --argjson local '{"head":"c2bbbbbbbb","at":"2026-12-01T11:30:00Z","outcome":"local","event":""}' -f "$here/zse-ci.jq" | "$JQ" -r .wait_since)" "2026-12-01T12:00:00Z"
pr0=$(printf '%s' "$pr" | "$JQ" -c '.reviews = []')
check "wait never reviewed"  "$(printf '%s' "$pr0" | "$JQ" --arg me me --argjson local null -f "$here/zse-ci.jq" | "$JQ" -r .wait_since)" "2026-11-30T08:00:00Z"
# A Botty PR: the requester from the footer, not the (unordered) assignees.
bot=$(printf '%s' "$pr" | "$JQ" -c '.author = {login: "app/example-bot"} | .assignees = [{login: "max-x", name: "Max Z"}, {login: "rory-x", name: "Rory Y"}] | .body = "Fix.\n\n🤖 Generated with Botty · <sub>requested by @rory-x</sub>"')
botauthor() { printf '%s' "$1" | "$JQ" --arg me me --argjson local null -f "$here/zse-ci.jq" | "$JQ" -r .author; }
check "bot author"           "$(botauthor "$bot")" "Rory 🤖"
check "bot not assignee"     "$(botauthor "$(printf '%s' "$bot" | "$JQ" -c '.assignees = []')")" "Rory 🤖"
check "bot no footer"        "$(botauthor "$(printf '%s' "$bot" | "$JQ" -c '.body = "Software factory build"')")" "Botty 🤖"

# The work-file loader of zse-ci.sh: a map assignment before a scalar must
# not stop the file (the maps are declared first). Temp work file only.
wd=$(mktemp -d)
printf '%s\n' "ZSE_REPO_SHORT[example-infra]=infra" "ZSE_BOT_NAME=Late" >"$wd/work.zsh"
loader=$(sed -n '/^work=/,/^fi$/p' "$here/zse-ci.sh")
check "work file after a map" "$(env -i PATH="$PATH" HOME="$wd" ZSE_WORK_CONFIG="$wd/work.zsh" \
  bash -c "$loader"$'\n''echo "${ZSE_BOT_NAME:-unset}"')" "Late"
rm -rf "$wd"

echo
if ((fails)); then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
