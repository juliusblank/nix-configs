# zse-release — the release pane of the `shift` layout (roadmap #55).
#
# Plain bash, run by the `zse-release` wrapper in zellij.nix, which sets:
#   ZSE_RELEASE_JQ  zse-release.jq (jq definitions)
#   ZSE_SOURCE      zse (for the roles lookup, _z_shift_roles)
#   JQ, TIMEOUT, UNZIP
#
# Shows the release clock, the pipeline board (deployment-pipeline pages
# data plus gh), the pending QA block and the problem list, sorted by
# priority. Data from `gh` only (HTTPS, no Claude): every 60 s within
# 06:00–17:00 UTC Mon–Fri, every 5 min outside; the pages artifact at most
# every 5 min. The problem on the cursor goes to the tips pane
# (`<cache>/<session>.release.tip`) and the top problem to the tab name.
#
# Keys: j/k (or arrows) move, c canary, f full, R re-run failed jobs (c f R
# only when you are RM, else locked; each asks y/N first), v request cover,
# y / d accept / decline the cover request on the cursor, x cancel your own,
# o open, n Notion release page, a ask Claude, r refresh, q quit.
# Cover requests go through zse-shift-cover ($ZSE_SHIFT_COVER).
#
# ZSE_RELEASE_LIB=1: define the functions only (for zse_release_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
UNZIP=${UNZIP:-unzip}
session=${ZELLIJ_SESSION_NAME:-shift}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
WS=taktile-org/workspace-services
TS=taktile-org/taktile-services
INFRA=taktile-org/taktile-infra
PIPE=taktile-org/deployment-pipeline
PAGES_URL=https://musical-broccoli-zq72vyk.pages.github.io/
NOTION_DB=https://app.notion.com/p/01bfa254ceb741e9b670c5930084bebd
COVER=${ZSE_SHIFT_COVER:-zse-shift-cover}
# The infra holiday freeze (inclusive, UTC dates).
FREEZE_FROM=${ZSE_FREEZE_FROM:-2026-12-23} FREEZE_TO=${ZSE_FREEZE_TO:-2027-01-03}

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

# poll_interval EPOCH — 60 s within 06:00–17:00 UTC Mon–Fri, else 300 s.
poll_interval() {
  local h=$((($1 % 86400) / 3600))
  if (($(dow "$1") <= 5 && h >= 6 && h < 17)); then echo 60; else echo 300; fi
}

# infra_window EPOCH — `open <until>`, `closed` or `freeze <until>`:
# Mon–Thu 06–17 UTC, Fri 06–12 UTC, holiday freeze FREEZE_FROM..FREEZE_TO.
infra_window() {
  local d h end
  d=$(fmt_t "$1" UTC %F)
  if [[ ! $d < $FREEZE_FROM && ! $d > $FREEZE_TO ]]; then echo "freeze $FREEZE_TO"; return; fi
  h=$((($1 % 86400) / 3600))
  case $(dow "$1") in
    [1-4]) end=17 ;;
    5) end=12 ;;
    *) echo closed; return ;;
  esac
  if ((h >= 6 && h < end)); then printf 'open %02d:00\n' "$end"; else echo closed; fi
}

# services_window EPOCH — `open <until>` or `closed`: taktile-services
# stg / prod deploy 07:00–18:00 Berlin Mon–Thu, Fri until 15:00.
services_window() {
  local d hm end
  d=$(fmt_t "$1" Europe/Berlin %u)
  hm=$((10#$(fmt_t "$1" Europe/Berlin %H%M)))
  case $d in
    [1-4]) end=1800 ;;
    5) end=1500 ;;
    *) echo closed; return ;;
  esac
  if ((hm >= 700 && hm < end)); then printf 'open %02d:00\n' $((end / 100)); else echo closed; fi
}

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
# — two lines: the release clock (Mon–Thu) and the deploy windows.
clock_line() {
  local now=$1 tag=$2 tst=$3 cst=$4 cev=$5 soak=$6 fst=$7 fev=$8 d0 cut line w
  d0=$(day0 "$now")
  cut=$((d0 + 17 * 3600))
  line="$(fmt_t "$now" UTC '%a %d %b %H:%M') UTC / $(fmt_t "$now" Europe/Berlin %H:%M) Berlin · "
  if (($(dow "$now") <= 4)); then
    line+="tag 05:20 $(mark "$tst")${tag:+ $tag} · canary 06:23 $(mark "$cst")"
    [[ $cev == workflow_dispatch ]] && line+=" manual"
    if [[ -n $soak ]]; then
      if ((now < soak)); then line+=" · soak until $(fmt_t "$soak" UTC %H:%M)"; else line+=" · soak done $(fmt_t "$soak" UTC %H:%M)"; fi
    fi
    line+=" · full 09:23 $(mark "$fst")"
    [[ $fev == workflow_dispatch ]] && line+=" manual"
    if ((now < cut)); then line+=" · cut-off 17:00 ($(dur $((cut - now))) left)"; else line+=" · ${grey}cut-off passed${reset}"; fi
  else
    line+="${grey}no base release today (Mon–Thu)${reset}"
  fi
  printf '%s\n' "$line"
  w=$(services_window "$now")
  line="windows: services "
  if [[ $w == open* ]]; then line+="${green}open${reset} to ${w#open } Berlin"; else line+="${grey}closed${reset}"; fi
  w=$(infra_window "$now")
  line+=" · infra "
  case $w in
    open*) line+="${green}open${reset} to ${w#open } UTC" ;;
    freeze*) line+="${orange}freeze${reset} to ${w#freeze }" ;;
    *) line+="${grey}closed${reset}" ;;
  esac
  printf '%s\n' "$line"
}

# full_allowed EPOCH SOAK_END — fails with the reason when a full release
# must not start: before the end of the soak, or after 17:00 UTC.
full_allowed() {
  local now=$1 soak=$2 cut
  cut=$(($(day0 "$now") + 17 * 3600))
  if ((now >= cut)); then echo "after the 17:00 UTC cut-off"; return 1; fi
  if [[ -z $soak ]]; then echo "no successful canary today (soak end unknown)"; return 1; fi
  if ((now < soak)); then echo "the soak runs until $(fmt_t "$soak" UTC %H:%M) UTC"; return 1; fi
  return 0
}

# ----- Commands -----

# dispatch_cmd canary|full — the scheduler dispatch, one word per line.
dispatch_cmd() { printf '%s\n' gh workflow run ws-release-scheduler.yaml -R "$TS" -f "stage=$1"; }

# rerun_cmd RUN_ID REPO — re-run the failed jobs of a run, one word per line.
rerun_cmd() { printf '%s\n' gh run rerun "$1" --failed -R "$2"; }

# ----- Classification (pure) -----

# classify_log — a failed job log (and job name) on stdin → the problem
# class, or nothing when no known signature matches.
classify_log() {
  local log
  log=$(cat)
  case $log in
    *"Code storage limit exceeded"*) echo lambda-storage-full ;;
    *"upload-layers"*) echo layer-upload-failure ;;
    *"last deployment failed. Manual intervention required"*) echo stuck-stg-module-op ;;
    *"One or more workspaces upgrades failed"* | *"Stopping further processing due to failure"*) echo fleet-rollout-halted ;;
    *"default release version should correspond to today"*) echo e2e-pr-not-merged ;;
    *"Skipping scheduled full release"*) echo scheduler-stopped ;;
    *"Commit not QAd"* | *"Not all checkboxes are checked"*) echo qa-ticks-missing ;;
    *"Failing tests are blocking the readiness"*) echo tag-ci-failure ;;
    *"IAM role gate"*"failed"* | *"IAM role limit"*) echo iam-role-limit ;;
  esac
}

# qa_parse — the log of a failed Release QA Check job on stdin → JSON
# {count, rows, notion}: the "Commit not QAd: …" lines when the log has them
# (since November 2026 they go to Slack only, so count is usually 0), and
# today's Notion release page from "Not all checkboxes are checked on <url|…>".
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

# fetch_pages — the newest github-pages artifact of deployment-pipeline
# (2 calls; the download only when the artifact changed), at most every
# 5 min: data/{taktile-services,workspace-services}.json → $C/pages/.
fetch_pages() {
  local d="$C/pages" id old t f
  mkdir -p "$d"
  t=$(now)
  [[ -r $d/fetched ]] && (($(<"$d/fetched") > t - 300)) && return 0
  echo "$t" >"$d/fetched"
  id=$(gh_ api "repos/$PIPE/actions/artifacts?name=github-pages&per_page=1" -q '.artifacts[0].id') || return 1
  [[ -n $id ]] || return 1
  old=$(cat "$d/artifact.id" 2>/dev/null)
  [[ $id == "$old" ]] && return 0
  gh_ api "repos/$PIPE/actions/artifacts/$id/zip" >"$d/p.zip.tmp" || { rm -f "$d/p.zip.tmp"; return 1; }
  for f in taktile-services workspace-services; do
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
  save sched gh_ run list -R "$TS" -w ws-release-scheduler.yaml -L 10 --json "$run_fields" &
  save e2e gh_ pr list -R "$TS" -l release-process --json number,title,state,url,createdAt,statusCheckRollup &
  save dws gh_ run list -R "$TS" -w deploy-workspaces.yaml -L 100 --created ">=$today" --json "$run_fields" &
  save qatrig gh_ run list -R "$TS" -w notion-qa-prod-trigger.yaml -L 3 --json "$run_fields" &
  save cp gh_ run list -R "$TS" -w cp-serverless-full.yaml -L 10 --json "$run_fields" &
  (
    save tags gh_ api "repos/$WS/tags?per_page=3"
    tag=$(jqd -r "$(jlib) today_tag($(now)) // empty" "$C/gh/tags.json" 2>/dev/null)
    if [[ -n $tag ]]; then
      save tagci gh_ run list -R "$WS" -w ci-orchestrator.yaml -b "$tag" -L 3 --json "$run_fields"
    else
      echo '[]' >"$C/gh/tagci.json"
    fi
  ) &
  (
    save infra gh_ run list -R "$INFRA" -w deploy-to-prod.yaml -L 10 --json "$run_fields,headSha"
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
  # taktile-infra: ~353 jobs; job and step only, no log.
  f infra "$INFRA" 0 '[.[] | select(.status == "completed")] | sort_by(.createdAt) | last'
}

# fetch_details — for each failed run not in the cache: the failed job and
# step (`gh run view --json jobs`) and the class from its failed-job log;
# for a failed Release QA Check, the QA rows and the Notion page (qa.json).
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
  # Release QA Check of the open E2E PR: its job log, once per job.
  url=$(jqd -r "$(jlib) e2e_pr($(now)) | select(. != null and .qa == \"failure\") | .qa_url" "$C/gh/e2e.json" 2>/dev/null)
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
  for k in workspace-services taktile-services; do
    f="$C/pages/$k.json"
    [[ -s $f ]] && args+=(--slurpfile "${k%%-*}" "$f") || args+=(--argjson "${k%%-*}" '[]')
  done
  {
    cat "$C"/jobs/*.json 2>/dev/null
  } | jqd -sc "${args[@]}" --arg ahead "$(cat "$C/gh/infra_ahead" 2>/dev/null)" '
    {sched: $sched[0], e2e: $e2e[0], dws: $dws[0], cp: $cp[0], tags: $tags[0], tagci: $tagci[0],
     infra: $infra[0], qa: $qa[0], qatrig: $qatrig[0], ws: $workspace[0], ts: $taktile[0], covers: $covers[0],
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
  SOAK_END=$soak

  clear
  if ! is_rm; then
    printf '%s%snot your shift — RM: %s%s\n' "$dim" "$grey" "$(roles_get rm_name)" "$reset"
  fi
  clock_line "$t" "$tag" "$tst" "$cst" "$cev" "$soak" "$fst" "$fev"
  echo
  for d in workspace-services taktile-services; do
    if [[ -s $C/pages/$d.json ]]; then
      gen=$(jqd -r "$(jlib) .generatedAt | ts // 0" "$C/pages/$d.json" 2>/dev/null)
      gage=$((t - ${gen:-0}))
      jqd -r "$(jlib) board($t)" "$C/pages/$d.json" 2>/dev/null | while IFS= read -r line; do
        printf '%s%s%s\n' "$(age_color "$gage")" "${line}" "$reset"
      done
    else
      printf '%s%s: no pages data yet%s\n' "$grey" "$d" "$reset"
    fi
  done
  infra=$(jqd -rn --argjson d "$in" "$(jlib)"'
    ($d.infra // []) | infra_state
    | "taktile-infra  last green \(.green.createdAt | ts | hhmm) \(.green.headSha // "" | .[0:7])"
      + (if $d.infra_ahead then " · \($d.infra_ahead) merges not applied" else "" end)
      + (if .running > 0 then " · \u001b[33m\(.running) running\u001b[39m" else "" end)
      + (if .failing then " · \u001b[38;5;208mlatest ✗ \(.latest.createdAt | ts | hhmm)\u001b[39m" else "" end)' 2>/dev/null)
  [[ -n $infra ]] && printf '%s\n' "$infra"
  line=$(jqd -rn --argjson d "$in" --argjson now "$t" "$(jlib)"'
    (($d.e2e // []) | e2e_pr($now)) as $p
    | (($d.qatrig // []) | first) as $q
    | (if $p then "E2E PR #\($p.number): QA \($p.qa) · checks ✓\($p.passing) ✗\($p.failing | length) …\($p.pending)"
       else "E2E PR: none open" end)
      + (if $q then " · services QA gate \($q | runstate)" else "" end)' 2>/dev/null)
  [[ -n $line ]] && printf '%s\n' "$line"

  # Pending QA ticks (hidden when the QA check passes).
  if [[ -s $C/gh/qa.json ]]; then
    echo
    jqd -r '"\u001b[1mQA\u001b[22m " + (if .count > 0 then "\(.count) commits not QAd" else "ticks missing — the log does not name the commits; open the Notion page (n)" end),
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
          # PM-180: no blind re-runs. A run that failed twice asks again.
          if ((${att:-1} >= 2)) && ! confirm "This run failed ${att} times. A deterministic failure needs a fix, not a re-run (PM-180). Re-run anyway?"; then
            msg="cancelled"
            return
          fi
          run_cmd "${cmd[@]}"
          ;;
      esac
      ;;
    o)
      link=$(selected 5) || link=""
      open "${link:-$PAGES_URL}" >/dev/null 2>&1
      ;;
    n)
      # Today's release page (from the QA check log), else the database.
      link=$(jqd -r '.notion // empty' "$C/gh/qa.json" 2>/dev/null)
      open "${link:-$NOTION_DB}" >/dev/null 2>&1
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
  tip="${ZSE_TIPS_ROOT:-}/release/$cls.md"
  prompt="Analyse this release problem from the zse-release pane: $text${link:+ ($link)}. Problem class: $cls."
  [[ -r $tip ]] && prompt+=" Use the tip in $tip as context."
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
