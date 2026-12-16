#!/usr/bin/env bash
# Unit checks for zse-handover.sh (no network: claude and the clipboard are
# stubs that record their input; nothing reaches Slack or incident.io).
# Run: bash home/modules/zse_handover_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export ZSE_SHIFT_STATE=$tmp/state/zse/shift ZELLIJ_SESSION_NAME=shift-2026w51 TZ=UTC JQ=jq
unset ZSE_SHIFT_HANDOVER_CHANNEL ZSE_REQ_SH_CHANNEL ZSE_SH_DONE_EMOJI
mkdir -p "$ZSE_SHIFT_CACHE/gh" "$ZSE_SHIFT_CACHE/sh" "$ZSE_SHIFT_STATE"
# A test work file with neutral values, never ~/.config/zse/work.zsh.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_REQ_SH_CHANNEL='#support'
ZSE_SH_DONE_EMOJI=done-tick
WORK

ZSE_HANDOVER_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-handover.sh
source "$here/zse-handover.sh"
set +e

_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
CLAUDE_LOG=$tmp/claude.log
CLAUDE_OUT='Handover draft text'
# The stub: one line per call, the arguments separated by " | ".
claude() {
  local IFS='|'
  printf '%s\n' "$*" >>"$CLAUDE_LOG"
  printf '%s\n' "$CLAUDE_OUT"
}
clip() { cat >"$tmp/clip"; }
PBCOPY=clip
zellij() { echo "zellij must not run in tests" >&2; return 1; }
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
contains() {
  if [[ $2 == *"$3"* ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: '%s' does not contain '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
lacks() {
  if [[ $2 != *"$3"* ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: '%s' contains '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
ep() { jq -rn --arg t "$1" '$t | fromdate'; }
export ZSE_NOW
ZSE_NOW=$(ep 2026-12-18T15:00:00Z) # Friday of ISO week 51

# ----- Work file and week -----
check "channel default"   "$CHANNEL" "#support"
check "done emoji"        "$DONE_EMOJI" "white_check_mark done-tick"
check "week0 from name"   "$(week0 shift-2026w51)" "$(ep 2026-12-14T00:00:00Z)"
check "week0 week 1"      "$(week0 shift-2027w01)" "$(ep 2027-01-04T00:00:00Z)"
check "week0 fallback"    "$(week0 shift)" "$(ep 2026-12-14T00:00:00Z)"

# ----- Incidents: no timeline files -----
check "no timelines"      "$(incidents_md "$(week0 shift-2026w51)")" "- none (no incident timeline this week)"

# ----- Incidents: timelines of this week and an old one -----
cat >"$ZSE_SHIFT_STATE/inc-123.md" <<'EOF'
# Timeline INC-123

- 2026-12-15 09:10 UTC — paged, error rate up
- 2026-12-15 09:40 UTC — rolled back
EOF
echo "# facts" >"$ZSE_SHIFT_STATE/inc-123-postmortem.md"
cat >"$ZSE_SHIFT_STATE/inc-99.md" <<'EOF'
# Timeline INC-99

- 2026-12-02 10:00 UTC — old incident
EOF
inc=$(incidents_md "$(week0 shift-2026w51)")
contains "incident listed"   "$inc" "- INC-123: 2 entries from 2026-12-15 09:10 UTC"
contains "first and last"    "$inc" "first: paged, error rate up · last (2026-12-15 09:40 UTC): rolled back"
contains "post-mortem found" "$inc" "post-mortem input: $ZSE_SHIFT_STATE/inc-123-postmortem.md"
lacks    "old incident out"  "$inc" "INC-99"
check    "one line each"     "$(wc -l <<<"$inc" | tr -d ' ')" "1"
rm -f "$ZSE_SHIFT_STATE/inc-123-postmortem.md"
contains "no post-mortem"    "$(incidents_md "$(week0 shift-2026w51)")" "no post-mortem input yet"

# ----- Release -----
check "no release data"   "$(release_md "$(week0 shift-2026w51)")" "- (no release pane data: $ZSE_SHIFT_CACHE/gh/sched.json is missing)"
cat >"$ZSE_SHIFT_CACHE/gh/sched.json" <<'EOF'
[{"createdAt":"2026-12-15T06:01:00Z","status":"completed","conclusion":"success","event":"schedule","displayTitle":"canary","url":"https://example.invalid/run/1"},
 {"createdAt":"2026-12-16T09:05:00Z","status":"completed","conclusion":"failure","event":"workflow_dispatch","displayTitle":"full","url":"https://example.invalid/run/2"},
 {"createdAt":"2026-12-09T06:01:00Z","status":"completed","conclusion":"success","event":"schedule","displayTitle":"canary","url":"https://example.invalid/run/0"}]
EOF
printf '2\t%s\te2e-checks\tE2E PR checks failing\thttps://example.invalid/pr/7\t\t\n5\t0\tinfo\tjust info\t\t\t\n' "$ZSE_NOW" >"$ZSE_SHIFT_CACHE/release.problems.tsv"
rel=$(release_md "$(week0 shift-2026w51)")
contains "cron run"       "$rel" "- Tue 2026-12-15 06:01 UTC · canary · success · cron · https://example.invalid/run/1"
contains "manual run"     "$rel" "full · failure · workflow_dispatch"
lacks    "last week out"  "$rel" "run/0"
contains "open problem"   "$rel" "- open problem (priority 2): E2E PR checks failing · https://example.invalid/pr/7"
lacks    "info not listed" "$rel" "just info"

# ----- Cover requests -----
check "no cover data"     "$(covers_md "$ZSE_NOW")" "- (no cover data: $ZSE_SHIFT_CACHE/covers.json is missing)"
cat >"$ZSE_SHIFT_CACHE/covers.json" <<'EOF'
{"at":"2026-12-18T14:00:00Z","items":[
 {"id":"c1","role":"rm","start_at":"2026-12-21T09:00:00Z","end_at":"2026-12-21T17:00:00Z","requester":"Sam","state":"created","me_as":"candidate","message":"dentist"},
 {"id":"c2","role":"sh","start_at":"2026-12-10T09:00:00Z","end_at":"2026-12-10T17:00:00Z","requester":"Alex","state":"accepted","me_as":"requester","message":""},
 {"id":"c3","role":"sh","start_at":"2026-12-17T09:00:00Z","end_at":"2026-12-17T12:00:00Z","requester":"Alex","state":"declined","me_as":"candidate","message":""}]}
EOF
cov=$(covers_md "$ZSE_NOW")
check "pending cover"     "$cov" "- RM 2026-12-21T09:00:00Z → 2026-12-21T17:00:00Z · from Sam · pending · you: candidate · dentist"

# ----- SH requests and missed pages -----
contains "no request data" "$(requests_md)" "- (no SH request data:"
cat >"$ZSE_SHIFT_CACHE/sh/req.json" <<'EOF'
{"items":[
 {"from":"Kim","channel":"support","text":"please   review\nmy PR","permalink":"https://example.invalid/m/1","reactions":[],"reply_user_ids":[]},
 {"from":"Lee","channel":"support","text":"done one","permalink":"https://example.invalid/m/2","reactions":["done-tick"],"reply_user_ids":[]},
 {"from":"Max","channel":"support","text":"answered","permalink":"https://example.invalid/m/3","reactions":["eyes"],"reply_user_ids":["U1"]}]}
EOF
echo '{"missed":[{"title":"Disk full","created_at":"2026-12-16T03:00:00Z","url":"https://example.invalid/p/1"}]}' >"$ZSE_SHIFT_CACHE/sh/inc.json"
req=$(requests_md)
contains "open request"    "$req" "- SH request from Kim in support: please review my PR · https://example.invalid/m/1"
lacks    "closed by emoji" "$req" "Lee"
lacks    "answered"        "$req" "Max"
contains "missed page"     "$req" "- missed page: Disk full · 2026-12-16T03:00:00Z"

# ----- Facts file -----
echo "- watch the infra freeze" >"$ZSE_SHIFT_STATE/shift-2026w51.md"
f=$(facts_build)
check    "facts path"      "$f" "$ZSE_SHIFT_STATE/shift-2026w51.handover-facts.md"
facts=$(cat "$f")
contains "facts week"      "$facts" "Week from 2026-12-14 00:00 UTC"
contains "facts roles"     "$facts" "your roles: RM and SH"
contains "facts incidents" "$facts" "## Incidents"$'\n'"- INC-123"
contains "facts notes"     "$facts" "- $ZSE_SHIFT_STATE/shift-2026w51.md"

# ----- Draft (claude stub) -----
check "draft prompt"      "$(draft_prompt /x/facts.md)" "/shift:shift-handover --print /x/facts.md"
draft_make
check "draft written"     "$(cat "$DRAFT")" "Handover draft text"
call=$(tail -n 1 "$CLAUDE_LOG")
contains "draft model"    "$call" "-p|--model|sonnet"
contains "draft command"  "$call" "/shift:shift-handover --print $f"
lacks    "no send tool"   "$call" "slack_send_message"
lacks    "no write tool"  "$call" "Edit"
CLAUDE_OUT='ERROR: tool failed'
draft_make
check "failed draft kept" "$(cat "$DRAFT")" "Handover draft text"
check "error recorded"    "$(cat "$ERR")" "ERROR: tool failed"
CLAUDE_OUT='Handover draft text'

# ----- Keys -----
msg=""
handle_key c
check "copy"              "$(cat "$tmp/clip")" "Handover draft text"
contains "copy msg"       "$msg" "copied"
: >"$CLAUDE_LOG"
CLAUDE_OUT='OK https://example.invalid/slack/draft'
handle_key s <<<"n" >/dev/null
check "slack cancelled"   "$msg" "cancelled"
check "no call on no"     "$(cat "$CLAUDE_LOG")" ""
handle_key s <<<"y" >/dev/null
call=$(cat "$CLAUDE_LOG")
contains "slack draft tool" "$call" "--allowedTools|mcp__claude_ai_Slack__slack_send_message_draft,mcp__claude_ai_Slack__slack_search_channels"
lacks    "never send"     "$call" "slack_send_message,"
contains "slack channel"  "$call" 'Channel: "#support"'
contains "slack ok msg"   "$msg" "send it yourself"
CHANNEL="" handle_key s <<<"y" >/dev/null
contains "no channel"     "$msg" "set ZSE_SHIFT_HANDOVER_CHANNEL"

# ----- Roles: none → dimmed and locked -----
echo '{"sh":false,"rm":false,"rm_name":"Sam","sh_names":["Alex","Kim"]}' >"$ZSE_SHIFT_CACHE/roles.json"
check "off shift"         "$(on_shift && echo on || echo off)" "off"
check "role text none"    "$(role_text)" "none"
: >"$CLAUDE_LOG"
handle_key g
check "g locked"          "$msg" "Not on shift — RM: Sam · SH: Alex, Kim"
check "g no claude"       "$(cat "$CLAUDE_LOG")" ""
handle_key s </dev/null
check "s locked"          "$msg" "Not on shift — RM: Sam · SH: Alex, Kim"
handle_key c
contains "c still works"  "$msg" "copied"
out=$(tput() { echo 40; }; clear() { :; }; render)
contains "dim header"     "$out" "not your shift — RM: Sam · SH: Alex, Kim"
contains "locked keys"    "$out" "🔒 g s"
echo '{"sh":true,"rm":false,"rm_name":"Sam","sh_names":["Alex"]}' >"$ZSE_SHIFT_CACHE/roles.json"
check "sh only"           "$(on_shift && echo on || echo off) $(role_text)" "on SH"
out=$(tput() { echo 40; }; clear() { :; }; render)
lacks "not dimmed"        "$out" "not your shift"
contains "draft shown"    "$out" "Handover draft text"
rm -f "$ZSE_SHIFT_CACHE/roles.json"
check "unknown roles"     "$(on_shift && echo on || echo off) $(role_text)" "on RM and SH"

echo
if ((fails)); then
  echo "$fails check(s) failed"
  exit 1
fi
echo "all checks passed"
