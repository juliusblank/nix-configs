#!/usr/bin/env bash
# Unit checks for zse-radar.sh (no network, no Zellij: claude is a stub that
# records its arguments; nothing reaches incident.io).
# zse-notify is a stub too. Run: bash home/modules/zse_radar_test.sh
# (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export ZSE_SHIFT_STATE=$tmp/state/zse/shift ZSE_ONCALL_CACHE=$tmp/cache/zse/oncall
export ZELLIJ_SESSION_NAME=oncall-test JQ=jq ZSE_INC_SH=$here/zse-inc.sh
unset ZELLIJ ZSE_ONCALL_TEAMS ZSE_SOURCE
# A test work file, never ~/.config/zse/work.zsh. The map line first: the
# loader must read on past it.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_ONCALL_TEAMS='TEAM1 TEAM2'
WORK

ZSE_RADAR_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-radar.sh
source "$here/zse-radar.sh"
set +e

_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
CLAUDE_LOG=$tmp/claude.log
OUT=ERROR
claude() {
  local IFS='|'
  printf '%s\n' "$*" >>"$CLAUDE_LOG"
  printf '%s\n' "$OUT"
}
# zse-notify is a stub: one line per call, its arguments joined with `|`.
NOTE_LOG=$tmp/notify.log
zse_notify_stub() { local IFS='|'; printf '%s\n' "$*" >>"$NOTE_LOG"; }
ZSE_NOTIFY=zse_notify_stub
osascript() { echo "osascript must not run in tests" >&2; exit 2; }
alerter() { echo "alerter must not run in tests" >&2; exit 2; }
ZELLIJ_LOG=$tmp/zellij.log
zellij() { printf '%s\n' "$*" >>"$ZELLIJ_LOG"; return 1; }
open() { printf 'open %s\n' "$*" >>"$tmp/open.log"; }
pbcopy() { cat >"$tmp/clip"; }
clear() { :; }
tput() { echo 120; }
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

# ----- Work file and prompt -----
check "work teams"        "$TEAMS" "TEAM1 TEAM2"
check "prompt read only"  "$([[ $(radar_prompt X) == "Read only; change nothing."* ]] && echo 1)" 1
check "prompt teams"      "$([[ $(radar_prompt X) == *'page_size 50, team ["TEAM1","TEAM2"];'* ]] && echo 1)" 1
check "prompt no teams"   "$([[ $(TEAMS='' radar_prompt X) == *'page_size 50; alert_list'* ]] && echo 1)" 1

# ----- Urgency -----
urg() { jq -rn --arg s "$1" "$JQ_URG"' $s | urg'; }
check "urg sev1"          "$(urg 'SEV 1')" 0
check "urg P2"            "$(urg P2)" 2
check "urg critical"      "$(urg Critical)" 0
check "urg major"         "$(urg Major)" 1
check "urg minor"         "$(urg Minor)" 3
check "urg unknown"       "$(urg '')" 4

# ----- Fetch, cache, interval -----
OUT='{"me":"U1",
"pages":[
 {"id":"E1","title":"Disk full","status":"acked","priority":"High","created_at":"2026-12-01T09:00:00Z","url":"https://example.invalid/esc/1","incident":null},
 {"id":"E2","title":"API down","status":"triggered","priority":"High","created_at":"2026-12-01T09:57:00Z","url":"https://example.invalid/esc/2","incident":"INC-12"},
 {"id":"E3","title":"Old","status":"resolved","priority":"High","created_at":"2026-12-01T08:00:00Z","url":null,"incident":null}],
"incidents":[
 {"id":"I1","reference":"INC-11","name":"Slow search","severity":"sev3","status":"Investigating","created_at":"2026-12-01T08:00:00Z","url":"https://example.invalid/inc/11","roles":[{"role":"Incident Lead","user_id":"U2","user_name":"Ann"}]},
 {"id":"I2","reference":"INC-12","name":"API down","severity":"sev1","status":"Fixing","created_at":"2026-12-01T09:50:00Z","url":"https://example.invalid/inc/12","roles":[{"role":"Incident Lead","user_id":"U3","user_name":"Bob"}]},
 {"id":"I3","reference":"INC-13","name":"Queue lag","severity":"sev2","status":"Triage","created_at":"2026-12-01T09:30:00Z","url":"https://example.invalid/inc/13","roles":[{"role":"Incident Lead","user_id":"U2","user_name":"Ann"},{"role":"Operations","user_id":"U1","user_name":"Me"}]}],
"alerts":[
 {"id":"A1","title":"5xx rate","source":"Metrics","priority":"P2","created_at":"2026-12-01T09:40:00Z","url":"https://example.invalid/al/1","incident":null},
 {"id":"A2","title":"5xx rate","source":"Metrics","priority":"P1","created_at":"2026-12-01T09:45:00Z","url":"https://example.invalid/al/2","incident":null},
 {"id":"A3","title":"Latency","source":"Traces","priority":"P1","created_at":"2026-12-01T09:20:00Z","url":"https://example.invalid/al/3","incident":"INC-12"}]}'
OUT=$(tr -d '\n' <<<"$OUT")
refresh
check "first call"        "$(calls)" 1
check "tools"             "$(cut -d'|' -f5 "$CLAUDE_LOG")" "mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__escalation_list,mcp__claude_ai_incident_io__incident_list,mcp__claude_ai_incident_io__alert_list"
check "since 12h"         "$([[ $(cut -d'|' -f8 "$CLAUDE_LOG") == *'created_after "2026-11-30T22:00:00Z"'* ]] && echo 1)" 1
check "cached"            "$(jq -r '.at' "$ZSE_ONCALL_CACHE/radar.json")" "$ZSE_NOW"
ZSE_NOW=$((ZSE_NOW + 59)) refresh
check "on call 59s"       "$(calls)" 1
ZSE_NOW=$((ZSE_NOW + 60)) refresh
check "on call 60s"       "$(calls)" 2
mkdir -p "$ZSE_SHIFT_CACHE"
echo '{"sh":false,"rm":false,"oncall":false,"oncall_until":null}' >"$ZSE_SHIFT_CACHE/roles.json"
ZSE_NOW=$((ZSE_NOW + 359)) refresh
check "off call 299s"     "$(calls)" 2
ZSE_NOW=$((ZSE_NOW + 360)) refresh
check "off call 300s"     "$(calls)" 3
# A failed call keeps the data and marks it.
good=$OUT OUT=ERROR
ZSE_NOW=$((ZSE_NOW + 9999)) refresh
check "fail keeps data"   "$(jq -r '.pages | length' "$ZSE_ONCALL_CACHE/radar.json")" 3
check "fail marked"       "$([[ -e $ZSE_ONCALL_CACHE/radar.err ]] && echo 1)" 1
check "fail age red"      "$(render | tail -n 1 | grep -c $'\e\\[31mdata')" 1
OUT=$good
ZSE_NOW=$(ep 2026-12-01T10:00:00Z) fetch
check "ok clears mark"    "$([[ -e $ZSE_ONCALL_CACHE/radar.err ]] && echo 1)" ""

# ----- Rows: block order, sort, colours -----
mapfile -t r < <(rows <"$ZSE_ONCALL_CACHE/radar.json")
col() { cut -f "$1" <<<"${r[$2]}"; }
check "row count"         "${#r[@]}" 7
check "blocks"            "$(printf '%s\n' "${r[@]}" | cut -f1 | uniq | paste -sd' ' -)" "pages incidents firing"
check "page open first"   "$(col 2 0)/$(col 2 1)" "page/acked"
check "page text"         "$(col 3 0)" "⚑ API down · High · INC-12 · waiting"
check "resolved dropped"  "$(printf '%s\n' "${r[@]}" | grep -c Old)" 0
check "mine first"        "$(col 6 2)/$(col 2 2)" "INC-13/mine"
check "mine text"         "$(col 3 2)" "INC-13 sev2 · Queue lag · Triage · lead Ann · you: Operations"
check "sev order"         "$(col 6 3) $(col 6 4)" "INC-12 INC-11"
check "sev colours"       "$(col 2 3) $(col 2 4)" "u0 u2"
check "cooking first"     "$(col 2 5)/$(col 2 6)" "cooking/linked"
check "grouped"           "$(col 3 5)" "◆ Metrics · 5xx rate ×2 · P1 · cooking"
check "group start"       "$(col 4 5)" "$(ep 2026-12-01T09:40:00Z)"
check "linked text"       "$(col 3 6)" "· Traces · Latency · P1 → INC-12"
check "colour cooking"    "$(class_color cooking)" "$amber"
check "colour mine"       "$(class_color mine)" "$bold$red"

# ----- Render -----
rm -f "$ZSE_SHIFT_CACHE/roles.json"
out=$(render | plain)
check "render heads"      "$(grep -E '^(PAGES|INCIDENTS|FIRING)' <<<"$out" | paste -sd' ' -)" "PAGES (2) INCIDENTS (3) FIRING (2)"
check "render wait"       "$(grep -c '^> ⚑ API down · High · INC-12 · waiting 3m$' <<<"$out")" 1
check "render page blink" "$(render | grep 'API down · High' | grep -c $'\e\\[1m\e\\[5m\e\\[31m')" 1
check "render acked dim"  "$(render | grep 'Disk full' | grep -c $'\e\\[2m')" 1

# ----- Alerts: once per page, sev1/2 incidents -----
check "page alerted"      "$(grep -c 'API down · High · INC-12 · waiting' "$NOTE_LOG")" 1
check "page notify args"  "$(grep 'API down · High' "$NOTE_LOG")" "--sticky|--sound|--session|oncall-test|--title|zse on-call|--message|⚑ API down · High · INC-12 · waiting"
check "incident banner"   "$(grep 'INC-12 sev1' "$NOTE_LOG" | cut -d'|' -f1-4)" "--session|oncall-test|--title|zse on-call: incident"
check "acked no alert"    "$(grep -c 'Disk full' "$NOTE_LOG")" 0
check "sev1 alerted"      "$(grep -c 'INC-12 sev1' "$NOTE_LOG")" 1
check "sev2 alerted"      "$(grep -c 'INC-13 sev2' "$NOTE_LOG")" 1
check "sev3 quiet"        "$(grep -c 'INC-11' "$NOTE_LOG")" 0
n=$(wc -l <"$NOTE_LOG")
render >/dev/null
check "alert once"        "$(wc -l <"$NOTE_LOG")" "$n"

# ----- Tab name -----
rf=$ZSE_ONCALL_CACHE/rows.tsv
check "tab page"          "$(tab_name "$rf" "$ZSE_NOW")" "radar ⚑ page 3m"
jq -c '.pages = []' "$ZSE_ONCALL_CACHE/radar.json" >"$tmp/x" && rows <"$tmp/x" >"$rf"
check "tab mine"          "$(tab_name "$rf" "$ZSE_NOW")" "radar 🔥 INC-13"
jq -c '.pages = [] | .incidents |= map(select(.id != "I3"))' "$ZSE_ONCALL_CACHE/radar.json" >"$tmp/x" && rows <"$tmp/x" >"$rf"
check "tab sev1"          "$(tab_name "$rf" "$ZSE_NOW")" "radar 🔥 INC-12"
jq -c '.pages = [] | .incidents = []' "$ZSE_ONCALL_CACHE/radar.json" >"$tmp/x" && rows <"$tmp/x" >"$rf"
check "tab cooking"       "$(tab_name "$rf" "$ZSE_NOW")" "radar ◆ 1 cooking"
jq -c '.pages = [] | .incidents = [] | .alerts = []' "$ZSE_ONCALL_CACHE/radar.json" >"$tmp/x" && rows <"$tmp/x" >"$rf"
check "tab calm"          "$(tab_name "$rf" "$ZSE_NOW")" "radar"
echo '{"oncall":false}' >"$ZSE_SHIFT_CACHE/roles.json"
check "tab not on call"   "$(tab_name "$rf" "$ZSE_NOW")" "radar (not on call)"
check "render not on call" "$(render | plain | head -n 1)" "not on call — the radar refreshes every 5 min"
rows <"$ZSE_ONCALL_CACHE/radar.json" >"$rf"
check "page beats off"    "$(tab_name "$rf" "$ZSE_NOW")" "radar ⚑ page 3m"
rm -f "$ZSE_SHIFT_CACHE/roles.json"

# ----- Keys -----
render >/dev/null
sel=0
handle_key o
check "open"              "$(cat "$tmp/open.log")" "open https://example.invalid/esc/2"
# L on the page row: its incident becomes the incident tab's choice.
handle_key L
check "L choice"          "$(cat "$ZSE_SHIFT_CACHE/incident.choice")" INC-12
check "L switch"          "$(tail -n 1 "$ZELLIJ_LOG")" "action go-to-tab 2"
handle_key j
handle_key L
check "L none"            "$msg" "no incident on this row"
handle_key j
handle_key j
handle_key L
check "L incident row"    "$(cat "$ZSE_SHIFT_CACHE/incident.choice")" INC-12
handle_key a
check "ask no pane"       "$msg" "no Claude pane found: the prompt is on the clipboard"
check "ask prompt"        "$(cat "$tmp/clip")" "Read only; change nothing and post nothing. From the on-call radar (incidents): INC-12 sev1 · API down · Fixing · lead Bob (https://example.invalid/inc/12). What is it, how urgent is it, and what should I check first?"
for _ in 1 2 3 4 5 6 7 8 9; do handle_key j; done
check "cursor stops"      "$sel" 6
handle_key r
check "r drops cache"     "$([[ -e $ZSE_ONCALL_CACHE/radar.json ]] && echo kept || echo gone)" gone

# ----- No tool that writes -----
check "read tools only"   "$(grep -o 'mcp__[a-z_]*' "$CLAUDE_LOG" | grep -vcE '__(identity_show|escalation_list|incident_list|alert_list)$')" 0

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
