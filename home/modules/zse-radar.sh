# zse-radar — the radar tab of the `oncall` layout (roadmap #80, step 1).
#
# Plain bash, run by the `zse-radar` wrapper in zellij.nix, which sets JQ,
# TIMEOUT, ZSE_INC_SH (zse-inc.sh: its helpers are reused here) and
# ZSE_SOURCE (zse, for the roles lookup).
#
# One list in three blocks, each sorted by urgency, then by age (oldest
# first):
#   PAGES      escalations to you (last 12 h): not acknowledged first, with
#              the wait time; acknowledged ones dimmed
#   INCIDENTS  open incidents (ZSE_ONCALL_TEAMS: only these teams; empty:
#              all) by severity, with lead and age; one you are in (any
#              role) first and red
#   FIRING     firing alerts grouped by source and title; one without an
#              incident is "cooking" (amber)
# The change feed and the health line come in step 2.
#
# Every incident.io read is one `claude -p --model haiku` call with only
# read tools (identity_show, escalation_list, incident_list, alert_list),
# every 60 s while you are on call and every 5 min otherwise (roles.json
# of the roles lookup: `oncall`; unknown counts as on call), cached in
# <oncall cache>/radar.json. A failed call keeps the old data and shows
# its age in red. Nothing here writes to incident.io: acknowledging stays
# in the incident.io app.
#
# Alerts (at most once per item, <oncall cache>/notified): a new page gives
# a macOS alert that stays until clicked, with a sound; a new incident of
# the two highest severities a banner. Pages and incidents always alert.
#
# Keys: j/k (or arrows) move, o open, L make the incident on the cursor the
# incident tab's incident and switch to that tab, a ask Claude about the
# row, r refresh, q quit.
#
# Work file (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh; zsh syntax):
# ZSE_ONCALL_TEAMS, incident.io team IDs (space separated) for the
# incidents block. The on-call schedule (ZSE_ONCALL_SCHEDULE) is read by
# the roles lookup in zse.zsh.
#
# ZSE_RADAR_LIB=1: define the functions only (for zse_radar_test.sh).

set -uo pipefail

# The helpers of zse-inc.sh (now, dur, age, claude_call, with_lock, JQ_TS,
# cmd_choose, the colours) and its paths: C (the shift cache: roles.json,
# incident.choice), I, session, SESS_CACHE.
ZSE_INC_LIB=1
# shellcheck source-path=SCRIPTDIR source=zse-inc.sh disable=SC2034 # ZSE_INC_LIB is read by zse-inc.sh
source "${ZSE_INC_SH:?zse-radar: ZSE_INC_SH is not set}"
unset ZSE_INC_LIB

O=${ZSE_ONCALL_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/oncall}
work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1
    for v in ZSE_ONCALL_TEAMS; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" 2>/dev/null)"
fi
TEAMS=${ZSE_ONCALL_TEAMS:-}
ON_TTL=60 OFF_TTL=300 PAGES_H=12

T_ESC=mcp__claude_ai_incident_io__escalation_list
T_ALERTS=mcp__claude_ai_incident_io__alert_list

blink="${e}[5m" amber="${e}[38;5;214m" yellow="${e}[33m"

# ----- Roles -----

# oncall_state — `true`, `false` or empty (unknown) from roles.json.
oncall_state() {
  "$JQ" -r '.oncall | if . == null then "" else tostring end' "$C/roles.json" 2>/dev/null
}

# ttl — the refresh interval: 60 s on call (or unknown), 5 min otherwise.
ttl() { if [[ $(oncall_state) == false ]]; then echo "$OFF_TTL"; else echo "$ON_TTL"; fi; }

# roles_refresh — the roles lookup in the background (zse.zsh; at most
# once an hour, it keeps its own lock).
roles_refresh() {
  [[ -n ${ZSE_SOURCE:-} ]] || return 0
  (zsh -fc 'source "$ZSE_SOURCE"; _z_shift_roles' >/dev/null 2>&1 &)
}

# ----- incident.io -----

# radar_prompt SINCE_ISO — the one read-only call for all three blocks.
radar_prompt() {
  local team=""
  [[ -n $TEAMS ]] && team=", team $("$JQ" -cn --arg t "$TEAMS" '$t | [splits(" +") | select(. != "")]')"
  printf '%s\n' "Read only; change nothing. Make exactly these incident.io calls and no others: identity_show; escalation_list with user [\"me\"] and created_after \"$1\"; incident_list with status_category [\"triage\",\"active\",\"paused\"], include [\"roles\"] and page_size 50$team; alert_list with status [\"firing\"] and page_size 50. Reply with one line of compact JSON and nothing else: {\"me\":\"<user.id from identity_show>\",\"pages\":[<every escalation as {\"id\":…,\"title\":…,\"status\":…,\"priority\":<priority name or null>,\"created_at\":…,\"url\":<link or null>,\"incident\":<reference of the related incident or null>}>],\"incidents\":[<every incident as {\"id\":…,\"reference\":…,\"name\":…,\"severity\":<severity name or null>,\"status\":<status name>,\"created_at\":…,\"url\":<permalink>,\"roles\":[{\"role\":<role name>,\"user_id\":…,\"user_name\":…}]}>],\"alerts\":[<every alert as {\"id\":…,\"title\":…,\"source\":<alert source name>,\"priority\":<priority name or null>,\"created_at\":…,\"url\":<link or null>,\"incident\":<reference of the related incident or null>}>]}. Copy the values exactly; do not filter. If a tool fails, reply ERROR."
}

# radar_parse NOW — the answer on stdin → radar.json, or nothing.
radar_parse() {
  "$JQ" -Rc --argjson now "$1" 'fromjson? | select(type == "object" and .me
      and (.pages | type) == "array" and (.incidents | type) == "array" and (.alerts | type) == "array")
    | {at: $now, me, pages, incidents, alerts}' | head -n 1
}

# fetch — one call; a bad answer keeps radar.json and stamps radar.err.
fetch() {
  local json since t
  t=$(now)
  since=$(TZ=UTC printf '%(%Y-%m-%dT%H:%M:%SZ)T' $((t - PAGES_H * 3600)))
  mkdir -p "$O"
  json=$(claude_call "$T_ID,$T_ESC,$T_LIST,$T_ALERTS" "$(radar_prompt "$since")" | radar_parse "$t")
  if [[ -z $json ]]; then
    printf '%s\n' "$t" >"$O/radar.err"
    return 1
  fi
  printf '%s\n' "$json" >"$O/radar.json.tmp" && mv "$O/radar.json.tmp" "$O/radar.json"
  rm -f "$O/radar.err"
}

# refresh — fetch when radar.json is older than the interval.
refresh() {
  (($(age "$O/radar.json") >= $(ttl))) || return 0
  I=$O with_lock radar fetch
}

# ----- Rows -----

# jq: urgency of a severity or priority name (0 most urgent): critical /
# urgent 0, major / high 1, medium 2, minor / low 3, P<n> n, sev<n> n-1,
# anything else 4.
JQ_URG='def urg: (. // "" | tostring | ascii_downcase) as $s
  | if $s | test("crit|urgent") then 0
    elif $s | test("major|high") then 1
    elif $s | test("medium|moderate") then 2
    elif $s | test("minor|low") then 3
    elif $s | test("^(p|sev) ?[0-9]") then ($s | capture("^(?<k>p|sev) ?(?<n>[0-9])")
      | [(.n | tonumber) - (if .k == "sev" then 1 else 0 end), 0] | max)
    else 4 end;'

# rows — radar.json on stdin → one TSV row per line, in display order:
# block, class (colour), text, time (epoch, for the age), url, incident
# reference (for L), notify key (empty: no alert).
# Classes: page, acked, mine, u0 … u4, cooking, linked.
rows() {
  "$JQ" -r "$JQ_TS$JQ_URG"'
    .me as $me
    | ([.pages[]? | (.status // "" | ascii_downcase) as $st
        | select($st | test("resolv|expir|cancel") | not)
        | {open: ($st | test("ack") | not), t: (.created_at | ts) // 0, p: .}]
       | sort_by([(if .open then 0 else 1 end), (.p.priority | urg), .t])[]
       | ["pages", (if .open then "page" else "acked" end),
          "\(if .open then "⚑" else "✓" end) \(.p.title // "page")"
          + (if .p.priority then " · \(.p.priority)" else "" end)
          + (if .p.incident then " · \(.p.incident)" else "" end)
          + (if .open then " · waiting" else " · acknowledged" end),
          .t, (.p.url // ""), (.p.incident // ""), (if .open then "page:\(.p.id)" else "" end)]),
      ([.incidents[]? | (.roles // []) as $r
        | {mine: ([$r[] | select(.user_id == $me) | .role] | unique), u: (.severity | urg),
           t: (.created_at | ts) // 0, lead: ([$r[] | select(.role | test("lead"; "i")) | .user_name] | first), p: .}]
       | sort_by([(if (.mine | length) > 0 then 0 else 1 end), .u, .t])[]
       | ["incidents", (if (.mine | length) > 0 then "mine" else "u\([.u, 3] | min)" end),
          "\(.p.reference // .p.id) \(.p.severity // "no severity") · \(.p.name // "") · \(.p.status // "?") · lead \(.lead // "—")"
          + (if (.mine | length) > 0 then " · you: \(.mine | join(", "))" else "" end),
          .t, (.p.url // ""), (.p.reference // .p.id // ""), (if .u <= 1 then "inc:\(.p.id // .p.reference)" else "" end)]),
      ([.alerts[]? | . + {t: ((.created_at | ts) // 0)}]
       | group_by([.source, .title])
       | map({source: .[0].source, title: .[0].title, n: length, t: (map(.t) | min),
              u: (map(.priority | urg) | min), priority: (sort_by(.priority | urg) | .[0].priority),
              incident: (map(.incident // empty) | first), url: (sort_by(.t) | last | .url)})
       | sort_by([(if .incident then 1 else 0 end), .u, .t])[]
       | ["firing", (if .incident then "linked" else "cooking" end),
          "\(if .incident then "·" else "◆" end) \(.source // "?") · \(.title // "alert")"
          + (if .n > 1 then " ×\(.n)" else "" end)
          + (if .priority then " · \(.priority)" else "" end)
          + (if .incident then " → \(.incident)" else " · cooking" end),
          .t, (.url // ""), (.incident // ""), ""])
    | map(tostring | gsub("[\t\n]"; " ")) | @tsv' 2>/dev/null
}

# class_color CLASS — SGR for a row class.
class_color() {
  case $1 in
    page) printf '%s' "$bold$blink$red" ;;
    acked) printf '%s' "$dim$grey" ;;
    mine) printf '%s' "$bold$red" ;;
    u0) printf '%s' "$red" ;;
    u1) printf '%s' "$orange" ;;
    u2) printf '%s' "$yellow" ;;
    cooking) printf '%s' "$amber" ;;
    linked) printf '%s' "$grey" ;;
    *) ;;
  esac
}

# ----- Alerts -----

# alert_page TEXT — a macOS alert that stays until clicked, with a sound:
# `alerter` when it is installed (roadmap #79), else a banner with a sound
# and an osascript alert dialog.
alert_page() {
  if command -v alerter >/dev/null 2>&1; then
    (alerter -title "zse on-call" -message "$1" -sound default -timeout 0 >/dev/null 2>&1 &)
    return 0
  fi
  osascript -e "display notification \"$1\" with title \"zse on-call\" sound name \"Sosumi\"" >/dev/null 2>&1
  (osascript -e "display alert \"zse on-call\" message \"$1\" as critical" >/dev/null 2>&1 &)
  return 0
}

# notify_rows — the rows on stdin: one alert per new notify key.
notify_rows() {
  local f="$O/notified" blk cls text _t _u _r key
  mkdir -p "$O"
  touch "$f"
  while IFS=$'\t' read -r blk cls text _t _u _r key; do
    [[ -n $key ]] || continue
    grep -qxF -- "$key" "$f" && continue
    printf '%s\n' "$key" >>"$f"
    text=${text//\"/\'}
    if [[ $blk == pages ]]; then
      alert_page "${text:0:120}"
    else
      osascript -e "display notification \"${text:0:120}\" with title \"zse on-call: incident\"" >/dev/null 2>&1
    fi
  done
  return 0
}

# ----- Tab name -----

tab_id=""
# tab_name ROWS_FILE NOW — the most urgent thing: an open page and its wait,
# an incident you are in (else one of the two highest severities), the
# number of cooking alerts; `radar (not on call)` when roles.json says so.
tab_name() {
  local blk cls text t _u ref _k page="" inc="" cook=0 hot=""
  while IFS=$'\t' read -r blk cls text t _u ref _k; do
    case $cls in
      page) [[ -z $page ]] && page="⚑ page $(dur $(($2 - t)))" ;;
      mine) [[ -z $inc ]] && inc="🔥 $ref" ;;
      u0 | u1) [[ -z $hot ]] && hot="🔥 $ref" ;;
      cooking) cook=$((cook + 1)) ;;
    esac
  done <"$1"
  if [[ -n $page ]]; then echo "radar $page"
  elif [[ $(oncall_state) == false ]]; then echo "radar (not on call)"
  elif [[ -n $inc ]]; then echo "radar $inc"
  elif [[ -n $hot ]]; then echo "radar $hot"
  elif ((cook)); then echo "radar ◆ $cook cooking"
  else echo radar; fi
}

# set_radar_tab NAME — rename the tab when the name changes.
set_radar_tab() {
  [[ $1 == "${last_tab:-}" ]] && return 0
  last_tab=$1
  if [[ -n $tab_id ]]; then
    zellij action rename-tab-by-id "$tab_id" "$1" >/dev/null 2>&1
  elif [[ -n ${ZELLIJ:-} ]]; then
    zellij action rename-tab "$1" >/dev/null 2>&1
  fi
}

# ----- Display -----

lines=()
sel=0
msg=""

# render — the three blocks, the status line; alerts and the tab name.
render() {
  local t cols blk cls text ts url ref key i=0 cur="" n line oc rf="$O/rows.tsv" fage col age_s
  t=$(now)
  cols=$(tput cols 2>/dev/null || echo 100)
  mkdir -p "$O"
  if [[ -s $O/radar.json ]]; then rows <"$O/radar.json" >"$rf"; else : >"$rf"; fi
  mapfile -t lines <"$rf"
  ((sel >= ${#lines[@]})) && sel=$((${#lines[@]} > 0 ? ${#lines[@]} - 1 : 0))
  notify_rows <"$rf"
  set_radar_tab "$(tab_name "$rf" "$t")"

  clear
  oc=$(oncall_state)
  if [[ $oc == false ]]; then
    printf '%s%snot on call — the radar refreshes every 5 min%s\n\n' "$dim" "$grey" "$reset"
  fi
  if [[ ! -s $O/radar.json ]]; then
    printf '%sloading … (one Claude call, about a minute)%s\n' "$dim" "$reset"
  fi
  for blk in pages incidents firing; do
    [[ -s $O/radar.json ]] || break
    n=0
    for line in "${lines[@]}"; do [[ ${line%%$'\t'*} == "$blk" ]] && n=$((n + 1)); done
    printf '%s%s (%d)%s\n' "$bold" "${blk^^}" "$n" "$reset"
    ((n)) || printf '  %snone%s\n' "$green" "$reset"
    for i in "${!lines[@]}"; do
      IFS=$'\t' read -r cur cls text ts url ref key <<<"${lines[$i]}"
      [[ $cur == "$blk" ]] || continue
      # The age stays; a long text is cut before it.
      age_s=""
      if [[ $cls == page ]]; then age_s=" $(dur $((t - ts)))"
      elif ((ts > 0)); then age_s="  $(dur $((t - ts)))"; fi
      line=$text
      ((${#line} + ${#age_s} > cols - 3)) && line="${line:0:$((cols - 4 - ${#age_s}))}…"
      if ((i == sel)); then printf '> '; else printf '  '; fi
      printf '%s%s%s%s\n' "$(class_color "$cls")" "$line" "$age_s" "$reset"
    done
    echo
  done
  [[ -n $msg ]] && printf '%s\n\n' "$msg"
  fage=""
  if [[ -s $O/radar.json ]]; then
    col=""
    [[ -e $O/radar.err ]] && col=$red
    fage=" · ${col}data $(dur "$(age "$O/radar.json")") old${col:+ (refresh failed)}${col:+$reset$dim}"
  fi
  printf '%s%s%s · j k o L a r q%s\n' "$dim" "$(TZ=UTC printf '%(%H:%M:%S)T' "$t") UTC" "$fage" "$reset"
}

# ----- Keys -----

# selected N — field N of the row on the cursor (1 block … 7 key).
selected() {
  ((${#lines[@]})) || return 1
  cut -f "$1" <<<"${lines[$sel]}"
}

# ask_claude — a prompt about the row on the cursor in the session's
# Claude pane (radar tab); without one, the prompt goes to the clipboard.
ask_claude() {
  local text url pane prompt
  text=$(selected 3) || { msg="no row on the cursor"; return; }
  url=$(selected 5)
  prompt="Read only; change nothing and post nothing. From the on-call radar ($(selected 1)): $text${url:+ ($url)}. What is it, how urgent is it, and what should I check first?"
  pane=$(cat "$SESS_CACHE/$session.claude-pane" 2>/dev/null)
  if [[ -n $pane ]] && zellij action write-chars --pane-id "$pane" "$prompt" >/dev/null 2>&1; then
    zellij action send-keys --pane-id "$pane" Enter >/dev/null 2>&1
    msg="asked Claude in the left pane"
  else
    printf '%s' "$prompt" | pbcopy 2>/dev/null
    msg="no Claude pane found: the prompt is on the clipboard"
  fi
}

# handle_key KEY — one key press.
handle_key() {
  local url ref
  case $1 in
    j) ((sel < ${#lines[@]} - 1)) && sel=$((sel + 1)) ;;
    k) ((sel > 0)) && sel=$((sel - 1)) ;;
    o)
      url=$(selected 5)
      if [[ -n $url ]]; then open "$url" >/dev/null 2>&1; else msg="no link for this row"; fi
      ;;
    L)
      ref=$(selected 6)
      if [[ -z $ref ]]; then
        msg="no incident on this row"
      else
        msg=$(cmd_choose "$ref")
        zellij action go-to-tab 2 >/dev/null 2>&1
      fi
      ;;
    a) ask_claude ;;
    r) rm -f "$O/radar.json" "$O/radar.err" ;;
  esac
}

[[ ${ZSE_RADAR_LIB:-} == 1 ]] && return 0 2>/dev/null

# ----- Main loop -----

mkdir -p "$O"
tab_id=$(zellij action list-panes --tab --json 2>/dev/null \
  | "$JQ" -r --arg id "${ZELLIJ_PANE_ID:-}" \
    '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' | head -n 1)
next=0 pid=""
while :; do
  t=$(now)
  if [[ -z $pid ]] && ((t >= next)); then
    roles_refresh
    (refresh >/dev/null 2>&1) &
    pid=$!
    next=$((t + 5))
  fi
  if [[ -n $pid ]] && ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid" 2>/dev/null
    pid=""
  fi
  render
  key=""
  read -rsn1 -t 5 key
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
  [[ -z $key || $key == $'\e' ]] && continue
  [[ $key == q ]] && { set_radar_tab radar; exit 0; }
  msg=""
  handle_key "$key"
  [[ $key == r ]] && next=0
done
