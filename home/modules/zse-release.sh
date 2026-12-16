# zse-release — the release pane of the `shift` layout (roadmap #55).
#
# Plain bash, run by the `zse-release` wrapper in zellij.nix, which sets:
#   ZSE_RELEASE_JQ  zse-release.jq (jq definitions)
#   ZSE_SOURCE      zse (for the roles lookup, _z_shift_roles)
#   ZSE_TIPS_REPO   the repo's zse-tips (fallback for the tips and signatures)
#   JQ, TIMEOUT, UNZIP
#
# Shows the release clock, the pipeline board (the pages data of the
# pipeline repo plus gh), the pending QA block and the problem list, sorted
# by priority. Data from `gh` only (HTTPS, no Claude): every 60 s on
# weekdays from the canary hour to the cut-off, every 5 min outside; the
# pages artifact at most every 5 min. The problem on the cursor goes to the
# tips pane (`<cache>/<session>.release.tip`) and the top problem to the tab
# name.
#
# Keys: j/k (or arrows) move, c canary, f full, R re-run failed jobs (c f R
# only when you are RM, else locked; each asks y/N first), v request cover,
# y / d accept / decline the cover request on the cursor, x cancel your own,
# o open, n release page, a ask Claude, r refresh, q quit.
# Cover requests go through zse-shift-cover ($ZSE_SHIFT_COVER).
#
# The repos, workflows, release times and deploy windows come from the work
# file (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh; zsh syntax): the
# ZSE_REL_* values in home/modules/zse-work.example.zsh. Without the
# release repos the pane shows one line that says so.
#
# ZSE_RELEASE_LIB=1: define the functions only (for zse_release_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
UNZIP=${UNZIP:-unzip}
session=${ZELLIJ_SESSION_NAME:-shift}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
COVER=${ZSE_SHIFT_COVER:-zse-shift-cover}

# ----- Work settings -----

work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
WORK_VARS=(ZSE_REL_WS_REPO ZSE_REL_CP_REPO ZSE_REL_INFRA_REPO ZSE_REL_PIPE_REPO ZSE_REL_PAGES_URL
  ZSE_REL_NOTION_DB ZSE_REL_WF_SCHEDULER ZSE_REL_WF_TAG_CI ZSE_REL_WF_FLEET ZSE_REL_WF_QA_GATE
  ZSE_REL_WF_CP ZSE_REL_WF_INFRA ZSE_REL_E2E_LABEL ZSE_REL_QA_CHECK ZSE_REL_DAYS ZSE_REL_TAG_AT
  ZSE_REL_CANARY_AT ZSE_REL_FULL_AT ZSE_REL_CUTOFF ZSE_REL_SOAK_MIN ZSE_REL_SVC_TZ ZSE_REL_SVC_HOURS
  ZSE_REL_SVC_FRI ZSE_REL_INFRA_TZ ZSE_REL_INFRA_HOURS ZSE_REL_INFRA_FRI ZSE_REL_FREEZE_FROM
  ZSE_REL_FREEZE_TO)
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1; shift
    for v in "$@"; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" "${WORK_VARS[@]}" 2>/dev/null)"
fi

# Repos (owner/name). WS: the repo that is tagged and released; TS: the
# services repo with the release scheduler, the E2E PR and the fleet
# rollout; INFRA: the infra repo; PIPE: the repo whose `github-pages`
# artifact has the pipeline data (data/<repo name>.json).
WS=${ZSE_REL_WS_REPO:-} TS=${ZSE_REL_CP_REPO:-} INFRA=${ZSE_REL_INFRA_REPO:-} PIPE=${ZSE_REL_PIPE_REPO:-}
PAGES_URL=${ZSE_REL_PAGES_URL:-} NOTION_DB=${ZSE_REL_NOTION_DB:-}
# Workflow file names; an empty one turns its source off.
WF_SCHED=${ZSE_REL_WF_SCHEDULER:-} WF_TAG_CI=${ZSE_REL_WF_TAG_CI:-} WF_FLEET=${ZSE_REL_WF_FLEET:-}
WF_QA_GATE=${ZSE_REL_WF_QA_GATE:-} WF_CP=${ZSE_REL_WF_CP:-} WF_INFRA=${ZSE_REL_WF_INFRA:-}
# The E2E PR's label and the QA check on it.
E2E_LABEL=${ZSE_REL_E2E_LABEL:-} QA_CHECK=${ZSE_REL_QA_CHECK:-}
# Release days (ISO weekday digits) and times (HH:MM UTC), soak in minutes.
REL_DAYS=${ZSE_REL_DAYS:-12345}
TAG_AT=${ZSE_REL_TAG_AT:-05:00} CANARY_AT=${ZSE_REL_CANARY_AT:-06:00} FULL_AT=${ZSE_REL_FULL_AT:-09:00}
CUTOFF=${ZSE_REL_CUTOFF:-17:00} SOAK_MIN=${ZSE_REL_SOAK_MIN:-60}
# Deploy windows: a time zone, HH:MM-HH:MM Mon–Thu and on Friday (`closed`:
# none); never at the weekend. The freeze (inclusive dates) is for infra.
SVC_TZ=${ZSE_REL_SVC_TZ:-UTC} SVC_HOURS=${ZSE_REL_SVC_HOURS:-09:00-17:00} SVC_FRI=${ZSE_REL_SVC_FRI:-09:00-17:00}
INFRA_TZ=${ZSE_REL_INFRA_TZ:-UTC} INFRA_HOURS=${ZSE_REL_INFRA_HOURS:-09:00-17:00} INFRA_FRI=${ZSE_REL_INFRA_FRI:-09:00-17:00}
FREEZE_FROM=${ZSE_REL_FREEZE_FROM:-} FREEZE_TO=${ZSE_REL_FREEZE_TO:-}
# Tips: your own (with the log signatures), then the repo's examples
# (ZSE_TIPS_REPO).
TIPS_ROOT=${ZSE_TIPS_ROOT:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/tips}

# missing_settings — the names of required work values that are not set.
missing_settings() {
  local m=()
  [[ -n $WS ]] || m+=(ZSE_REL_WS_REPO)
  [[ -n $TS ]] || m+=(ZSE_REL_CP_REPO)
  printf '%s' "${m[*]}"
}

e=$'\e'
bold="${e}[1m" dim="${e}[2m" red="${e}[31m" green="${e}[32m" yellow="${e}[33m" grey="${e}[90m"
orange="${e}[38;5;208m" blink="${e}[5m" reset="${e}[0m"

# ----- Time (pure: everything takes the epoch) -----

# now — epoch seconds; ZSE_NOW overrides (tests).
now() { echo "${ZSE_NOW:-$(date +%s)}"; }

# fmt_t EPOCH TZ FORMAT — strftime in a time zone.
fmt_t() { TZ=$2 printf "%($3)T" "$1"; }

# dow EPOCH — day of week (UTC): 1 = Monday … 7 = Sunday.
dow() { echo $(((($1 / 86400) + 3) % 7 + 1)); }

# day0 EPOCH — the start of the UTC day.
day0() { echo $(($1 - $1 % 86400)); }

# dur SECONDS — "3d" (from 2 days), "5h12m", "12m".
dur() {
  local s=$1
  ((s < 0)) && s=0
  if ((s >= 172800)); then printf '%dd' $((s / 86400))
  elif ((s >= 3600)); then printf '%dh%02dm' $((s / 3600)) $((s % 3600 / 60))
  else printf '%dm' $((s / 60)); fi
}

# hm_min HH:MM — minutes since midnight.
hm_min() { echo $((10#${1%%:*} * 60 + 10#${1#*:})); }

# tz_label TZ — the short name of a time zone: `Europe/Paris` → `Paris`.
tz_label() { echo "${1##*/}"; }

# release_day EPOCH — true on a release day (REL_DAYS, UTC weekday).
release_day() { [[ $REL_DAYS == *"$(dow "$1")"* ]]; }

# poll_interval EPOCH — 60 s Mon–Fri from the canary's hour to the cut-off
# (UTC), else 300 s.
poll_interval() {
  local mins=$((($1 % 86400) / 60)) from
  from=$(($(hm_min "$CANARY_AT") / 60 * 60))
  if (($(dow "$1") <= 5 && mins >= from && mins < $(hm_min "$CUTOFF"))); then echo 60; else echo 300; fi
}

# deploy_window EPOCH TZ HOURS FRI_HOURS — `open <HH:MM>` or `closed`:
# HOURS (`HH:MM-HH:MM` in TZ) Mon–Thu, FRI_HOURS on Friday (`closed`:
# none), never at the weekend.
deploy_window() {
  local hm span
  hm=$(fmt_t "$1" "$2" %H:%M)
  case $(fmt_t "$1" "$2" %u) in
    [1-4]) span=$3 ;;
    5) span=$4 ;;
    *) echo closed; return ;;
  esac
  if [[ $span == ??:??-??:?? && ! $hm < ${span%-*} && $hm < ${span#*-} ]]; then
    echo "open ${span#*-}"
  else
    echo closed
  fi
}

# infra_window EPOCH — `open <until>`, `closed` or `freeze <until>`: the
# infra window, or the freeze FREEZE_FROM..FREEZE_TO (dates in INFRA_TZ).
infra_window() {
  local d
  d=$(fmt_t "$1" "$INFRA_TZ" %F)
  if [[ -n $FREEZE_FROM && -n $FREEZE_TO && ! $d < $FREEZE_FROM && ! $d > $FREEZE_TO ]]; then
    echo "freeze $FREEZE_TO"
    return
  fi
  deploy_window "$1" "$INFRA_TZ" "$INFRA_HOURS" "$INFRA_FRI"
}

# services_window EPOCH — `open <until>` or `closed`: the services window.
services_window() { deploy_window "$1" "$SVC_TZ" "$SVC_HOURS" "$SVC_FRI"; }

# mark STATE — ✓ ✗ … for a run state.
mark() {
  case $1 in
    success) printf '%s✓%s' "$green" "$reset" ;;
    failure | cancelled | timed_out) printf '%s✗%s' "$red" "$reset" ;;
    running | pending) printf '%s…%s' "$yellow" "$reset" ;;
    *) printf '%s·%s' "$grey" "$reset" ;;
  esac
}

# clock_line EPOCH TAG TAG_STATE CANARY_STATE CANARY_EVENT SOAK_END FULL_STATE FULL_EVENT
# — two lines: the release clock (on release days) and the deploy windows.
clock_line() {
  local now=$1 tag=$2 tst=$3 cst=$4 cev=$5 soak=$6 fst=$7 fev=$8 d0 cut line w
  d0=$(day0 "$now")
  cut=$((d0 + $(hm_min "$CUTOFF") * 60))
  line="$(fmt_t "$now" UTC '%a %d %b %H:%M') UTC"
  [[ $SVC_TZ != UTC ]] && line+=" / $(fmt_t "$now" "$SVC_TZ" %H:%M) $(tz_label "$SVC_TZ")"
  line+=" · "
  if release_day "$now"; then
    line+="tag $TAG_AT $(mark "$tst")${tag:+ $tag} · canary $CANARY_AT $(mark "$cst")"
    [[ $cev == workflow_dispatch ]] && line+=" manual"
    if [[ -n $soak ]]; then
      if ((now < soak)); then line+=" · soak until $(fmt_t "$soak" UTC %H:%M)"; else line+=" · soak done $(fmt_t "$soak" UTC %H:%M)"; fi
    fi
    line+=" · full $FULL_AT $(mark "$fst")"
    [[ $fev == workflow_dispatch ]] && line+=" manual"
    if ((now < cut)); then line+=" · cut-off $CUTOFF ($(dur $((cut - now))) left)"; else line+=" · ${grey}cut-off passed${reset}"; fi
  else
    line+="${grey}no base release today${reset}"
  fi
  printf '%s\n' "$line"
  w=$(services_window "$now")
  line="windows: services "
  if [[ $w == open* ]]; then line+="${green}open${reset} to ${w#open } $(tz_label "$SVC_TZ")"; else line+="${grey}closed${reset}"; fi
  w=$(infra_window "$now")
  line+=" · infra "
  case $w in
    open*) line+="${green}open${reset} to ${w#open } $(tz_label "$INFRA_TZ")" ;;
    freeze*) line+="${orange}freeze${reset} to ${w#freeze }" ;;
    *) line+="${grey}closed${reset}" ;;
  esac
  printf '%s\n' "$line"
}

# full_allowed EPOCH SOAK_END — fails with the reason when a full release
# must not start: before the end of the soak, or after the cut-off.
full_allowed() {
  local now=$1 soak=$2 cut
  cut=$(($(day0 "$now") + $(hm_min "$CUTOFF") * 60))
  if ((now >= cut)); then echo "after the $CUTOFF UTC cut-off"; return 1; fi
  if [[ -z $soak ]]; then echo "no successful canary today (soak end unknown)"; return 1; fi
  if ((now < soak)); then echo "the soak runs until $(fmt_t "$soak" UTC %H:%M) UTC"; return 1; fi
  return 0
}

# ----- Commands -----

# dispatch_cmd canary|full — the scheduler dispatch, one word per line.
dispatch_cmd() { printf '%s\n' gh workflow run "$WF_SCHED" -R "$TS" -f "stage=$1"; }

# rerun_cmd RUN_ID REPO — re-run the failed jobs of a run, one word per line.
rerun_cmd() { printf '%s\n' gh run rerun "$1" --failed -R "$2"; }

# ----- Classification (pure) -----

# tip_path TAB FILE — the first readable TAB/FILE in your tips (TIPS_ROOT),
# then in the repo's examples (ZSE_TIPS_REPO).
tip_path() {
  local d
  for d in "$TIPS_ROOT" "${ZSE_TIPS_REPO:-}"; do
    [[ -n $d && -r $d/$1/$2 ]] && { printf '%s\n' "$d/$1/$2"; return 0; }
  done
  return 1
}

# classify_log — a failed job log (and job name) on stdin → the problem
# class, or nothing when no signature matches. The signatures are in
# release/signatures.tsv of the tips (tip_path): `class<TAB>text`, where
# text is a glob that the log contains; the first match wins.
classify_log() {
  local log f cls pat
  log=$(cat)
  f=$(tip_path release signatures.tsv) || return 0
  while IFS=$'\t' read -r cls pat; do
    [[ -z $cls || $cls == \#* || -z $pat ]] && continue
    # shellcheck disable=SC2053 # the signature is a glob on purpose
    if [[ $log == *$pat* ]]; then echo "$cls"; return 0; fi
  done <"$f"
}

# qa_parse — the log of a failed QA check job on stdin → JSON
# {count, rows, notion}: the "Commit not QAd: …" lines when the log has them
# (count 0 when the log does not name the commits), and today's release
# page from "… checked on <url|…>".
qa_parse() {
  sed -E "s/$e\\[[0-9;]*m//g; s/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //" | "$JQ" -Rsc '
    split("\n") as $l
    | [$l[] | select(startswith("Commit not QAd:")) | sub("^Commit not QAd: *"; "")] as $rows
    | {count: ($rows | length), rows: $rows,
       notion: ([$l[] | capture("checked on <(?<u>https://[^|>]+)").u] | first)}'
}

# ----- Data -----

# gh_ ARGS — gh with a 30 s timeout.
gh_() { "$TIMEOUT" 30 gh "$@"; }

# fetch_pages — the newest github-pages artifact of the pipeline repo
# (2 calls; the download only when the artifact changed), at most every
# 5 min: data/<name of WS / TS>.json → $C/pages/.
fetch_pages() {
  local d="$C/pages" id old t f
  [[ -n $PIPE ]] || return 0
  mkdir -p "$d"
  t=$(now)
  [[ -r $d/fetched ]] && (($(<"$d/fetched") > t - 300)) && return 0
  echo "$t" >"$d/fetched"
  id=$(gh_ api "repos/$PIPE/actions/artifacts?name=github-pages&per_page=1" -q '.artifacts[0].id') || return 1
  [[ -n $id ]] || return 1
  old=$(cat "$d/artifact.id" 2>/dev/null)
  [[ $id == "$old" ]] && return 0
  gh_ api "repos/$PIPE/actions/artifacts/$id/zip" >"$d/p.zip.tmp" || { rm -f "$d/p.zip.tmp"; return 1; }
  for f in "${WS##*/}" "${TS##*/}"; do
    "$UNZIP" -p "$d/p.zip.tmp" artifact.tar | tar -xOf - "./data/$f.json" >"$d/$f.json.tmp" 2>/dev/null \
      && "$JQ" -e .stages "$d/$f.json.tmp" >/dev/null 2>&1 && mv "$d/$f.json.tmp" "$d/$f.json"
    rm -f "$d/$f.json.tmp"
  done
  rm -f "$d/p.zip.tmp"
  echo "$id" >"$d/artifact.id"
}

# jqd FILTER — run a jq filter with the definitions of zse-release.jq.
jqd() { "$JQ" "$@"; }
jlib() { cat "$ZSE_RELEASE_JQ"; }

# cfg_json — the work values that zse-release.jq needs, as JSON (times in
# minutes since midnight UTC, the soak in seconds).
cfg_json() {
  "$JQ" -nc --arg ws "$WS" --arg cp "$TS" --arg infra "$INFRA" --arg days "$REL_DAYS" --arg qa "$QA_CHECK" \
    --argjson tag "$(hm_min "$TAG_AT")" --argjson canary "$(hm_min "$CANARY_AT")" \
    --argjson full "$(hm_min "$FULL_AT")" --argjson cutoff "$(hm_min "$CUTOFF")" --argjson soak "$((SOAK_MIN * 60))" \
    '{ws: $ws, cp: $cp, infra: $infra, days: $days, qa_check: $qa,
      tag: $tag, canary: $canary, full: $full, cutoff: $cutoff, soak: $soak}'
}
CFG=$(cfg_json 2>/dev/null) || CFG='{}'

# runs NAME REPO WORKFLOW ARGS… — `gh run list` of a workflow into
# NAME.json; `[]` when the repo or the workflow is not set.
runs() {
  local n=$1 r=$2 w=$3
  shift 3
  if [[ -n $r && -n $w ]]; then save "$n" gh_ run list -R "$r" -w "$w" "$@"; else echo '[]' >"$C/gh/$n.json"; fi
}

# save NAME CMD… — write CMD's output to $C/gh/NAME.json when it succeeds.
save() {
  local f="$C/gh/$1.json"
  shift
  if "$@" >"$f.tmp" 2>/dev/null; then mv "$f.tmp" "$f"; else rm -f "$f.tmp"; fi
}

# fetch_gh — the parts the pages data lacks, in parallel; then the job
# details of failed runs (only on a state change: cached per run attempt).
fetch_gh() {
  # green_sha, not green: `green` is the colour.
  local today tag green_sha run_fields="databaseId,status,conclusion,createdAt,updatedAt,event,displayTitle,attempt,url"
  mkdir -p "$C/gh" "$C/jobs"
  today=$(fmt_t "$(now)" UTC %F)
  runs sched "$TS" "$WF_SCHED" -L 10 --json "$run_fields" &
  if [[ -n $E2E_LABEL ]]; then
    save e2e gh_ pr list -R "$TS" -l "$E2E_LABEL" --json number,title,state,url,createdAt,statusCheckRollup &
  else
    echo '[]' >"$C/gh/e2e.json"
  fi
  runs dws "$TS" "$WF_FLEET" -L 100 --created ">=$today" --json "$run_fields" &
  runs qatrig "$TS" "$WF_QA_GATE" -L 3 --json "$run_fields" &
  runs cp "$TS" "$WF_CP" -L 10 --json "$run_fields" &
  (
    save tags gh_ api "repos/$WS/tags?per_page=3"
    tag=$(jqd -r "$(jlib) today_tag($(now)) // empty" "$C/gh/tags.json" 2>/dev/null)
    if [[ -n $tag ]]; then
      runs tagci "$WS" "$WF_TAG_CI" -b "$tag" -L 3 --json "$run_fields"
    else
      echo '[]' >"$C/gh/tagci.json"
    fi
  ) &
  (
    runs infra "$INFRA" "$WF_INFRA" -L 10 --json "$run_fields,headSha"
    green_sha=$(jqd -r "$(jlib) infra_state | .green.headSha // empty" "$C/gh/infra.json" 2>/dev/null)
    [[ -n $green_sha ]] && gh_ api "repos/$INFRA/compare/$green_sha...main" -q .ahead_by >"$C/gh/infra_ahead.tmp" 2>/dev/null \
      && mv "$C/gh/infra_ahead.tmp" "$C/gh/infra_ahead"
  ) &
  wait
  fetch_details
  now >"$C/gh/fetched"
}

# failed_runs — "repo<TAB>run id<TAB>attempt<TAB>log" for the newest failed
# run of each source (log: 1 = also classify its failed-job log).
failed_runs() {
  local f
  f() { [[ -r $C/gh/$1.json ]] && jqd -r --arg repo "$2" --arg log "$3" "$4"' | select(. != null and .conclusion == "failure")
      | [$repo, (.databaseId | tostring), ((.attempt // 1) | tostring), $log] | @tsv' "$C/gh/$1.json" 2>/dev/null; }
  f tagci "$WS" 1 'sort_by(.createdAt) | last'
  f sched "$TS" 1 'sort_by(.createdAt) | last'
  f dws "$TS" 1 'map(select((.displayTitle // "") | test("release/"))) | sort_by(.createdAt) | last'
  f cp "$TS" 1 '[.[] | select(.status == "completed")] | sort_by(.createdAt) | last'
  # The infra deploy has hundreds of jobs: job and step only, no log.
  f infra "$INFRA" 0 '[.[] | select(.status == "completed")] | sort_by(.createdAt) | last'
}

# fetch_details — for each failed run not in the cache: the failed job and
# step (`gh run view --json jobs`) and the class from its failed-job log;
# for a failed QA check, the QA rows and the release page (qa.json).
fetch_details() {
  local repo id att log j jf cls job url
  while IFS=$'\t' read -r repo id att log; do
    jf="$C/jobs/$id-$att.json"
    [[ -s $jf ]] && continue
    j=$(gh_ run view "$id" -R "$repo" --json jobs -q '[.jobs[] | select(.conclusion == "failure")][0]
      | {job: .name, step: ([.steps[]? | select(.conclusion == "failure") | .name][0] // "")}' 2>/dev/null) || continue
    cls=""
    if [[ $log == 1 ]]; then
      job=$(printf '%s' "$j" | jqd -r '.job // ""' 2>/dev/null)
      cls=$({ printf '%s\n' "$job"; gh_ run view "$id" -R "$repo" --log-failed 2>/dev/null | head -c 4000000; } | classify_log)
    fi
    printf '%s' "$j" | jqd -c --arg id "$id" --arg c "$cls" '. + {id: $id} + (if $c != "" then {class: $c} else {} end)' >"$jf.tmp" \
      && mv "$jf.tmp" "$jf"
  done < <(failed_runs)
  # The QA check of the open E2E PR: its job log, once per job.
  url=$(jqd -r --argjson cfg "$CFG" "$(jlib) e2e_pr($(now); \$cfg) | select(. != null and .qa == \"failure\") | .qa_url" "$C/gh/e2e.json" 2>/dev/null)
  if [[ $url =~ /job/([0-9]+) ]]; then
    j=${BASH_REMATCH[1]}
    if [[ $(jqd -r '.job // ""' "$C/gh/qa.json" 2>/dev/null) != "$j" ]]; then
      gh_ api "repos/$TS/actions/jobs/$j/logs" --allow-escape-sequences 2>/dev/null | qa_parse \
        | jqd -c --arg j "$j" '. + {job: $j}' >"$C/gh/qa.json.tmp" && mv "$C/gh/qa.json.tmp" "$C/gh/qa.json"
    fi
  else
    rm -f "$C/gh/qa.json"
  fi
}

# inputs_json — all cached inputs as one JSON object for problems().
inputs_json() {
  local k f args=()
  for k in sched e2e dws cp tags tagci infra qa qatrig; do
    f="$C/gh/$k.json"
    [[ -s $f ]] && args+=(--slurpfile "$k" "$f") || args+=(--argjson "$k" '[]')
  done
  # covers.json (zse-shift-cover list) lives next to roles.json.
  [[ -s $C/covers.json ]] && args+=(--slurpfile covers "$C/covers.json") || args+=(--argjson covers '[]')
  for k in ws:"${WS##*/}" ts:"${TS##*/}"; do
    f="$C/pages/${k#*:}.json"
    [[ -n ${k#*:} && -s $f ]] && args+=(--slurpfile "${k%%:*}" "$f") || args+=(--argjson "${k%%:*}" '[]')
  done
  {
    cat "$C"/jobs/*.json 2>/dev/null
  } | jqd -sc "${args[@]}" --argjson cfg "$CFG" --arg ahead "$(cat "$C/gh/infra_ahead" 2>/dev/null)" '
    {cfg: $cfg, sched: $sched[0], e2e: $e2e[0], dws: $dws[0], cp: $cp[0], tags: $tags[0], tagci: $tagci[0],
     infra: $infra[0], qa: $qa[0], qatrig: $qatrig[0], ws: $ws[0], ts: $ts[0], covers: $covers[0],
     infra_ahead: ($ahead | tonumber? // null),
     jobs: (map({key: .id, value: .}) | from_entries)}'
}

# ----- Roles -----

# roles_get KEY — a key of roles.json (`sh`, `rm`, `rm_name`, `sh_names`).
roles_get() { jqd -r --arg k "$1" '.[$k] | if type == "array" then join(", ") elif . == null then "" else tostring end' "$C/roles.json" 2>/dev/null; }

# is_rm — true unless roles.json says that someone else is RM (unknown = yours).
is_rm() { [[ $(roles_get rm) != false ]]; }

# roles_refresh — the roles lookup in the background (zse.zsh, at most once
# an hour; it keeps its own lock).
roles_refresh() {
  [[ -n ${ZSE_SOURCE:-} ]] || return 0
  (zsh -fc 'source "$ZSE_SOURCE"; _z_shift_roles' >/dev/null 2>&1 &)
}

# covers_refresh — `zse-shift-cover list` in the background when
# covers.json is older than 5 min (it keeps its own lock).
covers_refresh() {
  local at
  at=$(jqd -r '.at | fromdate' "$C/covers.json" 2>/dev/null) || at=0
  (($(now) - ${at:-0} < 300)) && return 0
  ("$COVER" list >/dev/null 2>&1 &)
}

# ----- Display -----

# prio_color PRIO — SGR for a priority: 1 red blinking, 2 red, 3 orange,
# 4 yellow, 5 grey.
prio_color() {
  case $1 in
    1) printf '%s' "$bold$blink$red" ;;
    2) printf '%s' "$red" ;;
    3) printf '%s' "$orange" ;;
    4) printf '%s' "$yellow" ;;
    *) printf '%s' "$grey" ;;
  esac
}

# rank_problems — problem TSV rows on stdin, sorted by priority, then age
# (oldest first).
rank_problems() { sort -t $'\t' -k1,1n -k2,2n; }

# age_color AGE_SECONDS — grey when the data is older than 10 min.
age_color() { (($1 > 600)) && printf '%s' "$grey"; }

tab_id=""
# set_tab TEXT — the tab name: `release`, or `release ⚠ TEXT`.
set_tab() {
  local want=release
  [[ -n $1 ]] && want="release ⚠ ${1:0:32}"
  [[ $want == "${last_tab:-}" ]] && return 0
  last_tab=$want
  if [[ -n $tab_id ]]; then
    zellij action rename-tab-by-id "$tab_id" "$want" >/dev/null 2>&1
  elif [[ -n ${ZELLIJ:-} ]]; then
    zellij action rename-tab "$want" >/dev/null 2>&1
  fi
}

problems=()
sel=0
msg=""

render() {
  local t cols in st tag tst cst cev soak fst fev line p prio at cls text link d gen gage fage i infra
  t=$(now)
  cols=$(tput cols 2>/dev/null || echo 100)
  in=$(inputs_json 2>/dev/null) || in='{}'
  st=$(jqd -rn --argjson d "$in" "$(jlib) release_state($t; \$d)" 2>/dev/null)
  IFS='|' read -r tag tst cst cev soak fst fev <<<"$st"
  [[ $tag == - ]] && tag=""
  mapfile -t problems < <(jqd -rn --argjson d "$in" "$(jlib) problems_tsv($t; \$d)" 2>/dev/null | rank_problems)
  ((sel >= ${#problems[@]})) && sel=$((${#problems[@]} > 0 ? ${#problems[@]} - 1 : 0))
  # The handover pane reads the open problems (zse-handover).
  printf '%s' "${problems[@]/%/$'\n'}" >"$C/release.problems.tsv.tmp" 2>/dev/null \
    && mv "$C/release.problems.tsv.tmp" "$C/release.problems.tsv"
  SOAK_END=$soak

  clear
  if ! is_rm; then
    printf '%s%snot your shift — RM: %s%s\n' "$dim" "$grey" "$(roles_get rm_name)" "$reset"
  fi
  clock_line "$t" "$tag" "$tst" "$cst" "$cev" "$soak" "$fst" "$fev"
  echo
  for d in "${WS##*/}" "${TS##*/}"; do
    if [[ -z $PIPE ]]; then
      :
    elif [[ -s $C/pages/$d.json ]]; then
      gen=$(jqd -r "$(jlib) .generatedAt | ts // 0" "$C/pages/$d.json" 2>/dev/null)
      gage=$((t - ${gen:-0}))
      jqd -r "$(jlib) board($t)" "$C/pages/$d.json" 2>/dev/null | while IFS= read -r line; do
        printf '%s%s%s\n' "$(age_color "$gage")" "${line}" "$reset"
      done
    else
      printf '%s%s: no pages data yet%s\n' "$grey" "$d" "$reset"
    fi
  done
  [[ -n $INFRA ]] && infra=$(jqd -rn --argjson d "$in" --arg name "${INFRA##*/}" "$(jlib)"'
    ($d.infra // []) | infra_state
    | "\($name)  last green \(.green.createdAt | ts | hhmm) \(.green.headSha // "" | .[0:7])"
      + (if $d.infra_ahead then " · \($d.infra_ahead) merges not applied" else "" end)
      + (if .running > 0 then " · \u001b[33m\(.running) running\u001b[39m" else "" end)
      + (if .failing then " · \u001b[38;5;208mlatest ✗ \(.latest.createdAt | ts | hhmm)\u001b[39m" else "" end)' 2>/dev/null)
  [[ -n ${infra:-} ]] && printf '%s\n' "$infra"
  line=$(jqd -rn --argjson d "$in" --argjson now "$t" "$(jlib)"'
    (($d.e2e // []) | e2e_pr($now; $d.cfg // {})) as $p
    | (($d.qatrig // []) | first) as $q
    | (if $p then "E2E PR #\($p.number): QA \($p.qa) · checks ✓\($p.passing) ✗\($p.failing | length) …\($p.pending)"
       else "E2E PR: none open" end)
      + (if $q then " · services QA gate \($q | runstate)" else "" end)' 2>/dev/null)
  [[ -n $line ]] && printf '%s\n' "$line"

  # Pending QA ticks (hidden when the QA check passes).
  if [[ -s $C/gh/qa.json ]]; then
    echo
    jqd -r '"\u001b[1mQA\u001b[22m " + (if .count > 0 then "\(.count) commits not QAd" else "ticks missing — the log does not name the commits; open the release page (n)" end),
      (.rows[0:8][] | "  · " + .)' "$C/gh/qa.json" 2>/dev/null
  fi

  echo
  printf '%sPROBLEMS (%d)%s\n' "$bold" "${#problems[@]}" "$reset"
  if ((${#problems[@]} == 0)); then
    printf '  %snothing wrong right now%s\n' "$green" "$reset"
  fi
  for i in "${!problems[@]}"; do
    IFS=$'\t' read -r prio at cls text link _ _ <<<"${problems[$i]}"
    p=" "
    ((i == sel)) && p=">"
    line="$text"
    ((at > 0)) && line+="  $(dur $((t - at)))"
    printf '%s %s%s%s\n' "$p" "$(prio_color "$prio")" "${line:0:$((cols - 4))}" "$reset"
  done
  if ((${#problems[@]})); then
    IFS=$'\t' read -r _ _ cls text _ _ _ <<<"${problems[0]}"
    set_tab "$text"
  else
    set_tab ""
  fi
  write_tip

  fage=$(( t - $(cat "$C/gh/fetched" 2>/dev/null || echo 0) ))
  gage=$(( t - $(cat "$C/pages/fetched" 2>/dev/null || echo 0) ))
  [[ -n $msg ]] && printf '\n%s\n' "$msg"
  printf '\n%s%s · gh %s · pages %s · every %ss%s · %s\n' \
    "$(age_color "$fage")$dim" "$(fmt_t "$t" UTC %H:%M:%S)" "$(dur "$fage")" "$(dur "$gage")" "$(poll_interval "$t")" "$reset" "$(key_hints)"
}

# key_hints — the key line; c f R dimmed with a lock when you are not RM.
key_hints() {
  local rm="c f R"
  is_rm || rm="${dim}${grey}🔒 c f R${reset}${dim}"
  printf '%sj/k %s v y d x o n a r q%s' "$dim" "$rm" "$reset"
}

# write_tip — the class of the problem on the cursor, for the tips pane.
write_tip() {
  local cls="" text="" f="$C/$session.release.tip"
  ((${#problems[@]})) && IFS=$'\t' read -r _ _ cls text _ _ _ <<<"${problems[$sel]}"
  printf '%s\t%s\n' "$cls" "$text" >"$f.tmp" && mv "$f.tmp" "$f"
}

# selected FIELD — a field of the problem on the cursor (3 class, 4 text,
# 5 link, 6 repo, 7 run).
selected() {
  ((${#problems[@]})) || return 1
  printf '%s' "${problems[$sel]}" | cut -f "$1"
}

# confirm TEXT — y/N on one line.
confirm() {
  local k=""
  printf '\n%s%s [y/N] %s' "$bold" "$1" "$reset"
  read -rsn1 k
  echo
  [[ $k == y || $k == Y ]]
}

# run_cmd WORD… — run a dispatch command and report the result in msg.
run_cmd() {
  local out
  if out=$("$@" 2>&1); then msg="${green}ok:${reset} $* ${out:+— $out}"; else msg="${red}failed:${reset} $* — $out"; fi
}

# handle_key KEY — one key press.
handle_key() {
  local k=$1 cmd reason id repo att link t
  t=$(now)
  case $k in
    j) ((sel < ${#problems[@]} - 1)) && sel=$((sel + 1)) ;;
    k) ((sel > 0)) && sel=$((sel - 1)) ;;
    c | f | R)
      # Locked: one status line, no prompt.
      if ! is_rm; then msg="Not RM — RM now: $(roles_get rm_name)"; return; fi
      if [[ $k != R && -z $WF_SCHED ]]; then msg="no release scheduler: set ZSE_REL_WF_SCHEDULER in the work file"; return; fi
      case $k in
        c)
          mapfile -t cmd < <(dispatch_cmd canary)
          confirm "${cmd[*]}?" && run_cmd "${cmd[@]}" || msg="cancelled"
          ;;
        f)
          if ! reason=$(full_allowed "$t" "${SOAK_END:-}"); then msg="${red}full refused:${reset} $reason"; return; fi
          mapfile -t cmd < <(dispatch_cmd full)
          confirm "${cmd[*]}?" && run_cmd "${cmd[@]}" || msg="cancelled"
          ;;
        R)
          id=$(selected 7) repo=$(selected 6)
          if [[ -z $id || -z $repo ]]; then msg="no run on the cursor line"; return; fi
          mapfile -t cmd < <(rerun_cmd "$id" "$repo")
          att=$(gh_ run view "$id" -R "$repo" --json attempt -q .attempt 2>/dev/null)
          if ! confirm "${cmd[*]}?"; then msg="cancelled"; return; fi
          # No blind re-runs: a run that failed twice asks again.
          if ((${att:-1} >= 2)) && ! confirm "This run failed ${att} times. A deterministic failure needs a fix, not a re-run. Re-run anyway?"; then
            msg="cancelled"
            return
          fi
          run_cmd "${cmd[@]}"
          ;;
      esac
      ;;
    o)
      link=$(selected 5) || link=""
      link=${link:-$PAGES_URL}
      if [[ -n $link ]]; then open "$link" >/dev/null 2>&1; else msg="no link (ZSE_REL_PAGES_URL is not set)"; fi
      ;;
    n)
      # Today's release page (from the QA check log), else the database.
      link=$(jqd -r '.notion // empty' "$C/gh/qa.json" 2>/dev/null)
      link=${link:-$NOTION_DB}
      if [[ -n $link ]]; then open "$link" >/dev/null 2>&1; else msg="no release page (ZSE_REL_NOTION_DB is not set)"; fi
      ;;
    a) ask_claude ;;
    v) cover_run request ;;
    y | d)
      if [[ $(selected 3) != cover-request ]]; then msg="y / d: only on a cover request row"; return; fi
      if [[ $k == y ]]; then cover_run accept "$(selected 7)"; else cover_run decline "$(selected 7)"; fi
      ;;
    x)
      if [[ $(selected 3) != cover-own ]]; then msg="x: only on your own cover request row"; return; fi
      cover_run cancel "$(selected 7)"
      ;;
    r) rm -f "$C/pages/fetched"; next=0 ;;
  esac
}

# cover_run ARGS — zse-shift-cover in this pane (it asks y/N itself), then
# wait for a key so that its answer stays readable.
cover_run() {
  local k
  echo
  "$COVER" "$@"
  printf '%s(any key goes back)%s' "$dim" "$reset"
  read -rsn1 k
  msg=""
}

# ask_claude — type a prompt about the problem on the cursor into the
# release Claude pane (its pane ID from zse-claude); without one, copy the
# prompt to the clipboard.
ask_claude() {
  local text cls link pane prompt tip
  text=$(selected 4) || { msg="no problem on the cursor"; return; }
  cls=$(selected 3) link=$(selected 5)
  tip=$(tip_path release "$cls.md") || tip=""
  prompt="Analyse this release problem from the zse-release pane: $text${link:+ ($link)}. Problem class: $cls."
  [[ -n $tip ]] && prompt+=" Use the tip in $tip as context."
  pane=$(cat "${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions/$session.claude-pane" 2>/dev/null)
  if [[ -n $pane ]] && zellij action write-chars --pane-id "$pane" "$prompt" >/dev/null 2>&1; then
    zellij action send-keys --pane-id "$pane" Enter >/dev/null 2>&1
    msg="asked Claude in the left pane"
  else
    printf '%s' "$prompt" | pbcopy 2>/dev/null
    msg="no Claude pane found: the prompt is on the clipboard"
  fi
}

[[ ${ZSE_RELEASE_LIB:-} == 1 ]] && return 0 2>/dev/null

# ----- Main loop -----

missing=$(missing_settings)
if [[ -n $missing ]]; then
  printf '%szse-release: set %s in the work file (%s); q quits%s\n' "$grey" "$missing" "$work" "$reset"
  while read -rsn1 key && [[ $key != q ]]; do :; done
  exit 0
fi

mkdir -p "$C"
tab_id=$(zellij action list-panes --tab --json 2>/dev/null \
  | "$JQ" -r --arg id "${ZELLIJ_PANE_ID:-}" \
    '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' | head -n 1)
next=0 pid=""
while :; do
  t=$(now)
  if [[ -z $pid ]] && ((t >= next)); then
    roles_refresh
    covers_refresh
    (fetch_pages; fetch_gh) >/dev/null 2>&1 &
    pid=$!
    next=$((t + $(poll_interval "$t")))
    render
    printf '%srefreshing …%s' "$dim" "$reset"
  fi
  if [[ -n $pid ]] && ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid" 2>/dev/null
    pid=""
    render
  fi
  key=""
  read -rsn1 -t 1 key
  rc=$?
  ((rc != 0 && rc <= 128)) && sleep 1
  if [[ $key == $'\e' ]]; then
    rest=""
    read -rsn2 -t 0.05 rest
    case $rest in
      '[A') key=k ;;
      '[B') key=j ;;
    esac
  fi
  [[ -z $key ]] && continue
  [[ $key == q ]] && { set_tab ""; exit 0; }
  msg=""
  handle_key "$key"
  render
done
