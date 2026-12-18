# zse-sh — the support pane of the `shift` layout (roadmap #55, tab
# `support`).
#
# Plain bash, run by the `zse-sh` wrapper in zellij.nix, which sets:
#   ZSE_SH_JQ       zse-sh.jq (jq definitions)
#   ZSE_RELEASE_JQ  zse-release.jq (ts, dur, window)
#   ZSE_SOURCE      zse (for the roles lookup and `zse shift incident`)
#   ZSE_SHIFT_COVER zse-shift-cover
#   JQ, TIMEOUT
#
# One list, sorted by priority, then age: pages to you, incidents, missed
# pages, cover requests, SH requests, triage tickets with SLA, post-incident
# and review items. The data comes from read-only `claude -p --model haiku`
# calls, each with only the tools it needs, cached in ~/.cache/zse/shift/sh/:
#   inc     incident.io identity_show, escalation_list, incident_list, alert_list
#   req     Slack search and thread reads
#   triage  Linear list_issues
# incident.io every 60 s while you are SH (else every 5 min), Slack and
# Linear every 5 min. Nothing is ever posted, acknowledged or changed.
# The picker's SH rows (requests view) are read too, not searched again.
#
# The row on the cursor goes to the tips pane (`<cache>/<session>.support.tip`),
# the top row to the tab name (`support ⚠ …`). New pages, P0/P1 incidents,
# cover requests and new SH requests send a macOS notification, once per
# item and only while you are SH.
#
# Keys: j/k (or arrows) move, o open (a missed page then leaves the list),
# L lead the incident on the cursor (`zse shift incident ID`, then the
# `incident` tab), a ask Claude (only when you are SH, else locked), v
# request cover, y / d accept / decline a cover request, x cancel your own,
# r refresh, q quit.
#
# Work values (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh): see
# ZSE_SH_* in home/modules/zse-work.example.zsh. Without them, the pane
# shows your pages and all open incidents only.
#
# ZSE_SH_LIB=1: define the functions only (for zse_sh_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
session=${ZELLIJ_SESSION_NAME:-shift}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
D=$C/sh
COVER=${ZSE_SHIFT_COVER:-zse-shift-cover}
REQ_DIR=${ZSE_REQ_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/requests}

# ----- Work settings -----

work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
WORK_VARS=(ZSE_REQ_SH_CHANNEL ZSE_SH_SLACK_QUERIES ZSE_SH_TEAM_SLACK_IDS ZSE_SH_DONE_EMOJI
  ZSE_SH_INC_TEAMS ZSE_SH_ALERT_PRIORITY ZSE_SH_URGENT_RE ZSE_SH_INHOURS_MIN
  ZSE_SH_LINEAR_TEAM ZSE_SH_LINEAR_VIEW ZSE_SH_TRIAGE_LABELS ZSE_SH_POLL ZSE_SH_POLL_INC
  ZSE_SH_REQ_PAGES ZSE_SH_CLAUDE_TIMEOUT)
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file. Arrays come out one item per line.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1; shift
    for v in "$@"; do
      [[ -n ${(P)v:-} ]] || continue
      if [[ ${(Pt)v} == array* ]]; then print -r -- "export $v=${(qq)${(pj:\n:)${(@P)v}}}"
      else print -r -- "export $v=${(qq)${(P)v}}"; fi
    done' zse "$work" "${WORK_VARS[@]}" 2>/dev/null)"
fi

# Slack: the support channel (as in the requests view) and the searches for
# the user-group mentions, one per line: `<!subteam^<group ID>>`, or Slack
# search filters.
SH_CHANNEL=${ZSE_REQ_SH_CHANNEL:-} SLACK_QUERIES=${ZSE_SH_SLACK_QUERIES:-}
# Result pages per Slack search (20 messages each; the week of a busy
# channel needs more than 3) and the time limit of one claude -p call (a
# full week with threads took 4.5 min on 2026-12-18).
REQ_PAGES=${ZSE_SH_REQ_PAGES:-10} CLAUDE_TIMEOUT=${ZSE_SH_CLAUDE_TIMEOUT:-600}
# Slack user IDs of the team (a thread reply from one of them closes a
# request; empty: a reply from anyone but the poster) and the reactions
# that close a request.
TEAM_IDS=${ZSE_SH_TEAM_SLACK_IDS:-} DONE_EMOJI=${ZSE_SH_DONE_EMOJI:-white_check_mark}
# incident.io: team IDs for the incident list (with sub-teams; empty: all
# teams), the alert priority ID of an Urgent alert (empty: no alert rows),
# the urgency names that count as Urgent (ERE), the minutes before an
# In-hours page expires.
INC_TEAMS=${ZSE_SH_INC_TEAMS:-} ALERT_PRIORITY=${ZSE_SH_ALERT_PRIORITY:-}
URGENT_RE=${ZSE_SH_URGENT_RE:-urgent} INHOURS_MIN=${ZSE_SH_INHOURS_MIN:-5}
# Linear: the triage team (with sub-teams; empty: no triage rows), the SLA
# view (optional) and the labels that the count line shows, one per line.
LINEAR_TEAM=${ZSE_SH_LINEAR_TEAM:-} LINEAR_VIEW=${ZSE_SH_LINEAR_VIEW:-} TRIAGE_LABELS=${ZSE_SH_TRIAGE_LABELS:-}
# Refresh intervals in seconds: Slack and Linear; incident.io while you are SH.
POLL=${ZSE_SH_POLL:-300} POLL_INC=${ZSE_SH_POLL_INC:-60}
TIPS_ROOT=${ZSE_TIPS_ROOT:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/tips}

T_ID=mcp__claude_ai_incident_io__identity_show
T_ESC=mcp__claude_ai_incident_io__escalation_list
T_INC=mcp__claude_ai_incident_io__incident_list
T_ALERT=mcp__claude_ai_incident_io__alert_list
T_SEARCH=mcp__claude_ai_Slack__slack_search_public_and_private
T_THREAD=mcp__claude_ai_Slack__slack_read_thread
T_ISSUES=mcp__claude_ai_Linear__list_issues

e=$'\e'
bold="${e}[1m" dim="${e}[2m" red="${e}[31m" green="${e}[32m" yellow="${e}[33m" grey="${e}[90m"
orange="${e}[38;5;208m" blink="${e}[5m" reset="${e}[0m"

# now — epoch seconds; ZSE_NOW overrides (tests).
now() { echo "${ZSE_NOW:-$(date +%s)}"; }

# week0 EPOCH — Monday 00:00 UTC of the week (the shifts hand over on Monday).
week0() { echo $(($1 - $1 % 86400 - ((($1 / 86400) + 3) % 7) * 86400)); }

# iso EPOCH — UTC RFC 3339.
iso() { TZ=UTC printf '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; }

# dur SECONDS — "3d", "5h12m", "12m".
dur() {
  local s=$1
  ((s < 0)) && s=0
  if ((s >= 172800)); then printf '%dd' $((s / 86400))
  elif ((s >= 3600)); then printf '%dh%02dm' $((s / 3600)) $((s % 3600 / 60))
  else printf '%dm' $((s / 60)); fi
}

# lines_json TEXT — the lines of TEXT as a JSON array (empty lines drop).
lines_json() { printf '%s' "$1" | "$JQ" -Rsc 'split("\n") | map(select(. != ""))'; }

# ----- Roles -----

# roles_get KEY — a key of roles.json (`sh`, `sh_names`, …).
roles_get() { "$JQ" -r --arg k "$1" '.[$k] | if type == "array" then join(", ") elif . == null then "" else tostring end' "$C/roles.json" 2>/dev/null; }

# is_sh — true unless roles.json says that someone else is SH (unknown = yours).
is_sh() { [[ $(roles_get sh) != false ]]; }

# roles_refresh — the roles lookup in the background (zse.zsh, at most once an hour).
roles_refresh() {
  [[ -n ${ZSE_SOURCE:-} ]] || return 0
  (zsh -fc 'source "$ZSE_SOURCE"; _z_shift_roles' >/dev/null 2>&1 &)
}

# covers_refresh — `zse-shift-cover list` in the background when
# covers.json is older than 5 min.
covers_refresh() {
  local at
  at=$("$JQ" -r '.at | fromdate' "$C/covers.json" 2>/dev/null) || at=0
  (($(now) - ${at:-0} < 300)) && return 0
  ("$COVER" list >/dev/null 2>&1 &)
}

# ----- Claude calls (read only) -----

# claude_call TOOLS PROMPT — one `claude -p` call with Haiku and only TOOLS,
# 180 s timeout, run in $HOME without the session's markers.
claude_call() {
  (
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    MAX_MCP_OUTPUT_TOKENS=60000 "$TIMEOUT" "$CLAUDE_TIMEOUT" claude -p --model haiku --allowedTools "$1" --output-format text "$2" </dev/null 2>/dev/null
  )
}

READONLY='Make only the read calls below. Never acknowledge, resolve, post, react, edit or change anything.'

# inc_prompt NOW — pages, missed pages, incidents and alerts.
inc_prompt() {
  local teams="" alert="" n=4
  [[ -n $INC_TEAMS ]] && teams=", team_part_of $(lines_json "$(tr ' ' '\n' <<<"$INC_TEAMS")")"
  if [[ -n $ALERT_PRIORITY ]]; then
    n=5
    alert="
5. alert_list with status [\"firing\"], has_related_incident false, priority [\"$ALERT_PRIORITY\"], page_size 50."
  fi
  cat <<EOF
$READONLY
1. identity_show.
2. escalation_list with user ["me"], status ["triggered", "pending"], page_size 50.
3. escalation_list with user ["me"], status ["expired"], created_after "$(iso "$(week0 "$1")")", page_size 50.
4. incident_list with status_category ["triage", "active", "paused", "post-incident"], include ["roles"], page_size 50$teams.$alert
After call $n, reply with one line of compact JSON and nothing else:
{"me":"<user id from identity_show>","pages":[<each escalation of call 2 as {"id","title","status","urgency":"<urgency name>","created_at","url":"<link>"}>],"missed":[<the same for call 3>],"incidents":[<each incident of call 4 as {"id","reference","name","status":"<status name>","status_category","severity":"<severity name or null>","created_at":"<reported_at>","url":"<permalink>","lead_id":"<user id of the incident lead or null>"}>],"alerts":[<each alert of call 5 as {"id","title","created_at","url"}, else empty>]}
Copy the values exactly; do not filter or merge. If a tool fails, reply ERROR: <the reason>.
EOF
}

# req_queries — the Slack searches, one per line: the user-group searches
# and `in:<support channel>`.
req_queries() {
  [[ -n $SLACK_QUERIES ]] && printf '%s\n' "$SLACK_QUERIES"
  [[ -n $SH_CHANNEL ]] && printf 'in:%s\n' "$SH_CHANNEL"
  return 0
}

# req_prompt NOW — the Slack searches of the shift week and the thread reads.
req_prompt() {
  local q qs="" after
  after=$(TZ=UTC printf '%(%Y-%m-%d)T' $(($(week0 "$1") - 86400)))
  # A user group (`<!subteam^ID>`) is a keyword: the search tool has no
  # filter for it (an `@group` filter is ignored and finds every message).
  while IFS= read -r q; do
    if [[ $q == '<!subteam^'* ]]; then
      qs+="   - filters \`after:$after\`, keywords \`[\"$q\"]\`"$'\n'
    else
      qs+="   - filters \`$q after:$after\`, no keywords"$'\n'
    fi
  done < <(req_queries)
  cat <<EOF
$READONLY
1. Run each of these searches with the Slack search tool, with the filters and keywords exactly as given (sort "timestamp", include_bots true, include_context false, empty natural_language_query). When a result gives a cursor, run the same search with it, until the result says "End of results", at most $REQ_PAGES pages per search:
${qs}2. For each message found that has thread replies, read its thread once with the thread tool.
Then reply with one line of compact JSON and nothing else:
{"items":[<each message found, once, as {"ts":"<message ts>","channel":"<channel name>","from":"<author name>","from_id":"<author user id>","bot":<true for a bot message>,"text":"<the message text, at most 300 characters>","permalink":"<permalink>","reactions":[<reaction names>],"reply_user_ids":[<user ids of the thread replies>]}>]}
Copy the values exactly. If a tool fails, reply ERROR: <the reason>.
EOF
}

# triage_prompt — the open tickets of the triage team (and the SLA view).
triage_prompt() {
  local view=""
  [[ -n $LINEAR_VIEW ]] && view="
2. list_issues with customView \"$LINEAR_VIEW\", limit 250, and the same fields."
  cat <<EOF
$READONLY
1. list_issues with team "$LINEAR_TEAM", includeSubTeams true, limit 250, fields ["id", "title", "url", "labels", "status", "statusType", "createdAt", "slaBreachesAt", "slaHighRiskAt"]. While hasNextPage is true, get the next page with the cursor, at most 3 pages.$view
Then reply with one line of compact JSON and nothing else:
{"issues":[<each issue, once, as {"identifier":"<id>","title","url","labels":[<label names>],"status","statusType","createdAt","slaBreachesAt","slaHighRiskAt"}>]}
Copy the values exactly. If a tool fails, reply ERROR: <the reason>.
EOF
}

# parse_answer KEY — the answer on stdin → its JSON object with KEY (the
# last such line, else the text from the first `{` to the last `}`), or
# nothing.
parse_answer() {
  "$JQ" -Rsc --arg k "$1" 'def ok: type == "object" and has($k);
    ([split("\n")[] | fromjson? | select(ok)] | last)
    // (if index("{") then .[index("{"):(rindex("}") + 1)] | fromjson? | select(ok) else null end)
    // empty' 2>/dev/null
}

# src_enabled SRC — true when the source has its work values.
src_enabled() {
  case $1 in
    inc) return 0 ;;
    req) [[ -n $(req_queries) ]] ;;
    triage) [[ -n $LINEAR_TEAM ]] ;;
    *) return 1 ;;
  esac
}

# src_interval SRC — seconds between two calls.
src_interval() { if [[ $1 == inc ]] && is_sh; then echo "$POLL_INC"; else echo "$POLL"; fi; }

# src_due SRC — true when the source is on and its cache is older than its interval.
src_due() {
  local at
  src_enabled "$1" || return 1
  at=$(cat "$D/$1.at" 2>/dev/null) || at=0
  (($(now) - ${at:-0} >= $(src_interval "$1")))
}

# fetch SRC — one call; the answer to $D/SRC.json, or the reason to
# $D/SRC.error (the old answer stays).
fetch() {
  local src=$1 tools prompt key out json lock="$D/$1.lock" t
  mkdir -p "$D"
  # A lock older than the call limit is left over from a run that died.
  [[ -d $lock && -n $(find "$lock" -maxdepth 0 -mmin +$((CLAUDE_TIMEOUT / 60 + 1)) 2>/dev/null) ]] && rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || return 0
  t=$(now)
  now >"$D/$src.at"
  case $src in
    inc) tools="$T_ID,$T_ESC,$T_INC"; [[ -n $ALERT_PRIORITY ]] && tools+=",$T_ALERT"; prompt=$(inc_prompt "$t"); key=incidents ;;
    req) tools="$T_SEARCH,$T_THREAD"; prompt=$(req_prompt "$t"); key=items ;;
    triage) tools=$T_ISSUES; prompt=$(triage_prompt); key=issues ;;
  esac
  out=$(claude_call "$tools" "$prompt")
  json=$(printf '%s\n' "$out" | parse_answer "$key")
  if [[ -n $json ]]; then
    printf '%s\n' "$json" >"$D/$src.json.tmp" && mv "$D/$src.json.tmp" "$D/$src.json"
    rm -f "$D/$src.error"
  else
    out=$(grep -m1 '^ERROR' <<<"$out")
    printf '%s\n' "${out:-ERROR: no answer}" >"$D/$src.error"
  fi
  rm -rf "$lock"
}

# fetch_due — every due source, in parallel.
fetch_due() {
  local s
  for s in inc req triage; do
    src_due "$s" && fetch "$s" &
  done
  wait
}

# ----- Rows -----

jlib() { cat "$ZSE_RELEASE_JQ" "$ZSE_SH_JQ"; }

# cfg_json — the work values that zse-sh.jq needs.
cfg_json() {
  "$JQ" -nc --arg re "$URGENT_RE" --argjson min "${INHOURS_MIN:-5}" --argjson w0 "$(week0 "$(now)")" \
    --argjson "done" "$(lines_json "$(tr ' ' '\n' <<<"$DONE_EMOJI")")" \
    --argjson team "$(lines_json "$(tr ' ' '\n' <<<"$TEAM_IDS")")" \
    --argjson labels "$(lines_json "$TRIAGE_LABELS")" \
    '{urgent_re: $re, inhours_min: $min, week0: $w0, warn: 14400, late: 86400,
      done: $done, team: $team, labels: $labels}'
}

seen_file() { echo "$C/$session.sh.seen"; }

# inputs_json — all cached inputs as one JSON object for sh_rows().
inputs_json() {
  local k f args=() err='{}' r
  for k in inc req triage; do
    f="$D/$k.json"
    [[ -s $f ]] && args+=(--slurpfile "$k" "$f") || args+=(--argjson "$k" '[]')
    if src_enabled "$k" && [[ -s $D/$k.error ]]; then
      r=$(head -n 1 "$D/$k.error")
      err=$("$JQ" -c --arg k "$k" --arg r "${r#ERROR: }" '. + {($k): $r}' <<<"$err")
    fi
  done
  [[ -s $C/covers.json ]] && args+=(--slurpfile covers "$C/covers.json") || args+=(--argjson covers '[]')
  [[ -s $REQ_DIR/slack.json ]] && args+=(--slurpfile pr "$REQ_DIR/slack.json") || args+=(--argjson pr '[]')
  "$JQ" -nc "${args[@]}" --argjson cfg "$(cfg_json)" --argjson err "$err" \
    --argjson seen "$(lines_json "$(cat "$(seen_file)" 2>/dev/null)")" '
    {cfg: $cfg, inc: $inc[0], req: $req[0], triage: $triage[0], covers: $covers[0],
     pr: ([$pr[0][]? | select(.source == "sh")]), seen: $seen, err: $err}'
}

# style_sgr STYLE — the colour of a row.
style_sgr() {
  case $1 in
    rb) printf '%s' "$bold$blink$red" ;;
    rk) printf '%s' "$blink$red" ;;
    r) printf '%s' "$red" ;;
    rd) printf '%s' "$dim$red" ;;
    o) printf '%s' "$orange" ;;
    yb) printf '%s' "$blink$yellow" ;;
    y) printf '%s' "$yellow" ;;
    g) printf '%s' "$grey" ;;
    *) ;;
  esac
}

# ----- Notifications -----

# notify TITLE TEXT — a macOS notification.
notify() {
  osascript -e 'on run argv' -e 'display notification (item 2 of argv) with title (item 1 of argv)' -e 'end run' \
    "$1" "$2" >/dev/null 2>&1
}

# notify_new — a notification for each row with the notify flag that has
# none yet (~/.cache/zse/shift/notified, `sh:<id>`), only while you are SH.
notify_new() {
  local f="$C/notified" row text id flag
  is_sh || return 0
  for row in "${rows[@]}"; do
    IFS=$'\t' read -r _ _ _ text _ id _ flag <<<"$row"
    [[ $flag == 1 && -n $id ]] || continue
    grep -qxF "sh:$id" "$f" 2>/dev/null && continue
    printf 'sh:%s\n' "$id" >>"$f"
    notify "zse-sh" "$text"
  done
}

# ----- Display -----

tab_id=""
# set_tab TEXT — the tab name: `support`, or `support ⚠ TEXT`.
set_tab() {
  local want=support
  [[ -n $1 ]] && want="support ⚠ ${1:0:32}"
  [[ $want == "${last_tab:-}" ]] && return 0
  last_tab=$want
  if [[ -n $tab_id ]]; then
    zellij action rename-tab-by-id "$tab_id" "$want" >/dev/null 2>&1
  elif [[ -n ${ZELLIJ:-} ]]; then
    zellij action rename-tab "$want" >/dev/null 2>&1
  fi
}

rows=()
sel=0
msg=""

# load_rows — the sorted rows from the cache.
load_rows() {
  local in
  in=$(inputs_json 2>/dev/null) || in='{}'
  mapfile -t rows < <("$JQ" -rn --argjson d "$in" "$(jlib) rows_tsv($(now); \$d)" 2>/dev/null)
  ((sel >= ${#rows[@]})) && sel=$((${#rows[@]} > 0 ? ${#rows[@]} - 1 : 0))
  return 0
}

# age_of SRC — "inc 2m" for the status line (grey after 10 min); nothing when off.
age_of() {
  local at a
  src_enabled "$1" || return 0
  at=$(cat "$D/$1.at" 2>/dev/null) || { printf ' · %s -' "$1"; return 0; }
  a=$(($(now) - at))
  if ((a > 600)); then printf ' · %s%s %s%s%s' "$grey" "$1" "$(dur "$a")" "$reset" "$dim"; else printf ' · %s %s' "$1" "$(dur "$a")"; fi
}

render() {
  local t cols i p line at cls text style counts
  t=$(now)
  cols=$(tput cols 2>/dev/null || echo 100)
  load_rows
  clear
  if ! is_sh; then
    printf '%s%snot your shift — SH: %s%s\n' "$dim" "$grey" "$(roles_get sh_names)" "$reset"
  fi
  if src_enabled triage && [[ -s $D/triage.json ]]; then
    counts=$("$JQ" -r --argjson cfg "$(cfg_json)" "$(jlib) triage_counts(sh_cfg(\$cfg); .)" "$D/triage.json" 2>/dev/null)
    [[ -n $counts ]] && printf '%striage%s %s\n' "$bold" "$reset" "$counts"
  fi
  printf '%sSUPPORT (%d)%s\n' "$bold" "${#rows[@]}" "$reset"
  ((${#rows[@]} == 0)) && printf '  %snothing open right now%s\n' "$green" "$reset"
  for i in "${!rows[@]}"; do
    IFS=$'\t' read -r _ at cls text _ _ style _ <<<"${rows[$i]}"
    p=" "
    ((i == sel)) && p=">"
    line=$text
    ((at > 0)) && line+="  $(dur $((t - at)))"
    printf '%s %s%s%s\n' "$p" "$(style_sgr "$style")" "${line:0:$((cols - 4))}" "$reset"
  done
  set_tab "$(next_action)"
  write_tip
  notify_new
  [[ -n $msg ]] && printf '\n%s\n' "$msg"
  printf '\n%s%s%s%s · %s\n' "$dim" "$(TZ=UTC printf '%(%H:%M:%S)T' "$t")" \
    "$(age_of inc)$(age_of req)$(age_of triage)" "$reset" "$(key_hints)"
}

# next_action — the top row's text unless it is grey (information only).
next_action() {
  local text style
  ((${#rows[@]})) || return 0
  IFS=$'\t' read -r _ _ _ text _ _ style _ <<<"${rows[0]}"
  [[ $style == g ]] || printf '%s' "$text"
}

# key_hints — the key line; `a` dimmed with a lock when you are not SH.
key_hints() {
  local a=a
  is_sh || a="${dim}${grey}🔒 a${reset}${dim}"
  printf '%sj/k o L %s v y d x r q%s' "$dim" "$a" "$reset"
}

# write_tip — the class of the row on the cursor, for the tips pane.
write_tip() {
  local cls="" text="" f="$C/$session.support.tip"
  ((${#rows[@]})) && IFS=$'\t' read -r _ _ cls text _ _ _ _ <<<"${rows[$sel]}"
  mkdir -p "$C"
  printf '%s\t%s\n' "$cls" "$text" >"$f.tmp" && mv "$f.tmp" "$f"
}

# selected FIELD — a field of the row on the cursor (3 class, 4 text,
# 5 link, 6 id).
selected() {
  ((${#rows[@]})) || return 1
  printf '%s' "${rows[$sel]}" | cut -f "$1"
}

# incident_cmd ID — `zse shift incident ID` (the incident tab's command);
# ZSE_SH_INCIDENT_CMD overrides it (tests).
incident_cmd() {
  if [[ -n ${ZSE_SH_INCIDENT_CMD:-} ]]; then
    "$ZSE_SH_INCIDENT_CMD" "$1"
  elif [[ -n ${ZSE_SOURCE:-} ]]; then
    # shellcheck disable=SC2016 # expanded by zsh, not here
    zsh -fc 'source "$ZSE_SOURCE"; zse shift incident "$1"' zse "$1"
  else
    echo "ZSE_SOURCE is not set"
    return 1
  fi
}

# lead_incident — L: make the incident on the cursor the incident tab's
# incident and go to that tab; on a failure, one line.
lead_incident() {
  local id out
  if [[ $(selected 3) != incident ]]; then msg="L: only on an incident row"; return; fi
  id=$(selected 6)
  if out=$(incident_cmd "$id" 2>&1 </dev/null); then
    zellij action go-to-tab-name incident >/dev/null 2>&1
    msg="incident tab: $id"
  else
    msg="${red}zse shift incident $id failed:${reset} $(head -n 1 <<<"$out")"
  fi
}

# handle_key KEY — one key press.
handle_key() {
  local k=$1 link
  case $k in
    j) ((sel < ${#rows[@]} - 1)) && sel=$((sel + 1)) ;;
    k) ((sel > 0)) && sel=$((sel - 1)) ;;
    o)
      link=$(selected 5) || link=""
      if [[ -z $link ]]; then msg="no link on this row"; return; fi
      open "$link" >/dev/null 2>&1
      # A missed page leaves the list once you opened it.
      [[ $(selected 3) == missed-page ]] && selected 6 >>"$(seen_file)" && echo >>"$(seen_file)"
      ;;
    L) lead_incident ;;
    a)
      # Locked: one status line, no prompt.
      if ! is_sh; then msg="Not SH — SH now: $(roles_get sh_names)"; return; fi
      ask_claude
      ;;
    v) cover_run request ;;
    y | d)
      if [[ $(selected 3) != cover-request ]]; then msg="y / d: only on a cover request row"; return; fi
      if [[ $k == y ]]; then cover_run accept "$(selected 6)"; else cover_run decline "$(selected 6)"; fi
      ;;
    x)
      if [[ $(selected 3) != cover-own ]]; then msg="x: only on your own cover request row"; return; fi
      cover_run cancel "$(selected 6)"
      ;;
    r) rm -f "$D"/*.at; next=0 ;;
  esac
}

# cover_run ARGS — zse-shift-cover in this pane (it asks y/N itself), then
# wait for a key.
cover_run() {
  local k
  echo
  "$COVER" "$@"
  printf '%s(any key goes back)%s' "$dim" "$reset"
  read -rsn1 k
  msg=""
}

# tip_path TAB FILE — your tip, else the repo's example.
tip_path() {
  local d
  for d in "$TIPS_ROOT" "${ZSE_TIPS_REPO:-}"; do
    [[ -n $d && -r $d/$1/$2 ]] && { printf '%s\n' "$d/$1/$2"; return 0; }
  done
  return 1
}

# ask_claude — type a prompt about the row on the cursor into the support
# Claude pane; without one, copy it to the clipboard. Claude drafts only.
ask_claude() {
  local text cls link pane prompt tip
  text=$(selected 4) || { msg="nothing on the cursor"; return; }
  cls=$(selected 3) link=$(selected 5)
  tip=$(tip_path support "$cls.md") || tip=""
  prompt="Analyse this support item from the zse-sh pane: $text${link:+ ($link)}. Class: $cls. Read only; draft any reply, do not post or acknowledge."
  [[ -n $tip ]] && prompt+=" Use the tip in $tip as context."
  pane=$(cat "${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions/$session.claude-pane-support" 2>/dev/null)
  if [[ -n $pane ]] && zellij action write-chars --pane-id "$pane" "$prompt" >/dev/null 2>&1; then
    zellij action send-keys --pane-id "$pane" Enter >/dev/null 2>&1
    msg="asked Claude in the left pane"
  else
    printf '%s' "$prompt" | pbcopy 2>/dev/null
    msg="no Claude pane found: the prompt is on the clipboard"
  fi
}

[[ ${ZSE_SH_LIB:-} == 1 ]] && return 0 2>/dev/null

# ----- Main loop -----

mkdir -p "$D"
tab_id=$(zellij action list-panes --tab --json 2>/dev/null \
  | "$JQ" -r --arg id "${ZELLIJ_PANE_ID:-}" \
    '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' | head -n 1)
next=0 pid=""
while :; do
  t=$(now)
  if [[ -z $pid ]] && ((t >= next)); then
    roles_refresh
    covers_refresh
    fetch_due >/dev/null 2>&1 &
    pid=$!
    next=$((t + 20))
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
