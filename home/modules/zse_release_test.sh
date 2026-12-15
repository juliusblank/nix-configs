#!/usr/bin/env bash
# Unit checks for zse-release.sh / zse-release.jq (no Zellij, no network:
# gh is a stub that records its arguments and never runs).
# Run: bash home/modules/zse_release_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state or cache.
export XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state ZSE_SHIFT_CACHE=$tmp/cache/zse/shift
export ZSE_RELEASE_JQ=$here/zse-release.jq ZSE_TIPS_ROOT=$tmp/tips ZSE_TIPS_REPO=$here/zse-tips JQ=jq ZELLIJ_SESSION_NAME=shift-test
unset ZELLIJ ZSE_SOURCE "${!ZSE_REL_@}"
mkdir -p "$ZSE_SHIFT_CACHE/gh" "$ZSE_SHIFT_CACHE/pages" "$ZSE_SHIFT_CACHE/jobs" "$ZSE_TIPS_ROOT/release"
# A test work file with example values, never ~/.config/zse/work.zsh. The
# map line first: the loader must read on past it.
export ZSE_WORK_CONFIG=$tmp/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_REPO_SHORT[example-services]=svc
ZSE_REL_WS_REPO=example-org/example-services ZSE_REL_CP_REPO=example-org/example-platform
ZSE_REL_INFRA_REPO=example-org/example-infra ZSE_REL_PIPE_REPO=example-org/example-pipeline
ZSE_REL_PAGES_URL=https://example.invalid/pipeline/ ZSE_REL_NOTION_DB=https://example.invalid/releases
ZSE_REL_WF_SCHEDULER=release-scheduler.yaml ZSE_REL_WF_TAG_CI=tag-ci.yaml ZSE_REL_WF_FLEET=fleet-deploy.yaml
ZSE_REL_WF_QA_GATE=qa-gate.yaml ZSE_REL_WF_CP=cp-deploy.yaml ZSE_REL_WF_INFRA=infra-deploy.yaml
ZSE_REL_E2E_LABEL=release-e2e ZSE_REL_QA_CHECK='QA Check'
ZSE_REL_DAYS=1234 ZSE_REL_TAG_AT=05:00 ZSE_REL_CANARY_AT=06:00 ZSE_REL_FULL_AT=09:00 ZSE_REL_CUTOFF=17:00
ZSE_REL_SVC_TZ=Europe/Paris ZSE_REL_SVC_HOURS=08:00-18:00 ZSE_REL_SVC_FRI=08:00-14:00
ZSE_REL_INFRA_TZ=UTC ZSE_REL_INFRA_HOURS=07:00-16:00 ZSE_REL_INFRA_FRI=07:00-11:00
ZSE_REL_FREEZE_FROM=2026-12-20 ZSE_REL_FREEZE_TO=2027-01-05
WORK
# Your log signatures (the repo's example list is the fallback).
printf '%s\n' '# class<TAB>glob' $'lambda-storage-full\tCode storage limit exceeded' \
  $'layer-upload-failure\tupload-layers' $'stuck-stg-module-op\tManual intervention required' \
  $'fleet-rollout-halted\tworkspace upgrades failed' $'fleet-rollout-halted\tStopping further processing' \
  $'iam-role-limit\trole gate*failed' >"$ZSE_TIPS_ROOT/release/signatures.tsv"

ZSE_RELEASE_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-release.sh
source "$here/zse-release.sh"
set +e

# Stubs: no real gh, zellij, open, pbcopy, osascript, claude.
_no_timeout() { shift; "$@"; }
TIMEOUT=_no_timeout
GH_LOG=$tmp/gh.log
gh() { printf '%s\n' "$*" >>"$GH_LOG"; [[ $1 == run && $2 == view ]] && printf '%s\n' "${GH_ATTEMPT:-1}"; return 0; }
zellij() { :; }
open() { printf 'open %s\n' "$*" >>"$tmp/open.log"; }
pbcopy() { cat >/dev/null; }
osascript() { echo "osascript must not run in tests" >&2; exit 2; }
claude() { echo "claude must not run in tests" >&2; exit 2; }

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

tue10=$(ep 2026-12-01T10:00:00Z) # Tuesday
fri13=$(ep 2026-12-04T13:00:00Z)
sat10=$(ep 2026-12-05T10:00:00Z)
xmas=$(ep 2026-12-24T10:00:00Z)

# ----- Work file -----
check "work repo"         "$WS $TS $INFRA $PIPE" "example-org/example-services example-org/example-platform example-org/example-infra example-org/example-pipeline"
check "work workflow"     "$WF_SCHED $WF_INFRA $QA_CHECK" "release-scheduler.yaml infra-deploy.yaml QA Check"
check "work cfg"          "$(jq -c '[.ws, .days, .tag, .full, .soak]' <<<"$CFG")" '["example-org/example-services","1234",300,540,3600]'
check "work missing none" "$(missing_settings)" ""
check "work missing"      "$(WS="" TS="" missing_settings)" "ZSE_REL_WS_REPO ZSE_REL_CP_REPO"

# ----- Time -----
check "dow tue"           "$(dow "$tue10")"                 2
check "dow sat"           "$(dow "$sat10")"                 6
check "day0"              "$(day0 "$tue10")"                "$(ep 2026-12-01T00:00:00Z)"
check "dur m"             "$(dur 600)"                      10m
check "dur h"             "$(dur 18720)"                    5h12m
check "dur days"          "$(dur 200000)"                    2d
check "dur negative"      "$(dur -5)"                       0m
check "poll in hours"     "$(poll_interval "$tue10")"       60
check "poll evening"      "$(poll_interval "$(ep 2026-12-01T18:00:00Z)")" 300
check "poll saturday"     "$(poll_interval "$sat10")"       300
check "poll before"       "$(poll_interval "$(ep 2026-12-01T05:59:00Z)")" 300
check "infra open"        "$(infra_window "$tue10")"        "open 16:00"
check "infra fri closed"  "$(infra_window "$fri13")"        closed
check "infra fri open"    "$(infra_window "$(ep 2026-12-04T07:00:00Z)")" "open 11:00"
check "infra freeze"      "$(infra_window "$xmas")"         "freeze 2027-01-05"
check "infra freeze end"  "$(infra_window "$(ep 2027-01-06T07:00:00Z)")" "open 16:00"
check "infra no freeze"   "$(FREEZE_FROM="" infra_window "$(ep 2026-12-22T10:00:00Z)")" "open 16:00"
# Paris is UTC+1 in winter: 10:00 UTC = 11:00 Paris; Fri 12:30 UTC = 13:30.
check "services open"     "$(services_window "$tue10")"     "open 18:00"
check "services fri"      "$(services_window "$(ep 2026-12-04T12:30:00Z)")" "open 14:00"
check "services fri late" "$(services_window "$(ep 2026-12-04T13:30:00Z)")" closed
check "services early"    "$(services_window "$(ep 2026-12-01T06:30:00Z)")" closed
check "services fri off"  "$(SVC_FRI=closed services_window "$(ep 2026-12-04T09:00:00Z)")" closed

soak=$(ep 2026-12-01T10:30:00Z)
line=$(clock_line "$tue10" v2026-12-01 success success schedule "$soak" none "" | plain)
check "clock tag"         "$([[ $line == *"tag 05:00 ✓ v2026-12-01"* ]] && echo 1)" 1
check "clock soak"        "$([[ $line == *"soak until 10:30"* ]] && echo 1)" 1
check "clock cut-off"     "$([[ $line == *"cut-off 17:00 (7h00m left)"* ]] && echo 1)" 1
check "clock zone"        "$([[ $line == *"10:00 UTC / 11:00 Paris"* ]] && echo 1)" 1
check "clock utc only"    "$(SVC_TZ=UTC clock_line "$tue10" "" none none "" "" none "" | plain | sed -n 1p | cut -c1-24)" "Tue 01 Dec 10:00 UTC · t"
check "clock windows"     "$(sed -n 2p <<<"$line")" "windows: services open to 18:00 Paris · infra open to 16:00 UTC"
check "clock manual"      "$([[ $(clock_line "$tue10" "" none failure workflow_dispatch "" none "" | plain) == *"canary 06:00 ✗ manual"* ]] && echo 1)" 1
check "clock weekend"     "$([[ $(clock_line "$sat10" "" none none "" "" none "" | plain) == *"no base release today"* ]] && echo 1)" 1

check "full before soak"  "$(full_allowed "$tue10" "$soak" | tr -d "\n"; echo " rc=${PIPESTATUS[0]}")" "the soak runs until 10:30 UTC rc=1"
check "full no canary"    "$(full_allowed "$tue10" "" | tr -d "\n"; echo " rc=${PIPESTATUS[0]}")" "no successful canary today (soak end unknown) rc=1"
check "full after cut"    "$(full_allowed "$(ep 2026-12-01T17:05:00Z)" "$soak" | tr -d "\n"; echo " rc=${PIPESTATUS[0]}")" "after the 17:00 UTC cut-off rc=1"
check "full ok"           "$(full_allowed "$(ep 2026-12-01T11:00:00Z)" "$soak"; echo "rc=$?")" "rc=0"

# ----- Commands -----
check "cmd canary"        "$(dispatch_cmd canary | paste -sd' ' -)" "gh workflow run release-scheduler.yaml -R example-org/example-platform -f stage=canary"
check "cmd full"          "$(dispatch_cmd full | paste -sd' ' -)"   "gh workflow run release-scheduler.yaml -R example-org/example-platform -f stage=full"
check "cmd rerun"         "$(rerun_cmd 123 example-org/example-infra | paste -sd' ' -)" "gh run rerun 123 --failed -R example-org/example-infra"

# ----- Classification -----
check "class lambda"      "$(echo 'x: Code storage limit exceeded.' | classify_log)" lambda-storage-full
check "class layers"      "$(printf 'upload-layers\nError\n' | classify_log)" layer-upload-failure
check "class stuck"       "$(echo 'module x: Manual intervention required' | classify_log)" stuck-stg-module-op
check "class fleet"       "$(echo 'Some workspace upgrades failed on prod' | classify_log)" fleet-rollout-halted
check "class fleet 2"     "$(echo 'Stopping further processing now' | classify_log)" fleet-rollout-halted
check "class glob"        "$(echo 'role gate: 3 checks failed' | classify_log)" iam-role-limit
check "class none"        "$(echo 'something else' | classify_log)" ""
# Without your signatures: the repo's example list.
mv "$ZSE_TIPS_ROOT/release/signatures.tsv" "$tmp/sig.tsv"
check "class repo list"   "$(echo 'Code storage limit exceeded' | classify_log)" lambda-storage-full
check "class repo none"   "$(echo 'upload-layers' | classify_log)" ""
mv "$tmp/sig.tsv" "$ZSE_TIPS_ROOT/release/signatures.tsv"

# QA log (synthetic, the shape of a failed QA check log)
cat >"$tmp/qa.log" <<EOF
2026-12-01T09:54:24.0947495Z ##[group]Run RELEASE_NAME=x
2026-12-01T09:54:24.7405735Z Checking QA for release/v2026-12-01
2026-12-01T09:54:24.7405735Z Not all checkboxes are checked on <https://example.invalid/release-v2026-12-01-0000aaaa|release/v2026-12-01> notion page.
2026-12-01T09:54:24.7425968Z ${e}[31m##[error]Process completed with exit code 1.${e}[0m
EOF
check "qa notion"         "$(qa_parse <"$tmp/qa.log" | jq -r .notion)" "https://example.invalid/release-v2026-12-01-0000aaaa"
check "qa no rows"        "$(qa_parse <"$tmp/qa.log" | jq -r .count)" 0
printf '%s\n' '2026-12-01T09:54:24Z Commit not QAd: abc1234 Fix cache (#101) by alice' \
  '2026-12-01T09:54:24Z Commit not QAd: def5678 Add flag (#102) by bob' >>"$tmp/qa.log"
check "qa rows"           "$(qa_parse <"$tmp/qa.log" | jq -r '[.count, .rows[1]] | @tsv')" $'2\tdef5678 Add flag (#102) by bob'

# ----- Board (synthetic pages data) -----
cat >"$tmp/ws.json" <<'EOF'
{"repo":"example-org/example-services","generatedAt":"2026-12-01T09:57:00.123Z","refreshFailed":null,
 "stages":[
  {"key":"main","sha":"aaaaaaa1111","at":"2026-12-01T08:00:00Z","ref":null,"deploying":null,"items":[{},{}]},
  {"key":"stg","sha":"bbbbbbb2222","at":"2026-12-01T07:00:00Z","ref":"release/v2026-12-01","deploying":null,"items":[]},
  {"key":"prod","sha":"ccccccc3333","at":"2026-11-30T15:00:00Z","ref":"release/v2026-11-30","deploying":{"sha":"bbbbbbb2222","ref":"release/v2026-12-01"},"items":[]}],
 "history":[],
 "workspaces":{"prod":{"rollout":{"live":false,"url":"https://example.invalid/run/9"},
  "rows":[{"name":"ws-a","status":"updated"},{"name":"ws-b","status":"updated"},{"name":"ws-c","status":"failed"},
          {"name":"ws-d","status":"excluded"},{"name":"ws-e","status":"deploying"}]}}}
EOF
board=$(jq -r --argjson now "$tue10" "$(cat "$ZSE_RELEASE_JQ") board(\$now)" "$tmp/ws.json" | plain)
check "board header"      "$(sed -n 1p <<<"$board")" "example-services  data 3m old"
check "board main"        "$(sed -n 2p <<<"$board" | tr -s ' ')" " main aaaaaaa 2h 2 PRs"
check "board stg ref"     "$(sed -n 3p <<<"$board" | tr -s ' ')" " stg release/v2026-12-01 3h "
check "board deploying"   "$([[ $(sed -n 4p <<<"$board") == *"→ deploying release/v2026-12-01"* ]] && echo 1)" 1
check "board counts"      "$(sed -n 5p <<<"$board")" "  prod ws: updated 2 · deploying 1 · failed 1 · excluded 1  (ws-c)"

# ----- Problems (synthetic gh data, Tuesday 10:00 UTC) -----
cat >"$tmp/d.json" <<'EOF'
{"tags":[{"name":"v2026-12-01"},{"name":"v2026-11-30.1"}],
 "tagci":[{"databaseId":11,"status":"completed","conclusion":"failure","createdAt":"2026-12-01T05:05:00Z","url":"https://example.invalid/11"}],
 "e2e":[{"number":500,"title":"Update default WS version","state":"OPEN","url":"https://example.invalid/pr/500","createdAt":"2026-12-01T05:50:00Z",
   "statusCheckRollup":[{"name":"QA Check","status":"COMPLETED","conclusion":"FAILURE","detailsUrl":"https://github.com/o/r/actions/runs/77/job/78"},
                        {"name":"e2e","status":"COMPLETED","conclusion":"SUCCESS"}]}],
 "sched":[{"databaseId":21,"status":"completed","conclusion":"failure","event":"schedule","createdAt":"2026-12-01T06:48:00Z","updatedAt":"2026-12-01T06:50:00Z"},
          {"databaseId":20,"status":"completed","conclusion":"success","event":"workflow_dispatch","createdAt":"2026-11-30T12:00:00Z","updatedAt":"2026-11-30T12:05:00Z"}],
 "infra":[{"databaseId":31,"status":"completed","conclusion":"failure","createdAt":"2026-12-01T08:00:00Z","displayTitle":"EX-1: thing","headSha":"f1"},
          {"databaseId":30,"status":"completed","conclusion":"success","createdAt":"2026-11-30T17:00:00Z","displayTitle":"EX-0","headSha":"e0"}],
 "cp":[{"databaseId":41,"status":"completed","conclusion":"failure","createdAt":"2026-11-30T16:00:00Z"},
       {"databaseId":42,"status":"completed","conclusion":"success","createdAt":"2026-11-30T17:00:00Z"}],
 "jobs":{"11":{"job":"build-layers","step":"Upload","class":"layer-upload-failure"},"31":{"job":"Deploy","step":"Apply"}},
 "qa":{"count":0,"rows":[],"notion":"https://example.invalid/x"}}
EOF
# The work values, as inputs_json adds them.
jq -c --argjson cfg "$CFG" '. + {cfg: $cfg}' "$tmp/d.json" >"$tmp/d.tmp" && mv "$tmp/d.tmp" "$tmp/d.json"
probs=$(jq -rn --argjson now "$tue10" --slurpfile d "$tmp/d.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "problems classes"  "$(cut -f1,3 <<<"$probs" | paste -sd' ' -)" "2	layer-upload-failure 2	qa-ticks-missing 2	scheduler-stopped 3	infra-deploy-failed"
check "problem tag text"  "$(sed -n 1p <<<"$probs" | cut -f4)" "tag CI failed: v2026-12-01 (build-layers · Upload)"
check "problem tag run"   "$(sed -n 1p <<<"$probs" | cut -f6,7)" $'example-org/example-services\t11'
check "problem qa text"   "$(sed -n 2p <<<"$probs" | cut -f4)" "QA ticks missing: QA Check failed on #500"
check "problem qa link"   "$(sed -n 2p <<<"$probs" | cut -f5,6,7)" $'https://example.invalid/x\texample-org/example-platform\t77'
check "problem infra"     "$(sed -n 4p <<<"$probs" | cut -f4,6)" $'infra deploy failed: EX-1: thing (Deploy · Apply)\texample-org/example-infra'
check "cp superseded"     "$([[ $probs == *cp-deploy* ]] && echo shown || echo hidden)" hidden
# After the cut-off, a blocked release drops to priority 3.
late=$(jq -rn --argjson now "$(ep 2026-12-01T17:30:00Z)" --slurpfile d "$tmp/d.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "late prio 3"       "$(cut -f1 <<<"$late" | sort -u | paste -sd' ' -)" "3"
# The E2E PR open without failures before the 06:00 cron.
jq -c '.e2e[0].statusCheckRollup = [] | .tagci = [] | .sched = [] | .infra = [] | .cp = []' "$tmp/d.json" >"$tmp/d2.json"
early=$(jq -rn --argjson now "$(ep 2026-12-01T05:40:00Z)" --slurpfile d "$tmp/d2.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "e2e before cron"   "$(cut -f4 <<<"$early")" "E2E PR #500 not merged — the 06:00 run will fail"
# No tag after the canary hour: expected at the tag time.
jq -c '.tags = []' "$tmp/d2.json" >"$tmp/d4.json"
notag=$(jq -rn --argjson now "$(ep 2026-12-01T06:10:00Z)" --slurpfile d "$tmp/d4.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "no tag"            "$(grep -c 'no release tag for today yet (expected about 05:00)' <<<"$notag")" 1
# Friday is no release day here (ZSE_REL_DAYS=1234): no missing tag.
notag=$(jq -rn --argjson now "$(ep 2026-12-04T10:00:00Z)" --slurpfile d "$tmp/d4.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "friday no tag"     "$(grep -c 'no release tag' <<<"$notag")" 0
# Release window: canary done 10:00, full not run, 16:30.
cat >"$tmp/d3.json" <<'EOF'
{"sched":[{"databaseId":50,"status":"completed","conclusion":"success","event":"workflow_dispatch","createdAt":"2026-12-01T09:50:00Z","updatedAt":"2026-12-01T10:00:00Z"}]}
EOF
jq -c --argjson cfg "$CFG" '. + {cfg: $cfg}' "$tmp/d3.json" >"$tmp/d.tmp" && mv "$tmp/d.tmp" "$tmp/d3.json"
win=$(jq -rn --argjson now "$(ep 2026-12-01T16:30:00Z)" --slurpfile d "$tmp/d3.json" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d[0])")
check "window problem"    "$(grep release-window <<<"$win" | cut -f1,3,4)" $'2\trelease-window\tfull release must start before 17:00 UTC (30m left)'
st=$(jq -rn --argjson now "$(ep 2026-12-01T10:30:00Z)" --slurpfile d "$tmp/d3.json" "$(cat "$ZSE_RELEASE_JQ") release_state(\$now; \$d[0])")
check "state soak end"    "$(cut -d'|' -f3,4,5 <<<"$st")" "success|workflow_dispatch|$(ep 2026-12-01T11:00:00Z)"
# Scheduler stages: a scheduled 06:48 run (before the full cron) is the
# canary, a later dispatch after a canary is full; a scheduled 09:05 run full.
cat >"$tmp/s.json" <<'EOF'
[{"databaseId":1,"status":"completed","conclusion":"success","event":"schedule","createdAt":"2026-12-01T06:48:00Z","updatedAt":"2026-12-01T06:55:00Z"},
 {"databaseId":2,"status":"in_progress","conclusion":null,"event":"workflow_dispatch","createdAt":"2026-12-01T09:00:00Z","updatedAt":"2026-12-01T09:01:00Z"}]
EOF
check "sched stages"      "$(jq -r --argjson now "$tue10" --argjson cfg "$CFG" "$(cat "$ZSE_RELEASE_JQ") sched_today(\$now; \$cfg) | map(.stage + \":\" + .state) | join(\" \")" "$tmp/s.json")" "canary:success full:running"
check "sched full cron"   "$(jq -c '.[0].createdAt = "2026-12-01T09:05:00Z" | [.[0]]' "$tmp/s.json" | jq -r --argjson now "$tue10" --argjson cfg "$CFG" "$(cat "$ZSE_RELEASE_JQ") sched_today(\$now; \$cfg)[0].stage")" full

# Ranking and colours
check "rank"              "$(printf '3\t5\ta\n2\t9\tb\n2\t1\tc\n5\t0\td\n' | rank_problems | cut -f3 | paste -sd' ' -)" "c b a d"
check "prio 1 blinks"     "$(prio_color 1)" $'\e[1m\e[5m\e[31m'
check "prio 3 orange"     "$(prio_color 3)" $'\e[38;5;208m'
check "age grey"          "$(age_color 601)" $'\e[90m'
check "age fresh"         "$(age_color 30)" ""

# ----- Keys: the exact command, through the gh stub only -----
problems=($'2\t100\ttag-ci-failure\ttag CI failed\thttps://x\texample-org/example-services\t11')
sel=0
ZSE_NOW=$tue10
: >"$GH_LOG"
handle_key c <<<y >/dev/null
check "key c runs"        "$(cat "$GH_LOG")" "workflow run release-scheduler.yaml -R example-org/example-platform -f stage=canary"
: >"$GH_LOG"
handle_key c <<<n >/dev/null
check "key c no"          "$(cat "$GH_LOG")$msg" "cancelled"
SOAK_END=$soak
handle_key f <<<y >/dev/null
check "key f refused"     "$(cat "$GH_LOG")$(plain <<<"$msg")" "full refused: the soak runs until 10:30 UTC"
SOAK_END=$(ep 2026-12-01T09:00:00Z)
handle_key f <<<y >/dev/null
check "key f runs"        "$(cat "$GH_LOG")" "workflow run release-scheduler.yaml -R example-org/example-platform -f stage=full"
: >"$GH_LOG"
WF_SCHED="" handle_key c <<<y >/dev/null
check "key c no workflow" "$(cat "$GH_LOG")$msg" "no release scheduler: set ZSE_REL_WF_SCHEDULER in the work file"
: >"$GH_LOG"
GH_ATTEMPT=1 handle_key R <<<y >/dev/null
check "key R runs"        "$(sed -n 2p "$GH_LOG")" "run rerun 11 --failed -R example-org/example-services"
: >"$GH_LOG"
GH_ATTEMPT=2 handle_key R <<<yn >/dev/null
check "key R twice no"    "$(grep -c rerun "$GH_LOG")" 0
GH_ATTEMPT=2 handle_key R <<<yy >/dev/null
check "key R twice yes"   "$(grep -c rerun "$GH_LOG")" 1
# Not RM: dispatch keys are off.
echo '{"sh":true,"rm":false,"rm_name":"Someone Else","sh_names":["Me"],"until":"2026-12-07T09:00:00Z"}' >"$ZSE_SHIFT_CACHE/roles.json"
: >"$GH_LOG"
handle_key c <<<y >/dev/null
check "not RM no call"    "$(cat "$GH_LOG")" ""
check "not RM msg"        "$(plain <<<"$msg")" "Not RM — RM now: Someone Else"
check "not RM hint lock"  "$(key_hints | plain)" "j/k 🔒 c f R v y d x o n a r q"
for k in f R; do handle_key "$k" </dev/null >/dev/null; done
check "not RM f R no call" "$(cat "$GH_LOG")" ""
check "roles rm name"     "$(roles_get rm_name)" "Someone Else"
check "roles sh names"    "$(roles_get sh_names)" "Me"
rm -f "$ZSE_SHIFT_CACHE/roles.json"
check "no roles = RM"     "$(is_rm && echo yes)" yes
check "RM hint no lock"   "$(key_hints | plain)" "j/k c f R v y d x o n a r q"

# ----- Cover rows and keys (zse-shift-cover is a stub) -----
export TZ=Europe/Paris
cat >"$ZSE_SHIFT_CACHE/covers.json" <<'JSON'
{"at":"2026-12-01T09:58:00Z","items":[
 {"id":"CR1","schedule_id":"01EXAMPLERMSCHEDULE0000000","role":"rm","start_at":"2026-12-01T13:00:00Z","end_at":"2026-12-01T17:00:00Z","requester":"Ann","state":"created","me_as":"candidate","message":"doctor"},
 {"id":"CR2","schedule_id":"01EXAMPLESCHEDULEID0000000","role":"sh","start_at":"2026-12-02T08:00:00Z","end_at":"2026-12-03T08:00:00Z","requester":"Me","state":"created","me_as":"requester","message":""},
 {"id":"CR3","schedule_id":"01EXAMPLESCHEDULEID0000000","role":"sh","start_at":"2026-11-30T08:00:00Z","end_at":"2026-11-30T12:00:00Z","requester":"Bob","state":"created","me_as":"candidate","message":""}]}
JSON
cin=$(jq -n --slurpfile c "$ZSE_SHIFT_CACHE/covers.json" '{covers: $c[0]}')
crows=$(jq -rn --argjson now "$tue10" --argjson d "$cin" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d)" | grep cover)
check "cover rows"        "$(cut -f1,3,4,7 <<<"$crows")" $'2\tcover-request\tCover request from Ann (RM Tue 14:00–18:00)\tCR1\n5\tcover-own\tMy cover request (SH Wed 09:00–Thu 09:00): created\tCR2'
late=$(jq -rn --argjson now "$(ep 2026-12-01T16:30:00Z)" --argjson d "$cin" "$(cat "$ZSE_RELEASE_JQ") problems_tsv(\$now; \$d)")
check "cover stays prio 2" "$(grep cover-request <<<"$late" | cut -f1,3)" $'2\tcover-request'
COVER_LOG=$tmp/cover.log
fake_cover() { printf '%s\n' "$*" >>"$COVER_LOG"; }
COVER=fake_cover
mapfile -t problems <<<"$crows"
sel=0
handle_key y <<<k >/dev/null
check "key y accepts"     "$(cat "$COVER_LOG")" "accept CR1"
handle_key d <<<k >/dev/null
check "key d declines"    "$(sed -n 2p "$COVER_LOG")" "decline CR1"
handle_key x <<<k >/dev/null
check "key x wrong row"   "$(wc -l <"$COVER_LOG" | tr -d ' ')/$msg" "2/x: only on your own cover request row"
sel=1
handle_key x <<<k >/dev/null
check "key x cancels"     "$(sed -n 3p "$COVER_LOG")" "cancel CR2"
handle_key y <<<k >/dev/null
check "key y wrong row"   "$(wc -l <"$COVER_LOG" | tr -d ' ')/$msg" "3/y / d: only on a cover request row"
handle_key v <<<k >/dev/null
check "key v requests"    "$(sed -n 4p "$COVER_LOG")" "request"
ZSE_NOW=$(ep 2026-12-01T10:10:00Z) covers_refresh; sleep 0.3
check "cover refresh due" "$(sed -n 5p "$COVER_LOG")" "list"
ZSE_NOW=$(ep 2026-12-01T10:00:00Z) covers_refresh; sleep 0.3
check "cover refresh fresh" "$(wc -l <"$COVER_LOG" | tr -d ' ')" 5
rm -f "$ZSE_SHIFT_CACHE/covers.json"
unset TZ
problems=($'2\t100\ttag-ci-failure\ttag CI failed\thttps://x\texample-org/example-services\t11')
sel=0
# Selection moves and the tip file follows.
problems+=($'3\t200\tinfra-deploy-failed\tinfra\thttps://y\texample-org/example-infra\t31')
handle_key j
write_tip
check "tip selected"      "$(cut -f1 "$ZSE_SHIFT_CACHE/shift-test.release.tip")" infra-deploy-failed
handle_key j; handle_key k; handle_key k
check "sel clamps"        "$sel" 0
# Render from a cache with the fixtures (smoke test: every jq call works).
for k in tags tagci e2e sched infra cp qa; do jq ".$k" "$tmp/d.json" >"$ZSE_SHIFT_CACHE/gh/$k.json"; done
jq '.["11"] + {id: "11"}' <<<'{"11":{"job":"build-layers","step":"Upload","class":"layer-upload-failure"}}' >"$ZSE_SHIFT_CACHE/jobs/11-1.json"
cp "$tmp/ws.json" "$ZSE_SHIFT_CACHE/pages/example-services.json"
echo 3 >"$ZSE_SHIFT_CACHE/gh/infra_ahead"
clear() { :; }
sel=0
out=$(render 2>&1 | plain)
check "render e2e"        "$(grep -c '^E2E PR #500: QA failure' <<<"$out")" 1
check "render infra"      "$(grep -c 'example-infra  last green 17:00 e0 · 3 merges not applied' <<<"$out")" 1
check "render problems"   "$(grep -c '^PROBLEMS (5)' <<<"$out")" 1
check "render top"        "$(grep -m1 "^> " <<<"$out" | sed "s/  [0-9].*//")" "> tag CI failed: v2026-12-01 (build-layers · Upload)"
check "render qa"         "$(grep -c '^QA ticks missing' <<<"$out")" 1
check "render board"      "$(grep -c 'prod ws: updated 2' <<<"$out")" 1
check "render no pages"   "$(grep -c '^example-platform: no pages data yet' <<<"$out")" 1
check "render no errors"  "$(grep -ci 'jq: error\|syntax error' <<<"$out")" 0

# Tips: yours first, then the repo's example; `o` and `n` without links.
printf '# mine\n' >"$ZSE_TIPS_ROOT/release/example.md"
check "tip yours"         "$(tip_path release example.md)" "$ZSE_TIPS_ROOT/release/example.md"
rm "$ZSE_TIPS_ROOT/release/example.md"
check "tip repo"          "$(tip_path release example.md)" "$here/zse-tips/release/example.md"
check "tip none"          "$(tip_path release no-such.md || echo none)" none
problems=()
rm -f "$ZSE_SHIFT_CACHE/gh/qa.json"
msg=""; PAGES_URL="" handle_key o
check "key o no link"     "$msg" "no link (ZSE_REL_PAGES_URL is not set)"
msg=""; NOTION_DB="" handle_key n
check "key n no page"     "$msg" "no release page (ZSE_REL_NOTION_DB is not set)"
handle_key n
check "key n opens db"    "$(tail -n1 "$tmp/open.log")" "open https://example.invalid/releases"
check "no notifications"  "$([[ -e $tmp/osascript ]] && echo sent)" ""

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
