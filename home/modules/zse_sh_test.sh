#!/usr/bin/env bash
# Unit checks for zse-sh.sh / zse-sh.jq (no Zellij, no network: claude,
# zellij, open and osascript are stubs; nothing reaches incident.io, Slack
# or Linear). Run: bash home/modules/zse_sh_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export ZSE_REQ_DIR=$tmp/cache/zse/requests
export ZSE_SH_JQ=$here/zse-sh.jq ZSE_RELEASE_JQ=$here/zse-release.jq ZSE_TIPS_ROOT=$tmp/tips ZSE_TIPS_REPO=$here/zse-tips
export JQ=jq ZELLIJ_SESSION_NAME=shift-test TZ=UTC
unset ZELLIJ ZSE_SOURCE ZSE_REQ_SH_CHANNEL "${!ZSE_SH_@}"
export ZSE_SH_JQ=$here/zse-sh.jq
mkdir -p "$ZSE_SHIFT_CACHE/sh" "$ZSE_REQ_DIR" "$ZSE_TIPS_ROOT/support"
# A test work file with example values, never ~/.config/zse/work.zsh. The
# map line first: the loader must read on past it.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_REQ_SH_CHANNEL='#support'
ZSE_SH_SLACK_QUERIES=('<!subteam^S0EXAMPLE1>' 'in:#example-ops')
ZSE_SH_TEAM_SLACK_IDS=(UTEAM1 UTEAM2)
ZSE_SH_DONE_EMOJI=(white_check_mark example-done)
ZSE_SH_INC_TEAMS=(TEAMA TEAMB)
ZSE_SH_ALERT_PRIORITY=PRIOURGENT
ZSE_SH_LINEAR_TEAM=Example ZSE_SH_LINEAR_VIEW='Example SLA'
ZSE_SH_TRIAGE_LABELS=('CI Flake' 'AWS Cost' 'Type: Request')
WORK

ZSE_SH_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-sh.sh
source "$here/zse-sh.sh"
set +e

_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
CLAUDE_LOG=$tmp/claude.log
# The stub: one line per call, the arguments separated by " | "; answers
# from $tmp/answer.<first word of the tool list>.
claude() {
  local IFS='|'
  local a="$*"
  printf '%s\n' "${a//$'\n'/ }" >>"$CLAUDE_LOG"
  case $* in
    *escalation_list*) cat "$tmp/answer.inc" 2>/dev/null ;;
    *slack_search*) cat "$tmp/answer.req" 2>/dev/null ;;
    *list_issues*) cat "$tmp/answer.triage" 2>/dev/null ;;
  esac
}
ZELLIJ_LOG=$tmp/zellij.log
zellij() { printf '%s\n' "$*" >>"$ZELLIJ_LOG"; }
open() { printf 'open %s\n' "$*" >>"$tmp/open.log"; }
pbcopy() { cat >/dev/null; }
NOTIFY_LOG=$tmp/notify.log
osascript() { printf '%s\n' "${*: -1}" >>"$NOTIFY_LOG"; }
clear() { :; }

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
export ZSE_NOW
ZSE_NOW=$(ep 2026-12-01T10:00:00Z) # Tuesday

# ----- Work file -----
check "work channel"      "$SH_CHANNEL" "#support"
check "work queries"      "$(req_queries | paste -sd'|' -)" "<!subteam^S0EXAMPLE1>|in:#example-ops|in:#support"
check "work arrays"       "$TEAM_IDS/$DONE_EMOJI" $'UTEAM1\nUTEAM2/white_check_mark\nexample-done'
check "work labels"       "$(jq -c .labels <<<"$(cfg_json)")" '["CI Flake","AWS Cost","Type: Request"]'
check "work done"         "$(jq -c .done <<<"$(cfg_json)")" '["white_check_mark","example-done"]'
check "work linear"       "$LINEAR_TEAM/$LINEAR_VIEW" "Example/Example SLA"
check "week0"             "$(iso "$(week0 "$ZSE_NOW")")" "2026-11-30T00:00:00Z"

# ----- Prompts: read only, the tools of each source -----
p=$(inc_prompt "$ZSE_NOW")
check "inc prompt teams"  "$(grep -c 'team_part_of \["TEAMA","TEAMB"\]' <<<"$p")" 1
check "inc prompt missed" "$(grep -c 'created_after "2026-11-30T00:00:00Z"' <<<"$p")" 1
check "inc prompt alert"  "$(grep -c 'priority \["PRIOURGENT"\]' <<<"$p")" 1
check "inc prompt ro"     "$(grep -c 'Never acknowledge' <<<"$p")" 1
p=$(req_prompt "$ZSE_NOW")
check "req prompt"        "$(grep -c -- '- filters `in:#support after:2026-11-29`, no keywords' <<<"$p")" 1
check "req prompt group"  "$(grep -c -- '- filters `after:2026-11-29`, keywords `\["<!subteam^S0EXAMPLE1>"\]`' <<<"$p")" 1
check "req prompt filter" "$(grep -c -- '- filters `in:#example-ops after:2026-11-29`, no keywords' <<<"$p")" 1
check "req prompt pages"  "$(grep -c -- 'at most 10 pages per search' <<<"$p")" 1

# ----- Fetch: the stub answers, the cache, the allow-lists -----
cat >"$tmp/answer.inc" <<'JSON'
Here you go:
{"me":"UME","pages":[
 {"id":"E1","title":"Disk full","status":"triggered","urgency":"Urgent","created_at":"2026-12-01T09:58:00Z","url":"https://example.invalid/e1"},
 {"id":"E2","title":"Queue slow","status":"triggered","urgency":"In hours","created_at":"2026-12-01T09:57:00Z","url":"https://example.invalid/e2"},
 {"id":"E3","title":"Old one","status":"acked","urgency":"Urgent","created_at":"2026-12-01T08:00:00Z","url":""}],
 "missed":[{"id":"M1","title":"Night page","status":"expired","urgency":"In hours","created_at":"2026-11-30T23:00:00Z","url":"https://example.invalid/m1"},
 {"id":"M0","title":"Last week","status":"expired","urgency":"In hours","created_at":"2026-11-28T23:00:00Z","url":""}],
 "incidents":[
 {"id":"I3","reference":"INC-3","name":"Slow API","status":"Investigating","status_category":"active","severity":"P3","created_at":"2026-12-01T07:00:00Z","url":"https://example.invalid/i3","lead_id":"UX"},
 {"id":"I1","reference":"INC-1","name":"Outage","status":"Fixing","status_category":"active","severity":"P1","created_at":"2026-12-01T09:00:00Z","url":"https://example.invalid/i1","lead_id":"UX"},
 {"id":"I9","reference":"INC-9","name":"New thing","status":"Triage","status_category":"triage","severity":null,"created_at":"2026-12-01T09:30:00Z","url":"https://example.invalid/i9","lead_id":"UME"},
 {"id":"I0","reference":"INC-0","name":"All down","status":"Fixing","status_category":"active","severity":"P0","created_at":"2026-12-01T09:50:00Z","url":"https://example.invalid/i0","lead_id":"UX"},
 {"id":"I5","reference":"INC-5","name":"Done","status":"Post-incident","status_category":"post-incident","severity":"P2","created_at":"2026-11-30T09:00:00Z","url":"https://example.invalid/i5","lead_id":"UX"}],
 "alerts":[{"id":"A1","title":"Error rate","created_at":"2026-12-01T09:40:00Z","url":"https://example.invalid/a1"}]}
JSON
printf '%s\n' '{"items":[
 {"ts":"1796097600.000100","channel":"#support","from":"Ann","from_id":"U1","bot":false,"text":"Can someone grant access to the example bucket","permalink":"https://example.invalid/s1","reactions":[],"reply_user_ids":[]},
 {"ts":"1796118600.000200","channel":"#dev","from":"Bob","from_id":"U2","bot":false,"text":"@example-support please review https://github.com/example-org/example-services/pull/7","permalink":"https://example.invalid/s2","reactions":[],"reply_user_ids":[]},
 {"ts":"1796117400.000300","channel":"#ops","from":"Monitor","from_id":"B1","bot":true,"text":"Lambda errors high","permalink":"https://example.invalid/s3","reactions":["example-done"],"reply_user_ids":[]},
 {"ts":"1796116500.000400","channel":"#support","from":"Cy","from_id":"U3","bot":false,"text":"How do I rotate a key?","permalink":"https://example.invalid/s4","reactions":[],"reply_user_ids":["U3","UTEAM2"]},
 {"ts":"1796118000.000500","channel":"#support","from":"Di","from_id":"U4","bot":false,"text":"Where is the runbook page?","permalink":"https://example.invalid/s5","reactions":[],"reply_user_ids":["U4","U9"]}]}' >"$tmp/answer.req"
printf '%s\n' '{"issues":[
 {"identifier":"EX-1","title":"Flaky test","url":"https://example.invalid/ex1","labels":["CI Flake"],"status":"Todo","statusType":"unstarted","createdAt":"2026-11-20T10:00:00Z","slaBreachesAt":"2026-11-30T10:00:00Z","slaHighRiskAt":"2026-11-29T10:00:00Z"},
 {"identifier":"EX-2","title":"Cost spike","url":"https://example.invalid/ex2","labels":["AWS Cost"],"status":"Todo","statusType":"unstarted","createdAt":"2026-11-25T10:00:00Z","slaBreachesAt":"2026-12-03T10:00:00Z","slaHighRiskAt":"2026-12-01T09:00:00Z"},
 {"identifier":"EX-3","title":"Old flake","url":"https://example.invalid/ex3","labels":["CI Flake"],"status":"Todo","statusType":"unstarted","createdAt":"2026-11-10T10:00:00Z","slaBreachesAt":"2026-11-20T10:00:00Z","slaHighRiskAt":null},
 {"identifier":"EX-4","title":"Closed","url":"","labels":["CI Flake"],"status":"Done","statusType":"completed","createdAt":"2026-11-10T10:00:00Z","slaBreachesAt":"2026-11-20T10:00:00Z","slaHighRiskAt":null},
 {"identifier":"EX-5","title":"Access","url":"https://example.invalid/ex5","labels":["Type: Request"],"status":"Reviewing","statusType":"started","createdAt":"2026-11-28T10:00:00Z","slaBreachesAt":null,"slaHighRiskAt":null}]}' >"$tmp/answer.triage"
for s in inc req triage; do fetch "$s"; done
check "fetch inc"         "$(jq -r .me "$D/inc.json")" UME
check "fetch req"         "$(jq '.items | length' "$D/req.json")" 5
check "fetch triage"      "$(jq '.issues | length' "$D/triage.json")" 5
check "tools inc"         "$(grep escalation_list "$CLAUDE_LOG" | cut -d'|' -f5)" "mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__escalation_list,mcp__claude_ai_incident_io__incident_list,mcp__claude_ai_incident_io__alert_list"
check "tools req"         "$(grep slack_search "$CLAUDE_LOG" | cut -d'|' -f5)" "mcp__claude_ai_Slack__slack_search_public_and_private,mcp__claude_ai_Slack__slack_read_thread"
check "tools triage"      "$(grep list_issues "$CLAUDE_LOG" | cut -d'|' -f5)" "mcp__claude_ai_Linear__list_issues"
check "model haiku"       "$(cut -d'|' -f2,3 "$CLAUDE_LOG" | sort -u)" "--model|haiku"
check "no write tools"    "$(grep -ciE 'send_message|_create|_update|_respond|_resolve|_manage|save_|_ack' "$CLAUDE_LOG")" 0
# A failed call keeps the old answer and records the reason.
echo "ERROR: not authorised" >"$tmp/answer.triage"
fetch triage
check "fetch error kept"  "$(jq '.issues | length' "$D/triage.json")/$(cat "$D/triage.error")" "5/ERROR: not authorised"
check "due fresh"         "$(src_due inc && echo due)" ""
check "due later"         "$(ZSE_NOW=$((ZSE_NOW + 60)) src_due inc && echo due)" due
check "due req 5 min"     "$(ZSE_NOW=$((ZSE_NOW + 60)) src_due req && echo due)" ""
check "due off"           "$(LINEAR_TEAM="" src_due triage && echo due)" ""

# The picker's SH rows (requests view): one PR review, one reviewed.
printf '%s\n' '[{"url":"https://github.com/example-org/example-services/pull/7","title":"Fix the thing","source":"sh","from":"Bob","at":"2026-12-01T09:00:00Z","reviewed":null},
 {"url":"https://github.com/example-org/example-services/pull/8","title":"Reviewed","source":"sh","from":"Eve","at":"2026-12-01T08:00:00Z","reviewed":"2026-12-01T08:30:00Z"},
 {"url":"https://github.com/example-org/example-services/pull/9","title":"DM","source":"dm","from":"Fay","at":"2026-12-01T08:00:00Z","reviewed":null}]' >"$ZSE_REQ_DIR/slack.json"

# ----- Rows: priority order and colours -----
echo '{"sh":true,"rm":false,"rm_name":"Someone","sh_names":["Me"],"until":"2026-12-07T09:00:00Z"}' >"$ZSE_SHIFT_CACHE/roles.json"
load_rows
order=$(printf '%s\n' "${rows[@]}" | awk -F'\t' '{print $1, substr($4, 1, 40), $7}')
check "row order"         "$order" "10 Page (urgent): Disk full rb
11 Page (in-hours, 2m left): Queue slow yb
20 INC-0 P0 Fixing: All down rb
21 INC-1 P1 Fixing: Outage rk
23 INC-9 Triage: New thing (you lead, no se r
24 INC-3 P3 Investigating: Slow API o
25 Urgent alert without an incident: Error  rd
30 Missed page: Night page y
40 access: Ann in #support: Can someone gra y
40 pr-review: Bob: Fix the thing w
40 question: Di in #support: Where is the r w
50 SLA breached: EX-3 Old flake [CI Flake] r
50 SLA breached: EX-1 Flaky test [CI Flake] r
51 SLA high risk: EX-2 Cost spike [AWS Cost o
60 Reviewing: EX-5 Access [Type: Request] g
60 INC-5 P2 Post-incident: Done g
80 done · question: Cy in #support: How do  g
80 done · ops-alert: Monitor in #ops: Lambd g
95 triage: not authorised g"
style() { printf '%s\n' "${rows[@]}" | awk -F'\t' -v t="$1" 'index($4, t) {print $7; exit}'; }
check "style alert dim"   "$(style 'Error rate')" rd
check "style triage lead" "$(style 'New thing')" r
check "style req age"     "$(style 'grant acc')" y
check "style req new"     "$(style 'runbook page')" w
check "style pr picker"   "$(style 'Fix the thing')" w
check "pr dedup"          "$(printf '%s\n' "${rows[@]}" | grep -c 'pull/7')" 1
check "class triage"      "$(printf '%s\n' "${rows[@]}" | awk -F'\t' '$1 == 51 {print $3}')" triage-aws-cost
check "triage counts"     "$(jq -r --argjson cfg "$(cfg_json)" "$(jlib) triage_counts(sh_cfg(\$cfg); .)" "$D/triage.json")" "CI Flake 2 · AWS Cost 1 · Type: Request 1"
# In-hours page past its 5 minutes.
check "inhours expiring"  "$(ZSE_NOW=$(ep 2026-12-01T10:03:00Z) load_rows; printf '%s\n' "${rows[1]}" | cut -f4)" "Page (in-hours, expiring): Queue slow"
check "next action"       "$(next_action)" "Page (urgent): Disk full"

# ----- Notifications: once per item, only during your shift -----
: >"$NOTIFY_LOG"
notify_new
check "notify first"      "$(paste -sd'|' "$NOTIFY_LOG")" "Page (urgent): Disk full|Page (in-hours, 2m left): Queue slow|INC-0 P0 Fixing: All down|INC-1 P1 Fixing: Outage|pr-review: Bob: Fix the thing|question: Di in #support: Where is the runbook page?"
notify_new
check "notify once"       "$(wc -l <"$NOTIFY_LOG" | tr -d ' ')" 6
rm -f "$ZSE_SHIFT_CACHE/notified"
echo '{"sh":false,"rm":false,"rm_name":"Someone","sh_names":["Alex Example","Sam Example"],"until":"2026-12-07T09:00:00Z"}' >"$ZSE_SHIFT_CACHE/roles.json"
: >"$NOTIFY_LOG"
notify_new
check "notify not SH"     "$(wc -l <"$NOTIFY_LOG" | tr -d ' ')" 0

# ----- Locked keys when not SH -----
: >"$ZELLIJ_LOG"
sel=0
msg=""; handle_key a
check "not SH a locked"   "$msg" "Not SH — SH now: Alex Example, Sam Example"
check "not SH no prompt"  "$(cat "$ZELLIJ_LOG")" ""
check "not SH hint"       "$(key_hints | plain)" "j/k o L 🔒 a v y d x r q"
check "not SH interval"   "$(src_interval inc)" 300
out=$(render 2>&1 | plain)
check "not SH header"     "$(head -n1 <<<"$out")" "not your shift — SH: Alex Example, Sam Example"
rm -f "$ZSE_SHIFT_CACHE/roles.json"
check "no roles = SH"     "$(is_sh && echo yes)" yes
check "SH hint"           "$(key_hints | plain)" "j/k o L a v y d x r q"
check "SH interval"       "$(src_interval inc)" 60

# ----- L: lead the incident on the cursor -----
INC_LOG=$tmp/inc.log
fake_inc() { printf '%s\n' "$*" >>"$INC_LOG"; }
fake_inc_fail() { echo "zse: unknown command 'incident'"; echo "more"; return 2; }
load_rows
sel=3
: >"$ZELLIJ_LOG"
ZSE_SH_INCIDENT_CMD=fake_inc handle_key L
check "L calls command"   "$(cat "$INC_LOG")" "INC-1"
check "L goes to tab"     "$(cat "$ZELLIJ_LOG")" "action go-to-tab-name incident"
: >"$ZELLIJ_LOG"
ZSE_SH_INCIDENT_CMD=fake_inc_fail handle_key L
check "L failure line"    "$(plain <<<"$msg")" "zse shift incident INC-1 failed: zse: unknown command 'incident'"
check "L failure no tab"  "$(cat "$ZELLIJ_LOG")" ""
sel=0
ZSE_SH_INCIDENT_CMD=fake_inc handle_key L
check "L wrong row"       "$msg/$(wc -l <"$INC_LOG" | tr -d ' ')" "L: only on an incident row/1"

# ----- Missed page leaves the list once opened -----
sel=$(printf '%s\n' "${rows[@]}" | awk -F'\t' '$3 == "missed-page" {print NR - 1; exit}')
handle_key o
check "o opens"           "$(tail -n1 "$tmp/open.log")" "open https://example.invalid/m1"
load_rows
check "missed seen"       "$(printf '%s\n' "${rows[@]}" | grep -c 'Missed page')" 0

# ----- Tips selection -----
sel=0
write_tip
check "tip top"           "$(cut -f1 "$ZSE_SHIFT_CACHE/shift-test.support.tip")" page
handle_key j; handle_key j
write_tip
check "tip selected"      "$(cut -f1 "$ZSE_SHIFT_CACHE/shift-test.support.tip")" incident
for _ in $(seq 40); do handle_key j; done
check "sel clamps"        "$sel" "$((${#rows[@]} - 1))"
check "tip repo"          "$(tip_path support example.md)" "$here/zse-tips/support/example.md"
printf '# mine\n' >"$ZSE_TIPS_ROOT/support/page.md"
check "tip yours"         "$(tip_path support page.md)" "$ZSE_TIPS_ROOT/support/page.md"

# ----- Cover keys (zse-shift-cover is a stub) -----
cat >"$ZSE_SHIFT_CACHE/covers.json" <<'JSON'
{"at":"2026-12-01T09:58:00Z","items":[
 {"id":"CR1","schedule_id":"S1","role":"sh","start_at":"2026-12-01T13:00:00Z","end_at":"2026-12-01T17:00:00Z","requester":"Ann","state":"created","me_as":"candidate","message":""},
 {"id":"CR2","schedule_id":"S1","role":"sh","start_at":"2026-12-02T08:00:00Z","end_at":"2026-12-03T08:00:00Z","requester":"Me","state":"created","me_as":"requester","message":""}]}
JSON
COVER_LOG=$tmp/cover.log
fake_cover() { printf '%s\n' "$*" >>"$COVER_LOG"; }
COVER=fake_cover
load_rows
sel=$(printf '%s\n' "${rows[@]}" | awk -F'\t' '$3 == "cover-request" {print NR - 1; exit}')
check "cover row"         "$(printf '%s\n' "${rows[$sel]}" | cut -f1,4,7)" $'29\tCover request from Ann (SH Tue 13:00–17:00)\tr'
handle_key y <<<k >/dev/null
handle_key d <<<k >/dev/null
check "cover y d"         "$(paste -sd'|' "$COVER_LOG")" "accept CR1|decline CR1"
handle_key x <<<k >/dev/null
check "cover x wrong row" "$msg" "x: only on your own cover request row"
sel=$(printf '%s\n' "${rows[@]}" | awk -F'\t' '$3 == "cover-own" {print NR - 1; exit}')
handle_key x <<<k >/dev/null
handle_key v <<<k >/dev/null
check "cover x v"         "$(sed -n '3,4p' "$COVER_LOG" | paste -sd'|' -)" "cancel CR2|request"

# ----- Render (smoke test) and the tab name -----
: >"$ZELLIJ_LOG"
ZELLIJ=1
sel=0
out=$(render 2>&1 | plain)
check "render triage"     "$(grep -c '^triage CI Flake 2 · AWS Cost 1 · Type: Request 1' <<<"$out")" 1
check "render top"        "$(grep -m1 '^> ' <<<"$out" | sed 's/  [0-9].*//')" "> Page (urgent): Disk full"
check "render no errors"  "$(grep -ci 'jq: error\|syntax error' <<<"$out")" 0
render >/dev/null 2>&1
check "tab name"          "$(grep rename-tab "$ZELLIJ_LOG" | tail -n1)" "action rename-tab support ⚠ Page (urgent): Disk full"
unset ZELLIJ

# Without the work values: only incident.io, no Slack or Linear calls.
check "off req"           "$(SLACK_QUERIES="" SH_CHANNEL="" src_enabled req && echo on)" ""
check "off triage"        "$(LINEAR_TEAM="" src_enabled triage && echo on)" ""

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
