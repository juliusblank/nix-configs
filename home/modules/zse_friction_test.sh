#!/usr/bin/env bash
# Unit checks for zse-friction.sh (fake transcripts in a temporary HOME; no
# real transcript, no real state; a fixed clock).
# Run: bash home/modules/zse_friction_test.sh   (bash 4.3 or later; jq,
# gawk and GNU find on PATH, or JQ / AWK / FIND set)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp/home XDG_STATE_HOME=$tmp/state
unset ZSE_FRICTION_DIR ZSE_FRICTION_PROJECTS ZSE_FRICTION_SCAN_H ZSE_FRICTION_MAX ZSE_FRICTION_KEEP_D ZSE_FRICTION_MIN
export JQ=${JQ:-jq} AWK=${AWK:-gawk} FIND=${FIND:-find} ZSE_FRICTION_JQ=$here/zse-friction.jq
# 2026-12-17T12:00:00Z
export ZSE_FRICTION_NOW=1797508800
P=$HOME/.claude/projects
D=$tmp/state/zse/friction
mkdir -p "$P/-proj-a" "$P/-proj-b"

fails=0
check() {
  if [[ $2 == "$3" ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
fr() { bash "$here/zse-friction.sh" "$@"; }
events() { cat "$D"/events-*.jsonl 2>/dev/null; }
kinds() { events | "$JQ" -r .kind | sort | uniq -c | awk '{printf "%s=%s ", $2, $1}' | sed 's/ $//'; }

# Transcript lines. S: session; T: time.
S=s1 T=2026-12-10T10:00:00Z
call() { "$JQ" -cn --arg s "$S" --arg t "$T" --arg id "$1" --arg n "$2" --arg c "$3" \
  '{type: "assistant", sessionId: $s, timestamp: $t, message: {content: [{type: "tool_use", id: $id, name: $n, input: {command: $c}}]}}'; }
res() { "$JQ" -cn --arg s "$S" --arg t "$T" --arg id "$1" --argjson e "$2" --arg c "$3" \
  '{type: "user", sessionId: $s, timestamp: $t, message: {content: [{type: "tool_result", tool_use_id: $id, is_error: $e, content: $c}]}}'; }
say() { "$JQ" -cn --arg s "$S" --arg t "$T" --arg x "$1" \
  '{type: "assistant", sessionId: $s, timestamp: $t, message: {content: [{type: "text", text: $x}]}}'; }
ask() { "$JQ" -cn --arg s "$S" --arg t "$T" --arg x "$1" \
  '{type: "user", sessionId: $s, timestamp: $t, message: {content: $x}}'; }

# ----- One transcript with each kind once -----
{
  ask "Open the PR please"
  call t1 Bash "gh pr view 12"
  res t1 true "Exit code 1
GraphQL: Could not resolve to a PullRequest with the number of 12."
  call t2 Bash "git fetch origin"
  res t2 true "fatal: unable to access: Operation not permitted"
  call t3 Bash "just build concinnity"
  res t3 true "Command did not complete within 120000ms"
  call t4 Bash "gh -R o/r pr create --title x 2>/dev/null"
  res t4 false ""
  call t5 Bash "gh -R o/r pr create --title x"
  res t5 false "https://github.com/o/r/pull/3"
  call t6 Read "/tmp/a/file.txt"
  res t6 true "File does not exist."
  call t7 Read "/tmp/a/file.txt"
  res t7 false "content"
  ask "no, that is wrong"
  say "The first attempt failed because the file was missing."
  say "All fine now."
} >"$P/-proj-a/one.jsonl"
fr scan 2>"$tmp/err"
check "scan: no error output" "$(cat "$tmp/err")" ""
check "each kind once" "$(kinds)" "correction=1 retry=1 sandbox=1 self_report=1 silent=1 timeout=1 tool_error=2"
check "silent: the pr create" "$(events | "$JQ" -r 'select(.kind == "silent") | .cmd')" "gh -R o/r pr create --title x"
check "retry: the Read" "$(events | "$JQ" -r 'select(.kind == "retry") | .tool')" "Read"
check "ref: file and line" "$(events | "$JQ" -r 'select(.kind == "sandbox") | .ref')" "-proj-a/one.jsonl:5"
check "last-scan written" "$(cat "$D/last-scan")" "2026-12-17T12:00:00Z"
check "files mode 600" "$(stat -c %a "$D/groups.json" 2>/dev/null || stat -f %Lp "$D/groups.json")" "600"
check "groups built" "$("$JQ" 'length' "$D/groups.json")" "8"

# ----- A second scan reads only the new lines -----
n0=$(events | wc -l)
fr scan 2>/dev/null
check "rescan: no new events" "$(events | wc -l)" "$n0"
{
  call t8 Bash "gh pr view 345"
  res t8 true "Exit code 1
GraphQL: Could not resolve to a PullRequest with the number of 345."
} >>"$P/-proj-a/one.jsonl"
fr scan 2>/dev/null
check "append: one new event" "$(events | wc -l)" "$((n0 + 1))"
check "same signature (numbers differ)" "$(events | "$JQ" -r 'select(.cmd | startswith("gh pr view")) | .sig' | sort -u | wc -l | tr -d ' ')" "1"

# ----- A partial last line is read when it is complete -----
line=$(call t9 Bash "make x"; res t9 true "boom in /Users/x/a.txt at deadbeef1")
printf '%s' "${line:0:30}" >>"$P/-proj-a/one.jsonl"
fr scan 2>/dev/null
check "partial line: not read" "$(events | wc -l)" "$((n0 + 1))"
printf '%s\n' "${line:30}" >>"$P/-proj-a/one.jsonl"
fr scan 2>/dev/null
check "partial line: read when complete" "$(events | wc -l)" "$((n0 + 2))"

# ----- Signature: paths and SHAs -----
{
  S=s2
  call u1 Bash "make x"
  res u1 true "boom in /Users/y/b.txt at 0a1b2c3d4"
} >"$P/-proj-b/two.jsonl"
fr scan 2>/dev/null
check "same signature (path, sha differ)" "$(events | "$JQ" -r 'select(.cmd == "make x") | .sig' | sort -u | wc -l | tr -d ' ')" "1"
sig=$(events | "$JQ" -r 'select(.cmd == "make x") | .sig' | head -1)
check "group: 2 events, 2 sessions, 2 projects" "$("$JQ" -r --arg s "$sig" '.[$s] | "\(.count) \(.sessions) \(.projects | length)"' "$D/groups.json")" "2 2 2"

# ----- A shorter file is read again -----
{
  S=s3
  call v1 Bash "git push origin x"
  res v1 true "rejected: stale info"
} >"$P/-proj-b/two.jsonl"
fr scan 2>/dev/null
check "shorter file: read again" "$(events | "$JQ" -r 'select(.cmd == "git push origin x") | .kind')" "tool_error"

# ----- Credentials are dropped -----
{
  S=s4
  call w1 Bash "curl -H 'Authorization: token ghp_abcdefghijklmnopqrstuvwxyz0123456789'"
  res w1 true "401"
} >"$P/-proj-b/cred.jsonl"
fr scan 2>/dev/null
check "credential: dropped" "$(events | grep -c ghp_)" "0"

# ----- A /friction session is skipped -----
{
  S=s5
  ask "/friction"
  call x1 Bash "zse-friction report --json"
  res x1 true "Exit code 1"
} >"$P/-proj-b/triage.jsonl"
fr scan 2>/dev/null
check "/friction session: no events" "$(events | "$JQ" -r 'select(.session == "s5")' | wc -l | tr -d ' ')" "0"
check "/friction session: skip flag" "$("$JQ" -r '."-proj-b/triage.jsonl".s' "$D/offsets.json")" "1"

# ----- An old transcript is not parsed on first sight -----
{
  S=s6
  call y1 Bash "old thing"
  res y1 true "old error"
} >"$P/-proj-b/old.jsonl"
touch -t 202605010000 "$P/-proj-b/old.jsonl"
fr scan 2>/dev/null
check "old transcript: not parsed" "$(events | "$JQ" -r 'select(.session == "s6")' | wc -l | tr -d ' ')" "0"
check "old transcript: offset at end" "$("$JQ" -r '."-proj-b/old.jsonl".o' "$D/offsets.json")" "$(wc -c <"$P/-proj-b/old.jsonl" | tr -d ' ')"

# ----- States, regressed, report -----
check "set: prefix" "$(fr set "${sig:0:5}" fixed --pr https://example.test/pr/1)" "$sig: fixed"
check "set: closed date" "$("$JQ" -r --arg s "$sig" '.[$s] | "\(.state) \(.closed) \(.pr)"' "$D/groups.json")" "fixed 2026-12-17T12:00:00Z https://example.test/pr/1"
fr scan 2>/dev/null
check "fixed: no event since, stays fixed" "$("$JQ" -r --arg s "$sig" '.[$s].state' "$D/groups.json")" "fixed"
{
  S=s7 T=2026-12-18T09:00:00Z
  call z1 Bash "make x"
  res z1 true "boom in /Users/z/c.txt at 99aa88bb7"
} >"$P/-proj-a/three.jsonl"
fr scan 2>/dev/null
check "fixed + new event: regressed" "$("$JQ" -r --arg s "$sig" '.[$s].state' "$D/groups.json")" "regressed"
check "report: regressed first" "$(fr report --json | "$JQ" -r '.[0].sig')" "$sig"
check "report: min 2 events" "$(fr report --json | "$JQ" -r 'map(.count >= 2) | all')" "true"
check "report --all: more groups" "$(($(fr report --all --json | "$JQ" length) > $(fr report --json | "$JQ" length)))" "1"
check "report: text header" "$(fr report | head -1 | cut -c1-9)" "SIG      "
check "show: sample lines" "$(fr show "$sig" 1 | grep -c 'call Bash: make x')" "1"
fr set "$sig" wontfix >/dev/null
check "report: wontfix hidden" "$(fr report --json | "$JQ" -r --arg s "$sig" 'map(select(.sig == $s)) | length')" "0"
check "set: bad state" "$(fr set "$sig" maybe 2>&1 >/dev/null | head -1)" "zse-friction: state: new watch fixed wontfix"

# ----- Retention -----
echo '{"at":"2026-01-02T00:00:00Z","sig":"old","kind":"tool_error"}' >"$D/events-2026-01.jsonl"
echo '{"at":"2026-10-02T00:00:00Z","sig":"keep","kind":"tool_error"}' >"$D/events-2026-10.jsonl"
fr scan 2>/dev/null
check "retention: old month removed" "$([[ -e $D/events-2026-01.jsonl ]] && echo yes || echo no)" "no"
check "retention: recent month kept" "$([[ -e $D/events-2026-10.jsonl ]] && echo yes || echo no)" "yes"

# ----- tick, time limit, triaged -----
n1=$(events | wc -l)
{
  S=s8 T=2026-12-17T11:00:00Z
  call q1 Bash "ls nope"
  res q1 true "No such file"
} >"$P/-proj-a/four.jsonl"
fr tick 2>/dev/null
check "tick: fresh last-scan, no scan" "$(events | wc -l)" "$n1"
ZSE_FRICTION_NOW=$((ZSE_FRICTION_NOW + 25 * 3600)) ZSE_FRICTION_MAX=0 fr tick 2>"$tmp/err"
check "time limit: stops" "$(grep -c 'scan stopped' "$tmp/err")" "1"
check "time limit: last-scan kept" "$(cat "$D/last-scan")" "2026-12-17T12:00:00Z"
ZSE_FRICTION_NOW=$((ZSE_FRICTION_NOW + 25 * 3600)) fr tick 2>/dev/null
check "tick: due, scans" "$(events | wc -l)" "$((n1 + 1))"
fr triaged
check "triaged: last-triage" "$(cat "$D/last-triage")" "2026-12-17T12:00:00Z"
check "usage: exit 2" "$(fr nope 2>/dev/null; echo $?)" "2"

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
