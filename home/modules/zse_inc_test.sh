#!/usr/bin/env bash
# Unit checks for zse-inc.sh (no network, no Zellij: claude is a stub that
# records its arguments; nothing reaches incident.io).
# Run: bash home/modules/zse_inc_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export ZSE_SHIFT_STATE=$tmp/state/zse/shift ZELLIJ_SESSION_NAME=shift-test JQ=jq
unset ZELLIJ ZSE_INC_UPDATE_MIN ZSE_AWS_READ_SUFFIX
# A test work file, never ~/.config/zse/work.zsh. The map line first: the
# loader must read on past it.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_INC_UPDATE_MIN='sev1=30 sev2=60 default=120'
WORK

ZSE_INC_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-inc.sh
source "$here/zse-inc.sh"
set +e

_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
CLAUDE_LOG=$tmp/claude.log
LIST_OUT=ERROR DETAIL_OUT=ERROR
# The stub: one line per call (the arguments separated by " | "); the
# answer depends on the tools.
claude() {
  local IFS='|'
  printf '%s\n' "$*" >>"$CLAUDE_LOG"
  printf '%s\n' "$*" >>"$tmp/all.log"
  case $* in
    *incident_list*) printf '%s\n' "$LIST_OUT" ;;
    *) printf '%s\n' "$DETAIL_OUT" ;;
  esac
}
NOTE_LOG=$tmp/notify.log
osascript() { printf '%s\n' "$*" >>"$NOTE_LOG"; }
zellij() { return 1; }
open() { printf 'open %s\n' "$*" >>"$tmp/open.log"; }
pbcopy() { cat >"$tmp/clip"; }
clear() { :; }
gh() { echo "gh must not run in tests" >&2; exit 2; }

fails=0
check() {
  if [[ $2 == "$3" ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
plain() { sed -E $'s/\e\\[[0-9;]*m//g'; }
ep() { jq -rn --arg t "$1" '$t | fromdate'; }
calls() { if [[ -e $CLAUDE_LOG ]]; then wc -l <"$CLAUDE_LOG" | tr -d ' '; else echo 0; fi; }
export ZSE_NOW
ZSE_NOW=$(ep 2026-12-01T10:00:00Z)

# ----- Work file -----
check "work intervals"    "$UPDATE_MIN" "sev1=30 sev2=60 default=120"
check "interval sev1"     "$(interval_min Sev1)" 30
check "interval spaces"   "$(interval_min 'SEV 2')" 60
check "interval default"  "$(interval_min Minor)" 120
check "interval none"     "$(UPDATE_MIN='' interval_min sev1)" 60
check "read suffix"       "$READ_SUFFIX" core-admin-read

# ----- Choice -----
check "key ref"           "$(inc_key INC-123)" 123
check "key ulid"          "$(inc_key EXAMPLE-INC-1)" example-inc-1
check "timeline path"     "$(timeline_file INC-7)" "$ZSE_SHIFT_STATE/inc-7.md"
check "choose bad"        "$(cmd_choose 'x;rm' 2>&1; echo "rc=$?")" $'zse-inc: \'x;rm\' is not an incident ID (INC-123, 123 or an ID)\nrc=2'
cmd_choose INC-42 >/dev/null
check "choose id"         "$(choice)" INC-42
check "resolve choice"    "$(resolve)" INC-42
cmd_choose none >/dev/null
check "resolve none"      "$(resolve)" ""
cmd_choose auto >/dev/null
check "choose auto"       "$([[ -e $ZSE_SHIFT_CACHE/incident.choice ]] && echo set || echo auto)" auto

# Auto: the open incident where you are lead (the list from the lookup).
mkdir -p "$I"
LIST_OUT='{"me":"U1","incidents":[
{"id":"EXAMPLE-INC-1","reference":"INC-9","name":"Other","severity":"sev2","status":"Investigating","url":"https://example.invalid/inc/9","roles":[{"role":"Incident Lead","user_id":"U2","user_name":"Ann"}]},
{"id":"EXAMPLE-INC-2","reference":"INC-8","name":"Mine","severity":"sev1","status":"Fixing","url":"https://example.invalid/inc/8","roles":[{"role":"Incident Lead","user_id":"U1","user_name":"Me"},{"role":"Communications","user_id":"U2","user_name":"Ann"}]}]}'
LIST_OUT=$(tr -d '\n' <<<"$LIST_OUT")
fetch_list
check "list tools"        "$(cut -d'|' -f5 "$CLAUDE_LOG")" "mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__incident_list"
check "list prompt"       "$(cut -d'|' -f8 "$CLAUDE_LOG")" "$(list_prompt)"
check "resolve lead"      "$(resolve)" INC-8
# No incident you lead: none.
jq -c '.incidents |= map(select(.reference == "INC-9"))' "$I/list.json" >"$I/l" && mv "$I/l" "$I/list.json"
check "resolve no lead"   "$(resolve)" ""
check "no incident"       "$(render | plain | head -n 1)" "no incident you lead"
check "no incident dim"   "$(render | head -n 1 | grep -c $'^\e\\[2m')" 1
cmd_choose none >/dev/null
check "none chosen"       "$(render | plain | head -n 1)" "no incident chosen"
cmd_choose auto >/dev/null
: >"$CLAUDE_LOG"

# ----- Caching: the list 5 min, the incident 60 s -----
fetch_list >/dev/null # back to INC-8 as yours
: >"$CLAUDE_LOG"
DETAIL_OUT='{"id":"EXAMPLE-INC-2","reference":"INC-8","name":"Mine","url":"https://example.invalid/inc/8","severity":"sev1","status":"Fixing","status_category":"active","reported_at":"2026-12-01T09:00:00Z","roles":[{"role":"Incident Lead","user":"Me"},{"role":"Communications Lead","user":"Ann"},{"role":"Operations","user":"Bob"}],"alerts":[{"title":"High error rate","status":"firing"}],"actions":[{"description":"Roll back","assignee":"Bob"}],"last_update_at":"2026-12-01T10:30:00.123+01:00","accounts":["acme-prod"]}'
refresh
check "detail first"      "$(calls)" 1
check "detail tools"      "$(cut -d'|' -f5 "$CLAUDE_LOG")" "mcp__claude_ai_incident_io__incident_show,mcp__claude_ai_incident_io__incident_update_list,mcp__claude_ai_incident_io__action_list"
check "detail prompt"     "$(cut -d'|' -f8 "$CLAUDE_LOG")" "$(detail_prompt INC-8)"
check "detail parse"      "$(jq -r '[.lead, .comms, .ops, .last_ts, .resolved] | @tsv' "$I/8.json")" "Me	Ann	Bob	$(ep 2026-12-01T09:30:00Z)	false"
ZSE_NOW=$((ZSE_NOW + 30)) refresh
check "detail cached 30s" "$(calls)" 1
ZSE_NOW=$((ZSE_NOW + 59)) refresh
check "detail cached 59s" "$(calls)" 1
ZSE_NOW=$((ZSE_NOW + 60)) refresh
check "detail after 60s"  "$(calls)" 2
check "list not again"    "$(grep -c incident_list "$CLAUDE_LOG")" 0
ZSE_NOW=$((ZSE_NOW + 300)) refresh
check "list after 5 min"  "$(grep -c incident_list "$CLAUDE_LOG")" 1
# A chosen incident: no list call.
cmd_choose INC-8 >/dev/null
: >"$CLAUDE_LOG"
rm -f "$I/list.json"
ZSE_NOW=$((ZSE_NOW + 3600)) refresh
check "chosen no list"    "$(grep -c incident_list "$CLAUDE_LOG")" 0
check "chosen detail"     "$(calls)" 1
# A bad answer keeps the old file.
DETAIL_OUT=ERROR
ZSE_NOW=$((ZSE_NOW + 7200)) refresh
check "detail keeps old"  "$(jq -r .reference "$I/8.json")" INC-8
cmd_choose auto >/dev/null

# ----- Update timer: 79 / 80 / 100 % of 30 min (sev1) -----
last=$(ep 2026-12-01T09:30:00Z)
check "pct 79"            "$(timer_pct "$last" 30 $((last + 1422)))" 79
check "pct 80"            "$(timer_pct "$last" 30 $((last + 1440)))" 80
check "pct 100"           "$(timer_pct "$last" 30 $((last + 1800)))" 100
check "colour 79"         "$(timer_color 79)" "$green"
check "colour 80"         "$(timer_color 80)" "$orange"
check "colour 99"         "$(timer_color 99)" "$orange"
check "colour 100"        "$(timer_color 100)" "$red"

# Render and the notification: once when it turns red.
set_current INC-8
check "timeline created"  "$(head -n 1 "$ZSE_SHIFT_STATE/inc-8.md")" "# Timeline INC-8"
ZSE_NOW=$((last + 1422)) out=$(render | plain)
check "render head"       "$(sed -n 2p <<<"$out")" "sev1 · Fixing · lead Me · comms Ann · ops Bob"
check "render timer 79"   "$(grep '^update timer' <<<"$out")" "update timer 23m of 30m (79 %)"
check "render alerts"     "$(grep -A1 '^alerts' <<<"$out" | tail -n1)" "  · High error rate [firing]"
check "render actions"    "$(grep -A1 '^open actions' <<<"$out" | tail -n1)" "  · Roll back — Bob"
check "render aws"        "$(grep '^aws' <<<"$out")" "aws (read, hint): acme-prod.core-admin-read — assume by hand in the shell"
check "timer orange"      "$(ZSE_NOW=$((last + 1440)) render | grep 'update timer' | grep -c $'\e\\[38;5;208m')" 1
check "no note before red" "$([[ -e $NOTE_LOG ]] && echo sent)" ""
check "timer red"         "$(ZSE_NOW=$((last + 1800)) render | grep 'update timer' | grep -c $'\e\\[31m')" 1
ZSE_NOW=$((last + 1900)) render >/dev/null
ZSE_NOW=$((last + 2000)) render >/dev/null
check "notified once"     "$(wc -l <"$NOTE_LOG" | tr -d ' ')" 1
check "notification"      "$(cat "$NOTE_LOG")" '-e display notification "Status update for INC 8 is due" with title "zse incident"'
# A new status update resets it: the next red notifies again.
jq -c --argjson t $((last + 1800)) '.last_ts = $t' "$I/8.json" >"$I/x" && mv "$I/x" "$I/8.json"
ZSE_NOW=$((last + 3700)) render >/dev/null
check "notified again"    "$(wc -l <"$NOTE_LOG" | tr -d ' ')" 2

# ----- Timeline -----
ZSE_NOW=$(ep 2026-12-01T10:05:00Z) timeline_add INC-8 "rolled back the deploy"
check "timeline line"     "$(tail -n 1 "$ZSE_SHIFT_STATE/inc-8.md")" "- 2026-12-01 10:05 UTC — rolled back the deploy"
ZSE_NOW=$(ep 2026-12-01T10:05:00Z) handle_key t <<<"error rate normal"
check "timeline key"      "$(tail -n 1 "$ZSE_SHIFT_STATE/inc-8.md")" "- 2026-12-01 10:05 UTC — error rate normal"
handle_key t <<<""
check "timeline empty"    "$msg" "nothing added"

# ----- Keys -----
handle_key u
check "draft no pane"     "$msg" "no Claude pane found: the prompt is on the clipboard"
check "draft prompt"      "$([[ $(cat "$tmp/clip") == "Draft a status update for incident INC-8"*"never post it"* ]] && echo 1)" 1
handle_key o
check "open url"          "$(cat "$tmp/open.log")" "open https://example.invalid/inc/8"
handle_key a <<<""
check "ask default"       "$(cat "$tmp/clip")" "Summarise the state of incident INC-8 and propose the next steps."
# i: the menu from the cached list; 1 chooses INC-9.
fetch_list >/dev/null
handle_key i <<<"1" >/dev/null
check "menu choose"       "$(choice)" INC-9
handle_key i <<<"a" >/dev/null
check "menu auto"         "$(choice)" ""
handle_key i <<<"n" >/dev/null
check "menu none"         "$(choice)" none
cmd_choose auto >/dev/null

# Changing the incident stops the old Claude (its pid file).
mkdir -p "$SESS_CACHE"
sleep 30 &
spid=$!
echo "$spid" >"$SESS_CACHE/shift-test.inc-claude.pid"
set_current INC-9
sleep 0.2
check "old claude stopped" "$(kill -0 "$spid" 2>/dev/null && echo running || echo stopped)" stopped
check "current changed"   "$(current)" INC-9
set_current INC-8

# ----- Resolve -----
jq -c '.status_category = "post-incident" | .resolved = true' "$I/8.json" >"$I/x" && mv "$I/x" "$I/8.json"
: >"$CLAUDE_LOG"
ZSE_NOW=$((ZSE_NOW + 999999)) refresh
check "resolved no call"  "$(grep -c incident_show "$CLAUDE_LOG")" 0
out=$(render | plain)
check "resolved text"     "$(grep '^resolved' <<<"$out")" "resolved. Ask Claude (left) for the post-mortem input: it writes $ZSE_SHIFT_STATE/inc-8-postmortem.md"
handle_key r
check "resolved dropped"  "$(resolve)" ""

# ----- No tool that writes -----
check "read tools only"   "$(grep -o 'mcp__[a-z_]*' "$tmp/all.log" 2>/dev/null | grep -vcE '__(incident_show|incident_update_list|action_list|incident_list|identity_show)$')" 0
check "prompts read only" "$([[ $(list_prompt) == "Read only; change nothing."* && $(detail_prompt X) == "Read only; change nothing."* ]] && echo 1)" 1

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
