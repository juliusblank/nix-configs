# zse-handover — the handover pane of the `shift` layout (roadmap #55,
# tab `handover`).
#
# Plain bash, run by the `zse-handover` wrapper in zellij.nix, which sets
# JQ and TIMEOUT.
#
# Collects the facts of the shift week from the files that the other panes
# write, with no network call:
#   incidents   the incident timelines ~/.local/state/zse/shift/inc-<id>.md
#               with an entry in this week (and inc-<id>-postmortem.md)
#   release     the release scheduler runs of the week (<cache>/gh/sched.json)
#               and the open release problems (<cache>/release.problems.tsv)
#   covers      open cover requests (<cache>/covers.json)
#   requests    open SH requests and missed pages (<cache>/sh/req.json and
#               sh/inc.json, when the support pane wrote them)
#   notes       the week's notes ~/.local/state/zse/shift/<session>.md
# into ~/.local/state/zse/shift/<session>.handover-facts.md. A missing
# source is one line in the facts, never an error.
#
# `g` drafts the handover post: one `claude -p` call that runs
# `/shift:shift-handover --print <facts file>` (the `shift` plugin) with
# read-only tools only; the text goes to <session>.handover.md. `c` copies
# it to the clipboard (pbcopy). `s` makes it a Slack draft in the handover
# channel (slack_send_message_draft only, after y/N; never a send). `a`
# types /shift:shift-handover into the tab's Claude pane. `r` reads the
# facts again, `q` quits.
#
# Roles: when roles.json says that you are neither RM nor SH this week, the
# pane is dimmed with `not your shift`, and g and s are locked (one status
# line, nothing else). Unknown roles count as yours.
#
# Work file (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh; zsh syntax):
# ZSE_SHIFT_HANDOVER_CHANNEL (the channel for the Slack draft; default
# ZSE_REQ_SH_CHANNEL); ZSE_SH_DONE_EMOJI (reactions that close an SH
# request, besides white_check_mark).
#
# ZSE_HANDOVER_LIB=1: define the functions only (for zse_handover_test.sh).

set -uo pipefail

JQ=${JQ:-jq}
TIMEOUT=${TIMEOUT:-timeout}
PBCOPY=${PBCOPY:-pbcopy}
session=${ZELLIJ_SESSION_NAME:-shift}
C=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
S=${ZSE_SHIFT_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/shift}
SESS_CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions

work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1
    for v in ZSE_SHIFT_HANDOVER_CHANNEL ZSE_REQ_SH_CHANNEL ZSE_SH_DONE_EMOJI; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" 2>/dev/null)"
fi
CHANNEL=${ZSE_SHIFT_HANDOVER_CHANNEL:-${ZSE_REQ_SH_CHANNEL:-}}
DONE_EMOJI="white_check_mark ${ZSE_SH_DONE_EMOJI:-}"

FACTS=$S/$session.handover-facts.md
DRAFT=$S/$session.handover.md
ERR=$S/$session.handover.error

# Read-only tools of the draft call: the plugin command, files, and the
# reads that /shift:shift-handover may need beyond the facts.
DRAFT_TOOLS="Skill,Read,Glob,Grep,Bash(gh run list:*),Bash(gh pr list:*),Bash(gh pr view:*)"
DRAFT_TOOLS+=",mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__incident_list"
DRAFT_TOOLS+=",mcp__claude_ai_incident_io__incident_show,mcp__claude_ai_incident_io__escalation_list"
DRAFT_TOOLS+=",mcp__claude_ai_incident_io__team_list,mcp__claude_ai_Linear__list_issues"
DRAFT_TOOLS+=",mcp__claude_ai_Slack__slack_search_public_and_private,mcp__claude_ai_Slack__slack_read_thread"
DRAFT_TOOLS+=",mcp__claude_ai_Slack__slack_read_channel"
T_SLACK_DRAFT=mcp__claude_ai_Slack__slack_send_message_draft
T_SLACK_CHANNELS=mcp__claude_ai_Slack__slack_search_channels

e=$'\e'
bold="${e}[1m" dim="${e}[2m" red="${e}[31m" green="${e}[32m" grey="${e}[90m" reset="${e}[0m"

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

# ----- Week -----

# civil_epoch Y M D — the epoch of 00:00 UTC on that day.
civil_epoch() {
  local y=$((10#$1)) m=$((10#$2)) d=$((10#$3)) era yoe doy doe
  ((m <= 2)) && y=$((y - 1))
  era=$(((y >= 0 ? y : y - 399) / 400))
  yoe=$((y - era * 400))
  doy=$(((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1))
  doe=$((yoe * 365 + yoe / 4 - yoe / 100 + doy))
  echo $(((era * 146097 + doe - 719468) * 86400))
}

# monday0 EPOCH — 00:00 UTC on the Monday of EPOCH's week.
monday0() { local d=$(($1 / 86400)); echo $(((d - (d + 3) % 7) * 86400)); }

# week0 NAME — the start of the shift week: 00:00 UTC on the Monday of the
# ISO week in a `shift-<year>w<week>` name, else of this week.
week0() {
  local j
  if [[ $1 =~ ^shift-([0-9]{4})w([0-9]{1,2})$ ]]; then
    # ISO week 1 holds 4 January.
    j=$(civil_epoch "${BASH_REMATCH[1]}" 1 4)
    echo $(($(monday0 "$j") + (10#${BASH_REMATCH[2]} - 1) * 7 * 86400))
  else
    monday0 "$(now)"
  fi
}

# ----- Roles -----

# roles_get KEY — a key of roles.json (`sh`, `rm`, `rm_name`, `sh_names`).
roles_get() { "$JQ" -r --arg k "$1" '.[$k] | if type == "array" then join(", ") elif . == null then "" else tostring end' "$C/roles.json" 2>/dev/null; }

# on_shift — true unless roles.json says that you are neither RM nor SH.
on_shift() { [[ $(roles_get rm) != false || $(roles_get sh) != false ]]; }

# role_text — `RM and SH`, `RM`, `SH`, or `none`.
role_text() {
  local rm=false sh=false
  [[ $(roles_get rm) != false ]] && rm=true
  [[ $(roles_get sh) != false ]] && sh=true
  case $rm$sh in
    truetrue) echo "RM and SH" ;;
    truefalse) echo RM ;;
    falsetrue) echo SH ;;
    *) echo none ;;
  esac
}

# ----- Facts -----

# incidents_md W0 — one line per incident timeline with an entry in the
# week (or, without dated entries, changed in the week). Lines of a
# timeline: `- YYYY-MM-DD HH:MM UTC — text` (zse-inc).
incidents_md() {
  local w0=$1 f id first last n pm since day out=() mins lines=()
  day=$(TZ=UTC printf '%(%Y-%m-%d)T' "$w0")
  mins=$((($(now) - w0) / 60 + 1))
  shopt -s nullglob
  for f in "$S"/inc-*.md; do
    [[ $f == *-postmortem.md ]] && continue
    id=$(sed -n '1s/^# Timeline //p' "$f")
    [[ -n $id ]] || { id=${f##*/inc-}; id=${id%.md}; }
    # Entries in the week (dates sort as text).
    mapfile -t lines < <(grep -E '^- [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC — ' "$f" \
      | awk -v d="$day" 'substr($0, 3, 10) >= d')
    n=${#lines[@]}
    if ((n == 0)); then
      # No dated entry in the week: only a file without any dated entry
      # that changed in the week counts.
      grep -qE '^- [0-9]{4}-[0-9]{2}-[0-9]{2} ' "$f" && continue
      [[ -n $(find "$f" -mmin "-$mins" 2>/dev/null) ]] || continue
      out+=("- $id: timeline without entries · $f")
      continue
    fi
    first=${lines[0]#- } last=${lines[n - 1]#- }
    since=${first%% UTC — *}
    pm="${f%.md}-postmortem.md"
    if [[ -e $pm ]]; then pm="post-mortem input: $pm"; else pm="no post-mortem input yet"; fi
    out+=("- $id: $n entries from $since UTC · first: ${first#* UTC — } · last (${last%% UTC — *} UTC): ${last#* UTC — } · $pm · $f")
  done
  shopt -u nullglob
  if ((${#out[@]})); then printf '%s\n' "${out[@]}"; else echo "- none (no incident timeline this week)"; fi
}

# release_md W0 — the release scheduler runs of the week and the open
# release problems, from the release pane's cache.
release_md() {
  local w0=$1 f=$C/gh/sched.json p=$C/release.problems.tsv
  if [[ -s $f ]]; then
    "$JQ" -r --argjson w0 "$w0" '
      [.[] | select((.createdAt | fromdate? // 0) >= $w0)] | sort_by(.createdAt)
      | if length == 0 then "- no release scheduler run this week"
        else .[] | "- \(.createdAt | fromdate | strftime("%a %Y-%m-%d %H:%M")) UTC · \(.displayTitle // "run") · \(if .status != "completed" then "running" else (.conclusion // "unknown") end) · \(if .event == "schedule" then "cron" else .event end) · \(.url)" end' "$f" 2>/dev/null \
      || echo "- (could not read $f)"
  else
    echo "- (no release pane data: $f is missing)"
  fi
  if [[ -s $p ]]; then
    awk -F '\t' '$1 <= 3 { printf "- open problem (priority %s): %s%s\n", $1, $4, ($5 != "" ? " · " $5 : "") }' "$p"
  fi
}

# covers_md NOW — pending cover requests, and accepted ones not over yet.
covers_md() {
  local f=$C/covers.json
  [[ -s $f ]] || { echo "- (no cover data: $f is missing)"; return 0; }
  "$JQ" -r --argjson now "$1" '
    [.items[]? | select(.state == "created" or (.state == "accepted" and ((.end_at | sub("\\.[0-9]+"; "") | fromdate? // 0) > $now)))]
    | if length == 0 then "- none open"
      else .[] | "- \(.role | ascii_upcase) \(.start_at) → \(.end_at) · from \(.requester) · \(if .state == "created" then "pending" else .state end) · you: \(.me_as)\(if (.message // "") != "" then " · " + .message else "" end)" end' "$f" 2>/dev/null \
    || echo "- (could not read $f)"
}

# requests_md — open SH requests (no closing reaction, no reply) and missed
# pages, from the support pane's cache when it exists.
requests_md() {
  local r=$C/sh/req.json i=$C/sh/inc.json
  if [[ -s $r ]]; then
    "$JQ" -r --arg closers "$DONE_EMOJI" '
      ($closers | split(" ") | map(select(. != ""))) as $d
      | [.items[]? | select(((.reactions // []) - ((.reactions // []) - $d) | length) == 0 and ((.reply_user_ids // []) | length) == 0)]
      | if length == 0 then "- SH requests: none open"
        else .[] | "- SH request from \(.from // "?") in \(.channel // "?"): \((.text // "") | gsub("\\s+"; " ") | .[0:120]) · \(.permalink // "")" end' "$r" 2>/dev/null \
      || echo "- (could not read $r)"
  else
    echo "- (no SH request data: $r is missing; read Slack instead)"
  fi
  if [[ -s $i ]]; then
    "$JQ" -r '[.missed[]?] | if length == 0 then "- missed pages: none"
      else .[] | "- missed page: \(.title // "?") · \(.created_at // "") · \(.url // "")" end' "$i" 2>/dev/null \
      || echo "- (could not read $i)"
  fi
}

# facts_build — write the facts file; prints its path.
facts_build() {
  local t w0 notes=$S/$session.md
  t=$(now)
  w0=$(week0 "$session")
  mkdir -p "$S"
  {
    printf '# Handover facts %s\n\n' "$session"
    printf 'Week from %s UTC · built %s UTC · your roles: %s' \
      "$(TZ=UTC printf '%(%Y-%m-%d %H:%M)T' "$w0")" "$(TZ=UTC printf '%(%Y-%m-%d %H:%M)T' "$t")" "$(role_text)"
    [[ -n $(roles_get rm_name) ]] && printf ' · RM: %s' "$(roles_get rm_name)"
    [[ -n $(roles_get sh_names) ]] && printf ' · SH: %s' "$(roles_get sh_names)"
    printf '\n\n## Incidents\n'
    incidents_md "$w0"
    printf '\n## Releases\n'
    release_md "$w0"
    printf '\n## Cover requests\n'
    covers_md "$t"
    printf '\n## SH requests and missed pages\n'
    requests_md
    printf '\n## Notes\n'
    if [[ -s $notes ]]; then printf -- '- %s\n' "$notes"; else echo "- (no notes file)"; fi
  } >"$FACTS.tmp" && mv "$FACTS.tmp" "$FACTS"
  printf '%s\n' "$FACTS"
}

# ----- Claude calls -----

# claude_call MODEL SECONDS TOOLS PROMPT — one `claude -p` call with only
# TOOLS, run in $HOME without the session's markers.
claude_call() {
  (
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION ZSE_CONV_KEY
    "$TIMEOUT" "$2" claude -p --model "$1" --allowedTools "$3" --output-format text "$4" </dev/null 2>/dev/null
  )
}

# draft_prompt FACTS — the prompt of the draft call.
draft_prompt() { printf '/shift:shift-handover --print %s\n' "$1"; }

# draft_make — build the facts, then the draft (sonnet, 5 min); the text to
# $DRAFT, a failure to $ERR (the old draft stays).
draft_make() {
  local facts out
  facts=$(facts_build)
  out=$(claude_call sonnet 300 "$DRAFT_TOOLS" "$(draft_prompt "$facts")")
  if [[ -n $out && $out != ERROR* ]]; then
    printf '%s\n' "$out" >"$DRAFT.tmp" && mv "$DRAFT.tmp" "$DRAFT"
    rm -f "$ERR"
  else
    printf '%s\n' "${out:-ERROR: no answer from Claude}" >"$ERR"
    return 1
  fi
}

# slack_prompt CHANNEL TEXT — the strict prompt for one Slack draft.
slack_prompt() {
  local p
  p="Create exactly one Slack draft with the slack_send_message_draft tool, and make no other change. Never send a message. Channel: $(printf '%s' "$1" | "$JQ" -Rs .)."
  p+=" If that is a channel name, not an ID, first find its ID with slack_search_channels; if no channel or more than one matches, create nothing and reply ERROR: <the names you found>."
  p+=" The message text, exactly: $(printf '%s' "$2" | "$JQ" -Rs .)."
  p+=" Reply with one line: OK <the channel link the tool returns>, or ERROR: <the reason>."
  printf '%s\n' "$p"
}

# ----- Keys -----

msg=""
pid=""

# confirm TEXT — y/N on one line.
confirm() {
  local k=""
  printf '\n%s%s [y/N] %s' "$bold" "$1" "$reset"
  read -rsn1 k
  echo
  [[ $k == y || $k == Y ]]
}

locked_msg() { msg="Not on shift — RM: $(roles_get rm_name) · SH: $(roles_get sh_names)"; }

# handle_key KEY — one key press.
handle_key() {
  local out pane
  case $1 in
    g)
      on_shift || { locked_msg; return; }
      if [[ -n $pid ]]; then msg="a draft is on its way"; return; fi
      (draft_make >/dev/null 2>&1) &
      pid=$!
      msg="drafting (about a minute) …"
      ;;
    c)
      if [[ -s $DRAFT ]] && "$PBCOPY" <"$DRAFT" 2>/dev/null; then msg="${green}copied${reset} the draft to the clipboard"; else msg="no draft yet: g drafts it"; fi
      ;;
    s)
      on_shift || { locked_msg; return; }
      [[ -s $DRAFT ]] || { msg="no draft yet: g drafts it"; return; }
      [[ -n $CHANNEL ]] || { msg="no channel: set ZSE_SHIFT_HANDOVER_CHANNEL in the work file ($work)"; return; }
      confirm "Create a Slack draft (not a message) in $CHANNEL with this text?" || { msg="cancelled"; return; }
      out=$(claude_call haiku 120 "$T_SLACK_DRAFT,$T_SLACK_CHANNELS" "$(slack_prompt "$CHANNEL" "$(cat "$DRAFT")")" | head -n 1)
      if [[ $out == OK* ]]; then msg="${green}${out}${reset} — read it in Slack and send it yourself"; else msg="${red}${out:-ERROR: no answer from Claude}${reset}"; fi
      ;;
    a)
      pane=$(cat "$SESS_CACHE/$session.claude-pane-handover" 2>/dev/null)
      if [[ -n $pane ]] && zellij action write-chars --pane-id "$pane" "/shift:shift-handover" >/dev/null 2>&1; then
        zellij action send-keys --pane-id "$pane" Enter >/dev/null 2>&1
        msg="asked Claude in the left pane"
      else
        msg="no Claude pane found"
      fi
      ;;
    r) facts_build >/dev/null; msg="facts read again" ;;
  esac
}

# ----- Display -----

key_hints() {
  local gs="g s"
  on_shift || gs="${grey}🔒 g s${reset}${dim}"
  printf '%s%s c a r q%s' "$dim" "$gs" "$reset"
}

render() {
  local t rows used=0 lines n off=""
  t=$(now)
  rows=$(tput lines 2>/dev/null || echo 40)
  on_shift || off="$dim"
  clear
  if ! on_shift; then
    printf '%s%snot your shift — RM: %s · SH: %s%s\n' "$dim" "$grey" "$(roles_get rm_name)" "$(roles_get sh_names)" "$reset"
    used=$((used + 1))
  fi
  printf '%s%sHANDOVER%s%s · %s · facts: %s%s\n' "$off" "$bold" "$reset" "$off" "$session" "$FACTS" "$reset"
  # Counts per facts section.
  printf '%s%s%s\n' "$off" "$(awk '/^## /{s=substr($0,4)} /^- / && !/^- (none|no |\()/&& !/: none/ {if (s != "") c[s]++} END{n=split("Incidents|Releases|Cover requests|SH requests and missed pages", o, "|"); for (i=1;i<=n;i++) printf "%s%s %d", (i>1?" · ":""), o[i], c[o[i]]}' "$FACTS" 2>/dev/null)" "$reset"
  used=$((used + 3))
  echo
  if [[ -s $ERR ]]; then
    printf '%slast draft failed: %s%s\n' "$red" "$(head -n 1 "$ERR")" "$reset"
    used=$((used + 1))
  fi
  if [[ -s $DRAFT ]]; then
    n=$(wc -l <"$DRAFT")
    lines=$((rows - used - 4))
    printf '%s%sdraft%s%s · %s old · %s lines%s\n' "$off" "$bold" "$reset" "$off" "$(dur $((t - $(file_mtime "$DRAFT"))))" "${n// /}" "$reset"
    head -n "$((lines > 3 ? lines : 3))" "$DRAFT"
    ((n > lines)) && printf '%s… (c copies all of it)%s\n' "$dim" "$reset"
  else
    printf '%sno draft yet: g drafts it from the facts (claude -p, /shift:shift-handover)%s\n' "$grey" "$reset"
  fi
  [[ -n $msg ]] && printf '\n%s\n' "$msg"
  printf '\n%s' "$(key_hints)"
}

# file_mtime FILE — epoch seconds (macOS and GNU stat).
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || now; }

[[ ${ZSE_HANDOVER_LIB:-} == 1 ]] && return 0 2>/dev/null

# ----- Main loop -----

mkdir -p "$S" "$C"
facts_build >/dev/null
render
next=$(($(now) + 300))
while :; do
  if [[ -n $pid ]] && ! kill -0 "$pid" 2>/dev/null; then
    if wait "$pid" 2>/dev/null; then msg="${green}draft ready${reset}: c copies it, s makes it a Slack draft"; else msg=""; fi
    pid=""
    render
  fi
  # The facts every 5 min, from the files only.
  if (($(now) >= next)); then
    facts_build >/dev/null
    next=$(($(now) + 300))
    render
  fi
  key=""
  read -rsn1 -t 1 key
  rc=$?
  ((rc != 0 && rc <= 128)) && sleep 1
  [[ -z $key ]] && continue
  [[ $key == q ]] && exit 0
  msg=""
  handle_key "$key"
  render
done
