#!/usr/bin/env bash
# Unit checks for zse-shift-cover.sh (no network: claude is a stub that
# records its arguments; nothing reaches incident.io).
# Run: bash home/modules/zse_shift_cover_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export TZ=Europe/Paris JQ=jq
unset ZSE_SOURCE ZSE_REQ_SCHEDULE ZSE_RM_SCHEDULE
mkdir -p "$ZSE_SHIFT_CACHE"
# A test work file with example schedule IDs, never ~/.config/zse/work.zsh.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_REQ_SCHEDULE=01EXAMPLESCHEDULEID0000000
ZSE_RM_SCHEDULE=01EXAMPLERMSCHEDULE0000000
WORK

ZSE_COVER_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-shift-cover.sh
source "$here/zse-shift-cover.sh"
set +e

_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
CLAUDE_LOG=$tmp/claude.log
CLAUDE_OUT='OK'
# The stub: one line per call, the arguments separated by " | ".
claude() {
  local IFS='|'
  printf '%s\n' "$*" >>"$CLAUDE_LOG"
  printf '%s\n' "$CLAUDE_OUT"
}
list_bg() { echo list_bg >>"$tmp/bg.log"; }
osascript() { echo "osascript must not run in tests" >&2; exit 2; }

fails=0
check() {
  if [[ $2 == "$3" ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
ep() { jq -rn --arg t "$1" '$t | fromdate'; }
export ZSE_NOW
ZSE_NOW=$(ep 2026-12-01T10:00:00Z) # Tuesday 11:00 in Paris

# ----- Work file -----
check "work schedules"    "$SH_SCHEDULE $RM_SCHEDULE" "01EXAMPLESCHEDULEID0000000 01EXAMPLERMSCHEDULE0000000"
check "no schedule"       "$(RM_SCHEDULE="" cmd_request </dev/null; echo "rc=$?")" "zse-shift-cover: set ZSE_REQ_SCHEDULE and ZSE_RM_SCHEDULE in the work file ($ZSE_WORK_CONFIG).
rc=0"
check "no schedule list"  "$(SH_SCHEDULE="" cmd_list 2>&1; echo "rc=$?")" "zse-shift-cover: set ZSE_REQ_SCHEDULE and ZSE_RM_SCHEDULE in the work file ($ZSE_WORK_CONFIG).
rc=0"
check "no schedule call"  "$([[ -e $CLAUDE_LOG ]] && echo called)" ""

# ----- Time: local (Europe/Paris) → UTC Z -----
check "time hh:mm"        "$(parse_time 14:00)"              2026-12-01T13:00:00Z
check "time tomorrow"     "$(parse_time 'tomorrow 09:00')"   2026-12-02T08:00:00Z
check "time today"        "$(parse_time 'today 9:30')"       2026-12-01T08:30:00Z
check "time date"         "$(parse_time '2026-12-02 09:00')" 2026-12-02T08:00:00Z
check "time iso local"    "$(parse_time 2026-06-02T09:00)"   2026-06-02T07:00:00Z
check "time iso Z"        "$(parse_time 2026-12-02T09:00Z)"  2026-12-02T09:00:00Z
check "time dst"          "$(parse_time '2026-03-29 03:30')" 2026-03-29T01:30:00Z
check "time spaces"       "$(parse_time '  14:00 ')"         2026-12-01T13:00:00Z
check "time bad"          "$(parse_time 'next week' || echo bad)" bad
check "time no default"   "$(parse_time '' || echo bad)"     bad
# Tomorrow across the year end, from 23:30 Paris.
check "time new year"     "$(ZSE_NOW=$(ep 2026-12-31T22:30:00Z) parse_time 'tomorrow 08:00')" 2027-01-01T07:00:00Z

# ----- Roles -----
check "roles none file"   "$(my_roles | paste -sd' ' -)"     "rm sh"
echo '{"sh":true,"rm":false}' >"$ZSE_SHIFT_CACHE/roles.json"
check "roles sh only"     "$(my_roles | paste -sd' ' -)"     "sh"
echo '{"sh":null,"rm":true}' >"$ZSE_SHIFT_CACHE/roles.json"
check "roles unknown sh"  "$(my_roles | paste -sd' ' -)"     "rm sh"
echo '{"sh":false,"rm":false}' >"$ZSE_SHIFT_CACHE/roles.json"
check "request no role"   "$(cmd_request </dev/null; echo "rc=$?")" $'zse-shift-cover: no role is yours now (roles.json); nothing to cover.\nrc=1'
check "no role no call"   "$([[ -e $CLAUDE_LOG ]] && echo called)" ""

# ----- request -----
echo '{"sh":false,"rm":true}' >"$ZSE_SHIFT_CACHE/roles.json"
# Only RM is mine: no role question. start, end, person, message, then n.
out=$(printf '14:00\n18:00\nAnn Example\nat the doctor\nn' | cmd_request)
check "request shows"     "$(grep '^cover_request_create' <<<"$out")" "cover_request_create: role rm, schedule_id 01EXAMPLERMSCHEDULE0000000, start_at 2026-12-01T13:00:00Z, end_at 2026-12-01T17:00:00Z, candidate: Ann Example (resolved by user_list), message: at the doctor"
check "request n no call" "$([[ -e $CLAUDE_LOG ]] && echo called)" ""
CLAUDE_OUT='{"id":"CR9","state":"created"}'
out=$(printf '14:00\n18:00\nAnn Example\nat the doctor\ny' | cmd_request)
check "request answer"    "$(tail -n1 <<<"$out")" '{"id":"CR9","state":"created"}'
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "request argv"      "${call[*]:0:7}" "-p --model haiku --allowedTools mcp__claude_ai_incident_io__cover_request_create,mcp__claude_ai_incident_io__user_list --output-format text"
check "request prompt"    "${call[7]}" "$(request_prompt 01EXAMPLERMSCHEDULE0000000 2026-12-01T13:00:00Z 2026-12-01T17:00:00Z 'Ann Example' 'at the doctor')"
check "prompt values"     "$([[ ${call[7]} == *'schedule_id "01EXAMPLERMSCHEDULE0000000", start_at "2026-12-01T13:00:00Z", end_at "2026-12-01T17:00:00Z"'* && ${call[7]} == *'user_list with query "Ann Example"'* && ${call[7]} == *'message: "at the doctor"'* ]] && echo 1)" 1
check "request refresh"   "$(cat "$tmp/bg.log")" list_bg
: >"$CLAUDE_LOG"
# No person: only cover_request_create, no candidates.
printf '14:00\n18:00\n\n\ny' | cmd_request >/dev/null
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "request everyone"  "${call[4]}" mcp__claude_ai_incident_io__cover_request_create
check "prompt everyone"   "$([[ ${call[7]} == *"Do not pass candidate_user_ids."* && ${call[7]} != *user_list* ]] && echo 1)" 1
: >"$CLAUDE_LOG"
check "request end<start" "$(printf '14:00\n13:00\n' | cmd_request | tail -n1)" "zse-shift-cover: the end must be after the start."
check "request bad time"  "$(printf 'soon\n' | cmd_request | tail -n1)" "zse-shift-cover: cannot read the start 'soon'."
check "request past"      "$(printf 'today 08:00\ntoday 09:00\n' | cmd_request | tail -n1)" "zse-shift-cover: the window is over already."
check "request bad no call" "$(wc -c <"$CLAUDE_LOG" | tr -d ' ')" 0
# Both roles mine: the role question; a role that is not mine is refused.
rm -f "$ZSE_SHIFT_CACHE/roles.json"
check "request role ask"  "$(printf 'xx\n' | cmd_request | tail -n1)" "zse-shift-cover: 'xx' is not one of your roles (rm sh)."
printf 'sh\n14:00\n18:00\n\n\ny' | cmd_request >/dev/null
check "request sh sched"  "$([[ $(cat "$CLAUDE_LOG") == *'schedule_id "01EXAMPLESCHEDULEID0000000"'* ]] && echo 1)" 1
: >"$CLAUDE_LOG"

# ----- list → covers.json -----
CLAUDE_OUT='Sure. {"me":"U1","requests":[
{"id":"CR1","schedule_id":"01EXAMPLERMSCHEDULE0000000","start_at":"2026-12-01T13:00:00Z","end_at":"2026-12-01T17:00:00Z","state":"created","message":"doctor","requester_id":"U2","requester_name":"Ann"},
{"id":"CR2","schedule_id":"01EXAMPLESCHEDULEID0000000","start_at":"2026-12-02T08:00:00Z","end_at":"2026-12-03T08:00:00Z","state":"accepted","message":"","requester_id":"U1","requester_name":"Me"},
{"id":"CR1","schedule_id":"01EXAMPLERMSCHEDULE0000000","start_at":"2026-12-01T13:00:00Z","end_at":"2026-12-01T17:00:00Z","state":"created","message":"doctor","requester_id":"U2","requester_name":"Ann"}]}'
check "parse covers"      "$(printf '%s' "$CLAUDE_OUT" | tr -d '\n' | sed 's/^Sure. //' | covers_parse "$ZSE_NOW")" '{"at":"2026-12-01T10:00:00Z","items":[{"id":"CR1","schedule_id":"01EXAMPLERMSCHEDULE0000000","role":"rm","start_at":"2026-12-01T13:00:00Z","end_at":"2026-12-01T17:00:00Z","requester":"Ann","state":"created","me_as":"candidate","message":"doctor"},{"id":"CR2","schedule_id":"01EXAMPLESCHEDULEID0000000","role":"sh","start_at":"2026-12-02T08:00:00Z","end_at":"2026-12-03T08:00:00Z","requester":"Me","state":"accepted","me_as":"requester","message":""}]}'
check "parse error"       "$(echo ERROR | covers_parse "$ZSE_NOW")" ""
CLAUDE_OUT=$(printf '%s' "$CLAUDE_OUT" | tr -d '\n' | sed 's/^Sure. //')
cmd_list
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "list tools"        "${call[4]}" "mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__cover_request_list"
check "list prompt"       "${call[7]}" "$(list_prompt)"
check "covers.json"       "$(jq -r '[.items[] | "\(.id):\(.role):\(.me_as):\(.state)"] | join(" ")' "$ZSE_SHIFT_CACHE/covers.json")" "CR1:rm:candidate:created CR2:sh:requester:accepted"
CLAUDE_OUT=ERROR
check "list keeps old"    "$(cmd_list 2>/dev/null; echo "rc=$? $(jq -r '.items | length' "$ZSE_SHIFT_CACHE/covers.json")")" "rc=1 2"
: >"$CLAUDE_LOG"

# ----- accept / decline / cancel -----
echo '{"sh":true,"rm":true}' >"$ZSE_SHIFT_CACHE/roles.json"
CLAUDE_OUT=OK
out=$(cmd_action accept CR1 <<<n)
check "accept shows"      "$(head -n1 <<<"$out")" "cover_request_respond: accept cover request CR1 RM 2026-12-01T13:00:00Z → 2026-12-01T17:00:00Z from Ann (created)"
check "accept n no call"  "$(wc -c <"$CLAUDE_LOG" | tr -d ' ')" 0
check "accept n keeps roles" "$([[ -e $ZSE_SHIFT_CACHE/roles.json ]] && echo kept)" kept
ZSH_LOG=$tmp/zsh.log
fake_zsh() { printf '%s\n' "$*" >>"$ZSH_LOG"; }
export ZSE_ZSH=fake_zsh ZSE_SOURCE=/nonexistent/zse-source.zsh
cmd_action accept CR1 <<<y >/dev/null
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "accept tool"       "${call[4]}" mcp__claude_ai_incident_io__cover_request_respond
check "accept prompt"     "${call[7]}" 'Call cover_request_respond exactly once with cover_request_id "CR1" and response "accept", and make no other call. Reply with one line: OK, or ERROR: <the reason>.'
check "accept drops roles" "$([[ -e $ZSE_SHIFT_CACHE/roles.json ]] && echo kept || echo gone)" gone
check "accept refreshes"  "$(cat "$ZSH_LOG")" '-fc source "$ZSE_SOURCE"; _z_shift_roles'
: >"$CLAUDE_LOG"
cmd_action decline CR1 <<<y >/dev/null
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "decline prompt"    "${call[4]} ${call[7]}" 'mcp__claude_ai_incident_io__cover_request_respond Call cover_request_respond exactly once with cover_request_id "CR1" and response "decline", and make no other call. Reply with one line: OK, or ERROR: <the reason>.'
: >"$CLAUDE_LOG"
cmd_action cancel CR2 <<<y >/dev/null
IFS='|' read -r -a call <"$CLAUDE_LOG"
check "cancel prompt"     "${call[4]} ${call[7]}" 'mcp__claude_ai_incident_io__cover_request_manage Call cover_request_manage exactly once with cover_request_id "CR2" and action "cancel", and make no other call. Reply with one line: OK, or ERROR: <the reason>.'
: >"$CLAUDE_LOG"
check "action needs id"   "$(cmd_action cancel; echo "rc=$?")" $'usage: zse-shift-cover cancel ID\nrc=2'
check "decline n no call" "$(cmd_action decline CR1 <<<x >/dev/null; wc -c <"$CLAUDE_LOG" | tr -d ' ')" 0
# The tools of every call: only cover-request, user and identity tools.
check "no other tools"    "$(grep -o 'mcp__[a-z_]*' "$CLAUDE_LOG" "$tmp"/*.log 2>/dev/null | grep -vcE 'cover_request_(create|list|respond|manage)|user_list|identity_show')" 0

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
