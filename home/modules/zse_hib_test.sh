#!/usr/bin/env bash
# Unit checks for zse-hib.sh (no real session, no network, no notification:
# the facts are a fixture with a fixed clock; zse, gh and zse-notify are
# stubs that record their arguments; HOME and the XDG dirs are temporary).
# Run: bash home/modules/zse_hib_test.sh   (bash 4.3 or later, jq on PATH)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp/home XDG_STATE_HOME=$tmp/state XDG_CACHE_HOME=$tmp/cache
unset ZSE_LOG ZSE_LOG_LEVEL ZSE_SOURCE ZELLIJ ZELLIJ_SESSION_NAME
mkdir -p "$HOME" "$tmp/bin" "$tmp/reg"
export JQ=${JQ:-jq} ZSE_CI_JQ=$here/zse-ci.jq
LOGF=$tmp/state/zse/zse.log
CALLS=$tmp/calls.log
FACTS=$tmp/facts.json
GH_OUT=$tmp/gh.json
export CALLS FACTS GH_OUT

cat >"$tmp/bin/facts" <<'SH'
#!/usr/bin/env bash
cat "$FACTS"
SH
cat >"$tmp/bin/zse" <<'SH'
#!/usr/bin/env bash
echo "zse $*" >>"$CALLS"
SH
cat >"$tmp/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "gh $1 $2" >>"$CALLS"
for a in "$@"; do [[ $a == query=* ]] && printf '%s\n' "${a#query=}" >"$CALLS.query"; done
cat "$GH_OUT"
SH
cat >"$tmp/bin/notify" <<'SH'
#!/usr/bin/env bash
printf 'notify' >>"$CALLS"; printf ' [%s]' "$@" >>"$CALLS"; echo >>"$CALLS"
echo "client ${ZELLIJ_SESSION_NAME:-none}" >>"$CALLS"
SH
chmod +x "$tmp/bin"/*
export ZSE_HIB_FACTS=$tmp/bin/facts ZSE_CMD=$tmp/bin/zse ZSE_GH=$tmp/bin/gh ZSE_NOTIFY=$tmp/bin/notify

fails=0
check() {
  if [[ $2 == "$3" ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
hib() { bash "$here/zse-hib.sh" "$@"; }
has() { grep -cF -- "$1" "$CALLS" 2>/dev/null || true; }
logn() { grep -cF -- "$1" "$LOGF" 2>/dev/null || true; }
reset() {
  rm -rf "$tmp/hib" "$tmp/act" "$tmp/metrics" "$LOGF" "$CALLS" "$CALLS.query" "$tmp/reg"
  mkdir -p "$tmp/reg"
  : >"$CALLS"
  echo '{"data":{"viewer":{"login":"me"}}}' >"$GH_OUT"
}
view() { cat "$tmp/hib/view.tsv" 2>/dev/null; }
state() { "$JQ" -r "$1" "$tmp/hib/state.json"; }

NOW=1765800000 # 2025-12-15T12:00:00Z
M=60
# sess JSON — one session of the facts: defaults + JSON.
sess() {
  "$JQ" -cn --argjson o "$1" '{name: "x", uc: "review", live: true, clients: 0, act: "idle", agents: 0,
    started: 0, conv_mtime: 0, keep: "", rv: null, gh: "", gh_done_at: 0, lin: "", hib_reason: "", hib_at: 0,
    done: null, url: "", title: "", repo: "", branch: ""} + $o'
}
# facts MODE [CFG] SESSION... — write the facts fixture (clock NOW).
facts() {
  local mode=$1 cfg=$2
  shift 2
  local ss
  ss=$(printf '%s\n' "$@" | "$JQ" -sc .)
  "$JQ" -n --argjson now "$NOW" --arg mode "$mode" --argjson cfg "${cfg:-{\}}" --argjson ss "$ss" --arg d "$tmp" \
    '{now: $now, mode: $mode, cfg: ({approved_min: 60, changes_min: 240, idle_min: 480, close_min: 120} + $cfg),
      dirs: {reg: "\($d)/reg", activity: "\($d)/act", hib: "\($d)/hib", metrics: "\($d)/metrics"}, sessions: $ss}' >"$FACTS"
}
reg() { printf 'use_case=%s\ndir=/tmp\n' "$2" >"$tmp/reg/$1"; }
rv_approved() { echo "{\"state\":\"approved\",\"label\":\"approved\",\"summary\":\"\",\"base_at\":$1}"; }
not_idle=$((NOW - 10 * M))

# ----- Rules, dry mode -----
reset
reg rev-a review
facts dry '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 61 * M))),\"started\":$not_idle}")"
hib tick
check "dry: no stop"          "$(has 'zse stop')" 0
check "dry: log"              "$(logn 'dry run: would stop rev-a (hib:approved): you approved 1h01m ago, nothing new since')" 1
check "dry: view"             "$(view)" $'would\trev-a\tapproved'
check "dry: metrics"          "$("$JQ" -r '[.event, .name, .rule] | join(" ")' "$tmp/metrics/hib-2025-12.jsonl")" "would rev-a approved"
hib tick
check "dry: logged once"      "$(logn 'dry run: would stop rev-a')" 1
check "dry: one metrics line" "$(wc -l <"$tmp/metrics/hib-2025-12.jsonl" | tr -d ' ')" 1
check "dry: no gh call"       "$(has 'gh api')" 0

# ----- Rules, on mode: each rule and its threshold -----
reset
for n in rev-ok rev-early rev-chg rev-chg-early idle-ok idle-early tkt-merged proj-canceled tkt-open; do reg "$n" x; done
facts on '' \
  "$(sess "{\"name\":\"rev-ok\",\"rv\":$(rv_approved $((NOW - 60 * M))),\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"rev-early\",\"rv\":$(rv_approved $((NOW - 59 * M))),\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"rev-chg\",\"rv\":{\"state\":\"submitted\",\"label\":\"chg requested\",\"base_at\":$((NOW - 241 * M))},\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"rev-chg-early\",\"rv\":{\"state\":\"submitted\",\"label\":\"chg requested\",\"base_at\":$((NOW - 239 * M))},\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"idle-ok\",\"uc\":\"code\",\"act\":\"exited\",\"started\":$((NOW - 600 * M)),\"conv_mtime\":$((NOW - 481 * M))}")" \
  "$(sess "{\"name\":\"idle-early\",\"uc\":\"code\",\"act\":\"waiting\",\"started\":$((NOW - 600 * M)),\"conv_mtime\":$((NOW - 479 * M))}")" \
  "$(sess "{\"name\":\"tkt-merged\",\"uc\":\"ticket\",\"act\":\"idle\",\"gh\":\"merged\",\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"proj-canceled\",\"uc\":\"project\",\"lin\":\"canceled\",\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"tkt-open\",\"uc\":\"ticket\",\"lin\":\"started\",\"started\":$not_idle}")"
hib tick
check "on: stops"             "$(grep '^zse stop' "$CALLS" | sort | tr '\n' ' ')" "zse stop idle-ok zse stop proj-canceled zse stop rev-chg zse stop rev-ok zse stop tkt-merged "
check "on: approved log"      "$(logn 'stopped rev-ok (hib:approved)')" 1
check "on: changes log"       "$(logn 'stopped rev-chg (hib:changes): you asked for changes 4h01m ago, no new commit since')" 1
check "on: idle log"          "$(logn 'stopped idle-ok (hib:idle): no client, Claude exited, no transcript write for 8h01m')" 1
check "on: done log"          "$(logn 'stopped tkt-merged (hib:done): its PR is merged')" 1
check "on: canceled log"      "$(logn 'stopped proj-canceled (hib:done): the Linear project is canceled')" 1
check "on: registry reason"   "$(grep '^hib_' "$tmp/reg/rev-chg" | tr '\n' ' ')" "hib_reason=chg requested hib_at=2025-12-15T12:00:00Z "
check "on: registry kept"     "$(grep -c '^use_case=x' "$tmp/reg/rev-chg")" 1
check "on: no would view"     "$(view | grep -c would)" 0
check "on: state stopped"     "$(state '.stopped | keys | join(",")')" "idle-ok,proj-canceled,rev-chg,rev-ok,tkt-merged"
check "on: metrics stops"     "$("$JQ" -r 'select(.event == "stop") | .name' "$tmp/metrics/hib-2025-12.jsonl" | wc -l | tr -d ' ')" 5

# The memory freed: the session's RSS in the newest resource sample.
reset
reg rev-a review
mkdir -p "$tmp/metrics"
echo '{"at":1,"sessions":[{"name":"rev-a","rss_mb":900}]}' >"$tmp/metrics/res-2025-12.jsonl"
echo '{"at":2,"sessions":[{"name":"rev-a","rss_mb":812}]}' >>"$tmp/metrics/res-2025-12.jsonl"
facts on '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 90 * M))),\"started\":$not_idle}")"
hib tick
check "on: rss freed"         "$("$JQ" -r .rss_mb "$tmp/metrics/hib-2025-12.jsonl")" 812

# 0 turns a rule off.
reset
reg rev-a review
reg idle-a code
facts on '{"approved_min":0,"idle_min":0}' \
  "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 600 * M)))}")" \
  "$(sess '{"name":"idle-a","uc":"code","act":"idle"}')"
hib tick
check "0: rules off"          "$(has 'zse stop')" 0

# Approved, then new comments (zse-ci label): not the approved rule.
reset
reg rev-a review
facts on '' "$(sess "{\"name\":\"rev-a\",\"rv\":{\"state\":\"approved\",\"label\":\"new comments\",\"base_at\":$((NOW - 90 * M))},\"started\":$not_idle}")"
hib tick
check "approved+comments"     "$(has 'zse stop')" 0

# ----- Never stopped -----
reset
for n in att unk busy agents shift keep; do reg "$n" x; done
# Each one has a due rule (an approval 10 h ago).
old=$((NOW - 900 * M))
ap=$(rv_approved $((NOW - 600 * M)))
facts on '' \
  "$(sess "{\"name\":\"att\",\"rv\":$ap,\"clients\":1,\"started\":$old}")" \
  "$(sess "{\"name\":\"unk\",\"rv\":$ap,\"clients\":-1,\"started\":$old}")" \
  "$(sess "{\"name\":\"busy\",\"rv\":$ap,\"act\":\"busy\",\"started\":$old}")" \
  "$(sess "{\"name\":\"agents\",\"uc\":\"project\",\"agents\":2,\"started\":$old}")" \
  "$(sess "{\"name\":\"shift\",\"uc\":\"shift\",\"keep\":\"shift session of this week\",\"started\":$old}")" \
  "$(sess "{\"name\":\"keep\",\"uc\":\"code\",\"keep\":\"ZSE_HIB_KEEP (ke*)\",\"started\":$old}")"
ZSE_LOG_LEVEL=debug hib tick
check "never: no stop"        "$(has 'zse stop')" 0
check "never: attached"       "$(logn 'keeps att (1 client attached); else hib:approved')" 1
check "never: unknown"        "$(logn 'keeps unk (clients unknown)')" 1
check "never: busy"           "$(logn 'keeps busy (Claude busy)')" 1
check "never: agents"         "$(logn 'keeps agents (2 agents running)')" 1
check "never: shift"          "$(logn 'keeps shift (shift session of this week)')" 1
check "never: keep list"      "$(logn 'keeps keep (ZSE_HIB_KEEP (ke*))')" 1
check "attached recorded"     "$(state '.attached.att')" "$NOW"
# A client that left: idle counts from when it was last seen.
NOW=$((NOW + 60 * M))
facts on '' "$(sess "{\"name\":\"att\",\"uc\":\"code\",\"clients\":0,\"started\":$old}")"
hib tick
check "idle after detach"     "$(has 'zse stop att')" 0
NOW=$((NOW + 481 * M))
facts on '' "$(sess "{\"name\":\"att\",\"uc\":\"code\",\"clients\":0,\"started\":$old}")"
hib tick
check "idle 8h after detach"  "$(has 'zse stop att')" 1
NOW=1765800000

# No base_at in the review state (an older zse-ci): the time the agent
# first saw the approval.
reset
reg rev-a review
facts on '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved 0),\"started\":$not_idle}")"
hib tick
check "seen: not yet"         "$(has 'zse stop')" 0
check "seen: recorded"        "$(state '.seen["rev-a"].approved')" "$NOW"
NOW=$((NOW + 61 * M))
facts on '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved 0),\"started\":$((NOW - 10 * M))}")"
hib tick
check "seen: stops after 1h"  "$(has 'zse stop rev-a')" 1
NOW=1765800000

# A failed stop is logged; the session is not marked as stopped.
reset
reg rev-a review
cat >"$tmp/bin/zse-fail" <<'SH'
#!/usr/bin/env bash
echo "zellij: no such session" >&2
exit 1
SH
chmod +x "$tmp/bin/zse-fail"
facts on '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 90 * M))),\"started\":$not_idle}")"
ZSE_CMD=$tmp/bin/zse-fail hib tick
check "stop fails: log"       "$(logn 'zse stop rev-a failed')" 1
check "stop fails: no state"  "$(state '.stopped | length')" 0

# ----- Wake -----
reset
reg rev-a review
mkdir -p "$tmp/hib"
echo '{"stopped":{"rev-a":{"rule":"approved","at":1}},"watch":{"rev-a":["x"]},"news":{"rev-a":{"short":"merged"}}}' >"$tmp/hib/state.json"
facts on '' "$(sess "{\"name\":\"rev-a\",\"clients\":1,\"started\":$NOW}")"
hib tick
check "wake: log"             "$(logn 'woke rev-a (stopped by hib:approved)')" 1
check "wake: metrics"         "$("$JQ" -r '[.event, .rule] | join(" ")' "$tmp/metrics/hib-2025-12.jsonl")" "wake approved"
check "wake: state cleared"   "$(state '[.stopped, .watch, .news] | map(length) | add')" 0

# ----- Mode off -----
reset
mkdir -p "$tmp/hib"
echo stale >"$tmp/hib/view.tsv"
facts off '' "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 600 * M)))}")"
hib tick
check "off: nothing"          "$(cat "$CALLS")" ""
check "off: no view"          "$([[ -e $tmp/hib/view.tsv ]] && echo kept || echo gone)" gone

# ----- Watch: stopped reviews and tickets, one GraphQL call -----
# gh_pr COMMITS_JSON REVIEWS_JSON COMMENTS_JSON STATE [REQUESTS_JSON] — the
# GraphQL answer for a review (alias w0) and a ticket (alias w1).
gh_answer() {
  "$JQ" -n --argjson c "$1" --argjson r "$2" --argjson m "$3" --arg st "$4" --argjson q "${5:-[]}" --arg ck "${6:-SUCCESS}" '{data: {
    viewer: {login: "me"},
    w0: {url: "https://github.com/o/r/pull/7", createdAt: "2025-12-14T08:00:00Z", title: "Fix the cache", body: "",
         state: $st, isDraft: false, reviewDecision: "APPROVED", mergeable: "MERGEABLE",
         headRefName: "ann/ABC-123-cache", baseRefName: "main", headRefOid: "c1aaaaaaaa",
         author: {login: "ann", __typename: "User", name: "Ann B"}, assignees: {nodes: []},
         commits: {nodes: [$c[] | {commit: .}]}, reviews: {nodes: $r}, comments: {nodes: $m},
         timelineItems: {nodes: $q},
         checks: {nodes: [{commit: {statusCheckRollup: {contexts: {nodes: [
           {__typename: "CheckRun", name: "build", conclusion: "SUCCESS", status: "COMPLETED", startedAt: "2025-12-14T09:00:00Z",
            checkSuite: {workflowRun: {workflow: {name: "ci"}}}}]}}}}]}},
    w1: {pullRequests: {nodes: [{number: 9, url: "https://github.com/o/t/pull/9", state: "OPEN",
         reviews: {nodes: [{author: {login: "ann", __typename: "User"}, state: "COMMENTED", submittedAt: "2025-12-15T09:00:00Z"}]},
         commits: {nodes: [{commit: {oid: "t1", statusCheckRollup: {state: $ck}}}]}}]}}}}' >"$GH_OUT"
}
C1='{"oid":"c1aaaaaaaa","committedDate":"2025-12-14T09:00:00Z","messageHeadline":"one"}'
C2='{"oid":"c2bbbbbbbb","committedDate":"2025-12-15T10:00:00Z","messageHeadline":"two"}'
R1='{"author":{"login":"me","__typename":"User"},"state":"APPROVED","submittedAt":"2025-12-14T10:00:00Z","body":"","commit":{"oid":"c1aaaaaaaa"}}'
BOTC='{"author":{"login":"ci-bot","__typename":"Bot"},"createdAt":"2025-12-15T11:00:00Z","body":"coverage 90%"}'
watch_facts() {
  facts dry '' \
    "$(sess '{"name":"rev-w","live":false,"url":"https://github.com/o/r/pull/7","rv":{"state":"approved","label":"approved","base_at":0}}')" \
    "$(sess '{"name":"tkt-w","uc":"ticket","live":false,"repo":"o/t","branch":"me/ABC-9"}')" \
    "$(sess '{"name":"rev-run","url":"https://github.com/o/r/pull/8","clients":1,"started":'"$not_idle"'}')"
}
reset
reg rev-w review
reg tkt-w ticket
watch_facts
gh_answer "[$C1]" "[$R1]" "[$BOTC]" OPEN
hib tick
check "watch: one gh call"    "$(has 'gh api graphql')" 1
check "watch: aliases"        "$(grep -o 'w[01]: [a-z]*' "$CALLS.query" | tr '\n' ' ')" "w0: resource w1: repository "
check "watch: only stopped"   "$(grep -c 'pull/8' "$CALLS.query")" 0
check "watch: ticket branch"  "$(grep -c 'headRefName: "me/ABC-9"' "$CALLS.query")" 1
check "watch: first, no alert" "$(has notify)" 0
check "watch: state file"     "$(grep -E '^(state|label|author|ticket|base_at|by)=' "$tmp/act/rev-w.pr" | tr '\n' ' ')" "state=approved label=approved author=Ann ticket=ABC-123 base_at=2025-12-14T10:00:00Z by=zse-hib "
check "watch: baseline"       "$(state '.watch["tkt-w"] | length')" 1
# A new commit after my approval: news, one sticky alert with sound.
gh_answer "[$C1,$C2]" "[$R1]" "[$BOTC]" OPEN
hib tick
check "news: state new"       "$(grep -E '^(state|summary|commits)=' "$tmp/act/rev-w.pr" | tr '\n' ' ')" "state=new summary=re-review commits=1 "
check "news: alert"           "$(has 'notify [--sticky] [--sound] [--session] [rev-w] [--title] [✓ rev-w] [--message] [1 new commit]')" 1
check "news: one alert"       "$(has notify)" 1
check "news: click target"    "$(has 'client rev-run')" 1
check "news: view"            "$(view | grep news)" $'news\trev-w\tnew commits'
check "news: log"             "$(logn 'news for stopped rev-w: 1 new commit')" 1
hib tick
check "news: once per event"  "$(has notify)" 1
check "news: stays in view"   "$(view | grep -c news)" 1
# A comment that mentions me, and a new review request.
MENTION='{"author":{"login":"ann","__typename":"User"},"createdAt":"2025-12-15T11:30:00Z","body":"@me can you look again?"}'
REQ='[{"createdAt":"2025-12-15T11:40:00Z","requestedReviewer":{"login":"me"}}]'
gh_answer "[$C1,$C2]" "[$R1]" "[$BOTC,$MENTION]" OPEN "$REQ"
hib tick
check "news: mention, request" "$(has '[--message] [ann mentions you · comment by ann · your review is requested again]')" 1
check "news: re-requested"    "$(view | grep news | cut -f3)" "re-requested"
# Merged: a banner (no sticky alert, no sound).
gh_answer "[$C1,$C2]" "[$R1]" "[$BOTC,$MENTION]" MERGED "$REQ"
hib tick
check "news: merged banner"   "$(has 'notify [--session] [rev-w] [--title] [✓ rev-w] [--message] [PR merged]')" 1
check "news: merged state"    "$(grep '^state=' "$tmp/act/rev-w.pr")" "state=merged"
# A merged review is no longer watched.
watch_facts
"$JQ" '.sessions[0].rv.state = "merged"' "$FACTS" >"$FACTS.t" && mv "$FACTS.t" "$FACTS"
: >"$CALLS"
hib tick
check "merged: not watched"   "$(grep -c 'pull/7' "$CALLS.query")" 0
# The ticket's PR: a failed check.
# Only the ticket is watched now: its alias is w0.
gh_answer "[$C1,$C2]" "[$R1]" "[]" MERGED "$REQ" FAILURE
"$JQ" '.data.w0 = .data.w1 | .data |= del(.w1)' "$GH_OUT" >"$GH_OUT.t" && mv "$GH_OUT.t" "$GH_OUT"
# No client attached now: the alert has no click action.
"$JQ" '.sessions[2].clients = 0' "$FACTS" >"$FACTS.t" && mv "$FACTS.t" "$FACTS"
hib tick
check "ticket: check failed"  "$(has '[--title] [◆ tkt-w] [--message] [a check failed on PR #9]')" 1
check "ticket: sticky"        "$(grep -c 'notify \[--sticky\] \[--sound\] \[--title\] \[◆ tkt-w\]' "$CALLS")" 1
check "ticket: no client"     "$(has 'client none')" 1
# The session runs again: its news and watch end; stopped again, a new
# baseline.
facts dry '' "$(sess '{"name":"tkt-w","uc":"ticket","clients":1}')"
hib tick
check "live: news gone"       "$(view | grep -c tkt-w)" 0
check "live: watch gone"      "$(state '.watch | has("tkt-w")')" false
# A failed GraphQL call is logged and changes nothing.
reset
reg rev-w review
watch_facts
echo 'HTTP 502' >"$GH_OUT"
hib tick
check "gh fails: log"         "$(logn 'watch: GraphQL call failed')" 1
check "gh fails: no alert"    "$(has notify)" 0

# A session that this tick stops is watched in the same tick (baseline).
reset
reg rev-a review
facts on '' "$(sess "{\"name\":\"rev-a\",\"url\":\"https://github.com/o/r/pull/7\",\"rv\":$(rv_approved $((NOW - 90 * M))),\"started\":$not_idle}")"
gh_answer "[$C1]" "[$R1]" "[]" OPEN
"$JQ" '.data |= del(.w1)' "$GH_OUT" >"$GH_OUT.t" && mv "$GH_OUT.t" "$GH_OUT"
hib tick
check "stop then watch"       "$(grep -c 'w0: resource' "$CALLS.query")" 1
check "stop then baseline"    "$(state '.watch | has("rev-a")')" true

# ----- Close offer -----
reset
for n in rev-m rev-c rev-new tkt-m doc-m; do reg "$n" x; done
facts dry '' \
  "$(sess "{\"name\":\"rev-m\",\"live\":false,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 121 * M))}")" \
  "$(sess "{\"name\":\"rev-c\",\"gh\":\"closed\",\"gh_done_at\":$((NOW - 120 * M)),\"clients\":1}")" \
  "$(sess "{\"name\":\"rev-new\",\"live\":false,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 119 * M))}")" \
  "$(sess "{\"name\":\"tkt-m\",\"uc\":\"ticket\",\"live\":false,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 300 * M))}")" \
  "$(sess "{\"name\":\"doc-m\",\"uc\":\"review-doc\",\"live\":false,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 300 * M))}")"
hib tick
check "close: rows"           "$(view | grep close | sort | tr '\t\n' ': ')" "close:rev-c:closed close:rev-m:merged close:tkt-m:merged "
check "close: log once"       "$(logn 'close offer: rev-m (merged)')" 1
hib tick
check "close: log once more"  "$(logn 'close offer: rev-m (merged)')" 1
check "close: never kills"    "$(grep -c 'kill' "$CALLS")" 0
facts dry '{"close_min":0}' "$(sess "{\"name\":\"rev-m\",\"live\":false,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 999 * M))}")"
hib tick
check "close: 0 is off"       "$(view | grep -c close)" 0

# ----- Done sessions (#93) -----
reset
reg code-d code
reg code-m code
reg code-n code
facts on '' \
  "$(sess "{\"name\":\"code-d\",\"uc\":\"code\",\"started\":$not_idle,\"done\":{\"reason\":\"done\",\"why\":\"PR #12 merged\",\"at\":$((NOW - 5 * M))}}")" \
  "$(sess "{\"name\":\"code-m\",\"uc\":\"code\",\"started\":$not_idle,\"clients\":1,\"done\":{\"reason\":\"merged\",\"why\":\"its PR is merged\",\"at\":$((NOW - 130 * M))}}")" \
  "$(sess "{\"name\":\"code-n\",\"uc\":\"code\",\"started\":$not_idle}")"
hib tick
check "done: stops at once"    "$(has 'zse stop code-d')" 1
check "done: reason"           "$(grep '^hib_reason' "$tmp/reg/code-d")" "hib_reason=done"
check "done: log why"          "$(logn 'stopped code-d (hib:done): marked done: PR #12 merged')" 1
check "done: client keeps"     "$(has 'zse stop code-m')" 0
check "done: not done stays"   "$(has 'zse stop code-n')" 0
check "done: close row"        "$(view | grep close | tr '\t\n' ': ')" "close:code-m:merged "
facts on '' "$(sess "{\"name\":\"code-d\",\"uc\":\"code\",\"live\":false,\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 121 * M))}}")"
hib tick
check "done: close after min"  "$(view | grep close | tr '\t\n' ': ')" "close:code-d:done "
check "done: no kill (off)"    "$(has 'zse kill')" 0

# Automatic kill: only with ZSE_DONE_KILL_DAYS, mode on, stopped by the
# agent long enough ago, and still done.
D=86400
reset
facts on '{"kill_days":7}' \
  "$(sess "{\"name\":\"k-old\",\"uc\":\"code\",\"live\":false,\"hib_reason\":\"done\",\"hib_at\":$((NOW - 8 * D)),\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")" \
  "$(sess "{\"name\":\"k-new\",\"uc\":\"code\",\"live\":false,\"hib_reason\":\"done\",\"hib_at\":$((NOW - 6 * D)),\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")" \
  "$(sess "{\"name\":\"k-tkt\",\"uc\":\"ticket\",\"live\":false,\"hib_reason\":\"done\",\"hib_at\":$((NOW - 8 * D)),\"lin\":\"completed\"}")" \
  "$(sess "{\"name\":\"k-undone\",\"uc\":\"code\",\"live\":false,\"hib_reason\":\"idle\",\"hib_at\":$((NOW - 8 * D))}")" \
  "$(sess "{\"name\":\"k-live\",\"uc\":\"code\",\"hib_reason\":\"done\",\"hib_at\":$((NOW - 8 * D)),\"clients\":1,\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")" \
  "$(sess "{\"name\":\"k-manual\",\"uc\":\"code\",\"live\":false,\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")"
hib tick
check "kill: old done"         "$(has 'zse kill --auto k-old')" 1
check "kill: ticket done"      "$(has 'zse kill --auto k-tkt')" 1
check "kill: too new"          "$(has 'k-new')" 0
check "kill: not done"         "$(has 'k-undone')" 0
check "kill: running"          "$(has 'zse kill --auto k-live')" 0
check "kill: not stopped by hib" "$(has 'k-manual')" 0
check "kill: log"              "$(logn 'killed k-old: done (done)')" 1
check "kill: metrics"          "$(jq -r 'select(.event == "kill") | .name' "$tmp"/metrics/hib-*.jsonl | sort | tr '\n' ' ')" "k-old k-tkt "
check "kill: off the close row" "$(view | grep -c 'close.k-old')" 0
: >"$CALLS"
facts dry '{"kill_days":7}' "$(sess "{\"name\":\"k-old\",\"uc\":\"code\",\"live\":false,\"hib_reason\":\"done\",\"hib_at\":$((NOW - 8 * D)),\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")"
hib tick
check "kill: not in dry mode"  "$(has 'zse kill')" 0
printf '#!/usr/bin/env bash\necho "zse $*" >>"$CALLS"\necho "not safe" >&2\nexit 1\n' >"$tmp/bin/zse-fail"
chmod +x "$tmp/bin/zse-fail"
facts on '{"kill_days":7}' "$(sess "{\"name\":\"k-old\",\"uc\":\"code\",\"live\":false,\"hib_reason\":\"done\",\"hib_at\":$((NOW - 8 * D)),\"done\":{\"reason\":\"done\",\"why\":\"x\",\"at\":$((NOW - 9 * D))}}")"
ZSE_CMD=$tmp/bin/zse-fail hib tick
check "kill: refused is kept"  "$(logn 'kept k-old: not safe')" 1

# ----- Tickets: Linear decides; a woken session stays up (#93 fixes) -----
reset
reg tkt-open ticket
reg tkt-unk ticket
facts on '' \
  "$(sess "{\"name\":\"tkt-open\",\"uc\":\"ticket\",\"started\":$not_idle,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 300 * M)),\"lin\":\"started\"}")" \
  "$(sess "{\"name\":\"tkt-unk\",\"uc\":\"ticket\",\"started\":$not_idle,\"gh\":\"merged\",\"gh_done_at\":$((NOW - 300 * M)),\"lin\":\"unknown\"}")"
hib tick
check "ticket: merged, Linear open" "$(has 'zse stop tkt-open')" 0
check "ticket: merged, Linear unknown" "$(has 'zse stop tkt-unk')" 1
check "ticket: no close row while open" "$(view | grep -c 'close.tkt-open')" 0
reset
reg tkt-w ticket
facts on '' "$(sess "{\"name\":\"tkt-w\",\"uc\":\"ticket\",\"started\":$not_idle,\"lin\":\"completed\"}")"
hib tick
check "woken: first stop"      "$(has 'zse stop tkt-w')" 1
facts on '' "$(sess "{\"name\":\"tkt-w\",\"uc\":\"ticket\",\"started\":$NOW,\"lin\":\"completed\"}")"
hib tick
check "woken: not stopped again" "$(has 'zse stop tkt-w')" 1
check "woken: state"           "$(state '.woken["tkt-w"]')" "done"
hib tick
check "woken: next tick too"   "$(has 'zse stop tkt-w')" 1
facts on '' "$(sess "{\"name\":\"tkt-w\",\"uc\":\"ticket\",\"started\":$((NOW - 600 * M)),\"lin\":\"completed\"}")"
hib tick
check "woken: idle still stops" "$(has 'zse stop tkt-w')" 2
facts on '' "$(sess "{\"name\":\"tkt-w\",\"uc\":\"ticket\",\"live\":false,\"lin\":\"completed\"}")"
hib tick
check "woken: dropped when stopped" "$(state '.woken["tkt-w"] // "none"')" none

# ----- plan -----
reset
reg rev-a review
reg rev-b review
facts dry '' \
  "$(sess "{\"name\":\"rev-a\",\"rv\":$(rv_approved $((NOW - 90 * M))),\"started\":$not_idle}")" \
  "$(sess "{\"name\":\"rev-b\",\"rv\":$(rv_approved $((NOW - 20 * M))),\"started\":$not_idle}")"
out=$(hib plan)
check "plan: stop line"       "$(grep -c 'rev-a *stop (approved): you approved 1h30m ago' <<<"$out")" 1
check "plan: wait line"       "$(grep -c 'rev-b *running; approved in 40 min' <<<"$out")" 1
check "plan: no change"       "$([[ -e $tmp/hib/state.json || -s $CALLS ]] && echo changed || echo none)" none
check "usage"                 "$(hib nope 2>&1; echo $?)" $'usage: zse-hib tick | plan\n2'

echo
if ((fails)); then
  echo "$fails check(s) failed"
  exit 1
fi
echo "all checks passed"
