# zse-hib — automatic hibernation of zse sessions (roadmap #79).
#
# Plain bash, run by the `zse-hib` wrapper in zellij.nix, which sets:
#   ZSE_SOURCE  zse (the facts, `zse stop`)
#   ZSE_CI_JQ   zse-ci.jq (a PR → its review state, as the review pane has it)
#   ZSE_NOTIFY  zse-notify (macOS alerts)
#   JQ
#
#   zse-hib tick   one run; the zse agent (`zse agent tick`, every 5 min)
#                  calls it after the stale refresh
#   zse-hib plan   what a tick would decide now, one line per session; no
#                  stop, no alert, no state change
#
# A tick:
#  1. reads the facts from zse (_z_hib_facts: the sessions, their Claude
#     activity, clients, review state, stale cache, the mode and the
#     values of the work file);
#  2. applies the rules to every running session (first due rule wins):
#       done      any: zse says it is done (#93: the `zse done` marker, or
#                 a code session whose PRs are merged or closed); ticket /
#                 project: the Linear issue or project is completed or
#                 canceled (a merged PR only when Linear is unknown)
#                                                               at once
#     A session that the agent stopped and that runs again (a wake) is
#     not stopped again by the same rule while it runs (state: woken).
#       approved  review: my review approves, nothing new since
#                                                ZSE_HIB_APPROVED_MIN (60)
#       changes   review: I asked for changes, nothing new since
#                                                ZSE_HIB_CHANGES_MIN (240)
#       idle      no client, Claude idle / exited / waiting / not running,
#                 no transcript write             ZSE_HIB_IDLE_MIN (480)
#     Never: a client attached, Claude busy or agents running, the shift
#     and on-call sessions of this week, ZSE_HIB_KEEP. Mode `on` stops
#     the session (`zse stop`, registry keys hib_reason and hib_at); `dry`
#     logs once what it would do and the picker shows `⏾? <reason>`;
#   3. watches stopped reviews and tickets with one GraphQL call: a review
#     gets the state file of the review pane (zse-ci), so the picker shows
#     `new`; news (new commits, comments, reviews, a mention, a new review
#     request, merged / closed; for a ticket's PR a review or a failed
#     check) gives one alert per event through zse-notify. The first watch
#     of a session only records what is there (no alert for old news);
#  4. lists sessions that have been done (#93) or whose PR has been merged
#     or closed for ZSE_HIB_CLOSE_MIN (120) for the close row of the
#     picker; with ZSE_DONE_KILL_DAYS above 0 (mode `on` only), kills a
#     session it stopped that long ago and that is still done
#     (`zse kill --auto`: never when its worktree is not safe);
#  5. writes view.tsv for the picker, the events (stop, wake, dry-run stop, kill)
#     to the #78 metrics (hib-<YYYY-MM>.jsonl), its state (state.json) and
#     log lines (area `hib`) to the zse log.
#
# Test hooks: ZSE_HIB_FACTS (a command that prints the facts), ZSE_CMD (a
# `zse` command: `stop NAME`, `kill --auto NAME`), ZSE_GH (gh), ZSE_NOTIFY.

set -uo pipefail

JQ=${JQ:-jq}
NOTIFY=${ZSE_NOTIFY:-zse-notify}
GH=${ZSE_GH:-gh}

usage() {
  echo "usage: zse-hib tick | plan" >&2
  exit 2
}

# log LEVEL MESSAGE [DETAIL] — one line in the zse log in the format of
# _z_log (zse.zsh), area `hib`; DETAIL lines follow with `  | `.
log() {
  local level=$1 msg=$2 detail=${3:-} f entry l
  local -A rank=([debug]=1 [info]=2 [warn]=3 [error]=4)
  ((${rank[$level]:-2} >= ${rank[${ZSE_LOG_LEVEL:-info}]:-2})) || return 0
  f=${ZSE_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/zse.log}
  if [[ ! -e $f ]]; then
    mkdir -p "$(dirname "$f")" 2>/dev/null && (umask 077 && : >>"$f") 2>/dev/null || return 0
  fi
  entry="$(date +%Y-%m-%dT%H:%M:%S%z) $(tr '[:lower:]' '[:upper:]' <<<"$level") hib [$$] ${msg//$'\n'/ }"
  if [[ -n $detail ]]; then
    while IFS= read -r l; do entry+=$'\n'"  | $l"; done < <(head -n 20 <<<"$detail")
  fi
  printf '%s\n' "$entry" >>"$f" 2>/dev/null
  return 0
}

# facts — the facts JSON (see _z_hib_facts in zse.zsh).
facts() {
  if [[ -n ${ZSE_HIB_FACTS:-} ]]; then
    $ZSE_HIB_FACTS
  else
    # shellcheck disable=SC2016 # expanded by zsh, not here
    zsh -fc 'source "$ZSE_SOURCE" && _z_hib_facts'
  fi
}

# zse_cmd ARGS — zse ARGS (zse is a zsh function).
zse_cmd() {
  if [[ -n ${ZSE_CMD:-} ]]; then
    "$ZSE_CMD" "$@"
  else
    # shellcheck disable=SC2016 # expanded by zsh, not here
    NO_COLOR=1 zsh -fc 'source "$ZSE_SOURCE" && zse "$@"' zse "$@"
  fi
}

# reg_set NAME KEY VALUE — set one key in the session's registry file.
reg_set() {
  local f=$reg_dir/$1
  [[ -r $f ]] || return 1
  { grep -v "^$2=" "$f"; printf '%s=%s\n' "$2" "$3"; } >"$f.hib.$$" && mv "$f.hib.$$" "$f"
}

# ----- Rules -----

# The plan: facts on stdin, the state as $st → {actions: [{name, uc,
# action: stop | would | keep | none, rule, reason, why, keep, wait}],
# seen, attached}. reason: short, for the picker (`approved`); why: for the
# log. seen: when a rule's condition was first true (the start time of
# approved / changes when the review state has no base_at); attached: when
# a client was last attached.
# shellcheck disable=SC2016 # jq, not shell
PLAN_JQ='
def dur: if . >= 3600 then "\(. / 3600 | floor)h\(. % 3600 / 60 | floor | tostring | if length < 2 then "0" + . else . end)m"
         else "\(. / 60 | floor)m" end;
.now as $now | .cfg as $c
| [.sessions[] | select(.live) | . as $s
   | ($st.seen[$s.name] // {}) as $seen
   # Started again after a stop by this agent: the rule that stopped it
   # does not stop it again (only another rule can).
   | ($st.woken[$s.name] // $st.stopped[$s.name].rule // "") as $woke
   | (if $s.clients != 0 then $now else ($st.attached[$s.name] // 0) end) as $att
   | ([$s.started, $s.conv_mtime, $att] | max) as $last
   | ($s.rv.base_at // 0) as $base
   | [ (if $s.done != null then
          {rule: "done", reason: $s.done.reason, since: $now, min: 0,
           why: (if $s.done.reason == "done" then "marked done: \($s.done.why)" else $s.done.why end)}
        else empty end),
       (if ($s.uc == "ticket" or $s.uc == "project") then
          (if $s.lin == "completed" then {reason: "done", why: "the Linear \($s.uc | if . == "ticket" then "issue" else . end) is completed"}
           elif $s.lin == "canceled" then {reason: "canceled", why: "the Linear \($s.uc | if . == "ticket" then "issue" else . end) is canceled"}
           elif $s.gh == "merged" and ($s.lin | IN("", "unknown")) then {reason: "merged", why: "its PR is merged (Linear state unknown)"}
           else empty end) + {rule: "done", since: $now, min: 0}
        else empty end),
       (if $s.uc == "review" and $c.approved_min > 0 and $s.rv.state == "approved" and $s.rv.label != "new comments" then
          (if $base > 0 then $base else ($seen.approved // $now) end) as $t
          | {rule: "approved", reason: "approved", since: $t, min: $c.approved_min,
             why: "you approved \($now - $t | dur) ago, nothing new since"}
        else empty end),
       (if $s.uc == "review" and $c.changes_min > 0 and $s.rv.state == "submitted" and $s.rv.label == "chg requested" then
          (if $base > 0 then $base else ($seen.changes // $now) end) as $t
          | {rule: "changes", reason: "chg requested", since: $t, min: $c.changes_min,
             why: "you asked for changes \($now - $t | dur) ago, no new commit since"}
        else empty end),
       (if $c.idle_min > 0 and ($s.act | IN("idle", "exited", "waiting", "?")) then
          {rule: "idle", reason: "idle", since: $last, min: $c.idle_min,
           why: "no client, Claude \(if $s.act == "?" then "not running" elif $s.act == "waiting" then "waits for input" else $s.act end), no transcript write for \($now - $last | dur)"}
        else empty end)
     ] | map(select(.rule != $woke)) as $cands
   | ([$cands[] | select(.since + .min * 60 <= $now)] | first) as $hit
   | (if $s.clients > 0 then "\($s.clients) client\(if $s.clients > 1 then "s" else "" end) attached"
      elif $s.clients < 0 then "clients unknown"
      elif $s.act == "busy" then "Claude busy"
      elif $s.agents > 0 then "\($s.agents) agent\(if $s.agents > 1 then "s" else "" end) running"
      elif $s.keep != "" then $s.keep
      else null end) as $keep
   | {name: $s.name, uc: $s.uc,
      action: (if $hit == null then "none" elif $keep != null then "keep" else "stop" end),
      rule: ($hit.rule // ""), reason: ($hit.reason // ""), why: ($hit.why // ""), keep: $keep,
      wait: ([$cands[] | select(.since + .min * 60 > $now) | {rule, left: (.since + .min * 60 - $now)}] | first),
      seen: ([$cands[] | select(.rule == "approved" or .rule == "changes") | {key: .rule, value: ($seen[.rule] // $now)}] | from_entries),
      att: $att, woke: $woke}
  ] as $a
| {actions: [$a[] | del(.seen, .att, .woke)],
   woken: ([$a[] | select(.woke != "") | {key: .name, value: .woke}] | from_entries),
   seen: ([$a[] | select(.seen != {}) | {key: .name, value: .seen}] | from_entries),
   attached: ([$a[] | select(.att > 0) | {key: .name, value: .att}] | from_entries)}'

# ----- Watch -----

# The GraphQL query for the watch: stopped reviews (not merged or closed)
# and stopped tickets with a branch; aliases w0, w1, …. Facts on stdin,
# $stopped: the names this tick stopped. Prints nothing when there is
# nothing to watch; else `alias<TAB>name<TAB>kind` lines, then the query on
# the last line.
# shellcheck disable=SC2016 # jq, not shell
WATCH_Q_JQ='
def q: gsub("[\"\\\\]"; "");
[.sessions[] | select((.live | not) or (.name | IN($stopped[])))
  | if .uc == "review" and (.url | test("^https://github\\.com/[^/]+/[^/]+/pull/[0-9]+$"))
       and ((.rv.state // "") | IN("merged", "closed") | not) then {name, kind: "review", url}
    elif .uc == "ticket" and .repo != "" and .branch != "" then {name, kind: "ticket", repo, branch}
    else empty end] as $w
| if ($w | length) == 0 then empty else
  ($w | to_entries | map(.value + {alias: "w\(.key)"})) as $w
  | ($w[] | "\(.alias)\t\(.name)\t\(.kind)"),
    ("query { viewer { login } " + ([$w[] |
      if .kind == "review" then
        "\(.alias): resource(url: \"\(.url | q)\") { ... on PullRequest { url createdAt title body state isDraft reviewDecision mergeable headRefName baseRefName headRefOid author { login __typename ... on User { name } } assignees(first: 10) { nodes { login name } } commits(last: 50) { nodes { commit { oid committedDate messageHeadline } } } reviews(last: 50) { nodes { author { login __typename } state submittedAt body commit { oid } } } comments(last: 50) { nodes { author { login __typename } createdAt body } } timelineItems(last: 20, itemTypes: [REVIEW_REQUESTED_EVENT]) { nodes { ... on ReviewRequestedEvent { createdAt requestedReviewer { ... on User { login } } } } } checks: commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 50) { nodes { __typename ... on CheckRun { name conclusion status startedAt checkSuite { workflowRun { workflow { name } } } } ... on StatusContext { context state createdAt } } } } } } } } }"
      else
        "\(.alias): repository(owner: \"\(.repo | split("/")[0] | q)\", name: \"\(.repo | split("/")[1] | q)\") { pullRequests(headRefName: \"\(.branch | q)\", first: 1, orderBy: {field: CREATED_AT, direction: DESC}) { nodes { number url state reviews(last: 20) { nodes { author { login __typename } state submittedAt } } commits(last: 1) { nodes { commit { oid statusCheckRollup { state } } } } } } }"
      end] | join(" ")) + " }")
  end'

# A review from the GraphQL answer → the shape of `gh pr view --json`
# (what zse-ci.jq reads). Bots get the `app/` prefix that gh gives them.
# shellcheck disable=SC2016 # jq, not shell
PR_SHAPE_JQ='
def who: if . == null then {login: ""} else {login: ((if .__typename == "Bot" then "app/" else "" end) + (.login // "")), name: (.name // null)} end;
{url, createdAt, title, body, state, isDraft, reviewDecision, mergeable, headRefName, baseRefName, headRefOid,
 author: (.author | who), assignees: (.assignees.nodes // []),
 commits: [(.commits.nodes // [])[].commit],
 reviews: [(.reviews.nodes // [])[] | .author |= who],
 comments: [(.comments.nodes // [])[] | .author |= who],
 statusCheckRollup: [((.checks.nodes // [])[0].commit.statusCheckRollup.contexts.nodes // [])[]
   | if .__typename == "CheckRun" then {name, conclusion, status, startedAt, workflowName: (.checkSuite.workflowRun.workflow.name // "")}
     else {context, state, createdAt} end],
 requests: [(.timelineItems.nodes // [])[] | select(.requestedReviewer.login != null) | {login: .requestedReviewer.login, at: .createdAt}]}'

# The review pane's state (zse-ci.sh render) from zse-ci.jq's output, plus
# the events of the watch. --argjson pr (the PR in gh shape), --arg me.
# A review request for me after my last review: `new`, `re-review`.
# Events: {key, short, text, quiet} (quiet: a banner, not a sticky alert).
# shellcheck disable=SC2016 # jq, not shell
REVIEW_JQ='
. as $s
| ($s.base_at // "") as $b
| ([$pr.requests[] | select(.login == $me) | .at] | max) as $req
| ($req != null and $b != "" and $req > $b) as $rereq
| ($s.counts.commits) as $nc | ($s.counts.comments) as $nm | ($s.counts.reviews) as $nr
| (if $s.review_state == "merged" or $s.review_state == "closed" then {state: $s.review_state, label: $s.review_state, summary: ""}
   elif $s.review_state == "new" and $s.base == null then {state: "new", label: "pending", summary: "pending"}
   elif $s.review_state == "new" then
     {state: "new", label: "new", summary: ([
        (if $nc > 0 and ($s.my_review | IN("approved", "changes requested")) then "re-review"
         elif $nc > 0 then "+\($nc) \uf417" else empty end),
        (if $nm > 0 then "+\($nm) \uf41f" else empty end),
        (if $nr > 0 then "+\($nr) \uf4af" else empty end)] | join(" | "))}
   elif $rereq then {state: "new", label: "new", summary: "re-review"}
   elif $s.review_state == "approved" then {state: "approved", label: (if $nm > 0 then "new comments" else "approved" end), summary: ""}
   else {state: "submitted", label: (if $s.local then "not posted" elif $s.my_review == "changes requested" then "chg requested" else "commented" end), summary: ""}
   end) as $st
| ([$pr.comments[] | select(.author.login != $me and ($b == "" or .createdAt > $b)
     and ((.body // "") | test("@" + $me + "\\b"; "i")))] | last) as $mention
| {state: $st.state, label: $st.label, summary: $st.summary,
   author: ($s.author // ""), bot: ($s.bot // false), head: ($s.branch // ""), base: ($s.base_branch // ""),
   ticket: ($s.ticket // ""), commits: $nc, comments: $nm, reviews: $nr,
   wait_since: (if $rereq and $s.review_state != "new" then $req else ($s.wait_since // "") end), base_at: $b,
   events: [
     (if $s.review_state == "merged" then {key: "merged", short: "merged", text: "PR merged", quiet: true} else empty end),
     (if $s.review_state == "closed" then {key: "closed", short: "closed", text: "PR closed", quiet: true} else empty end),
     (if $rereq then {key: "request:\($req)", short: "re-requested", text: "your review is requested again"} else empty end),
     (if $mention != null then {key: "mention:\($mention.createdAt)", short: "mention", text: "\($mention.author.login) mentions you"} else empty end),
     (if $nc > 0 then {key: "commit:\($s.new_commits[-1].oid)", short: "new commits", text: "\($nc) new commit\(if $nc > 1 then "s" else "" end)"} else empty end),
     ($s.new_others[] | {key: "\(.kind):\(.at):\(.author)", short: (if .kind == "comment" then "new comment" else "new review" end),
       text: (if .kind == "comment" then "comment by \(.author)" else "\(.kind | sub("_"; " ")) by \(.author)" end)})
   ]}'

# A stopped ticket's PR → events (a review by someone else, a failed
# check). --arg me.
# shellcheck disable=SC2016 # jq, not shell
TICKET_JQ='
(.pullRequests.nodes // [])[0] as $p
| if $p == null then [] else
  [($p.reviews.nodes // [])[] | select(.author.login != $me and .author.__typename != "Bot")
     | {key: "review:\(.submittedAt):\(.author.login)", short: "new review",
        text: "\(.state | ascii_downcase | sub("_"; " ")) by \(.author.login) on PR #\($p.number)"}]
  + [($p.commits.nodes // [])[0].commit | select(.statusCheckRollup.state // "" | IN("FAILURE", "ERROR"))
     | {key: "check:\(.oid)", short: "CI failed", text: "a check failed on PR #\($p.number)"}]
  end'

# write_review_state NAME JSON — the state file of the review pane
# (zse-ci.sh write_state) from REVIEW_JQ's output.
write_review_state() {
  local f="$activity_dir/$1.pr"
  mkdir -p "$activity_dir" || return 1
  "$JQ" -r --arg at "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" '
    "state=\(.state)", "label=\(.label)",
    (if .author != "" then "author=\(.author)" else empty end),
    (if .bot then "bot=1" else empty end),
    (if .head != "" then "head=\(.head)" else empty end),
    (if .base != "" then "base=\(.base)" else empty end),
    (if .ticket != "" then "ticket=\(.ticket)" else empty end),
    (if .summary != "" then "summary=\(.summary)" else empty end),
    "commits=\(.commits)", "comments=\(.comments)", "reviews=\(.reviews)",
    (if .wait_since != "" then "wait_since=\(.wait_since)" else empty end),
    (if .base_at != "" then "base_at=\(.base_at)" else empty end),
    "at=\($at)", "by=zse-hib"' <<<"$2" >"$f.hib.$$" && mv "$f.hib.$$" "$f"
}

# ----- Tick -----

# rss_of NAME — the session's RSS (MiB) in the newest resource sample.
rss_of() {
  [[ -n $res_last ]] || { echo 0; return; }
  "$JQ" -r --arg n "$1" '[.sessions[]? | select(.name == $n) | .rss_mb] | first // 0' <<<"$res_last" 2>/dev/null || echo 0
}

# event KIND NAME USE_CASE RULE — one line in the #78 metrics.
event() {
  local rss=0
  [[ $1 == stop || $1 == would ]] && rss=$(rss_of "$2")
  mkdir -p "$metrics_dir" 2>/dev/null || return 0
  "$JQ" -cn --argjson at "$now" --arg e "$1" --arg n "$2" --arg uc "$3" --arg r "$4" --argjson rss "${rss:-0}" \
    '{at: $at, event: $e, name: $n, use_case: $uc, rule: $r, rss_mb: $rss}' >>"$metrics_dir/hib-$month.jsonl" 2>/dev/null
}

tick() {
  local plan_only=${1:-}
  local F mode line name uc action rule reason why keep st new_state
  F=$(facts) || { log error "cannot read the facts from zse"; return 1; }
  "$JQ" -e '.sessions' >/dev/null 2>&1 <<<"$F" || { log error "bad facts from zse" "${F:0:400}"; return 1; }
  mode=$("$JQ" -r '.mode' <<<"$F")
  now=$("$JQ" -r '.now' <<<"$F")
  reg_dir=$("$JQ" -r '.dirs.reg' <<<"$F")
  activity_dir=$("$JQ" -r '.dirs.activity' <<<"$F")
  hib_dir=$("$JQ" -r '.dirs.hib' <<<"$F")
  metrics_dir=$("$JQ" -r '.dirs.metrics' <<<"$F")
  month=$("$JQ" -rn --argjson t "$now" '$t | strftime("%Y-%m")')
  local state_f="$hib_dir/state.json" view_f="$hib_dir/view.tsv"

  if [[ $mode == off ]]; then
    [[ -n $plan_only ]] && echo "hibernation is off (ZSE_HIBERNATE=off)"
    rm -f "$view_f"
    return 0
  fi
  if [[ $mode != on && $mode != dry ]]; then
    log warn "unknown ZSE_HIBERNATE '$mode': dry run"
    mode=dry
  fi
  st='{}'
  [[ -r $state_f ]] && st=$("$JQ" -c 'if type == "object" then . else {} end' "$state_f" 2>/dev/null)
  [[ -n $st ]] || st='{}'

  local plan
  plan=$("$JQ" -c --argjson st "$st" "$PLAN_JQ" <<<"$F") || { log error "the rules failed (jq)"; return 1; }

  if [[ -n $plan_only ]]; then
    printf 'mode %s · %s\n' "$mode" "$("$JQ" -rn --argjson t "$now" '$t | localtime | strftime("%Y-%m-%d %H:%M")')"
    "$JQ" -r '.actions[] | [.name, (if .action == "stop" then "stop (" + .rule + "): " + .why
      elif .action == "keep" then "keep (" + .keep + "), else stop (" + .rule + "): " + .why
      elif .wait != null then "running; " + .wait.rule + " in \(.wait.left / 60 | ceil) min"
      else "running" end)] | @tsv' <<<"$plan" | column -t -s $'\t'
    return 0
  fi

  mkdir -p "$hib_dir" || { log error "cannot create $hib_dir"; return 1; }
  res_last=""
  [[ -r $metrics_dir/res-$month.jsonl ]] && res_last=$(tail -n 1 "$metrics_dir/res-$month.jsonl")

  # Wakes: a session the agent stopped runs again. Its watch ends.
  local -a stopped_now=()
  while IFS=$'\t' read -r name uc rule; do
    [[ -n $name ]] || continue
    log info "woke $name (stopped by hib:$rule)"
    event wake "$name" "$uc" "$rule"
  done < <("$JQ" -r --argjson st "$st" '.sessions[] | select(.live and $st.stopped[.name] != null)
    | [.name, (.uc | if . == "" then "-" else . end), $st.stopped[.name].rule] | @tsv' <<<"$F")

  # Stops and dry-run stops.
  local would_new='{}' stopped_new='{}' at_iso
  at_iso=$("$JQ" -rn --argjson t "$now" '$t | todate')
  while IFS=$'\t' read -r action name uc rule reason why keep; do
    case $action in
      stop)
        if [[ $mode == on ]]; then
          reg_set "$name" hib_reason "$reason"
          reg_set "$name" hib_at "$at_iso"
          local out
          if out=$(zse_cmd stop "$name" 2>&1); then
            log info "stopped $name (hib:$rule): $why"
            event stop "$name" "$uc" "$rule"
            stopped_now+=("$name")
            stopped_new=$("$JQ" -c --arg n "$name" --arg r "$rule" --argjson at "$now" '. + {($n): {rule: $r, at: $at}}' <<<"$stopped_new")
          else
            log error "zse stop $name failed" "$out"
          fi
        else
          if [[ $("$JQ" -r --arg n "$name" '.would[$n] // ""' <<<"$st") != "$rule" ]]; then
            log info "dry run: would stop $name (hib:$rule): $why"
            event would "$name" "$uc" "$rule"
          fi
          would_new=$("$JQ" -c --arg n "$name" --arg r "$rule" '. + {($n): $r}' <<<"$would_new")
        fi
        ;;
      keep) log debug "keeps $name ($keep); else hib:$rule: $why" ;;
    esac
  done < <("$JQ" -r '.actions[] | select(.action != "none") | [.action, .name, (.uc | if . == "" then "-" else . end), .rule, .reason, .why, (.keep // "")] | @tsv' <<<"$plan")

  # The watch: one GraphQL call for all stopped reviews and tickets.
  local -a wq=()
  local stopped_json news_new watch_new
  stopped_json=$(printf '%s\n' "${stopped_now[@]+"${stopped_now[@]}"}" | "$JQ" -Rsc 'split("\n") | map(select(. != ""))')
  watch_new=$("$JQ" -c --argjson st "$st" '[.sessions[] | select(.live | not) | .name] as $off
    | ($st.watch // {}) | with_entries(select(.key | IN($off[])))' <<<"$F")
  news_new=$("$JQ" -c --argjson st "$st" '[.sessions[] | select(.live | not) | .name] as $off
    | ($st.news // {}) | with_entries(select(.key | IN($off[])))' <<<"$F")
  mapfile -t wq < <("$JQ" -r --argjson stopped "$stopped_json" "$WATCH_Q_JQ" <<<"$F")
  local client_session
  client_session=$("$JQ" -r --argjson stopped "$stopped_json" \
    '[.sessions[] | select(.live and .clients > 0 and (.name | IN($stopped[]) | not)) | .name] | first // ""' <<<"$F")
  if ((${#wq[@]} > 1)); then
    local query=${wq[${#wq[@]} - 1]} resp me alias kind data events msg short quiet
    unset "wq[${#wq[@]} - 1]"
    if resp=$("$GH" api graphql -f query="$query" 2>&1) && me=$("$JQ" -r '.data.viewer.login // empty' <<<"$resp" 2>/dev/null) && [[ -n $me ]]; then
      for line in "${wq[@]}"; do
        IFS=$'\t' read -r alias name kind <<<"$line"
        data=$("$JQ" -c --arg a "$alias" '.data[$a] // empty' <<<"$resp")
        [[ -n $data && $data != null ]] || { log debug "watch: no data for $name"; continue; }
        if [[ $kind == review ]]; then
          local pr marker slug num
          pr=$("$JQ" -c "$PR_SHAPE_JQ" <<<"$data") || continue
          # The local review marker of /review-plus:review, as in zse-ci.sh.
          slug=$("$JQ" -r '.url | capture("github.com/(?<s>[^/]+/[^/]+)/pull/(?<n>[0-9]+)") | "\(.s) \(.n)"' <<<"$pr" 2>/dev/null)
          num=${slug#* } slug=${slug% *}
          marker=null
          local rdir=${ZSE_REVIEW_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/reviews}
          [[ -n $slug && -r $rdir/$slug/$num.json ]] \
            && marker=$("$JQ" -c 'if type == "object" then . else null end' "$rdir/$slug/$num.json" 2>/dev/null)
          [[ -n $marker ]] || marker=null
          local s r
          if ! s=$("$JQ" --arg me "$me" --argjson local "$marker" -f "$ZSE_CI_JQ" <<<"$pr" 2>&1) \
            || ! r=$("$JQ" -c --arg me "$me" --argjson pr "$pr" "$REVIEW_JQ" <<<"$s" 2>&1); then
            log error "watch: cannot read the PR of $name" "$s"
            continue
          fi
          write_review_state "$name" "$r" || log error "watch: cannot write the state of $name"
          events=$("$JQ" -c '.events' <<<"$r")
        else
          events=$("$JQ" -c --arg me "$me" "$TICKET_JQ" <<<"$data") || continue
        fi
        # News: events not seen before. The first watch only records them.
        local known
        known=$("$JQ" -c --arg n "$name" '.[$n] // null' <<<"$watch_new")
        if [[ $known == null ]]; then
          watch_new=$("$JQ" -c --arg n "$name" --argjson e "$events" '. + {($n): [$e[].key]}' <<<"$watch_new")
          log debug "watch: started for $name ($("$JQ" -r length <<<"$events") known events)"
          continue
        fi
        local fresh
        fresh=$("$JQ" -c --argjson k "$known" '[.[] | select(.key | IN($k[]) | not)]' <<<"$events")
        [[ $fresh != '[]' ]] || continue
        watch_new=$("$JQ" -c --arg n "$name" --argjson f "$fresh" '.[$n] += [$f[].key]' <<<"$watch_new")
        msg=$("$JQ" -r '[.[].text] | unique | join(" · ")' <<<"$fresh")
        short=$("$JQ" -r '.[0].short' <<<"$fresh")
        quiet=$("$JQ" -r 'all(.quiet == true)' <<<"$fresh")
        news_new=$("$JQ" -c --arg n "$name" --arg s "$short" --arg t "$msg" --argjson at "$now" \
          '.[$n] = {short: $s, text: ((.[$n].text // "") as $o | if $o == "" then $t else $o + " · " + $t end), at: $at}' <<<"$news_new")
        uc=$("$JQ" -r --arg n "$name" '.sessions[] | select(.name == $n) | .uc' <<<"$F")
        local icon
        case $uc in review) icon='✓' ;; ticket) icon='◆' ;; *) icon='⏾' ;; esac
        log info "news for stopped $name: $msg"
        # A click switches the Zellij client that is attached now (the agent
        # runs outside Zellij); without one, the alert has no click action.
        local -a nargs=()
        [[ $quiet == true ]] || nargs+=(--sticky --sound)
        if [[ -n $client_session ]]; then
          ZELLIJ=0 ZELLIJ_SESSION_NAME=$client_session "$NOTIFY" "${nargs[@]}" --session "$name" \
            --title "$icon $name" --message "$msg" >/dev/null 2>&1
        else
          "$NOTIFY" "${nargs[@]}" --title "$icon $name" --message "$msg" >/dev/null 2>&1
        fi
      done
    else
      log warn "watch: GraphQL call failed" "${resp:0:400}"
    fi
  fi

  # The close row: a done session (#93), or a review or ticket whose PR has
  # been merged or closed, for ZSE_HIB_CLOSE_MIN.
  local close
  close=$("$JQ" -c '.now as $now | .cfg.close_min as $m
    | [.sessions[] | select($m > 0) | . as $s
       | if $s.done != null and $s.done.at > 0 and $now - $s.done.at >= $m * 60 then {key: .name, value: $s.done.reason}
         elif (.uc == "review" or (.uc == "ticket" and (.lin | IN("", "unknown", "completed", "canceled"))))
           and (.gh | IN("merged", "closed")) and .gh_done_at > 0 and $now - .gh_done_at >= $m * 60 then {key: .name, value: .gh}
         else empty end] | from_entries' <<<"$F")
  while IFS=$'\t' read -r name reason; do
    [[ -n $name ]] && log info "close offer: $name ($reason)"
  done < <("$JQ" -r --argjson st "$st" 'to_entries[] | select(($st.close // {})[.key] == null) | [.key, .value] | @tsv' <<<"$close")

  # Automatic kill (#93, off with ZSE_DONE_KILL_DAYS=0): a session this
  # agent stopped at least that long ago, not running since, and still
  # done. `zse kill --auto` keeps it when its worktree is not safe.
  if [[ $mode == on ]]; then
    local out
    while IFS=$'\t' read -r name uc reason; do
      [[ -n $name ]] || continue
      if out=$(zse_cmd kill --auto "$name" 2>&1); then
        log info "killed $name: done ($reason) and stopped for ZSE_DONE_KILL_DAYS"
        event kill "$name" "$uc" "$reason"
        close=$("$JQ" -c --arg n "$name" 'del(.[$n])' <<<"$close")
      else
        log info "kept $name: $out"
      fi
    done < <("$JQ" -r '.now as $now | .cfg.kill_days as $d
      | .sessions[] | select(($d // 0) > 0 and (.live | not) and .hib_reason != "" and .hib_at > 0
          and $now - .hib_at >= $d * 86400
          and (.done != null or (.lin | IN("completed", "canceled"))
               or ((.gh | IN("merged", "closed")) and (.uc != "ticket" and .uc != "project" or (.lin | IN("", "unknown"))))))
      | [.name, (.uc | if . == "" then "-" else . end),
         (if .done != null then .done.reason elif (.gh | IN("merged", "closed")) then .gh else .lin end)] | @tsv' <<<"$F")
  fi

  # The picker's view and the state.
  {
    [[ $mode == dry ]] && "$JQ" -r '.actions[] | select(.action == "stop") | ["would", .name, .reason] | @tsv' <<<"$plan"
    "$JQ" -r 'to_entries[] | ["news", .key, .value.short] | @tsv' <<<"$news_new"
    "$JQ" -r 'to_entries[] | ["close", .key, .value] | @tsv' <<<"$close"
  } >"$view_f.$$" && mv "$view_f.$$" "$view_f"

  new_state=$("$JQ" -c --argjson st "$st" --argjson would "$would_new" --argjson stopped "$stopped_new" \
    --argjson watch "$watch_new" --argjson news "$news_new" --argjson close "$close" --argjson plan "$plan" '
    [.sessions[].name] as $names | [.sessions[] | select(.live) | .name] as $live
    | ($plan) as $p
    | {seen: $p.seen, attached: $p.attached, woken: $p.woken,
       would: $would,
       stopped: ((($st.stopped // {}) | with_entries(select((.key | IN($names[])) and (.key | IN($live[]) | not)))) + $stopped),
       watch: $watch, news: $news, close: $close}' <<<"$F")
  if [[ -n $new_state ]]; then
    printf '%s\n' "$new_state" >"$state_f.$$" && mv "$state_f.$$" "$state_f"
  else
    log error "cannot write $state_f"
  fi
  return 0
}

case ${1:-} in
  tick) tick ;;
  plan) tick plan ;;
  *) usage ;;
esac
