# zse-shift-cover — incident.io cover requests for the shift roles
# (roadmap #55). zse keeps no local cover state: an accepted cover creates
# an incident.io schedule override, which the roles lookup then sees.
#
# Plain bash, run by the `zse-shift-cover` wrapper in zellij.nix, which sets
# JQ, TIMEOUT and ZSE_SOURCE. Every incident.io call goes through
# `claude -p --model haiku` with only the tools it needs.
#
#   zse-shift-cover request        ask for cover of one of your roles (interactive)
#   zse-shift-cover list           cover requests → ~/.cache/zse/shift/covers.json
#   zse-shift-cover accept ID      accept a request you are a candidate on
#   zse-shift-cover decline ID     decline it
#   zse-shift-cover cancel ID      cancel your own pending request
#
# request, accept, decline and cancel print the exact action and ask y/N
# before anything is sent.
#
# The two incident.io schedules come from the work file (ZSE_WORK_CONFIG,
# default ~/.config/zse/work.zsh; zsh syntax): ZSE_REQ_SCHEDULE (support)
# and ZSE_RM_SCHEDULE (Release Manager). Without them, request and list
# print one line that says so.
#
# ZSE_COVER_LIB=1: define the functions only (for zse_release_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1
    for v in ZSE_REQ_SCHEDULE ZSE_RM_SCHEDULE; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" 2>/dev/null)"
fi
SH_SCHEDULE=${ZSE_REQ_SCHEDULE:-}
RM_SCHEDULE=${ZSE_RM_SCHEDULE:-}
T_CREATE=mcp__claude_ai_incident_io__cover_request_create
T_USERS=mcp__claude_ai_incident_io__user_list
T_LIST=mcp__claude_ai_incident_io__cover_request_list
T_ID=mcp__claude_ai_incident_io__identity_show
T_RESPOND=mcp__claude_ai_incident_io__cover_request_respond
T_MANAGE=mcp__claude_ai_incident_io__cover_request_manage

# now — epoch seconds; ZSE_NOW overrides (tests).
now() { echo "${ZSE_NOW:-$(date +%s)}"; }

# ----- Time (bash builtins only; local time = $TZ) -----

# civil_epoch Y M D H M — the epoch of a UTC wall-clock time.
civil_epoch() {
  local y=$((10#$1)) m=$((10#$2)) d=$((10#$3)) era yoe doy doe
  ((m <= 2)) && y=$((y - 1))
  era=$(((y >= 0 ? y : y - 399) / 400))
  yoe=$((y - era * 400))
  doy=$(((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1))
  doe=$((yoe * 365 + yoe / 4 - yoe / 100 + doy))
  echo $(((era * 146097 + doe - 719468) * 86400 + 10#$4 * 3600 + 10#$5 * 60))
}

# tz_offset EPOCH — the local UTC offset at EPOCH in seconds.
tz_offset() {
  local z sec
  printf -v z '%(%z)T' "$1"
  sec=$((10#${z:1:2} * 3600 + 10#${z:3:2} * 60))
  [[ ${z:0:1} == - ]] && sec=$((-sec))
  echo "$sec"
}

# local_epoch Y M D H M — the epoch of a local wall-clock time.
local_epoch() {
  local g e
  g=$(civil_epoch "$@")
  e=$((g - $(tz_offset "$g")))
  # Across a DST change the offset at the result can differ.
  echo $((g - $(tz_offset "$e")))
}

# parse_time TEXT — a local time → UTC RFC 3339 ending in Z. Accepts
# `HH:MM` (today), `tomorrow HH:MM`, `YYYY-MM-DD HH:MM`,
# `YYYY-MM-DDTHH:MM[:SS]` and the same with `Z` (already UTC). Fails on
# anything else.
parse_time() {
  local t=$1 y m d day e
  t=${t#"${t%%[![:space:]]*}"} t=${t%"${t##*[![:space:]]}"}
  if [[ $t =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2})(:00)?Z$ ]]; then
    e=$(civil_epoch "${BASH_REMATCH[@]:1:5}")
  elif [[ $t =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})[T\ ]([0-9]{1,2}):([0-9]{2})(:00)?$ ]]; then
    e=$(local_epoch "${BASH_REMATCH[@]:1:5}")
  elif [[ $t =~ ^(today\ |tomorrow\ )?([0-9]{1,2}):([0-9]{2})$ ]]; then
    day=$(now)
    [[ ${BASH_REMATCH[1]} == "tomorrow " ]] && day=$((day + 86400))
    printf -v y '%(%Y)T' "$day"
    printf -v m '%(%m)T' "$day"
    printf -v d '%(%d)T' "$day"
    e=$(local_epoch "$y" "$m" "$d" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
  else
    return 1
  fi
  TZ=UTC printf '%(%Y-%m-%dT%H:%M:%SZ)T\n' "$e"
}

# utc_epoch ISO_Z — the epoch of a `…Z` time from parse_time.
utc_epoch() {
  [[ $1 =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}) ]] || return 1
  civil_epoch "${BASH_REMATCH[@]:1:5}"
}

# ----- Roles -----

# my_roles — the roles that are yours now per roles.json (true or unknown
# counts as yours), one per line: rm, sh. No file: both.
my_roles() {
  local f="$C/roles.json" r
  for r in rm sh; do
    [[ $("$JQ" -r --arg r "$r" '.[$r] | tostring' "$f" 2>/dev/null || echo null) != false ]] && echo "$r"
  done
}

# need_schedules — true when both schedule IDs are set; else one line.
need_schedules() {
  [[ -n $SH_SCHEDULE && -n $RM_SCHEDULE ]] && return 0
  echo "zse-shift-cover: set ZSE_REQ_SCHEDULE and ZSE_RM_SCHEDULE in the work file ($work)."
  return 1
}

# schedule_of ROLE — the incident.io schedule ID of rm or sh.
schedule_of() { case $1 in rm) echo "$RM_SCHEDULE" ;; sh) echo "$SH_SCHEDULE" ;; *) return 1 ;; esac; }

# ----- Claude calls -----

# claude_call TOOLS PROMPT — one `claude -p` call with Haiku and only TOOLS,
# 120 s timeout, run in $HOME without the session's markers.
claude_call() {
  (
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    "$TIMEOUT" 120 claude -p --model haiku --allowedTools "$1" --output-format text "$2" </dev/null 2>/dev/null
  )
}

# confirm TEXT — y/N on one line.
confirm() {
  local k=""
  printf '%s [y/N] ' "$1"
  read -rsn1 k
  echo
  [[ $k == y || $k == Y ]]
}

# request_prompt SCHEDULE START END PERSON MESSAGE — the strict prompt for
# cover_request_create (PERSON empty: ask everyone on the schedule).
request_prompt() {
  local p
  p="Create exactly one incident.io cover request with the cover_request_create tool, and make no other change. Use these values exactly: schedule_id \"$1\", start_at \"$2\", end_at \"$3\"."
  if [[ -n $5 ]]; then
    p+=" message: $(printf '%s' "$5" | "$JQ" -Rs .)."
  fi
  if [[ -n $4 ]]; then
    p+=" First call user_list with query $(printf '%s' "$4" | "$JQ" -Rs .). Only if exactly one active user matches, pass that user's ID as the only item of candidate_user_ids. If no user or more than one user matches, create nothing and reply ERROR: <the names you found>."
  else
    p+=" Do not pass candidate_user_ids."
  fi
  p+=" Reply with one line of compact JSON and nothing else: {\"id\":\"<cover request id>\",\"state\":\"<state>\"}. If the tool fails, reply ERROR: <the reason>."
  printf '%s\n' "$p"
}

# ask VAR PROMPT — read one line into VAR (empty allowed).
ask() { local _v; read -r -p "$2" _v; printf -v "$1" '%s' "$_v"; }

cmd_request() {
  local roles=() role sched start end s_in e_in person message tools prompt out
  need_schedules || return 0
  mapfile -t roles < <(my_roles)
  if ((${#roles[@]} == 0)); then
    echo "zse-shift-cover: no role is yours now (roles.json); nothing to cover."
    return 1
  fi
  if ((${#roles[@]} == 1)); then
    role=${roles[0]}
    echo "role: $role"
  else
    ask role "role (${roles[*]}): "
  fi
  sched=$(schedule_of "$role") && [[ " ${roles[*]} " == *" $role "* ]] || {
    echo "zse-shift-cover: '$role' is not one of your roles (${roles[*]})."
    return 1
  }
  ask s_in "start (local, e.g. 14:00, tomorrow 09:00, 2026-12-02 09:00): "
  start=$(parse_time "$s_in") || { echo "zse-shift-cover: cannot read the start '$s_in'."; return 1; }
  ask e_in "end (local): "
  end=$(parse_time "$e_in") || { echo "zse-shift-cover: cannot read the end '$e_in'."; return 1; }
  if (($(utc_epoch "$end") <= $(utc_epoch "$start"))); then
    echo "zse-shift-cover: the end must be after the start."
    return 1
  fi
  if (($(utc_epoch "$end") <= $(now))); then
    echo "zse-shift-cover: the window is over already."
    return 1
  fi
  ask person "person to ask (name, empty = everyone on the schedule): "
  ask message "message (optional): "
  tools=$T_CREATE
  [[ -n $person ]] && tools+=",$T_USERS"
  prompt=$(request_prompt "$sched" "$start" "$end" "$person" "$message")
  echo
  echo "cover_request_create: role $role, schedule_id $sched, start_at $start, end_at $end${person:+, candidate: $person (resolved by user_list)}${message:+, message: $message}"
  confirm "Send this cover request?" || { echo "cancelled"; return 1; }
  out=$(claude_call "$tools" "$prompt" | head -n 1)
  echo "${out:-ERROR: no answer from Claude}"
  [[ ${out:-ERROR} != ERROR* ]] && list_bg
}

# ----- List -----

list_prompt() {
  printf '%s\n' 'Call the incident.io identity_show tool. Then call cover_request_list three times, each with user "me": once without state (pending requests), once with state "accepted", once with state "declined". Reply with one line of compact JSON and nothing else: {"me":"<user.id from identity_show>","requests":[<every cover request from the three lists as {"id":…,"schedule_id":…,"start_at":…,"end_at":…,"state":…,"message":…,"requester_id":…,"requester_name":…}>]}. Copy the values exactly; do not filter or merge. If a tool fails, reply ERROR.'
}

# covers_parse NOW_EPOCH — the list answer on stdin → covers.json:
# {at, items: [{id, schedule_id, role, start_at, end_at, requester, state,
# me_as, message}]}. role: rm, sh, or the schedule ID; me_as: requester
# when you raised it, else candidate. Prints nothing on a bad answer.
covers_parse() {
  "$JQ" -Rc --argjson now "$1" --arg rm "$RM_SCHEDULE" --arg sh "$SH_SCHEDULE" '
    fromjson? | select(type == "object" and .me and (.requests | type) == "array")
    | .me as $me
    | {at: ($now | todate),
       items: ([.requests[] | {id, schedule_id,
         role: (if .schedule_id == $rm then "rm" elif .schedule_id == $sh then "sh" else .schedule_id end),
         start_at, end_at, requester: (.requester_name // .requester_id // ""),
         state: (.state // "created"),
         me_as: (if .requester_id == $me then "requester" else "candidate" end),
         message: (.message // "")}] | unique_by(.id) | sort_by(.start_at))}' | head -n 1
}

cmd_list() {
  local lock="$C/covers.lock" out json
  need_schedules >&2 || return 0
  mkdir -p "$C"
  # A lock older than 5 minutes is left over from a run that died.
  [[ -d $lock && -n $(find "$lock" -maxdepth 0 -mmin +5 2>/dev/null) ]] && rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || return 0
  out=$(claude_call "$T_ID,$T_LIST" "$(list_prompt)")
  json=$(printf '%s\n' "$out" | covers_parse "$(now)")
  rm -rf "$lock"
  [[ -n $json ]] || { echo "zse-shift-cover: could not read the cover requests" >&2; return 1; }
  printf '%s\n' "$json" >"$C/covers.json.tmp" && mv "$C/covers.json.tmp" "$C/covers.json"
}

# list_bg — refresh covers.json in the background.
list_bg() { (cmd_list >/dev/null 2>&1 &); }

# ----- Respond, cancel -----

# action_prompt TOOL_KIND ID — the strict prompt for one action:
# accept / decline (cover_request_respond) or cancel (cover_request_manage).
action_prompt() {
  case $1 in
    accept | decline) printf '%s\n' "Call cover_request_respond exactly once with cover_request_id \"$2\" and response \"$1\", and make no other call. Reply with one line: OK, or ERROR: <the reason>." ;;
    cancel) printf '%s\n' "Call cover_request_manage exactly once with cover_request_id \"$2\" and action \"cancel\", and make no other call. Reply with one line: OK, or ERROR: <the reason>." ;;
  esac
}

# describe ID — the request's line from covers.json, for the confirmation.
describe() {
  "$JQ" -r --arg id "$1" '.items[] | select(.id == $id)
    | "\(.role | ascii_upcase) \(.start_at) → \(.end_at) from \(.requester) (\(.state))"' "$C/covers.json" 2>/dev/null
}

cmd_action() {
  local act=$1 id=${2:-} tool out
  [[ -n $id ]] || { echo "usage: zse-shift-cover $act ID"; return 2; }
  case $act in
    accept | decline) tool=$T_RESPOND ;;
    cancel) tool=$T_MANAGE ;;
  esac
  echo "${tool##*__}: $act cover request $id${id:+ }$(describe "$id")"
  [[ $act == accept ]] && echo "Accepting creates an incident.io override: you are on call for that window."
  confirm "$act it?" || { echo "cancelled"; return 1; }
  out=$(claude_call "$tool" "$(action_prompt "$act" "$id")" | head -n 1)
  echo "${out:-ERROR: no answer from Claude}"
  [[ $out == OK* ]] || return 1
  if [[ $act == accept ]]; then
    # The override changes your roles: look them up again now.
    rm -f "$C/roles.json"
    echo "refreshing roles.json (about a minute) …"
    roles_refresh
  fi
  list_bg
}

# roles_refresh — the roles lookup of zse.zsh (_z_shift_roles).
roles_refresh() {
  [[ -n ${ZSE_SOURCE:-} ]] || return 0
  "${ZSE_ZSH:-zsh}" -fc 'source "$ZSE_SOURCE"; _z_shift_roles' >/dev/null 2>&1
}

[[ ${ZSE_COVER_LIB:-} == 1 ]] && return 0 2>/dev/null

case ${1:-} in
  request) cmd_request ;;
  list) cmd_list ;;
  accept | decline | cancel) cmd_action "$1" "${2:-}" ;;
  *)
    echo "usage: zse-shift-cover request | list | accept ID | decline ID | cancel ID" >&2
    exit 2
    ;;
esac
