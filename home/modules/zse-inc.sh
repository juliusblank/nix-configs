# zse-inc — the incident tab of the `shift` layout (roadmap #55, step 2).
#
# Plain bash, run by the `zse-inc` wrapper in zellij.nix, which sets JQ,
# TIMEOUT and ZSE_CLAUDE (the zse-claude command, through zse-env).
#
#   zse-inc                    the status pane: severity, status, roles,
#                              alerts, open actions, update timer, keys
#   zse-inc choose [ID|none|auto]
#                              the tab's incident (no argument: show it);
#                              `zse shift incident` calls this
#   zse-inc claude             the Claude pane: its own conversation per
#                              incident (ZSE_CONV_KEY=inc-<id>), first prompt
#                              /shift:incident-lead <id>
#   zse-inc timeline           the timeline file of the incident
#   zse-inc shell              the AWS read profile hint, then a shell
#
# Which incident: the choice in <cache>/incident.choice (an ID, or `none`);
# without one, the open incident where incident.io lists you as lead. The
# status pane writes the result to <cache>/inc/current; the other panes
# only read that file.
#
# Every incident.io read goes through `claude -p --model haiku` with only
# read tools: the incident (incident_show, incident_update_list,
# action_list) every 60 s while it is open, and the open incidents
# (identity_show, incident_list) every 5 min while no incident is chosen,
# and on `i`. Nothing here posts to incident.io or Slack: Claude drafts
# only.
#
# Work file (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh; zsh syntax):
# ZSE_INC_UPDATE_MIN, the status update interval in minutes per severity
# (`sev1=30 sev2=60 sev3=120`; the key is the severity name in lower case
# without spaces; `default=` for the others; default `default=60`).
#
# ZSE_INC_LIB=1: define the functions only (for zse_inc_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
session=${ZELLIJ_SESSION_NAME:-shift}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
S=${ZSE_SHIFT_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/shift}
I=$C/inc
SESS_CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions

work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1
    for v in ZSE_INC_UPDATE_MIN ZSE_AWS_READ_SUFFIX; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" 2>/dev/null)"
fi
UPDATE_MIN=${ZSE_INC_UPDATE_MIN:-default=60}
READ_SUFFIX=${ZSE_AWS_READ_SUFFIX:-core-admin-read}
DETAIL_TTL=60 LIST_TTL=300

T_SHOW=mcp__claude_ai_incident_io__incident_show
T_UPDATES=mcp__claude_ai_incident_io__incident_update_list
T_ACTIONS=mcp__claude_ai_incident_io__action_list
T_LIST=mcp__claude_ai_incident_io__incident_list
T_ID=mcp__claude_ai_incident_io__identity_show

e=$'\e'
bold="${e}[1m" dim="${e}[2m" red="${e}[31m" green="${e}[32m" grey="${e}[90m"
orange="${e}[38;5;208m" reset="${e}[0m"

# now — epoch seconds; ZSE_NOW overrides (tests).
now() { echo "${ZSE_NOW:-$(date +%s)}"; }

# dur SECONDS — "3d" (from 2 days), "5h12m", "12m".
dur() {
  local s=$1
  ((s < 0)) && s=0
  if ((s >= 172800)); then printf '%dd' $((s / 86400))
  elif ((s >= 3600)); then printf '%dh%02dm' $((s / 3600)) $((s % 3600 / 60))
  else printf '%dm' $((s / 60)); fi
}

# ----- Incident choice -----

# inc_key ID — the file and conversation key: `INC-123` → `123`.
inc_key() {
  local k=${1#[Ii][Nn][Cc]-}
  printf '%s' "${k,,}"
}

# valid_id ID — an incident reference, number or ULID.
valid_id() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,40}$ ]]; }

# choice — the chosen ID, `none`, or empty (auto).
choice() { cat "$C/incident.choice" 2>/dev/null; }

# current — the incident the tab follows now (written by the status pane).
current() { cat "$I/current" 2>/dev/null; }

timeline_file() { printf '%s/inc-%s.md' "$S" "$(inc_key "$1")"; }

cmd_choose() {
  local id=${1:-}
  mkdir -p "$C"
  case $id in
    "")
      case $(choice) in
        "") echo "incident: auto (the open incident you lead): $(current)" ;;
        none) echo "incident: none" ;;
        *) echo "incident: $(choice)" ;;
      esac
      return 0
      ;;
    auto) rm -f "$C/incident.choice" ;;
    none) echo none >"$C/incident.choice" ;;
    *)
      valid_id "$id" || { echo "zse-inc: '$id' is not an incident ID (INC-123, 123 or an ID)" >&2; return 2; }
      printf '%s\n' "$id" >"$C/incident.choice"
      ;;
  esac
  rm -f "$I/dismissed"
  echo "incident: $id (the incident tab follows it within a few seconds)"
}

# lead_of — the list on stdin → the open incident you lead (newest first),
# or nothing.
lead_of() {
  "$JQ" -r '.me as $me | [.incidents[]? | select(any(.roles[]?; (.role | test("lead"; "i")) and .user_id == $me))]
    | first | .reference // .id // empty' 2>/dev/null
}

# resolve — the incident the tab shows: the choice, else the one you lead.
# Prints nothing for none. A resolved incident that you dismissed (r) is
# dropped.
resolve() {
  local c id=""
  c=$(choice)
  case $c in
    none) return 0 ;;
    "") id=$(lead_of 2>/dev/null <"$I/list.json") ;;
    *) id=$c ;;
  esac
  [[ -n $id && $id == "$(cat "$I/dismissed" 2>/dev/null)" ]] && return 0
  printf '%s' "$id"
}

# set_current ID — record the tab's incident; on a change, stop the Claude
# of the old one (the Claude pane starts the new one's conversation).
set_current() {
  local old pid
  old=$(current)
  [[ $1 == "$old" ]] && return 0
  mkdir -p "$I"
  printf '%s\n' "$1" >"$I/current.tmp" && mv "$I/current.tmp" "$I/current"
  pid=$(cat "$SESS_CACHE/$session.inc-claude.pid" 2>/dev/null)
  [[ -n $pid ]] && kill -TERM "$pid" 2>/dev/null
  if [[ -n $1 ]]; then
    mkdir -p "$S"
    [[ -e $(timeline_file "$1") ]] || printf '# Timeline %s\n\n' "$1" >"$(timeline_file "$1")"
  fi
  return 0
}

# ----- Claude calls -----

# claude_call TOOLS PROMPT — one `claude -p` call with Haiku and only TOOLS,
# 120 s timeout, run in $HOME without the session's markers.
claude_call() {
  (
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE ZSE_CONV_KEY CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    "$TIMEOUT" 120 claude -p --model haiku --allowedTools "$1" --output-format text "$2" </dev/null 2>/dev/null
  )
}

list_prompt() {
  printf '%s\n' 'Read only; change nothing. Call the incident.io identity_show tool. Then call incident_list once with status_category ["triage","active","paused"], include ["roles"] and page_size 50. Reply with one line of compact JSON and nothing else: {"me":"<user.id from identity_show>","incidents":[<every incident as {"id":…,"reference":…,"name":…,"severity":<severity name or null>,"status":<status name>,"url":<permalink>,"roles":[{"role":<role name>,"user_id":…,"user_name":…}]}>]}. Copy the values exactly; do not filter. If a tool fails, reply ERROR.'
}

detail_prompt() {
  printf '%s\n' "Read only; change nothing. For the incident.io incident \"$1\": call incident_show with id \"$1\", incident_update_list with incident_id \"$1\" and page_size 1, and action_list with incident_id \"$1\" and status [\"outstanding\"]. Make no other call. Reply with one line of compact JSON and nothing else: {\"id\":…,\"reference\":…,\"name\":…,\"url\":<permalink>,\"severity\":<severity name or null>,\"status\":<status name>,\"status_category\":<status category>,\"reported_at\":…,\"roles\":[{\"role\":<role name>,\"user\":<user name>}],\"alerts\":[<the alerts that incident_show names, as {\"title\":…,\"status\":…}>],\"actions\":[{\"description\":…,\"assignee\":<user name or null>}],\"last_update_at\":<created_at of the newest status update, or null>,\"accounts\":[<AWS account names that the incident names, as written; none: []>]}. Copy the values exactly. If a tool fails, reply ERROR."
}

# jq: an RFC 3339 time → epoch (fractions and offsets allowed).
JQ_TS='def ts: if type != "string" then null else sub("\\.[0-9]+"; "")
  | if test("Z$") then fromdate
    else (capture("^(?<b>.*T[0-9:]+)(?<s>[+-])(?<h>[0-9]{2}):?(?<m>[0-9]{2})$") as $c
      | ($c.b + "Z" | fromdate) - (($c.s + "1" | tonumber) * (($c.h | tonumber) * 3600 + ($c.m | tonumber) * 60)))
    end end;'

# list_parse NOW — the list answer on stdin → list.json.
list_parse() {
  "$JQ" -Rc --argjson now "$1" 'fromjson? | select(type == "object" and .me and (.incidents | type) == "array")
    | {at: $now, me, incidents}' | head -n 1
}

# detail_parse NOW — the incident answer on stdin → <key>.json, with
# `at`, `last_ts` (the newest status update, else the report time),
# `resolved` and the lead / comms / ops names.
detail_parse() {
  "$JQ" -Rc --argjson now "$1" "$JQ_TS"'
    def role($re): [.roles[]? | select(.role | test($re; "i")) | .user] | first // null;
    fromjson? | select(type == "object" and (.reference or .id))
    | . + {at: $now,
           last_ts: ((.last_update_at | ts) // (.reported_at | ts)),
           resolved: ((.status_category // "") | test("post-incident|closed|declined|canceled|cancelled|merged"; "i")),
           lead: role("lead"), comms: role("comm"), ops: role("ops|operations")}' | head -n 1
}

# age FILE — seconds since the file's `at`; a missing file is very old.
age() {
  local at
  at=$("$JQ" -r '.at // 0' "$1" 2>/dev/null) || at=0
  echo $(($(now) - ${at:-0}))
}

# with_lock NAME CMD… — run CMD unless another run holds NAME (a lock
# older than 5 min is left over from a run that died).
with_lock() {
  local lock="$I/$1.lock"
  shift
  mkdir -p "$I"
  [[ -d $lock && -n $(find "$lock" -maxdepth 0 -mmin +5 2>/dev/null) ]] && rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || return 0
  "$@"
  local rc=$?
  rm -rf "$lock"
  return $rc
}

fetch_list() {
  local json
  json=$(claude_call "$T_ID,$T_LIST" "$(list_prompt)" | list_parse "$(now)")
  [[ -n $json ]] || return 1
  printf '%s\n' "$json" >"$I/list.json.tmp" && mv "$I/list.json.tmp" "$I/list.json"
}

fetch_detail() {
  local json f
  f="$I/$(inc_key "$1").json"
  json=$(claude_call "$T_SHOW,$T_UPDATES,$T_ACTIONS" "$(detail_prompt "$1")" | detail_parse "$(now)")
  [[ -n $json ]] || return 1
  printf '%s\n' "$json" >"$f.tmp" && mv "$f.tmp" "$f"
}

# refresh — the calls that are due (cached: the incident 60 s while it is
# open, the list 5 min while no incident is chosen). Runs in the
# foreground; the pane runs it in the background.
refresh() {
  local c id f
  mkdir -p "$I"
  c=$(choice)
  if [[ -z $c ]] && (($(age "$I/list.json") >= LIST_TTL)); then
    with_lock list fetch_list
  fi
  id=$(resolve)
  [[ -n $id ]] || return 0
  f="$I/$(inc_key "$id").json"
  [[ $("$JQ" -r '.resolved' "$f" 2>/dev/null) == true ]] && return 0
  if (($(age "$f") >= DETAIL_TTL)); then
    with_lock "$(inc_key "$id")" fetch_detail "$id"
  fi
  return 0
}

# ----- Update timer -----

# interval_min SEVERITY — the update interval for a severity (minutes).
interval_min() {
  local sev=${1,,} kv d=60
  sev=${sev// /}
  for kv in $UPDATE_MIN; do
    [[ ${kv%%=*} == default ]] && d=${kv#*=}
  done
  for kv in $UPDATE_MIN; do
    [[ ${kv%%=*} == "$sev" ]] && { echo "${kv#*=}"; return; }
  done
  echo "$d"
}

# timer_pct LAST_TS INTERVAL_MIN NOW — elapsed share of the interval, in %.
timer_pct() { echo $((($3 - $1) * 100 / ($2 * 60))); }

# timer_color PCT — none below 80 %, orange from 80 %, red from 100 %.
timer_color() {
  if (($1 >= 100)); then printf '%s' "$red"
  elif (($1 >= 80)); then printf '%s' "$orange"
  else printf '%s' "$green"; fi
}

# notify_red KEY LAST_TS — a macOS notification once per overdue update
# (the newest update's time marks it; a new update resets it).
notify_red() {
  local f="$I/$1.notified"
  [[ $(cat "$f" 2>/dev/null) == "$2" ]] && return 0
  printf '%s\n' "$2" >"$f"
  osascript -e "display notification \"Status update for INC $1 is due\" with title \"zse incident\"" >/dev/null 2>&1
  return 0
}

# ----- Display -----

tab_id=""
# set_tab TEXT — `incident` or `incident TEXT`.
set_tab() {
  local want=incident
  [[ -n $1 ]] && want="incident ${1:0:32}"
  [[ $want == "${last_tab:-}" ]] && return 0
  last_tab=$want
  if [[ -n $tab_id ]]; then
    zellij action rename-tab-by-id "$tab_id" "$want" >/dev/null 2>&1
  elif [[ -n ${ZELLIJ:-} ]]; then
    zellij action rename-tab "$want" >/dev/null 2>&1
  fi
}

msg=""

# render — the pane for the tab's incident.
render() {
  local id f t pct col iv d timer_line
  t=$(now)
  id=$(current)
  clear
  if [[ -z $id ]]; then
    if [[ $(choice) == none ]]; then
      printf '%s%sno incident chosen%s\n' "$dim" "$grey" "$reset"
    else
      printf '%s%sno incident you lead%s\n' "$dim" "$grey" "$reset"
    fi
    printf '%s%si chooses one · zse shift incident ID%s\n' "$dim" "$grey" "$reset"
    set_tab ""
  else
    f="$I/$(inc_key "$id").json"
    if [[ ! -s $f ]]; then
      printf '%s%s: loading …%s\n' "$bold" "$id" "$reset"
      set_tab "$id"
    else
      d=$(cat "$f")
      "$JQ" -r '"\u001b[1m\(.reference // .id) · \(.name // "")\u001b[22m",
        "\(.severity // "no severity") · \(.status // "?") · lead \(.lead // "—") · comms \(.comms // "—") · ops \(.ops // "—")"' <<<"$d"
      if [[ $("$JQ" -r .resolved <<<"$d") == true ]]; then
        printf '\n%sresolved.%s Ask Claude (left) for the post-mortem input: it writes %s\n' "$green" "$reset" "$(timeline_file "$id" | sed 's/\.md$/-postmortem.md/')"
        printf '%sr drops it from the tab%s\n' "$dim" "$reset"
        set_tab "$id ✓"
      else
        iv=$(interval_min "$("$JQ" -r '.severity // ""' <<<"$d")")
        local last
        last=$("$JQ" -r '.last_ts // empty' <<<"$d")
        if [[ -n $last ]]; then
          pct=$(timer_pct "$last" "$iv" "$t")
          col=$(timer_color "$pct")
          timer_line="update timer $(dur $((t - last))) of ${iv}m ($pct %)"
          printf '\n%s%s%s\n' "$col" "$timer_line" "$reset"
          if ((pct >= 100)); then
            notify_red "$(inc_key "$id")" "$last"
            set_tab "$id ⚠ update"
          else
            set_tab "$id"
          fi
        else
          printf '\n%supdate timer: no status update yet%s\n' "$grey" "$reset"
          set_tab "$id"
        fi
        "$JQ" -r '"", "alerts (\(.alerts | length))", (.alerts[0:5][] | "  · \(.title) [\(.status // "?")]"),
          "", "open actions (\(.actions | length))", (.actions[0:8][] | "  · \(.description)\(if .assignee then " — \(.assignee)" else "" end)")' <<<"$d" 2>/dev/null
        "$JQ" -r --arg sfx "$READ_SUFFIX" 'select((.accounts // []) | length > 0)
          | "", "aws (read, hint): " + ([.accounts[] | "\(.).\($sfx)"] | join(", ")) + " — assume by hand in the shell"' <<<"$d" 2>/dev/null
      fi
    fi
    printf '\n%stimeline: %s%s\n' "$dim" "$(timeline_file "$id")" "$reset"
  fi
  [[ -n $msg ]] && printf '\n%s\n' "$msg"
  local fage=""
  [[ -n $id && -s ${f:-} ]] && fage=" · data $(dur "$(age "$f")") old"
  printf '\n%s%s%s · u t o a i r q%s\n' "$dim" "$(TZ=UTC printf '%(%H:%M:%S)T' "$t") UTC" "$fage" "$reset"
}

# ----- Keys -----

# claude_pane — the pane ID of the incident's Claude (from zse-claude).
claude_pane() { cat "$SESS_CACHE/$session.claude-pane-inc-$(inc_key "$1")" 2>/dev/null; }

# send_claude ID PROMPT — type PROMPT into the incident's Claude pane; no
# pane: the prompt goes to the clipboard.
send_claude() {
  local pane
  pane=$(claude_pane "$1")
  if [[ -n $pane ]] && zellij action write-chars --pane-id "$pane" "$2" >/dev/null 2>&1; then
    zellij action send-keys --pane-id "$pane" Enter >/dev/null 2>&1
    msg="asked Claude in the left pane"
  else
    printf '%s' "$2" | pbcopy 2>/dev/null
    msg="no Claude pane found: the prompt is on the clipboard"
  fi
}

# timeline_add ID TEXT — append one line with the UTC time.
timeline_add() {
  local f
  f=$(timeline_file "$1")
  mkdir -p "$S"
  [[ -e $f ]] || printf '# Timeline %s\n\n' "$1" >"$f"
  printf -- '- %s — %s\n' "$(TZ=UTC printf '%(%Y-%m-%d %H:%M)T' "$(now)") UTC" "$2" >>"$f"
}

# choose_menu — the open incidents (refreshed when older than 5 min); a
# number chooses one, `a` auto, `n` none.
choose_menu() {
  local n=0 line ans ids=()
  echo
  if (($(age "$I/list.json") >= LIST_TTL)); then
    printf '%sreading the open incidents …%s\n' "$dim" "$reset"
    with_lock list fetch_list
  fi
  while IFS=$'\t' read -r id line; do
    n=$((n + 1))
    ids+=("$id")
    printf '%2d  %s\n' "$n" "$line"
  done < <("$JQ" -r '.me as $me | .incidents[]? | [(.reference // .id),
    "\(.reference // .id)  \(.severity // "-")  \(.status)  \(.name)"
    + (if any(.roles[]?; (.role | test("lead"; "i")) and .user_id == $me) then "  (you lead)" else "" end)] | @tsv' "$I/list.json" 2>/dev/null)
  ((n)) || echo "no open incidents (or the list failed)"
  read -r -p "number, a (auto: the one you lead), n (none), Enter (keep): " ans
  case $ans in
    "") msg="kept" ;;
    a) msg=$(cmd_choose auto) ;;
    n) msg=$(cmd_choose none) ;;
    *)
      if [[ $ans =~ ^[0-9]+$ ]] && ((ans >= 1 && ans <= n)); then
        msg=$(cmd_choose "${ids[$((ans - 1))]}")
      else
        msg="no incident $ans"
      fi
      ;;
  esac
}

# handle_key KEY — one key press.
handle_key() {
  local id text url
  id=$(current)
  case $1 in
    i) choose_menu ;;
    r)
      if [[ -n $id && $("$JQ" -r .resolved "$I/$(inc_key "$id").json" 2>/dev/null) == true ]]; then
        printf '%s\n' "$id" >"$I/dismissed"
        [[ $(choice) == "$id" ]] && rm -f "$C/incident.choice"
        msg="dropped $id"
      fi
      rm -f "$I/list.json"
      [[ -n $id ]] && rm -f "$I/$(inc_key "$id").json"
      ;;
    u | t | o | a)
      [[ -n $id ]] || { msg="no incident: i chooses one"; return; }
      case $1 in
        u) send_claude "$id" "Draft a status update for incident $id from its current state and the timeline $(timeline_file "$id"). Draft only: copy it to the clipboard with pbcopy and show it; never post it to incident.io or Slack." ;;
        t)
          echo
          read -r -p "timeline line (Enter: nothing): " text
          if [[ -n $text ]]; then timeline_add "$id" "$text"; msg="added to the timeline"; else msg="nothing added"; fi
          ;;
        o)
          url=$("$JQ" -r '.url // empty' "$I/$(inc_key "$id").json" 2>/dev/null)
          if [[ -n $url ]]; then open "$url" >/dev/null 2>&1; else msg="no link yet"; fi
          ;;
        a)
          echo
          read -r -p "ask Claude (Enter: state and next steps): " text
          send_claude "$id" "${text:-Summarise the state of incident $id and propose the next steps.}"
          ;;
      esac
      ;;
  esac
}

# ----- Other panes -----

# cmd_claude — the Claude pane: zse-claude with the incident's own
# conversation; waits while there is no incident, and starts the new
# incident's conversation when the tab's incident changes (the status pane
# stops the old Claude).
cmd_claude() {
  local id key k pidf="$SESS_CACHE/$session.inc-claude.pid"
  mkdir -p "$SESS_CACHE"
  while :; do
    id=$(current)
    if [[ -z $id ]]; then
      clear
      printf '%s%sClaude for the incident starts here when the tab has one (i in zse-inc, or zse shift incident ID).%s\n' "$dim" "$grey" "$reset"
      while [[ -z $(current) ]]; do sleep 2; done
      continue
    fi
    key=$(inc_key "$id")
    (
      printf '%s\n' "$BASHPID" >"$pidf"
      export ZSE_CONV_KEY="inc-$key"
      # shellcheck disable=SC2086 # ZSE_CLAUDE is a command with its wrapper
      exec ${ZSE_CLAUDE:-zse-claude} --own --first-prompt "/shift:incident-lead $id"
    )
    rm -f "$pidf"
    [[ $(current) != "$id" ]] && continue
    printf '\n%sClaude ended. Enter starts it again.%s\n' "$dim" "$reset"
    while [[ $(current) == "$id" ]]; do
      read -rsn1 -t 2 k && break
    done
  done
}

# cmd_timeline — the timeline file of the tab's incident, every 2 s.
cmd_timeline() {
  local id f last="" cur rows
  while :; do
    id=$(current)
    f=""
    [[ -n $id ]] && f=$(timeline_file "$id")
    cur="$id:$(cksum <"${f:-/dev/null}" 2>/dev/null)"
    if [[ $cur != "$last" ]]; then
      last=$cur
      clear
      rows=$(($(tput lines 2>/dev/null || echo 20) - 1))
      if [[ -z $id ]]; then
        printf '%s%stimeline · no incident%s\n' "$dim" "$grey" "$reset"
      elif [[ -s $f ]]; then
        tail -n "$rows" "$f"
      else
        printf '%stimeline · %s (empty: t in zse-inc adds a line)%s\n' "$dim" "$f" "$reset"
      fi
    fi
    if read -rsn1 -t 2 k && [[ $k == q ]]; then exit 0; fi
  done
}

# cmd_shell — the AWS read profile hint, then a shell.
cmd_shell() {
  local id acc
  id=$(current)
  echo "incident shell. No AWS credentials here: run \`assume PROFILE\` by hand when you need them."
  if [[ -n $id ]]; then
    acc=$("$JQ" -r --arg sfx "$READ_SUFFIX" '[.accounts[]? | "\(.).\($sfx)"] | join(", ")' "$I/$(inc_key "$id").json" 2>/dev/null)
    [[ -n $acc ]] && echo "$id names: $acc (read). For Claude: zse aws $session $acc, then /mcp reconnect."
  fi
  exec "${SHELL:-zsh}"
}

[[ ${ZSE_INC_LIB:-} == 1 ]] && return 0 2>/dev/null

# ----- Main loop (the status pane) -----

cmd_pane() {
  local t pid="" key rest rc
  mkdir -p "$I" "$S"
  tab_id=$(zellij action list-panes --tab --json 2>/dev/null \
    | "$JQ" -r --arg id "${ZELLIJ_PANE_ID:-}" \
      '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' | head -n 1)
  local next=0
  while :; do
    t=$(now)
    set_current "$(resolve)"
    if [[ -z $pid ]] && ((t >= next)); then
      (refresh >/dev/null 2>&1) &
      pid=$!
      next=$((t + 5))
    fi
    if [[ -n $pid ]] && ! kill -0 "$pid" 2>/dev/null; then
      wait "$pid" 2>/dev/null
      pid=""
    fi
    set_current "$(resolve)"
    render
    key=""
    read -rsn1 -t 5 key
    rc=$?
    ((rc != 0 && rc <= 128)) && sleep 1
    [[ $key == $'\e' ]] && read -rsn2 -t 0.05 rest
    [[ -z $key || $key == $'\e' ]] && continue
    [[ $key == q ]] && { set_tab ""; exit 0; }
    msg=""
    handle_key "$key"
    next=0
  done
}

case ${1:-} in
  "") cmd_pane ;;
  choose) cmd_choose "${2:-}" ;;
  claude) cmd_claude ;;
  timeline) cmd_timeline ;;
  shell) cmd_shell ;;
  *)
    echo "usage: zse-inc [choose [ID|none|auto] | claude | timeline | shell]" >&2
    exit 2
    ;;
esac
