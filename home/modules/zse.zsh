# zse — Zellij session CLI for Claude Code workflows.
#
# Sourced from ~/.zshrc by home/modules/zellij.nix. Docs: docs/usage/zellij.md.
#
#   zse [-l USE_CASE] [-a AWS_PROFILE[,…]] [-t HINT] [-C DIR] [NAME]   start or attach
#   zse [-l project] --join LINK [SLUG]          join a running project (delivery plugin)
#   zse ls                                      registry + live state + activity
#   zse pick                                    fzf picker (Ctrl Space in Zellij)
#   zse color [--all | NAME]                    Claude /color for running sessions
#   zse stop [NAME] | --all [--force]           stop, keep registered
#   zse kill [NAME]                             end: worktree prompt, cleanup, unregister
#   zse done [--undo] [NAME] [REASON]           mark a session done (Claude runs it)
#   zse restore [NAME…]                         start stopped sessions in the background
#   zse switch NAME                             switch to a session (start it if stopped)
#   zse migrate NAME... | --all [--force]       old-style session → name schema
#   zse log [-f] [-n N]                         the zse log (ZSE_LOG)
#   zse manual-report [--all]                   PRs reviewed by pasting their URL
#   zse aws [NAME [PROFILE…]]                   show or set a session's AWS profiles
#   zse stats [--days N] [--by use-case|session] [--json]   memory and CPU per session
#   zse agent tick                              one run of the background agent (launchd)
#
# Zellij session serialization is off (config.kdl). The registry below is the
# record of which sessions exist; each session is always (re)created from the
# current layout file, and `zse-claude --own` resumes its own conversation.

typeset -g ZSE_STATE_DIR="${ZSE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/sessions}"
typeset -g ZSE_CACHE_DIR="${ZSE_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions}"
# Repo short names for session names; filled by home/modules/zellij.nix
# before this file is sourced.
(( ${+ZSE_REPO_SHORT} )) || typeset -gA ZSE_REPO_SHORT
# Colours (#42 phase 3), also from zellij.nix: RGB per "<type>-<shade>",
# Claude /color per use case, and the generated per-shade Zellij configs.
(( ${+ZSE_SHADE_RGB} )) || typeset -gA ZSE_SHADE_RGB
(( ${+ZSE_CLAUDE_COLOR} )) || typeset -gA ZSE_CLAUDE_COLOR
typeset -g ZSE_ZELLIJ_CONFIG_DIR="${ZSE_ZELLIJ_CONFIG_DIR:-$HOME/.config/zellij/zse}"

# ----- CLI output: colours, spinner, progress panel -----
#
# In a terminal, messages get a coloured mark (✓ ok, › info, ⚠ warn,
# ✗ error) and quoted session names in bold; long steps show a spinner, and
# `restore` / `restart` of several sessions draw a panel that updates in
# place. Plain output (`zse: <text>`, as before) when the stream is not a
# terminal, or with NO_COLOR or ZSE_UI=plain.

typeset -gF ZSE_START_TIMEOUT=${ZSE_START_TIMEOUT:-15}
typeset -ga ZSE_SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)

# _z_ui_fancy [FD] — true when FD (default 1) gets the coloured output.
_z_ui_fancy() {
  [[ -t ${1:-1} && -z ${NO_COLOR:-} && ${ZSE_UI:-} != plain && ${TERM:-dumb} != dumb ]]
}

# _z_say KIND FD TEXT — one message. KIND: ok, info, warn, err. A leading
# ✓ / ⚠ / ✗ in TEXT stays in plain output and gives way to KIND's mark in
# colour. In a running panel (ZSE_UI_NOTES), the message goes to the notes
# file and is printed after the panel.
_z_say() {
  emulate -L zsh
  setopt extended_glob
  local kind=$1 fd=$2 text=$3 e=$'\e' mark col
  if [[ -n ${ZSE_UI_NOTES:-} ]]; then
    print -r -- "$kind	$fd	$text" >>"$ZSE_UI_NOTES"
    return 0
  fi
  case $kind in
    err) _z_log error cli "${text#[✓⚠✗] }" ;;
    warn) _z_log warn cli "${text#[✓⚠✗] }" ;;
    *) _z_log info cli "${text#[✓⚠✗] }" ;;
  esac
  if ! _z_ui_fancy "$fd"; then
    print -u "$fd" -r -- "zse: $text"
    return 0
  fi
  text=${text#[✓⚠✗] }
  case $kind in
    ok) mark='✓' col=78 ;;
    warn) mark='⚠' col=214 ;;
    err) mark='✗' col=203 ;;
    *) mark='›' col=75 ;;
  esac
  # 'name' → bold name
  text=${text//(#b)\'([^\' ]##)\'/${e}[1m${match[1]}${e}[22m}
  print -u "$fd" -r -- "${e}[38;5;${col}m${mark}${e}[39m ${text}"
}
_z_ok() { local fd=1; [[ $1 == -2 ]] && { fd=2; shift; }; _z_say ok $fd "$*"; }
_z_info() { local fd=1; [[ $1 == -2 ]] && { fd=2; shift; }; _z_say info $fd "$*"; }
_z_warn() { local fd=2; [[ $1 == -1 ]] && { fd=1; shift; }; _z_say warn $fd "$*"; }
_z_err() { local fd=2; [[ $1 == -1 ]] && { fd=1; shift; }; _z_say err $fd "$*"; }

# ----- Work settings -----
#
# Values of the organisation you work for (team, PR bot, support shift,
# repo names) are not in this repo. They live in an untracked work file,
# ZSE_WORK_CONFIG (default ~/.config/zse/work.zsh), which zse sources at the
# end of this file when it exists, so it can change any default below.
# home/modules/zse-work.example.zsh shows every value with neutral examples.
# Without the file, the team, bot and SH request sources are off.
#   ZSE_NAME_AFFIX      a prefix / suffix to drop from repo names and logins
#                       (`example-infra` → `infra`, `sam-example` → `Sam`)
#   ZSE_BOT_LOGIN_RE    the login of the PR bot whose PRs end with
#                       `requested by @login` (a regex; empty: no bot)
#   ZSE_BOT_NAME        the bot's name in the picker (default `bot`)
#   ZSE_QUIET_LOGIN_RE  automation logins whose PR comments are not news
# The shift layout (roadmap #55) reads its values from the same file:
# ZSE_RM_SCHEDULE, ZSE_SHIFT_REPO here; the ZSE_REL_* values in
# zse-release.sh, the ZSE_SH_* values in zse-sh.sh; ZSE_INC_UPDATE_MIN (status update interval per
# severity, `sev1=30 sev2=60 default=120`) in zse-inc.sh;
# ZSE_SHIFT_HANDOVER_CHANNEL in zse-handover.sh. The on-call
# layout (roadmap #80): ZSE_ONCALL_SCHEDULE here; ZSE_ONCALL_TEAMS in
# zse-radar.sh.
typeset -g ZSE_WORK_CONFIG=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
typeset -g ZSE_NAME_AFFIX=${ZSE_NAME_AFFIX:-} ZSE_BOT_LOGIN_RE=${ZSE_BOT_LOGIN_RE:-}
typeset -g ZSE_BOT_NAME=${ZSE_BOT_NAME:-bot} ZSE_QUIET_LOGIN_RE=${ZSE_QUIET_LOGIN_RE:-}

# ----- Log -----
#
# One log for zse and its background jobs (request searches and the
# picker's refreshes), so that a failure in the background can be read
# later: ZSE_LOG (default ~/.local/state/zse/zse.log, mode 600). One line
# per event, `2026-12-02T10:23:15+0100 ERROR req/team [4711] message`;
# more lines (for example a command's stderr, at most 20) follow, indented
# with `  | `. Levels: debug, info, warn, error; ZSE_LOG_LEVEL (default
# info) is the lowest level written. Every CLI message (_z_ok … _z_err) is
# logged too. Over ZSE_LOG_MAX bytes (1 MB) the log moves to zse.log.1 (one
# old file is kept). Read it with `zse log [-f]` or Ctrl-L in the picker.
typeset -g ZSE_LOG="${ZSE_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/zse.log}"
typeset -g ZSE_LOG_LEVEL=${ZSE_LOG_LEVEL:-info}
typeset -gi ZSE_LOG_MAX=${ZSE_LOG_MAX:-1048576}
typeset -gA ZSE_LOG_RANK=(debug 1 info 2 warn 3 error 4)

# _z_log LEVEL AREA MESSAGE [DETAIL] — DETAIL: more lines (stderr). Never
# fails: a log that cannot be written is skipped.
_z_log() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  zmodload -F zsh/stat b:zstat
  zmodload -F zsh/system p:sysparams
  local level=$1 area=$2 msg=$3 detail=${4:-} entry l
  local -a sz dl
  (( ${ZSE_LOG_RANK[$level]:-2} >= ${ZSE_LOG_RANK[$ZSE_LOG_LEVEL]:-2} )) || return 0
  if [[ ! -e $ZSE_LOG ]]; then
    mkdir -p "${ZSE_LOG:h}" 2>/dev/null && : >>"$ZSE_LOG" 2>/dev/null && chmod 600 "$ZSE_LOG" 2>/dev/null \
      || return 0
  elif zstat -A sz +size "$ZSE_LOG" 2>/dev/null && ((sz[1] > ZSE_LOG_MAX)); then
    mv -f "$ZSE_LOG" "$ZSE_LOG.1" 2>/dev/null
    : >>"$ZSE_LOG" 2>/dev/null && chmod 600 "$ZSE_LOG" 2>/dev/null
  fi
  msg=${msg//$'\e'\[[0-9;]#m/}
  entry="$(strftime '%Y-%m-%dT%H:%M:%S%z' $EPOCHSECONDS) ${(U)level} $area [${sysparams[pid]}] ${msg//$'\n'/ }"
  if [[ -n $detail ]]; then
    dl=("${(@f)detail}")
    for l in "${(@)dl[1,20]}"; do entry+=$'\n'"  | ${l//$'\e'\[[0-9;]#m/}"; done
    ((${#dl} > 20)) && entry+=$'\n'"  | … $((${#dl} - 20)) more lines"
  fi
  print -r -- "$entry" >>"$ZSE_LOG" 2>/dev/null
  return 0
}

# zse log [-f] [-n N] — the last N lines of the log (default 50); -f
# follows it.
_zse_log() {
  emulate -L zsh
  local -i n=50 follow=0
  while (($#)); do
    case $1 in
      -f) follow=1 ;;
      -n) n=$2; shift ;;
      *) print -u2 -r -- "usage: zse log [-f] [-n N]"; return 2 ;;
    esac
    shift
  done
  if [[ ! -r $ZSE_LOG ]]; then
    print -r -- "zse: no log yet ($ZSE_LOG)"
    return 0
  fi
  if ((follow)); then tail -n $n -F "$ZSE_LOG"; else tail -n $n "$ZSE_LOG"; fi
}

# _z_log_view — the log in a pager, at its end (Ctrl-L in the picker).
_z_log_view() {
  if [[ -r $ZSE_LOG ]]; then
    ${=ZSE_PAGER:-less -R +G} "$ZSE_LOG"
  else
    print -r -- "zse: no log yet ($ZSE_LOG)"
    sleep 2
  fi
}

# _z_dur SECONDS — `1.4s`, `0:41` from one minute on.
_z_dur() {
  local -i s=${1%.*}
  if ((s >= 60)); then printf '%d:%02d' $((s / 60)) $((s % 60)); else printf '%.1fs' "$1"; fi
}

# _z_ui_wait PID TIMEOUT — wait for PID, calling $ZSE_UI_TICK every 0.1 s.
# After TIMEOUT seconds (0: none), kill PID and return 124; else PID's exit
# status.
_z_ui_wait() {
  emulate -L zsh
  zmodload zsh/datetime zsh/zselect
  local pid=$1 t0=$EPOCHREALTIME
  local -F limit=${2:-0}
  while kill -0 "$pid" 2>/dev/null; do
    if ((limit > 0 && EPOCHREALTIME - t0 > limit)); then
      kill "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    ${ZSE_UI_TICK:-:}
    zselect -t 10
  done
  wait "$pid"
}

# _z_spin_begin TEXT — a spinner line on stdout until _z_spin_end (only in
# a terminal; ZSE_UI_TICK redraws it). 'name' in TEXT shows in bold.
_z_spin_begin() {
  _z_ui_fancy 1 || return 0
  setopt local_options extended_glob
  zmodload zsh/datetime
  local e=$'\e'
  typeset -g ZSE_SPIN_TEXT=${1//(#b)\'([^\' ]##)\'/${e}[1m${match[1]}${e}[22m} ZSE_UI_TICK=_z_spin_tick
  typeset -gF ZSE_SPIN_T0=$EPOCHREALTIME
  typeset -gi ZSE_SPIN_I=0
  print -n $'\e[?25l'
  _z_spin_tick
}
_z_spin_tick() {
  local e=$'\e' s=${ZSE_SPIN[$((ZSE_SPIN_I++ % ${#ZSE_SPIN} + 1))]}
  print -n -r -- $'\r'"${e}[38;5;75m${s}${e}[39m ${ZSE_SPIN_TEXT} ${e}[2m· $(_z_dur $((EPOCHREALTIME - ZSE_SPIN_T0)))${e}[22m${e}[K"
}
_z_spin_end() {
  [[ ${ZSE_UI_TICK:-} == _z_spin_tick ]] || return 0
  print -n $'\r\e[K\e[?25h'
  unset ZSE_UI_TICK ZSE_SPIN_TEXT
}

# The panel: one row per session (P_NAME, P_UC, P_ST, P_MSG, P_T0, P_T).
# P_ST: wait (·, dim), run (spinner), ok (✓), fail (✗), skip (–).
# _z_panel_begin TITLE NAME... — draw it (only in a terminal; returns 1
# otherwise, and the caller prints plain lines).
_z_panel_begin() {
  _z_ui_fancy 1 || return 1
  zmodload zsh/datetime
  typeset -g P_TITLE=$1 ZSE_UI_TICK=_z_panel_draw
  shift
  typeset -ga P_NAME=("$@") P_UC=() P_ST=() P_MSG=() P_T0=() P_T=()
  typeset -gF P_START=$EPOCHREALTIME
  typeset -gi P_LINES=0
  local n
  for n in $P_NAME; do
    _z_rg "$n" use_case
    P_UC+=("$REPLY") P_ST+=(wait) P_MSG+=('') P_T0+=(0) P_T+=('')
  done
  typeset -g ZSE_UI_NOTES=$(mktemp "${TMPDIR:-/tmp}/zse-ui.XXXXXX")
  print -n $'\e[?25l'
  _z_panel_draw
  return 0
}

# _z_panel_set I STATE MSG — row I (1-based): state and text; `run` starts
# its clock, `ok` / `fail` / `skip` stop it.
_z_panel_set() {
  [[ -n ${P_TITLE:-} ]] || return 0
  P_ST[$1]=$2 P_MSG[$1]=$3
  case $2 in
    run) P_T0[$1]=$EPOCHREALTIME P_T[$1]='' ;;
    ok | fail) ((P_T0[$1] > 0)) && P_T[$1]=$(_z_dur $((EPOCHREALTIME - P_T0[$1]))) ;;
  esac
  _z_panel_draw
}

# _z_panel_draw — (re)draw the panel in place.
_z_panel_draw() {
  emulate -L zsh
  local e=$'\e' out="" line st mark name msg t icon col left
  local -i cols=${COLUMNS:-$(tput cols 2>/dev/null)} w i namew pad done=0 fail=0 total=${#P_NAME}
  ((cols > 0)) || cols=80
  w=$((cols < 84 ? cols : 84))
  ((w < 48)) && w=48
  namew=$((w - 35))
  local spin=${ZSE_SPIN[$(( ${EPOCHREALTIME%.*} * 10 + ${${EPOCHREALTIME#*.}[1]} ))%${#ZSE_SPIN}+1]}
  local bc="${e}[38;5;240m" rs="${e}[39m"
  # Header: ╭─ title ───── 0:09 ─╮
  local head=" $P_TITLE " clock=" $(_z_dur $((EPOCHREALTIME - P_START))) "
  out+="${bc}╭─${rs}${e}[1;38;5;75m${head}${e}[22;39m${bc}${(l:$((w - 4 - ${#head} - ${#clock}))::─:)}${rs}${e}[2m${clock}${e}[22m${bc}─╮${rs}${e}[K"$'\n'
  for ((i = 1; i <= total; i++)); do
    st=${P_ST[i]} msg=${P_MSG[i]} t=${P_T[i]}
    ((${#msg} > 20)) && msg="${msg[1,19]}…"
    pad=$((20 - ${#msg}))
    [[ $st == run ]] && t=$(_z_dur $((EPOCHREALTIME - P_T0[i])))
    icon=${ZSE_ICON[${P_UC[i]}]:-·} col=${ZSE_COLOR[${P_UC[i]}]:-245}
    name=${P_NAME[i]}
    ((${#name} > namew)) && name="${name[1,namew-1]}…"
    name=${(r:namew:: :)name}
    case $st in
      run) mark="${e}[38;5;75m${spin}${rs}" msg="${e}[38;5;75m${msg}${rs}" ;;
      ok) mark="${e}[38;5;78m✓${rs}" msg="${e}[38;5;78m${msg}${rs}"; ((done++)) ;;
      fail) mark="${e}[38;5;203m✗${rs}" msg="${e}[38;5;203m${msg}${rs}"; ((fail++)) ;;
      skip) mark="${e}[2m–${e}[22m" name="${e}[2m${name}${e}[22m" msg="${e}[2m${msg}${e}[22m" ;;
      *) mark="${e}[2m·${e}[22m" name="${e}[2m${name}${e}[22m" msg="${e}[2m${msg}${e}[22m" ;;
    esac
    # │ ✓ › name msg(20) time(6) │ = 2 + 2 + 2 + namew + 1 + 20 + 6 + 2
    out+="${bc}│${rs} ${mark} ${e}[38;5;${col}m${icon}${rs} ${name} ${msg}${(l:pad:: :)}${e}[2m${(l:6:: :)t}${e}[22m ${bc}│${rs}${e}[K"$'\n'
  done
  # Footer: progress bar and counts
  local -i bw=20 fill
  fill=$(( total ? bw * (done + fail) / total : 0 ))
  local foot="${e}[38;5;75m${(l:fill::━:)}${e}[38;5;238m${(l:$((bw - fill))::━:)}${rs}  ${e}[1m$((done))${e}[22m/${total} done"
  local -i footw=$((bw + 2 + ${#done} + 1 + ${#total} + 5))
  if ((fail)); then
    foot+="  ${e}[38;5;203m${fail} failed${rs}"
    footw+=$((2 + ${#fail} + 7))
  fi
  out+="${bc}├${(l:$((w - 2))::─:)}┤${rs}${e}[K"$'\n'
  out+="${bc}│${rs} ${foot}${(l:$((w - 4 - footw)):: :)} ${bc}│${rs}${e}[K"$'\n'
  out+="${bc}╰${(l:$((w - 2))::─:)}╯${rs}${e}[K"$'\n'
  ((P_LINES)) && print -n -- "${e}[${P_LINES}A"
  print -n -r -- "$out"
  P_LINES=$((total + 4))
}

# _z_panel_end — last draw, then the notes collected while it ran.
_z_panel_end() {
  [[ -n ${P_TITLE:-} ]] || return 0
  unset ZSE_UI_TICK
  _z_panel_draw
  print -n $'\e[?25h'
  local notes=$ZSE_UI_NOTES kind fd text
  unset ZSE_UI_NOTES P_TITLE
  if [[ -s $notes ]]; then
    print
    while IFS=$'\t' read -r kind fd text; do _z_say "$kind" "$fd" "$text"; done <"$notes"
  fi
  rm -f "$notes"
}

# ----- Zellij state -----

# Print `live`, `exited` (a serialized session left over from before
# serialization was turned off) or `none`.
_z_session_state() {
  local line
  line=$(zellij list-sessions --no-formatting 2>/dev/null | awk -v n="$1" '$1 == n { print; exit }')
  if [[ -z $line ]]; then
    print none
  elif [[ $line == *EXITED* ]]; then
    print exited
  else
    print live
  fi
}

_z_session_exists() { [[ $(_z_session_state "$1") != none ]]; }

# ----- Registry: one KEY=VALUE file per session -----

_z_reg_file() { print -r -- "$ZSE_STATE_DIR/$1"; }

# _z_reg_get NAME KEY — print the value; fails when the session is unregistered.
_z_reg_get() {
  _z_rg "$1" "$2" || return 1
  [[ -n $REPLY ]] && print -r -- "$REPLY"
  return 0
}

# _z_rg NAME KEY — the value in REPLY, without a subshell; fails when the
# session is unregistered. Uses the registry cache when _z_reg_load filled
# it (one read for a whole picker view), else reads the file.
_z_rg() {
  REPLY=""
  if [[ -n ${ZSE_REG_LOADED:-} ]]; then
    [[ -n ${ZSE_REG[$1:]:-} ]] || return 1
    REPLY=${ZSE_REG[$1:$2]:-}
    return 0
  fi
  local f="$ZSE_STATE_DIR/$1" k v
  [[ -r $f ]] || return 1
  while IFS= read -r k; do
    [[ $k == "$2="* ]] && { REPLY=${k#*=}; return 0; }
  done <"$f"
  return 0
}

# _z_reg_load — read every registry file once into ZSE_REG ("NAME:KEY" →
# value; "NAME:" marks a registered session). Writes drop the cache.
_z_reg_load() {
  typeset -gA ZSE_REG
  typeset -g ZSE_REG_LOADED=1
  ZSE_REG=()
  local f k n
  for f in "$ZSE_STATE_DIR"/*(N); do
    n=${f:t}
    ZSE_REG[$n:]=1
    while IFS= read -r k; do
      [[ $k == *=* ]] && ZSE_REG[$n:${k%%=*}]=${k#*=}
    done <"$f"
  done
}

# _z_reg_write NAME USE_CASE DIR AWS_PROFILE [URL] — sets these keys and
# `last_started`; keeps `created`, `url` (when URL is not given) and every
# other key (the name keys below). `url` is the PR of a `review` session or
# the doc of a `review-doc` session; the claude panes read it (`zse-meta`).
_z_reg_write() {
  unset ZSE_REG_LOADED
  local f now created url
  f=$(_z_reg_file "$1")
  now=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
  created=$(_z_reg_get "$1" created 2>/dev/null)
  url=${5:-$(_z_reg_get "$1" url 2>/dev/null)}
  local -a keep
  # A (re)start ends a hibernation (#79): hib_reason and hib_at go.
  [[ -r $f ]] && keep=(${(f)"$(grep -v -E '^(use_case|dir|aws_profile|created|last_started|url|hib_reason|hib_at)=' "$f")"})
  mkdir -p "$ZSE_STATE_DIR"
  {
    printf 'use_case=%s\ndir=%s\naws_profile=%s\ncreated=%s\nlast_started=%s\n' \
      "$2" "$3" "$4" "${created:-$now}" "$now"
    [[ -n $url ]] && printf 'url=%s\n' "$url"
    ((${#keep})) && print -rl -- $keep
  } >"$f"
  return 0
}

# _z_reg_set NAME KEY VALUE — set one key of a registered session.
# Name keys (schema `names=2`, written at the start of a new session):
#   ticket, pr, owner, repo, slug   what the session is about
#   wt                              worktree dir name under .claude/worktrees
#   title, hint                     source title and the hint in the name
#   conv                            Claude conversation ID (set by `zse migrate`;
#                                   otherwise zse-claude derives it from the name)
#   lproj                           Linear project ID of a project session (found
#                                   once by the stale refresh)
#   prompt                          the first prompt of a code session (the
#                                   weekly picker-rules check sets it) or of a
#                                   project session (`--join`)
_z_reg_set() {
  unset ZSE_REG_LOADED
  local f rest
  f=$(_z_reg_file "$1")
  [[ -r $f ]] || return 1
  rest=$(grep -v "^$2=" "$f")
  { [[ -n $rest ]] && print -r -- "$rest"; print -r -- "$2=${3//$'\n'/ }"; } >"$f"
}

# _z_find KEY VALUE [USE_CASE] — the first registered session whose KEY is
# VALUE (and whose use case is USE_CASE, when given).
_z_find() {
  local n
  for n in $(_z_reg_names); do
    [[ $(_z_reg_get "$n" "$1") == "$2" ]] || continue
    [[ -z ${3:-} || $(_z_reg_get "$n" use_case) == "$3" ]] || continue
    print -r -- "$n"
    return 0
  done
  return 1
}

# _z_resolve NAME — the session NAME refers to: NAME itself when it runs or is
# registered, else the registered session whose ticket ID is NAME, else
# `proj-NAME` / `exp-NAME`. Fails when there is none.
_z_resolve() {
  local n=$1 m
  if [[ $(_z_session_state "$n") != none ]] || _z_reg_get "$n" use_case >/dev/null 2>&1; then
    print -r -- "$n"
    return 0
  fi
  if m=$(_z_find ticket "${n:u}"); then
    print -r -- "$m"
    return 0
  fi
  for m in "proj-$n" "exp-$n"; do
    if _z_reg_get "$m" use_case >/dev/null 2>&1; then
      print -r -- "$m"
      return 0
    fi
  done
  return 1
}

_z_reg_names() {
  local f
  for f in "$ZSE_STATE_DIR"/*(N); do
    print -r -- "${f:t}"
  done
}

# ----- AWS profiles -----

# AWS profiles of a session (#59): `aws_profile` holds one or more,
# comma-separated. A profile that ends in ZSE_AWS_READ_SUFFIX only goes to the
# AWS MCP (`aws-mcp` reads the list from the registry). Any other profile is a
# write profile: only a hint (SPEC row 63). No pane gets credentials at start;
# the person runs `assume PROFILE` in a shell pane, Claude gets none.
typeset -g ZSE_AWS_READ_SUFFIX="${ZSE_AWS_READ_SUFFIX:-core-admin-read}"

# _z_aws_write_r LIST — REPLY: the write profiles of LIST, comma-separated.
_z_aws_write_r() {
  emulate -L zsh
  local p
  local -a w
  for p in ${(s:,:)1}; do
    [[ $p == *.$ZSE_AWS_READ_SUFFIX ]] || w+=($p)
  done
  REPLY=${(j:,:)w}
}

# _z_aws_norm_r PROFILE... — REPLY: the profiles as one comma-separated list
# (each argument may hold a list), without empty items and duplicates.
_z_aws_norm_r() {
  emulate -L zsh
  local a p
  local -aU out
  for a in "$@"; do
    for p in ${(s:,:)a}; do
      p=${p//[[:space:]]/}
      [[ -n $p ]] && out+=($p)
    done
  done
  REPLY=${(j:,:)out}
}

# _z_aws_check LIST — fail when LIST has more than one write profile
# (the hint names the one to `assume`).
_z_aws_check() {
  emulate -L zsh
  _z_aws_write_r "$1"
  if [[ $REPLY == *,* ]]; then
    _z_err "more than one write profile ($REPLY): name one. Use *.$ZSE_AWS_READ_SUFFIX profiles for the others."
    return 1
  fi
}

# _z_aws_recommend_r REPO TEAM TEXT [PATH...] — REPLY: the read profiles
# proposed for a new session (comma-separated), REPLY_WHY: the sources (SPEC
# row 65). Only *.$ZSE_AWS_READ_SUFFIX profiles of ~/.aws/config; a rule that
# names another profile of an account maps to the account's read profile.
# Sources, as a union of at most ZSE_AWS_RECOMMEND_MAX (3): the local rules
# file (`repo OWNER/REPO`, `team KEY`, `path GLOB`, then profiles; patterns
# are globs, case-insensitive), then account names as whole words in TEXT
# (4 or more characters).
_z_aws_recommend_r() {
  emulate -L zsh
  setopt extended_glob
  local repo=${1:l} team=${2:l} text=$3
  shift 3
  local -a paths=("$@")
  local cfg=${ZSE_AWS_CONFIG:-$HOME/.aws/config}
  local rules=${ZSE_AWS_RULES:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/aws-rules}
  local -i max=${ZSE_AWS_RECOMMEND_MAX:-3}
  REPLY="" REPLY_WHY=""
  [[ -r $cfg ]] || return 0
  local -A acct   # account (lower case) -> read profile
  local p q
  for p in ${(f)"$(sed -n "s/^\[profile \(.*\.$ZSE_AWS_READ_SUFFIX\)\]\$/\1/p" "$cfg")"}; do
    acct[${${p%.$ZSE_AWS_READ_SUFFIX}:l}]=$p
  done
  ((${#acct})) || return 0
  local -aU out why
  if [[ -r $rules ]]; then
    local kind pat profs rest hit w
    while read -r kind pat profs rest; do
      [[ -z $kind || $kind == \#* || -z $profs ]] && continue
      hit="" w=""
      case $kind in
        repo) [[ -n $repo && $repo == (#i)${~pat} ]] && hit=1 w="repo rule" ;;
        team) [[ -n $team && $team == (#i)${~pat} ]] && hit=1 w="team rule" ;;
        path)
          for q in $paths; do
            [[ $q == (#i)${~pat} ]] && { hit=1 w="path rule"; break; }
          done ;;
      esac
      [[ -n $hit ]] || continue
      for q in ${(s:,:)profs}; do
        q=${acct[${${q%.*}:l}]:-${acct[${q:l}]:-}}
        [[ -n $q ]] && { out+=($q); why+=($w); }
      done
    done <"$rules"
  fi
  local word
  for word in ${(s: :)${(L)text//[^A-Za-z0-9_-]/ }}; do
    ((${#word} >= 4)) || continue
    q=${acct[$word]:-}
    [[ -n $q ]] && { out+=($q); why+=("ticket/PR text"); }
  done
  REPLY=${(j:,:)out[1,max]}
  REPLY_WHY=${(j:, :)why}
}

# _z_aws_propose_r NAME LIST WHY — REPLY: the profiles to start NAME with.
# In a terminal outside Zellij (and not from the picker: ZSE_AWS_ASK=0) one
# question; otherwise LIST as it is.
_z_aws_propose_r() {
  emulate -L zsh
  local name=$1 list=$2 why=$3 ans
  REPLY=$list
  [[ -t 0 && -t 2 && -z ${ZELLIJ:-} && ${ZSE_AWS_ASK:-1} != 0 ]] || return 0
  print -u2 -rn -- "zse: AWS for '$name': ${list//,/, } ($why) — [Y]es / [n]o / [e]dit: "
  read -r ans </dev/tty || ans=""
  case ${ans:l} in
    n|no) REPLY="" ;;
    e|edit)
      local edited=$list
      vared -p "profiles: " edited </dev/tty
      _z_aws_norm_r "$edited"
      REPLY=$REPLY ;;
  esac
}

# zse aws [NAME [PROFILE...]] — show or set the AWS profiles of a session.
# The AWS MCP reads them when it starts: in the session, run `/mcp` and
# reconnect aws-mcp.
_zse_aws() {
  emulate -L zsh
  local name=${1:-${ZELLIJ_SESSION_NAME:-}}
  [[ -n $name ]] || { _z_err "usage: zse aws [NAME [PROFILE...]]"; return 2; }
  (($#)) && shift
  name=$(_z_resolve "$name" 2>/dev/null || print -r -- "$name")
  local old
  if ! old=$(_z_reg_get "$name" aws_profile 2>/dev/null) && ! _z_reg_get "$name" use_case >/dev/null 2>&1; then
    _z_err "no registered session '$name'."
    return 1
  fi
  if ((!$#)); then
    print -r -- "${old:-<none>}"
    return 0
  fi
  local new
  if [[ $1 == - || $1 == none ]]; then
    new=""
  else
    _z_aws_norm_r "$@"; new=$REPLY
    _z_aws_check "$new" || return 1
  fi
  _z_reg_set "$name" aws_profile "$new"
  _z_log info aws "$name: profiles ${old:-<none>} -> ${new:-<none>}"
  _z_ok "'$name' AWS profiles: ${new:-<none>}."
  if [[ $(_z_session_state "$name") == live ]]; then
    _z_ok "In the session: /mcp, then reconnect aws-mcp."
  fi
  return 0
}

# ----- Worktrees -----

# Worktree dir name for a session: the registry's `wt`. Sessions from before
# the name schema: review sessions are `review-<repo>-pr<n>` (or
# `review-doc-<repo>-pr<n>`), checked out into `.claude/worktrees/pr-<n>`;
# every other session uses its name.
_z_worktree_name() {
  local wt
  wt=$(_z_reg_get "$1" wt 2>/dev/null)
  if [[ -n $wt ]]; then
    print -r -- "$wt"
  elif [[ $1 =~ '^review-.+-pr([0-9]+)$' ]]; then
    print -r -- "pr-$match[1]"
  else
    print -r -- "$1"
  fi
}

# Print `origin/<default branch>` of the repo at $1. Order: the local
# `refs/remotes/origin/HEAD`, then `git remote set-head origin --auto` (asks
# the remote), then `gh repo view`. Fails when none of them knows it.
_z_default_branch() {
  emulate -L zsh
  local root="$1" ref
  ref=$(git -C "$root" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null) \
    || { git -C "$root" remote set-head origin --auto >/dev/null 2>&1 \
         && ref=$(git -C "$root" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null); } \
    || { ref=$(cd -q "$root" && gh repo view --json defaultBranchRef -q .defaultBranchRef.name 2>/dev/null) \
         && [[ -n $ref ]] && ref="origin/$ref"; }
  [[ -n $ref ]] || return 1
  print -r -- "$ref"
}

# _z_branch_worktree ROOT WT_NAME BRANCH — create (or re-attach)
# `.claude/worktrees/WT_NAME` on BRANCH, based on the fetched origin default
# branch, never on the main checkout's HEAD. Self-check: a new branch is
# exactly origin/<default>; an existing branch is reused with a warning about
# commits beyond it that do not name WT_NAME. Same rules as the
# tktl-eng-delivery plugin's `worktree.sh`, which ticket sessions use first.
_z_branch_worktree() {
  emulate -L zsh
  local root="$1" wt="$2" branch="$3" base dir
  dir="$root/.claude/worktrees/$wt"
  [[ -e $dir/.git ]] && return 0
  _z_info "fetching origin in $root …"
  if ! git -C "$root" fetch --quiet origin; then
    _z_err "✗ git fetch origin failed in $root — not creating $dir from a stale base."
    return 1
  fi
  if ! base=$(_z_default_branch "$root"); then
    _z_err "✗ cannot resolve origin's default branch in $root (origin/HEAD unset, gh failed)."
    return 1
  fi
  mkdir -p "${dir:h}"
  if git -C "$root" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$root" worktree add "$dir" "$branch" >/dev/null || return 1
    local -a foreign
    foreign=(${(f)"$(git -C "$dir" log --format='%h %s' "$base..HEAD" 2>/dev/null | grep -v -i -F -- "$wt")"})
    if ((${#foreign})); then
      _z_warn "⚠ existing branch $branch has ${#foreign} commit(s) beyond $base that do not name '$wt':"
      print -u2 -rl -- "      "${^foreign}
      print -u2 -r "      Check them before you push (git -C $dir log $base..HEAD)."
    fi
    return 0
  fi
  # --no-track: the branch must not get origin/<default> as its upstream.
  git -C "$root" worktree add --no-track -b "$branch" "$dir" "$base" >/dev/null || return 1
  local extra
  extra=$(git -C "$dir" rev-list "$base..HEAD" 2>/dev/null)
  if ! git -C "$dir" merge-base --is-ancestor "$base" HEAD || [[ -n $extra ]]; then
    git -C "$root" worktree remove --force "$dir" >/dev/null 2>&1
    git -C "$root" branch -D "$branch" >/dev/null 2>&1
    _z_err "✗ self-check failed: new branch $branch was not exactly $base (commits beyond it: ${extra:-none}); removed it again."
    return 1
  fi
  _z_ok "✓ $branch created from $base ($(git -C "$dir" rev-parse --short HEAD))"
}

# _z_main_root DIR — the main checkout of DIR's repo (also when DIR is in a
# linked worktree); fails outside a git repo.
_z_main_root() {
  emulate -L zsh
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [[ $common == */.git ]] || return 1
  print -r -- "${common%/.git}"
}

# _z_code_worktree_r DIR NAME — REPLY: the start folder of a new code session
# (roadmap #90). DIR in a repo's main checkout: a worktree
# `.claude/worktrees/NAME`, detached at the fetched origin default branch
# (reused when it exists); Claude makes the topic branch in it. DIR already
# in a linked worktree, or outside a git repo: DIR itself. Fails, with no
# worktree, when the fetch or the default branch fails.
_z_code_worktree_r() {
  emulate -L zsh
  local dir="$1" wt="$2" root top base wdir
  REPLY=$dir
  root=$(_z_main_root "$dir") || return 0
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
  [[ $top == $root ]] || return 0
  wdir="$root/.claude/worktrees/$wt"
  if [[ -e $wdir/.git ]]; then
    REPLY=$wdir
    return 0
  fi
  _z_info "fetching origin in $root …"
  if ! git -C "$root" fetch --quiet origin; then
    _z_err "✗ git fetch origin failed in $root — not creating $wdir from a stale base. Start it with -C DIR in a worktree, or retry."
    return 1
  fi
  if ! base=$(_z_default_branch "$root"); then
    _z_err "✗ cannot resolve origin's default branch in $root (origin/HEAD unset, gh failed)."
    return 1
  fi
  mkdir -p "${wdir:h}"
  git -C "$root" worktree add --quiet --detach "$wdir" "$base" >/dev/null || return 1
  _z_ok "✓ worktree ${wdir/#$HOME/~} at $base (detached; Claude makes the topic branch)"
  REPLY=$wdir
}

# _z_code_reg NAME REPO — register a picker-started code session (weekly
# rows) in its own worktree of REPO (roadmap #90).
_z_code_reg() {
  emulate -L zsh
  REPLY=$2
  [[ ${ZSE_CODE_WORKTREE:-on} == on ]] && { _z_code_worktree_r "$2" "$1" || return 1; }
  _z_reg_write "$1" code "$REPLY" ""
  [[ $REPLY != $2 ]] && _z_reg_set "$1" wt "$1"
  return 0
}

# _z_ticket_worktree ROOT ID — the ticket's worktree `.claude/worktrees/ID`:
# the tktl-eng-delivery plugin's `scripts/worktree.sh` when the plugin is
# installed (one implementation with the project session's ticket sessions),
# else `_z_branch_worktree` on `$ZSE_BRANCH_USER/ID`.
_z_ticket_worktree() {
  emulate -L zsh
  local root="$1" id="$2" plugin
  [[ -e $root/.claude/worktrees/$id/.git ]] && return 0
  plugin=$(jq -r '.plugins["tktl-eng-delivery@taktile-skills"][]? | select(.scope == "user") | .installPath' \
    "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json" 2>/dev/null)
  if [[ -n $plugin && -r $plugin/scripts/worktree.sh ]]; then
    bash "$plugin/scripts/worktree.sh" "$id" "$root" >/dev/null || return 1
  elif [[ -n ${ZSE_BRANCH_USER:-} ]]; then
    _z_branch_worktree "$root" "$id" "$ZSE_BRANCH_USER/$id"
  fi
}

# _z_review_worktree ROOT WT PR — the review's worktree `.claude/worktrees/WT`,
# detached at the PR head, made before claude starts: in the user's terminal
# the fetch can use the SSH agent, and the checkout can write files such as
# `.mcp.json` that the Claude Code sandbox does not let it write. An existing
# worktree stays as it is (a re-review moves it). A failure only warns: the
# review command can still make the worktree itself.
_z_review_worktree() {
  emulate -L zsh
  local root="$1" wt="$2" pr="$3" dir
  dir="$root/.claude/worktrees/$wt"
  [[ -e $dir/.git || $pr != <-> ]] && return 0
  _z_info "fetching PR #$pr in $root …"
  if ! git -C "$root" fetch --quiet origin "pull/$pr/head"; then
    _z_warn "⚠ git fetch of PR #$pr failed; the review command makes the worktree."
    return 0
  fi
  mkdir -p "${dir:h}"
  if ! git -C "$root" worktree add --quiet --detach "$dir" FETCH_HEAD >/dev/null; then
    _z_warn "⚠ git worktree add $dir failed; the review command makes the worktree."
    return 0
  fi
  _z_ok "✓ $wt at the PR head ($(git -C "$dir" rev-parse --short HEAD))"
}

# ----- Names: <type>-<repo>-<id>-<hint> -----

# _z_repo_short REPO — short repo name for session names: the entry in
# $ZSE_REPO_SHORT (a map from home/modules/zellij.nix and the work file), else:
# drop the `$ZSE_NAME_AFFIX-` prefix; 3+ parts (split on - and _) become their initials;
# otherwise the first 8 chars.
_z_repo_short() { _z_repo_short_r "$1"; print -r -- "$REPLY"; }
# _z_repo_short_r REPO — the same in REPLY (no subshell).
_z_repo_short_r() {
  emulate -L zsh
  local r=${1:l}
  if [[ -n ${ZSE_REPO_SHORT[$r]:-} ]]; then
    REPLY=${ZSE_REPO_SHORT[$r]}
    return
  fi
  [[ -n $ZSE_NAME_AFFIX ]] && r=${r#${ZSE_NAME_AFFIX}-}
  local -a parts
  parts=(${(s:-:)${r//_/-}})
  if ((${#parts} >= 3)); then
    REPLY=${(j::)${(@M)parts#?}}
  else
    REPLY=${${r//_/-}[1,8]%-}
  fi
}

# _z_hint_clean TEXT — a valid hint: lower case, runs of other chars as `-`,
# at most 3 words of at most 8 chars.
_z_hint_clean() {
  emulate -L zsh
  setopt extended_glob
  local -a words out
  words=(${(s:-:)${${1:l}//[^a-z0-9]##/-}})
  local w
  for w in ${words[1,3]}; do
    out+=("${w[1,8]}")
  done
  print -r -- "${(j:-:)out}"
}

# _z_hint_rule TITLE — hint without AI: prefixes like `[ABC]`, `feat(x):` or
# `PEP:` and stop words dropped, then the first 3 words.
_z_hint_rule() {
  emulate -L zsh
  setopt extended_glob
  local t=${1:l}
  t=${t##\[[^\]]#\][[:space:]]#}
  t=${t##[a-z]##(\([^\)]#\))#\!#:[[:space:]]#}
  local -a stop words out
  stop=(a an the and or of for to in on at by with from into via is are be as it its this that add adds make makes use new)
  words=(${(s: :)${t//[^a-z0-9]##/ }})
  local w
  for w in $words; do
    ((${stop[(Ie)$w]})) && continue
    out+=("$w")
    ((${#out} == 3)) && break
  done
  _z_hint_clean "${(j:-:)out}"
}

typeset -g _ZSE_HINT_RULES='a reminder hint of at most 3 lower-case words (letters a-z and digits only, each word at most 8 characters) joined by "-", saying what it is about'

# _z_claude_p TOOLS PROMPT — one `claude -p` call with Haiku, 30 s timeout,
# run in $HOME without the session's markers (no repo context, no delivery
# rules). Prints the answer; fails on error or timeout.
# When the Claude sign-in has expired ("Failed to authenticate"), zse
# writes ZSE_CLAUDE_AUTH_FILE, logs a warning, and makes no `claude -p`
# call for ZSE_CLAUDE_AUTH_PAUSE (3600) s; the picker header shows it.
# The next call that works removes the file.
typeset -g ZSE_CLAUDE_AUTH_FILE="${ZSE_CLAUDE_AUTH_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/claude-auth-failed}"
typeset -gi ZSE_CLAUDE_AUTH_PAUSE=${ZSE_CLAUDE_AUTH_PAUSE:-3600}
_z_claude_p() {
  emulate -L zsh
  zmodload -F zsh/stat b:zstat
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local f=$ZSE_CLAUDE_AUTH_FILE out err errf
  local -a tools mt
  local -i rc
  if [[ -e $f ]] && zstat -A mt +mtime -- "$f" 2>/dev/null \
    && ((EPOCHSECONDS - mt[1] < ZSE_CLAUDE_AUTH_PAUSE)); then
    return 1
  fi
  [[ -n $1 ]] && tools=(--allowedTools "$1")
  local prompt=$2
  errf=$(mktemp "${TMPDIR:-/tmp}/zse-claude.XXXXXX") || return 1
  out=$(
    cd -q "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    ${ZSE_TIMEOUT:-timeout} 30 claude -p --model haiku $tools \
      --output-format text "$prompt" </dev/null 2>"$errf"
  )
  rc=$?
  err=$(<"$errf")
  rm -f -- "$errf"
  if [[ $out == 'Failed to authenticate'* || $err == *'Failed to authenticate'* ]]; then
    mkdir -p -- "${f:h}" && : >|"$f"
    _z_log warn claude "the Claude sign-in failed: no claude -p call for $((ZSE_CLAUDE_AUTH_PAUSE / 60)) min; run claude and /login" "${out}${out:+$'\n'}${err}"
    return 1
  fi
  ((rc == 0)) || return $rc
  rm -f -- "$f"
  print -r -- "$out"
}

# _z_ticket_info ID — sets REPLY to the Linear title of ticket ID,
# REPLY_HINT to a suggested hint and REPLY_REPO to the GitHub repo
# (owner/name) of the PRs linked to it (one `claude -p` call through the
# Linear connector). All empty when Claude cannot read the ticket;
# REPLY_REPO empty when no PR is linked.
_z_ticket_info() {
  emulate -L zsh
  local out
  REPLY="" REPLY_HINT="" REPLY_REPO=""
  _z_info -2 "reading $1 from Linear (about 10 s) …"
  out=$(_z_claude_p mcp__claude_ai_Linear__get_issue \
    "Read Linear issue $1 with the get_issue tool. Reply with exactly three lines and nothing else. Line 1: the issue title. Line 2: $_ZSE_HINT_RULES. Line 3: owner/name of the GitHub repository of the pull requests or branches linked to the issue (its attachments), or NONE. If you cannot read the issue, reply with the single line ERROR.") || out=ERROR
  local -a lines
  lines=(${(f)out})
  if [[ ${lines[1]:-ERROR} == ERROR ]]; then
    _z_log warn cli "could not read $1 from Linear; the stale refresh fills in the title later"
    return 0
  fi
  REPLY=${lines[1]}
  REPLY_HINT=${lines[2]:-}
  [[ $REPLY_HINT =~ '^[a-z0-9]{1,8}(-[a-z0-9]{1,8}){0,2}$' ]] || REPLY_HINT=$(_z_hint_rule "$REPLY")
  [[ ${lines[3]:-} =~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' ]] && REPLY_REPO=${lines[3]}
  return 0
}

# _z_ticket_dir_r ID REPO — REPLY: the start folder of a new ticket session
# started outside a git repo (roadmap #85): ZSE_GITHUB_DIR/REPO when it is
# a git checkout; else, in a terminal, a repo picked from the checkouts
# under ZSE_GITHUB_DIR (fzf). Fails with an error when none is found or
# picked.
_z_ticket_dir_r() {
  emulate -L zsh
  local id=$1 repo=$2 root=${ZSE_GITHUB_DIR:-$HOME/github} pick
  REPLY=""
  if [[ -n $repo ]] && git -C "$root/$repo" rev-parse --git-dir >/dev/null 2>&1; then
    REPLY=$root/$repo
    _z_info -2 "$id: starting in ${REPLY/#$HOME/~} (the repo of its linked PRs)"
    return 0
  fi
  if [[ ! -t 0 || ! -t 2 ]]; then
    _z_err "$id: not in a git repo, and no checkout found for the ticket${repo:+ ($repo)}. Start it from the repo, or use -C DIR."
    return 1
  fi
  local -a repos=($root/*/*/.git(N:h))
  if ((! $#repos)); then
    _z_err "$id: not in a git repo, and no checkouts under ${root/#$HOME/~}. Use -C DIR."
    return 1
  fi
  _z_info -2 "$id: no repo found${repo:+ ($repo is not checked out)}; pick one"
  pick=$(print -rl -- ${repos#$root/} | ${ZSE_FZF:-fzf} --height=40% --reverse --prompt="repo for $id> ") || pick=""
  if [[ -z $pick ]]; then
    _z_err "$id: no repo picked."
    return 1
  fi
  REPLY=$root/$pick
}

# _z_hint_ai TITLE — a hint for TITLE from Claude; the rule-based hint when
# Claude fails or answers out of shape.
_z_hint_ai() {
  emulate -L zsh
  local out
  out=$(_z_claude_p "" "Title: $1
Reply with only $_ZSE_HINT_RULES.")
  out=${${out%%$'\n'*}// /}
  if [[ $out =~ '^[a-z0-9]{1,8}(-[a-z0-9]{1,8}){0,2}$' ]]; then
    print -r -- "$out"
  else
    _z_hint_rule "$1"
  fi
}

# _z_hint_ask WHAT TITLE SUGGESTION — sets REPLY to the hint. In a terminal,
# shows WHAT and TITLE and lets the user edit SUGGESTION (Enter accepts, an
# empty line means no hint); without a terminal, the suggestion.
_z_hint_ask() {
  emulate -L zsh
  local hint=$3
  if [[ -t 0 && -t 2 ]]; then
    _z_info -2 "hint for $1${2:+ \"$2\"}"
    vared -p 'zse: hint (Enter accepts, empty = none): ' hint
  fi
  REPLY=$(_z_hint_clean "$hint")
}

# _z_name PREFIX ID [HINT] — `PREFIX-ID-HINT`, at most 40 chars (Zellij's
# socket path limit is about 55): hint words are dropped from the end first.
_z_name() {
  emulate -L zsh
  local base="$1-$2" hint=${3:-}
  while [[ -n $hint ]] && ((${#base} + 1 + ${#hint} > 40)); do
    [[ $hint == *-* ]] && hint=${hint%-*} || hint=""
  done
  print -r -- "$base${hint:+-$hint}"
}

# _z_worktree_safe WORKTREE [--review] — true when removing the worktree
# loses no work: no uncommitted changes and no commits that are on no remote
# branch. A squash-merged PR whose remote branch is gone counts as safe when
# its merged head is HEAD. --review (a reviewer does not commit): only the
# uncommitted-changes check. Otherwise prints why it is not safe.
_z_worktree_safe() {
  emulate -L zsh
  local worktree="$1"
  if [[ -n $(cd -q "$worktree" 2>/dev/null && git status --porcelain 2>/dev/null) ]]; then
    print -r -- "it has uncommitted changes"
    return 1
  fi
  [[ ${2:-} == --review ]] && return 0
  local -a own
  own=(${(f)"$(cd -q "$worktree" && git rev-list HEAD --not --remotes 2>/dev/null)"})
  ((${#own})) || return 0
  local branch head merged
  branch=$(cd -q "$worktree" && git symbolic-ref --short -q HEAD)
  head=$(cd -q "$worktree" && git rev-parse HEAD)
  if [[ -n $branch ]]; then
    merged=$(cd -q "$worktree" && ${ZSE_GH:-gh} pr list --head "$branch" --state merged \
      --json headRefOid -q '.[].headRefOid' 2>/dev/null)
    [[ -n $head && ${(f)merged} == *$head* ]] && return 0
  fi
  print -r -- "it has ${#own} commit$( ((${#own} > 1)) && print s) on no remote branch"
  return 1
}

# Remove a `.claude/worktrees/<name>` worktree if it is safe
# (_z_worktree_safe; --review passes on). Prints why it skipped. Also
# deletes the `worktree-<name>` branch that `claude --worktree` leaves behind.
_z_cleanup_worktree() {
  emulate -L zsh
  local worktree="$1" wt_name="${1:t}" why
  [[ -d $worktree ]] || return 0
  if ! why=$(_z_worktree_safe "$worktree" ${2:-}); then
    _z_warn "keeping worktree $worktree — $why."
    return 1
  fi

  local common_dir repo_root
  common_dir=$(cd -q "$worktree" && git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  repo_root="${common_dir%/.git}"
  if [[ ! -d $repo_root ]]; then
    _z_err "cannot resolve parent repo for $worktree."
    return 1
  fi

  (
    cd -q "$repo_root" || exit 1
    # `claude --worktree` locks the worktree; unlock fails silently when it
    # is already unlocked.
    git worktree unlock "$worktree" 2>/dev/null
    git worktree remove "$worktree" || exit 1
    git worktree prune 2>/dev/null
    # Only Claude's default branch; a `$ZSE_BRANCH_USER/<name>` or
    # `explore/<name>` branch stays (it holds the work, usually a PR).
    git branch -D "worktree-$wt_name" >/dev/null 2>&1 || true
  ) || return 1
  _z_ok "removed worktree $worktree"
}

# ----- Launch -----

# ----- Terminal tint (Ghostty) -----
#
# The terminal background of a Zellij client follows the session:
# ZSE_TERM_TINT_PCT % (default 5, 0 = off) of the session's shade mixed into
# ZSE_TERM_BG (Ghostty 0x96f: #262427), set with OSC 11 on the client's tty.
# Zellij does not pass OSC 11 from a pane on to the terminal, so zse writes
# to the client's tty itself. ~/.cache/zse/clients/<tty> holds the session
# that zse last put on that client; a switch inside Zellij tints the
# clients of the current session (or the only client). OSC 111 resets the
# background when the client ends. A switch with Zellij's own session
# manager does not change the tint.
typeset -g ZSE_TERM_BG=${ZSE_TERM_BG:-38;36;39}
typeset -gi ZSE_TERM_TINT_PCT=${ZSE_TERM_TINT_PCT:-5}
typeset -g ZSE_CLIENT_DIR="${ZSE_CLIENT_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/clients}"

# _z_mix NAME USE_CASE PCT — "r;g;b": PCT % of the session's shade colour
# (shade 1 when none is stored yet) mixed into ZSE_TERM_BG; empty without a
# use case or an RGB value for the shade.
_z_mix() { _z_mix_r "$@"; [[ -n $REPLY ]] && print -r -- "$REPLY"; return 0; }
# _z_mix_r NAME USE_CASE PCT — the same in REPLY (no subshell).
_z_mix_r() {
  emulate -L zsh
  REPLY=""
  [[ -n $2 ]] || return 0
  local rgb i
  _z_rg "$1" shade
  rgb=${ZSE_SHADE_RGB[${${2:-code}/#code-resume/code}-${REPLY:-1}]:-}
  REPLY=""
  [[ -n $rgb ]] || return 0
  local -a c=(${(s:;:)rgb}) b=(${(s:;:)ZSE_TERM_BG}) out
  for i in 1 2 3; do out+=$((b[i] + (c[i] - b[i]) * $3 / 100)); done
  REPLY=${(j:;:)out}
}

# _z_term_hex NAME [USE_CASE] — "rr/gg/bb" for OSC 11; empty when the tint
# is off or the session has no shade colour.
_z_term_hex() {
  emulate -L zsh
  ((ZSE_TERM_TINT_PCT > 0)) || return 0
  local mix
  mix=$(_z_mix "$1" "${2:-$(_z_reg_get "$1" use_case 2>/dev/null)}" "$ZSE_TERM_TINT_PCT")
  [[ -n $mix ]] || return 0
  printf '%02x/%02x/%02x\n' ${(s:;:)mix}
}

# _z_tty_tint TTY NAME — set (or, without a colour, reset) the background of
# the terminal on TTY for session NAME, and remember NAME for that client.
_z_tty_tint() {
  emulate -L zsh
  local tty=$1 hex
  [[ -w $tty ]] || return 0
  hex=$(_z_term_hex "$2")
  if [[ -n $hex ]]; then
    printf '\e]11;rgb:%s\e\\' "$hex" >"$tty" 2>/dev/null
  else
    printf '\e]111\e\\' >"$tty" 2>/dev/null
  fi
  mkdir -p "$ZSE_CLIENT_DIR" && print -r -- "$2" >"$ZSE_CLIENT_DIR/${tty:t}"
}

# _z_tty_reset TTY — the theme's background again; forget the client.
_z_tty_reset() {
  [[ -w $1 ]] && printf '\e]111\e\\' >"$1" 2>/dev/null
  rm -f "$ZSE_CLIENT_DIR/${1:t}"
}

# _z_client_ttys SESSION — the ttys of the Zellij clients that show
# SESSION: the clients zse put on it, else the only Zellij client.
_z_client_ttys() {
  emulate -L zsh
  local -a all mine
  local t
  all=(${(f)"$(ps -axo tty=,comm= 2>/dev/null | awk '$1 !~ /^\?+$/ && $2 ~ /(^|\/)zellij$/ { print "/dev/" $1 }' | sort -u)"})
  for t in $all; do
    [[ -r $ZSE_CLIENT_DIR/${t:t} && $(<"$ZSE_CLIENT_DIR/${t:t}") == "$1" ]] && mine+=$t
  done
  if ((${#mine})); then
    print -rl -- $mine
  elif ((${#all} == 1)); then
    print -r -- $all
  fi
}

# _z_attach NAME — switch to NAME inside Zellij, else attach in this
# terminal; the terminal background follows the session.
_z_attach() {
  local t
  if [[ -n ${ZELLIJ:-} ]]; then
    local -a ttys=($(_z_client_ttys "${ZELLIJ_SESSION_NAME:-}"))
    zellij action switch-session "$1"
    for t in $ttys; do _z_tty_tint "$t" "$1"; done
  else
    t=$(tty 2>/dev/null) || t=""
    [[ -n $t ]] && _z_tty_tint "$t" "$1"
    zellij attach "$1"
    [[ -n $t ]] && _z_tty_reset "$t"
  fi
}

# _z_launch NAME USE_CASE DIR AWS_PROFILE [bg] — register the session and
# create it from the current layout file. `bg` creates it in the background.
_z_launch() {
  emulate -L zsh
  local name=$1 use_case=$2 dir=$3 aws=$4 bg=${5:-}
  # Inside Zellij, a foreground start would nest a client: start it in the
  # background, then switch to it.
  local switch=""
  if [[ -z $bg && -n ${ZELLIJ:-} ]]; then
    bg=1 switch=1
  fi
  # A serialized session from before serialization was turned off would be
  # resurrected with its old saved layout — remove it first.
  if [[ $(_z_session_state "$name") == exited ]]; then
    zellij delete-session "$name" >/dev/null 2>&1
  fi
  _z_reg_write "$name" "$use_case" "$dir" "$aws"
  # The session's theme (#42 phase 3): Zellij ignores `options --theme`, so
  # start it with the shade's generated config.
  local cfg
  local -a zcfg
  cfg="$ZSE_ZELLIJ_CONFIG_DIR/$(_z_color_type "$use_case")-$(_z_shade "$name" "$use_case").kdl"
  if [[ -r $cfg ]]; then zcfg=(--config "$cfg"); else cfg=""; fi
  # A background start shows a spinner (unless a panel draws already).
  local spun=""
  if [[ -n $bg && -z ${ZSE_UI_TICK:-} ]] && _z_ui_fancy 1; then
    _z_spin_begin "starting '$name'"
    spun=1
  fi
  # A foreground client in this terminal: tint it now, reset it when the
  # client ends.
  local fg_tty=""
  if [[ -z $bg ]]; then
    fg_tty=$(tty 2>/dev/null) || fg_tty=""
    [[ -n $fg_tty ]] && _z_tty_tint "$fg_tty" "$name"
  fi
  (
    # -q: no chpwd hooks. direnv's hook would export the devshell's
    # `name=nix-shell-env` over our local `name`. The panes load the devshell
    # themselves (`zse-env`, home/modules/zellij.nix).
    cd -q "$dir" || exit 1
    # Run from a Claude Code tool shell, the new Zellij server (and every pane
    # in it) would inherit that session's markers: claude then turns
    # transcript saving off (CLAUDE_CODE_CHILD_SESSION) and carries the
    # parent's session ID and messaging socket.
    unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_EXECPATH \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION \
      CLAUDE_CODE_SESSION_ATTENDED CLAUDE_CODE_BRIDGE_SESSION_ID \
      CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN
    # No AWS credentials in any pane (SPEC row 63): the starting shell may hold
    # some (`assume`, an aws-vault subshell). A shell pane gets them only by
    # `assume`; Claude never (zse-claude). The profiles come from the registry.
    unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN \
      AWS_SESSION_EXPIRATION AWS_CREDENTIAL_EXPIRATION AWS_VAULT AWS_PROFILE AWS_DEFAULT_PROFILE
    # Every pane (and the AWS MCP in claude) sees the session's profiles.
    if [[ -n $aws ]]; then
      export ZSE_AWS_PROFILES=${aws//,/ }
    else
      unset ZSE_AWS_PROFILES
    fi
    if [[ -n $bg ]]; then
      _z_bg_start "$name" "$use_case" $zcfg
    else
      zellij $zcfg -s "$name" -n "$use_case"
    fi
  )
  local rc=$?
  [[ -n $spun ]] && _z_spin_end
  [[ -n $fg_tty ]] && _z_tty_reset "$fg_tty"
  ((rc)) && return $rc
  [[ -n $switch ]] && _z_attach "$name"
  return 0
}

# _z_bg_start NAME USE_CASE [ZELLIJ_OPTION...] — create the session in the
# background. A zellij server that crashes at start leaves its client
# retrying for ever: stop the client after ZSE_START_TIMEOUT seconds
# (default 15) and try once more. Returns 124 when both tries time out.
_z_bg_start() {
  emulate -L zsh
  local name=$1 uc=$2 try pid rc=0
  shift 2
  for try in 1 2; do
    if [[ -n ${ZSE_UI_TICK:-} ]]; then
      zellij "$@" attach --create-background "$name" options --default-layout "$uc" </dev/null >/dev/null 2>&1 &
    else
      zellij "$@" attach --create-background "$name" options --default-layout "$uc" </dev/null &
    fi
    pid=$!
    _z_ui_wait $pid $ZSE_START_TIMEOUT
    rc=$?
    ((rc == 0)) && return 0
    # A crashed server can leave a dead session behind.
    [[ $(_z_session_state "$name") == exited ]] && zellij delete-session "$name" >/dev/null 2>&1
    [[ $(_z_session_state "$name") == live ]] && return 0
    ((try == 1)) && sleep 1
  done
  return $rc
}

# _z_doc_page_id URL — the 32-hex Notion page ID at the end of the URL's last
# path segment, or nothing.
_z_doc_page_id() {
  emulate -L zsh
  setopt extended_glob
  local seg=${${1%%[?#]*}%/}
  print -r -- "${(M)${seg:t}%%[0-9a-f](#c32)}"
}

# _z_doc_slug URL — session slug for a Notion page URL: the title part of the
# last path segment (lower case, non-alphanumeric runs as `-`, at most 34
# chars), then `-` and the first 8 chars of the page ID, so two pages with the
# same title get different sessions. Only the ID part when there is no title.
_z_doc_slug() {
  emulate -L zsh
  setopt extended_glob
  local seg=${${1%%[?#]*}%/}
  seg=${seg:t}
  local id
  id=$(_z_doc_page_id "$1")
  seg=${seg%$id}
  seg=${${seg:l}//[^a-z0-9]##/-}
  seg=${${seg#-}%-}
  # Reserve socket-path space for review-doc- and -<id8> on macOS.
  seg=${seg[1,34]%-}
  if [[ -n $seg && -n $id ]]; then
    print -r -- "$seg-${id[1,8]}"
  else
    print -r -- "${seg:-${id[1,8]}}"
  fi
}

# ----- Activity: what each session's Claude is doing -----

# _z_activity_load — fill the global maps from one `claude agents --json`
# call (about 0.2 s): ZSE_ACT[session] = busy | waiting | idle | exited | ?
# (the interactive claude whose name is the session name; zse-claude sets
# --name), ZSE_AGENTS[session] = number of background Claude sessions
# running under a project session's start directory (its ticket
# sub-sessions). No hooks: Claude reports its own state, so a crashed
# session cannot stay "busy". Exception: a Claude that hangs on exit (its
# pane already shows "Resume this session with:") keeps its last state in
# `claude agents`; a full load checks the pane of each busy / waiting
# session and records it as `exited` (in the cache too).
_z_activity_load() {
  emulate -L zsh
  typeset -gA ZSE_ACT ZSE_AGENTS
  ZSE_ACT=() ZSE_AGENTS=()
  local json line name kind st cwd n dir
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity/agents.json"
  if [[ ${1:-} == --cached ]]; then
    # The last result (written by a full load); none yet: no activity.
    [[ -r $cache ]] && json=$(<"$cache")
    [[ -n $json ]] || return 0
  else
    json=$(${ZSE_TIMEOUT:-timeout} 5 claude agents --json 2>/dev/null) || return 0
    # Busy / waiting sessions whose Claude has exited but still hangs.
    local -a gone
    for name in ${(f)"$(print -r -- "$json" | ${ZSE_JQ:-jq} -r '.[] | select(.kind != "background" and (.name // "") != "" and (.waitingFor or .status == "busy" or .status == "waiting")) | .name' 2>/dev/null)"}; do
      _z_claude_exited "$name" && gone+=("$name")
    done
    if ((${#gone})); then
      json=$(print -r -- "$json" | ${ZSE_JQ:-jq} -c --args 'map(if (.name // "") as $n | $ARGS.positional | index($n) then .status = "exited" | del(.waitingFor) else . end)' "${gone[@]}" 2>/dev/null) || return 0
    fi
    mkdir -p "${cache:h}" && print -r -- "$json" >"$cache.tmp" && mv "$cache.tmp" "$cache"
  fi
  local -A rank=(busy 4 waiting 3 idle 2 exited 1 '?' 0)
  for line in ${(f)"$(print -r -- "$json" | ${ZSE_JQ:-jq} -r '.[] | [.name // "", .kind // "", (if .waitingFor then "waiting" else (.status // "?") end), .cwd // ""] | join("\u001f")' 2>/dev/null)"}; do
    # \x1f, not a tab: read collapses a leading empty field (no name).
    IFS=$'\x1f' read -r name kind st cwd <<<"$line"
    [[ $st == (busy|waiting|idle|exited) ]] || st='?'
    if [[ $kind == background ]]; then
      for n in $(_z_reg_names); do
        _z_rg "$n" use_case; [[ $REPLY == project ]] || continue
        _z_rg "$n" dir; dir=$REPLY
        [[ -n $dir && $cwd == $dir* ]] && ((ZSE_AGENTS[$n]++))
      done
    elif [[ -n $name ]]; then
      ((${rank[$st]} > ${rank[${ZSE_ACT[$name]:-?}]})) || [[ -z ${ZSE_ACT[$name]:-} ]] && ZSE_ACT[$name]=$st
    fi
  done
}

# _z_claude_exited NAME — true when the session's Claude pane (ID from
# zse-claude, else the layout's pane named `claude`) ends with Claude's exit
# message: Claude has quit, even if its process still hangs.
_z_claude_exited() {
  emulate -L zsh
  setopt extended_glob
  local name=$1 pid="" l
  [[ -r $ZSE_CACHE_DIR/$name.claude-pane ]] && pid=$(<"$ZSE_CACHE_DIR/$name.claude-pane")
  if [[ -z $pid ]]; then
    for l in ${(f)"$(zellij --session "$name" action list-panes 2>/dev/null)"}; do
      [[ $l == terminal_*[[:space:]]terminal[[:space:]]##claude ]] && { pid=${l%%[[:space:]]*}; break; }
    done
  fi
  [[ -n $pid ]] || return 1
  local -a lines=(${(f)"$(zellij --session "$name" action dump-screen --pane-id "$pid" 2>/dev/null)"})
  lines=(${lines:#[[:space:]]#})
  ((${#lines} >= 2)) && [[ ${lines[-2]} == [[:space:]]#Resume\ this\ session\ with:* && ${lines[-1]} == *--resume* ]]
}

# _z_is_active NAME — true when the session's Claude is busy or waiting for
# the user, or it has background agents running (after _z_activity_load).
_z_is_active() {
  [[ ${ZSE_ACT[$1]:-} == (busy|waiting) ]] || ((${ZSE_AGENTS[$1]:-0} > 0))
}

# _z_activity_word NAME — "busy, 2 agents" etc. for messages.
_z_activity_word() {
  local w=${ZSE_ACT[$1]:-?} a=${ZSE_AGENTS[$1]:-0}
  ((a)) && w+=", $a agent$( ((a > 1)) && print s)"
  print -r -- "$w"
}

# ----- Display: icons and colours per use case -----

# shift: the siren (Nerd Font md-alarm_light, U+F078F); oncall: the radar
# (md-radar, U+F0437).
typeset -gA ZSE_ICON=(ticket '◆' project '▲' review '✓' review-doc '¶' explore '✦' code '›' code-resume '›' daily '☀'
  shift $'\U000f078f' oncall $'\U000f0437')
# ANSI 256 colours: ticket yellow, project orange, review green, review-doc
# teal, explore purple, code blue, daily grey, shift and oncall red.
typeset -gA ZSE_COLOR=(ticket 178 project 208 review 70 review-doc 37 explore 134 code 69 code-resume 69 daily 245
  shift 203 oncall 203)
# Activity per running session (Nerd Font): icon, colour and the STATE
# word in the picker. `?` (no `claude agents` data yet) counts as running.
typeset -gA ZSE_ACT_ICON=(busy $'\U000f0493' waiting $'\U000f009e' idle $'\U000f04b2' exited $'\U000f0425' '?' '·')
typeset -gA ZSE_ACT_COLOR=(busy f2c94c waiting f85149 idle 8a8a8a exited 6e6e6e '?' 8a8a8a)
typeset -gA ZSE_ACT_WORD=(busy running waiting 'input needed' idle idle exited 'Claude exited' '?' running)
# Status icons (Nerd Font) and colours per state: a review's PR state, a
# ticket's Linear issue state type, a project's Linear project status (the
# stale cache: gh, lin). Other use cases keep their use-case icon.
typeset -gA ZSE_STATUS_ICON=(
  pr-open $'\uf407' pr-draft $'\uf4dd' pr-merged $'\uf419' pr-closed $'\uf4dc'
  triage $'\uf41b' backlog $'\uf4aa' unstarted $'\uf4aa' planned $'\uf4aa'
  started $'\U000f1396' paused $'\U000f03e6' completed $'\U000f05e0' canceled $'\U000f015a'
  rv-new '☐' rv-submitted '☑' rv-approved $'\U000f0e1e' rv-merged $'\uf419' rv-closed '✗')
typeset -gA ZSE_STATUS_COLOR=(
  pr-open 3fb950 pr-draft 8b949e pr-merged a371f7 pr-closed f85149
  triage f2994a backlog 8a8a8a unstarted e2e2e2 planned 8a8a8a
  started f2c94c paused f2994a completed 5e6ad2 canceled 8a8a8a
  rv-new e2e2e2 rv-submitted 8a8a8a rv-approved 3fb950 rv-merged a371f7 rv-closed 8a8a8a)
# A stopped session: this icon in the activity column, the row dimmed.
typeset -g ZSE_STOP_ICON=$'\U000f03c3' ZSE_STOP_COLOR=f85149

# _z_color_type USE_CASE — the colour type: code-resume shares code,
# oncall shares shift (the shifts group).
_z_color_type() { print -r -- "${${${1:-code}/#code-resume/code}/#oncall/shift}"; }

# _z_shade NAME USE_CASE — the session's shade (1–4): the registry's
# `shade`, else the lowest one no other registered session of the colour
# type has (all four taken: cycle by count), stored in the registry.
_z_shade() {
  emulate -L zsh
  local name=$1 type n sh i
  sh=$(_z_reg_get "$name" shade 2>/dev/null)
  if [[ -z $sh ]]; then
    type=$(_z_color_type "$2")
    local -A used
    local -i count=0
    for n in $(_z_reg_names); do
      [[ $n == "$name" ]] && continue
      [[ $(_z_color_type "$(_z_reg_get "$n" use_case)") == "$type" ]] || continue
      ((count++))
      i=$(_z_reg_get "$n" shade 2>/dev/null) && [[ -n $i ]] && used[$i]=1
    done
    for i in 1 2 3 4; do
      [[ -z ${used[$i]:-} ]] && { sh=$i; break; }
    done
    [[ -z $sh ]] && sh=$((count % 4 + 1))
    _z_reg_set "$name" shade "$sh"
  fi
  print -r -- "$sh"
}

# _z_sgr NAME USE_CASE — SGR foreground for the session: its shade as
# 24-bit colour, else the type's 256 colour.
_z_sgr() { _z_sgr_r "$@"; print -r -- "$REPLY"; }
# _z_sgr_r NAME USE_CASE — the same in REPLY (no subshell).
_z_sgr_r() {
  local sh rgb
  _z_rg "$1" shade; sh=$REPLY
  rgb=${ZSE_SHADE_RGB[${${2:-code}/#code-resume/code}-$sh]:-}
  if [[ -n $sh && -n $rgb ]]; then
    REPLY="38;2;$rgb"
  else
    REPLY="38;5;${ZSE_COLOR[$2]:-250}"
  fi
}

# ----- Picker -----

# _z_age ISO_UTC — "5m", "3h", "2d" since the time.
_z_age() { _z_age_r "$1"; print -r -- "$REPLY"; }
# _z_age_r ISO — the same in REPLY (no subshell); REPLY_SECS holds the
# age in seconds (-1 for a bad date).
_z_age_r() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local t s
  REPLY_SECS=-1
  # strftime -r: no GNU / BSD `date` difference (Nix coreutils may come first).
  TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$1" 2>/dev/null || { REPLY="-"; return; }
  s=$((EPOCHSECONDS - t))
  REPLY_SECS=$s
  if ((s < 3600)); then REPLY="$((s / 60))m"
  elif ((s < 86400)); then REPLY="$((s / 3600))h"
  else REPLY="$((s / 86400))d"; fi
}

# Picker groups (one per colour type, in this order) and their labels;
# sessions without a registered use case go to "other".
typeset -ga ZSE_GROUPS=(shift review review-doc ticket project explore code daily other)
typeset -gA ZSE_GROUP_LABEL=(shift shifts review reviews review-doc 'doc reviews' ticket tickets
  project projects explore explorations code code daily daily other other)
# Row background in the picker: ZSE_TINT_PCT % of the session's shade mixed
# into ZSE_TERM_BG (see "Terminal tint").
typeset -gi ZSE_TINT_PCT=${ZSE_TINT_PCT:-14}
# Sessions view (roadmap #56): the STATUS column width; the bar colour for
# rows that need you (amber; SH rows keep their red bar); the age
# of a row that needs you turns yellow after ZSE_AGE_WARN and red after
# ZSE_AGE_LATE seconds; done rows in grey; a text colour per repo.
typeset -gi ZSE_STATUS_W=${ZSE_STATUS_W:-13}
# The NEW column (roadmap #58): new commits, comments and reviews by others
# since my last review (Nerd Font Material: source-commit, comment-text,
# eye), one fixed slot each; the TITLE column gets at most ZSE_TITLE_PCT %
# of the width.
typeset -ga ZSE_NEW_GLYPH=($'\U000f0718' $'\U000f0189' $'\U000f0208')
typeset -gi ZSE_NEW_W=12 ZSE_TITLE_PCT=${ZSE_TITLE_PCT:-40}
typeset -g ZSE_ATT_COLOR=${ZSE_ATT_COLOR:-ffaf00} ZSE_DONE_COLOR=8a8a8a
typeset -gi ZSE_AGE_WARN=86400 ZSE_AGE_LATE=$((3 * 86400))
# Repo colours (roadmap #58, muted): one per known repo; any other repo
# gets a stable colour from ZSE_REPO_COLOR_POOL by a hash of its name.
# The work file adds its repos (ZSE_REPO_COLOR[REPO]=RRGGBB).
typeset -gA ZSE_REPO_COLOR=(nix-configs 9e9e9e)
typeset -ga ZSE_REPO_COLOR_POOL=(a3a37f 8f9fb3 b3967f 7fb38f a38fb3 b38f8f)
typeset -g ZSE_REPO_COLOR_OTHER=9aa0a6

# _z_repo_color_r REPO — REPLY: the repo's colour (RRGGBB); the name
# without its owner.
_z_repo_color_r() {
  local r=${1#*/} c
  REPLY=${ZSE_REPO_COLOR[$r]:-}
  [[ -n $REPLY ]] && return 0
  [[ -n $r ]] || { REPLY=$ZSE_REPO_COLOR_OTHER; return 0; }
  local -i h=0 i
  for ((i = 1; i <= ${#r}; i++)); do h=$(( (h * 31 + #r[i]) % 65521 )); done
  REPLY=${ZSE_REPO_COLOR_POOL[$(( h % ${#ZSE_REPO_COLOR_POOL} + 1 ))]}
}

# _z_new_cells_r COMMITS COMMENTS REVIEWS — REPLY: the NEW column (three
# slots `<glyph>NN `, blank for 0; ZSE_NEW_W cells).
_z_new_cells_r() {
  local out="" n
  local -i i
  for i in 1 2 3; do
    n=${@[i]:-0}
    ((n > 99)) && n=99
    if ((n > 0)); then out+="${ZSE_NEW_GLYPH[i]}${(l:2:: :)n} "; else out+="    "; fi
  done
  REPLY=$out
}

# _z_hex_bg_r RRGGBB PCT — REPLY: the SGR background (without ESC [ … m) of
# PCT % of the colour mixed into ZSE_TERM_BG.
_z_hex_bg_r() {
  local -a b=(${(s:;:)ZSE_TERM_BG}) c=($((16#${1[1,2]})) $((16#${1[3,4]})) $((16#${1[5,6]}))) out
  local i
  for i in 1 2 3; do out+=$((b[i] + (c[i] - b[i]) * $2 / 100)); done
  REPLY="48;2;${(j:;:)out}"
}

# _z_cut_r TEXT WIDTH — REPLY: TEXT cut to WIDTH cells, with `…` when cut
# (Nerd Font glyphs count as one cell, see _z_width_r).
_z_cut_r() {
  local t=$1
  _z_width_r "$t"
  if ((REPLY <= $2)); then REPLY=$t; return 0; fi
  while ((REPLY > $2 - 1)) && [[ -n $t ]]; do t=${t[1,-2]}; _z_width_r "$t"; done
  REPLY="${t%% #}…"
}

# _z_group USE_CASE — the picker group of a use case.
_z_group() {
  local g
  g=$(_z_color_type "$1")
  [[ -n $1 && -n ${ZSE_GROUP_LABEL[$g]:-} ]] && print -r -- "$g" || print -r -- other
}

# _z_tint NAME USE_CASE — SGR background for the session's picker row
# (shade 1 when none is stored yet); empty without a use case or RGB.
_z_tint() { _z_tint_r "$@"; [[ -n $REPLY ]] && print -r -- "$REPLY"; return 0; }
# _z_tint_r NAME USE_CASE — the same in REPLY (no subshell).
_z_tint_r() {
  _z_mix_r "$1" "$2" "$ZSE_TINT_PCT"
  [[ -n $REPLY ]] && REPLY="48;2;$REPLY"
  return 0
}

# _z_pick_width — the width of an fzf row: FZF_COLUMNS in a reload, else
# the terminal, minus the pointer gutter and the scrollbar.
_z_pick_width() {
  local w=${FZF_COLUMNS:-${COLUMNS:-$(tput cols 2>/dev/null)}}
  print -r -- $(( ${w:-100} - 3 ))
}

# Review states from the `zse-ci` pane (zse-ci.jq), with the markers that
# the pane also puts at the end of the tab name.
typeset -gA ZSE_REVIEW_MARK=(new '☐' submitted '☑' approved $'\U000f0e1e' closed '✗' merged $'\uf419')

# _z_review NAME — read ~/.cache/zse/activity/NAME.pr: sets REPLY (state),
# REPLY_LABEL, REPLY_SUMMARY and REPLY_AT (ISO UTC of the last poll).
# Returns 1 when there is no state.
_z_review() {
  emulate -L zsh
  local f="${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity/$1.pr" k v
  REPLY="" REPLY_LABEL="" REPLY_SUMMARY="" REPLY_AT="" REPLY_AUTHOR="" REPLY_BOT=""
  REPLY_HEAD="" REPLY_BASE="" REPLY_TICKET="" REPLY_NC="" REPLY_NM="" REPLY_NR="" REPLY_WAIT="" REPLY_BASEAT=""
  [[ -r $f ]] || return 1
  while IFS== read -r k v; do
    case $k in
      state) REPLY=$v ;;
      label) REPLY_LABEL=$v ;;
      summary) REPLY_SUMMARY=$v ;;
      at) REPLY_AT=$v ;;
      author) REPLY_AUTHOR=$v ;;
      bot) REPLY_BOT=$v ;;
      head) REPLY_HEAD=$v ;;
      base) REPLY_BASE=$v ;;
      ticket) REPLY_TICKET=$v ;;
      commits) REPLY_NC=$v ;;
      comments) REPLY_NM=$v ;;
      reviews) REPLY_NR=$v ;;
      wait_since) REPLY_WAIT=$v ;;
      base_at) REPLY_BASEAT=$v ;;
    esac
  done <"$f"
  # A state file from before the counts: read them from the summary
  # (`+2 <commit> | +4 <comment>`).
  if [[ -z $REPLY_NC && -n $REPLY_SUMMARY ]]; then
    setopt local_options extended_glob
    REPLY_NC=0 REPLY_NM=0 REPLY_NR=0
    [[ $REPLY_SUMMARY == (#b)*+([0-9]##)\ $'\uf417'* ]] && REPLY_NC=$match[1]
    [[ $REPLY_SUMMARY == (#b)*+([0-9]##)\ $'\uf41f'* ]] && REPLY_NM=$match[1]
    [[ $REPLY_SUMMARY == (#b)*+([0-9]##)\ $'\uf4af'* ]] && REPLY_NR=$match[1]
  fi
  # A bot PR: the robot after the name (`Alex 🤖`; older files have it
  # before).
  [[ $REPLY_AUTHOR == '🤖 '* ]] && REPLY_AUTHOR="${REPLY_AUTHOR#🤖 } 🤖"
  # A file from before the states: only `new=` and `summary=`.
  [[ -z $REPLY && -n $REPLY_SUMMARY ]] && REPLY=new
  [[ -n $REPLY ]]
}

# _z_review_badge NAME FG RUNNING — the review state text for the STATUS
# column (the icon is in its own column, _z_status_icon_r): `new` bold
# (`not reviewed`, `2 new commits · 1 new comment`), `commented` dim,
# `approved` green, `closed` / `merged` grey. A stopped session adds the age
# of the state (`· 2d`): zse-ci only runs in running sessions.
_z_review_badge() { _z_review_badge_r "$@"; print -rn -- "$REPLY"; }
# _z_review_badge_r NAME FG RUNNING — the same in REPLY (no subshell); the
# review state stays in REPLY_STATE and the REPLY_* of _z_review.
_z_review_badge_r() {
  emulate -L zsh
  REPLY_STATE=""
  _z_review "$1" || { REPLY=""; return 0; }
  local e=$'\e' st=$REPLY text="${REPLY_LABEL:-$REPLY}"
  REPLY_STATE=$st
  # Only the state word (roadmap #58); the counts are in the NEW column.
  # `new`: `re-review` after my approval or change request, `pending`
  # before my first review, else what is new, most important first:
  # `new commits`, `new review`, `new comments`.
  if [[ $st == new ]]; then
    case $REPLY_SUMMARY in
      re-review*) text=re-review ;;
      *)
        if [[ $REPLY_LABEL == pending || -z $REPLY_SUMMARY ]]; then text=pending
        elif ((${REPLY_NC:-0})); then text='new commits'
        elif ((${REPLY_NR:-0})); then text='new review'
        elif ((${REPLY_NM:-0})); then text='new comments'
        else text=new
        fi
        ;;
    esac
  fi
  case $text in
    'not reviewed') text=pending ;;
    'changes requested') text='chg requested' ;;
  esac
  _z_cut_r "$text" $ZSE_STATUS_W; text=$REPLY
  case $st in
    new) REPLY="${e}[1m${text}${e}[22m" ;;
    # Approved, then only comments: plain, no attention (zse-ci label).
    approved) [[ $text == 'new comments' ]] && REPLY=$text || REPLY="${e}[32m${text}${e}[39m" ;;
    submitted) REPLY="${e}[2m${text}${e}[22m" ;;
    *) REPLY="${e}[90m${text}${e}[39m" ;;
  esac
}

# ----- Stale sessions (roadmap #49) -----
#
# A session is stale when its work is done: review — the PR is merged or
# closed, or my latest review approves and nothing is new since; ticket —
# its PR is merged, or the Linear issue is completed or canceled; project —
# the Linear project is completed or canceled. Any session without activity
# for ZSE_IDLE_DAYS days is `idle`: a marker only, not stale. The picker
# reads ~/.cache/zse/stale/<name> only; _z_stale_refresh updates it in the
# background (GitHub after ZSE_STALE_TTL_GH s, Linear after
# ZSE_STALE_TTL_LIN s).
typeset -g ZSE_STALE_DIR="${ZSE_STALE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/stale}"
typeset -gi ZSE_IDLE_DAYS=${ZSE_IDLE_DAYS:-14}
typeset -gi ZSE_STALE_TTL_GH=${ZSE_STALE_TTL_GH:-3600}
typeset -gi ZSE_STALE_TTL_LIN=${ZSE_STALE_TTL_LIN:-21600}
# Done sessions (roadmap #93): the `done` marker (`zse done`) expires when
# the transcript is written more than ZSE_DONE_GRACE_MIN after it; a code
# session with its own worktree is done when its branch's PRs are merged or
# closed, the worktree is safe and the transcript is quiet for
# ZSE_DONE_QUIET_MIN; the zse agent kills a session that has been stopped
# and done for ZSE_DONE_KILL_DAYS (0: never).
typeset -gi ZSE_DONE_GRACE_MIN=${ZSE_DONE_GRACE_MIN:-10} ZSE_DONE_QUIET_MIN=${ZSE_DONE_QUIET_MIN:-120}
typeset -gi ZSE_DONE_KILL_DAYS=${ZSE_DONE_KILL_DAYS:-0}

# _z_done NAME — true when the session is done (#93). REPLY: `done` (the
# marker), `merged` or `closed` (the code rule); REPLY_WHY: the marker's
# reason or `its PR is merged`; REPLY_AT: since when (epoch s). Reads the
# registry, the stale cache and the transcript's mtime only. ZSE_NOW: a
# fixed clock (tests).
_z_done() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  zmodload -F zsh/stat b:zstat
  local n=$1 at uc wt gh safe
  local -i now=${ZSE_NOW:-$EPOCHSECONDS} cm=0 t=0
  local -a m
  REPLY_WHY="" REPLY_AT=0
  # Cheap checks first (the picker calls this for every row); the
  # transcript's mtime only when a marker or a done PR is there.
  _z_rg "$n" done_at; at=$REPLY
  if [[ $at == <-> ]]; then
    _z_conv_file_r "$n"
    [[ -n $REPLY ]] && zstat -A m +mtime -- "$REPLY" 2>/dev/null && cm=$m[1]
    if ((cm <= at + ZSE_DONE_GRACE_MIN * 60)); then
      _z_rg "$n" done_reason
      REPLY_WHY=${REPLY:-finished} REPLY=done REPLY_AT=$at
      return 0
    fi
  fi
  _z_rg "$n" use_case; uc=$REPLY
  _z_rg "$n" wt; wt=$REPLY
  REPLY=""
  [[ $uc == code && -n $wt ]] || return 1
  _z_sg "$n" gh; gh=$REPLY
  _z_sg "$n" wt_safe; safe=$REPLY
  _z_sg "$n" gh_done_at; [[ $REPLY == <-> ]] && t=$REPLY
  REPLY=""
  [[ $gh == (merged|closed) && $safe == 1 ]] || return 1
  if ((cm == 0)); then
    _z_conv_file_r "$n"
    [[ -n $REPLY ]] && zstat -A m +mtime -- "$REPLY" 2>/dev/null && cm=$m[1]
    REPLY=""
  fi
  ((ZSE_DONE_QUIET_MIN > 0 && now - cm >= ZSE_DONE_QUIET_MIN * 60)) || return 1
  REPLY=$gh REPLY_WHY="its PR is $gh" REPLY_AT=$((t > cm ? t : cm))
  return 0
}

# _z_done_reason_r — REPLY (after a true _z_done) as the stale reason.
_z_done_reason_r() {
  case $REPLY in
    done) REPLY="✓ done: $REPLY_WHY" ;;
    merged) REPLY='✓ merged' ;;
    closed) REPLY='⊘ closed' ;;
  esac
}

# zse done [--undo] [NAME] [REASON] — mark a session as done (#93): Claude
# runs it when the session's task is finished. NAME defaults to the current
# zse session; the first word counts as NAME only when it is a registered
# session. REASON: one line, at most 60 characters (default `finished`).
# --undo removes the marker.
_zse_done() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local undo="" name reason
  [[ ${1:-} == --undo ]] && { undo=1; shift; }
  if [[ -n ${1:-} && -r $ZSE_STATE_DIR/$1 ]]; then
    name=$1
    shift
  else
    name=${ZELLIJ_SESSION_NAME:-}
  fi
  if [[ -z $name || ! -r $ZSE_STATE_DIR/$name ]]; then
    _z_err "usage: zse done [--undo] [NAME] [REASON] (NAME: a registered session; default the current zse session)."
    return 2
  fi
  local f=$ZSE_STATE_DIR/$name rest
  rest=$(grep -v -E '^(done_at|done_reason)=' "$f")
  if [[ -n $undo ]]; then
    { [[ -n $rest ]] && print -r -- "$rest"; } >"$f"
    unset ZSE_REG_LOADED
    _z_ok "'$name' is no longer marked done."
  else
    reason=${${*//[$'\t\n\r']/ }:-finished}
    reason=${reason[1,60]}
    { [[ -n $rest ]] && print -r -- "$rest"
      print -r -- "done_at=${ZSE_NOW:-$EPOCHSECONDS}"
      print -r -- "done_reason=$reason"; } >"$f"
    unset ZSE_REG_LOADED
    _z_log info done "$name: $reason"
    _z_ok "'$name' is marked done: $reason"
  fi
  _z_stale_notify
  return 0
}

# _z_stale_get NAME KEY — a value from the stale cache of NAME.
_z_stale_get() { _z_sg "$@" && print -r -- "$REPLY"; }
# _z_sg NAME KEY — the same in REPLY (no subshell).
_z_sg() {
  local f="$ZSE_STALE_DIR/$1" k v
  REPLY=""
  [[ -r $f ]] || return 1
  while IFS== read -r k v; do
    [[ $k == $2 ]] && { REPLY=$v; return 0; }
  done <"$f"
  return 1
}

# _z_stale_set NAME KEY VALUE [KEY VALUE...] — update the stale cache of NAME.
_z_stale_set() {
  emulate -L zsh
  local f="$ZSE_STALE_DIR/$1" k v
  shift
  mkdir -p "$ZSE_STALE_DIR"
  local -A kv
  if [[ -r $f ]]; then
    while IFS== read -r k v; do kv[$k]=$v; done <"$f"
  fi
  while (($# >= 2)); do kv[$1]=$2; shift 2; done
  for k v in ${(kv)kv}; do print -r -- "$k=$v"; done >"$f.$$" && mv "$f.$$" "$f"
}

# A ticket or project is stale by its Linear state; its merged PR counts
# only when the Linear state is unknown.
# _z_stale NAME — sets REPLY to the reason (`✓ merged`, `⊘ closed`,
# `✓ approved`, `✓ done`, `⊘ canceled`) and returns 0 when the session is
# stale; sets REPLY to `idle <n>d` and returns 2 when it is idle; else 1.
_z_stale() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  zmodload -F zsh/stat b:zstat
  local n=$1 uc gh lin rs
  _z_rg "$n" use_case; uc=$REPLY
  _z_sg "$n" gh; gh=$REPLY
  _z_sg "$n" lin; lin=$REPLY
  REPLY=""
  if _z_done "$n"; then
    _z_done_reason_r
    return 0
  fi
  case $uc in
    review*)
      _z_review "$n"
      rs=$REPLY
      if [[ $rs == merged || $gh == merged ]]; then REPLY='✓ merged'; return 0; fi
      if [[ $rs == closed || $gh == closed ]]; then REPLY='⊘ closed'; return 0; fi
      # Approved, then new comments (zse-ci label): not stale yet.
      if [[ $rs == approved && $REPLY_LABEL != 'new comments' ]]; then REPLY='✓ approved'; return 0; fi
      ;;
    ticket | project)
      # Linear decides: a merged PR is not the end of a ticket that has
      # more work (#93 fix). It counts only when Linear cannot be read.
      if [[ $lin == completed ]]; then REPLY='✓ done'; return 0; fi
      if [[ $lin == canceled ]]; then REPLY='⊘ canceled'; return 0; fi
      if [[ $gh == merged && ( -z $lin || $lin == unknown ) ]]; then REPLY='✓ merged'; return 0; fi
      ;;
  esac
  # Idle: the newest of the last start and the conversation's last write.
  local -i t=0
  local started conv
  local -a m
  _z_rg "$n" last_started; started=$REPLY
  [[ -n $started ]] && TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$started" 2>/dev/null
  _z_conv_file_r "$n"; conv=$REPLY
  REPLY=""
  [[ -n $conv ]] && zstat -A m +mtime -- "$conv" 2>/dev/null && ((m[1] > t)) && t=$m[1]
  if ((t > 0 && EPOCHSECONDS - t >= ZSE_IDLE_DAYS * 86400)); then
    REPLY="idle $(((EPOCHSECONDS - t) / 86400))d"
    return 2
  fi
  return 1
}

# _z_stale_refresh — update the stale cache entries older than their TTL:
# one GraphQL call for all PR states (reviews: the PR; tickets: my PRs that
# name the ticket ID in their branch, title or body, in any repo (#93); code
# sessions with their own worktree: the PRs of the worktree's branch, and
# whether the worktree is safe to remove), one `claude -p` call for all
# Linear issues and projects. It also removes expired `done` markers. Then
# reload the picker's sessions view. One run at a time.
_z_stale_refresh() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime p:EPOCHSECONDS
  mkdir -p "$ZSE_STALE_DIR"
  local lock="$ZSE_STALE_DIR/.lock"
  rm -rf "$lock"(N/mm+10)
  mkdir "$lock" 2>/dev/null || return 0
  {
    local n uc at url root wt branch remote o r id slug q="" line k v ids="{}"
    local -i i=0
    local -A alias_of
    local -a lin_in lin_of code_of
    for n in $(_z_reg_names); do
      uc=$(_z_reg_get "$n" use_case 2>/dev/null)
      # An expired `done` marker (the session went on) goes.
      at=$(_z_reg_get "$n" done_at 2>/dev/null)
      if [[ $at == <-> ]] && ! _z_done "$n"; then
        local rest
        rest=$(grep -v -E '^(done_at|done_reason)=' "$(_z_reg_file "$n")")
        { [[ -n $rest ]] && print -r -- "$rest"; } >"$(_z_reg_file "$n")"
        unset ZSE_REG_LOADED
      fi
      at=$(_z_stale_get "$n" gh_at)
      if ((EPOCHSECONDS - ${at:-0} >= ZSE_STALE_TTL_GH)); then
        case $uc in
          review*)
            url=$(_z_reg_get "$n" url 2>/dev/null)
            if [[ $url == https://github.com/*/*/pull/<-> ]]; then
              q+="p$i: resource(url: \"$url\") { ... on PullRequest { state isDraft closedAt } } "
              alias_of[p$i]=$n
              ((i++))
            fi
            ;;
          ticket)
            # By ticket ID, not by the start dir's branch: the session may
            # start in another worktree or repo (#89, #93).
            id=$(_z_reg_get "$n" ticket 2>/dev/null)
            if [[ $id == [A-Za-z0-9]##-<-> ]]; then
              q+="p$i: search(query: \"is:pr author:@me $id\", type: ISSUE, first: 20) { nodes { ... on PullRequest { state mergedAt closedAt headRefName title body } } } "
              alias_of[p$i]=$n
              ids=$(${ZSE_JQ:-jq} -c --arg k "p$i" --arg v "$id" '. + {($k): $v}' <<<"$ids")
              ((i++))
            fi
            ;;
          code)
            # A code session with its own worktree (#90): the PRs of the
            # worktree's current branch.
            wt=$(_z_reg_get "$n" wt 2>/dev/null)
            root=$(_z_main_root "$(_z_reg_get "$n" dir 2>/dev/null || print /nonexistent)")
            if [[ -n $wt && -n $root && -d $root/.claude/worktrees/$wt ]]; then
              branch=$(git -C "$root/.claude/worktrees/$wt" symbolic-ref --short -q HEAD 2>/dev/null)
              remote=$(git -C "$root" remote get-url origin 2>/dev/null)
              remote=${${remote%.git}#*github.com[:/]}
              o=${remote%%/*} r=${remote#*/}
              if [[ -n $branch && -n $o && -n $r && $o != $r ]]; then
                q+="p$i: repository(owner: \"$o\", name: \"$r\") { pullRequests(headRefName: \"$branch\", first: 10) { nodes { state mergedAt closedAt } } } "
                alias_of[p$i]=$n
                code_of[i+1]="$root/.claude/worktrees/$wt"
                ((i++))
              else
                _z_stale_set "$n" gh none gh_at "$EPOCHSECONDS" gh_done_at 0 wt_safe 0
              fi
            fi
            ;;
        esac
      fi
      at=$(_z_stale_get "$n" lin_at)
      if ((EPOCHSECONDS - ${at:-0} >= ZSE_STALE_TTL_LIN)); then
        case $uc in
          ticket)
            id=$(_z_reg_get "$n" ticket 2>/dev/null)
            # A session whose start could not read the title gets it now.
            if [[ -n $id && -z $(_z_reg_get "$n" title 2>/dev/null) ]]; then
              lin_in+=("issue-title $id") lin_of+=("$n")
            elif [[ -n $id ]]; then
              lin_in+=("issue $id") lin_of+=("$n")
            fi
            ;;
          project)
            id=$(_z_reg_get "$n" lproj 2>/dev/null)
            slug=$(_z_reg_get "$n" slug 2>/dev/null)
            if [[ -n $id ]]; then lin_in+=("project-id $id") lin_of+=("$n")
            elif [[ -n $slug ]]; then lin_in+=("project ${slug//-/ }") lin_of+=("$n")
            fi
            ;;
        esac
      fi
    done
    if [[ -n $q ]]; then
      # gh_done_at: when the PR was merged or closed (epoch s; 0: open), for
      # the close row of #79.
      # PR lists (tickets, code sessions): open while one PR is open, else
      # merged when one is merged, else closed; none without a PR.
      local done_at safe
      while IFS=$'\t' read -r k v done_at; do
        [[ -n ${alias_of[$k]:-} ]] || continue
        safe=0
        if [[ -n ${code_of[${k#p}+1]:-} && $v == (merged|closed) ]]; then
          _z_worktree_safe "${code_of[${k#p}+1]}" >/dev/null && safe=1
        fi
        _z_stale_set "${alias_of[$k]}" gh "$v" gh_at "$EPOCHSECONDS" gh_done_at "${done_at:-0}" wt_safe $safe
      done < <(${ZSE_GH:-gh} api graphql -f query="query { $q}" 2>/dev/null | ${ZSE_JQ:-jq} -r --argjson ids "$ids" '
        def epoch: if type == "string" then (sub("\\.[0-9]+Z$"; "Z") | try fromdate catch 0) else 0 end;
        def agg: [.[] | select(.state != null)] as $p
          | ($p | map(.state)) as $s
          | (if ($s | length) == 0 then "none" elif ($s | index("OPEN")) then "open"
             elif ($s | index("MERGED")) then "merged" else "closed" end) as $st
          | [$st, (if $st == "merged" or $st == "closed" then ([$p[] | (.mergedAt // .closedAt) | epoch] | max // 0) else 0 end)];
        .data // {} | to_entries[] | select(.value != null) | .key as $k
        | if .value.state then
            [$k, (if .value.isDraft == true and .value.state == "OPEN" then "draft" else (.value.state | ascii_downcase) end),
             (.value.closedAt | epoch)]
          elif .value.pullRequests then [$k] + (.value.pullRequests.nodes | agg)
          elif .value.nodes then
            ($ids[$k] // "" | ascii_downcase) as $id
            | [$k] + ([.value.nodes[] | select($id != "" and (((.headRefName // "") + " " + (.title // "") + " " + (.body // "")) | ascii_downcase | test("(^|[^a-z0-9])" + $id + "($|[^0-9])")))] | agg)
          else empty end
        | @tsv')
    fi
    if (($#lin_in)); then
      local answer
      answer=$(_z_claude_p "mcp__claude_ai_Linear__get_issue mcp__claude_ai_Linear__get_project mcp__claude_ai_Linear__list_projects" \
        "Look up each line below in Linear: \`issue <ID>\` and \`issue-title <ID>\` with get_issue; \`project-id <ID>\` with get_project; \`project <words>\` with list_projects (query: the words). Reply with one line per input line, in the same order and nothing else: the input line, a tab, the status type in lower case, for an \`issue-title <ID>\` line a tab and the issue title, and for a \`project <words>\` line a tab and the project ID. Status type: for an issue its state type (triage, backlog, unstarted, started, completed, canceled), for a project its status type (backlog, planned, started, paused, completed, canceled). For \`project <words>\`, use the project only when exactly one project matches the words; else reply unknown and no ID. Reply unknown when you cannot read it.
$(print -rl -- $lin_in)")
      local pid
      for line in ${(f)answer}; do
        [[ $line == *$'\t'* ]] || continue
        k=${line%%$'\t'*} v=${line#*$'\t'}
        pid=""
        [[ $v == *$'\t'* ]] && pid=${v#*$'\t'} v=${v%%$'\t'*}
        v=${v:l}
        i=${lin_in[(ie)$k]}
        ((i <= $#lin_in)) || continue
        _z_stale_set "${lin_of[i]}" lin "${v//[^a-z]/}" lin_at "$EPOCHSECONDS"
        [[ $k == 'project '* && -n ${pid//[^A-Za-z0-9-]/} ]] && _z_reg_set "${lin_of[i]}" lproj "${pid//[^A-Za-z0-9-]/}"
        [[ $k == 'issue-title '* && -n ${pid//[[:space:]]/} ]] && _z_reg_set "${lin_of[i]}" title "${pid//[$'\t\r']/ }"
      done
    fi
  } always {
    rmdir "$lock" 2>/dev/null
  }
  _z_stale_notify
}

# _z_stale_notify — reload the picker's sessions view (no-op without one).
_z_stale_notify() {
  [[ -n ${ZSE_FZF_SOCK:-} && -S $ZSE_FZF_SOCK ]] || return 0
  curl -s --max-time 2 --unix-socket "$ZSE_FZF_SOCK" -X POST http://localhost \
    -d "transform:$ZSE_ZCALL _z_stale_on_update" >/dev/null 2>&1
}
_z_stale_on_update() {
  [[ $FZF_PROMPT == requests* ]] || print -r -- "reload($ZSE_ZCALL _z_pick_lines --cached)"
}

# _z_activity_refresh — the background half of the picker: one full
# `claude agents` load (it writes the cache), then a reload of the sessions
# view when the activity changed.
_z_activity_refresh() {
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity/agents.json" old=""
  [[ -r $cache ]] && old=$(<"$cache")
  _z_activity_load
  [[ -r $cache && $(<"$cache") != "$old" ]] || return 0
  # fzf may still be starting: wait up to 2 s for its socket.
  local -i i
  for i in {1..20}; do
    [[ -z ${ZSE_FZF_SOCK:-} || -S $ZSE_FZF_SOCK ]] && break
    sleep 0.1
  done
  _z_stale_notify
  return 0
}

# _z_pick_lines — one tab-separated line per session for fzf: the name
# (hidden, for the action), then the display: activity, type icon in the
# type colour, name, state, age, new-on-PR badge, agents, title, on a
# background tinted with the session's shade. Sessions are grouped by type
# (ZSE_GROUPS); a separator line heads each group (key `zse:sep:<group>`,
# see ZSE_SEP).
# Inside a group: running first (busy, waiting, idle or exited), then stopped;
# newest first.
_z_pick_lines() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  # --cached: only cached data (the last `claude agents` result); the picker
  # shows this at once and reloads when the background refresh is done.
  _z_activity_load ${1:-}
  # One read of the registry and one glob for the transcripts (_z_stale).
  _z_reg_load
  local ZSE_CONV_MAP=1
  # Hibernation (#79): what the agent would stop, news, the close row.
  _z_hib_view
  local -A live
  local l
  for l in ${(f)"$(zellij list-sessions --no-formatting --short 2>/dev/null)"}; do
    live[$l]=1
  done
  local n uc st act sort badge agents title fg bg icon age started g
  local head plain row bar agec agefg actcol u sicon rh rb rt ro rr rs stw au tk rc nm agefrom
  local -i tmax
  # SH requests in your shift (the requests cache): PR URL → oldest request.
  local -A shurl shat
  local -a shl
  shl=(${(f)"$(${ZSE_JQ:-jq} -r '[.[] | select(.group == "sh")] | group_by(.url)[] | "\(.[0].url)\t\(map(.at) | min)"' \
    "$ZSE_REQ_DIR/slack.json" 2>/dev/null)"})
  for l in $shl; do shurl[${l%%$'\t'*}]=${l#*$'\t'}; done
  local -i width=$(_z_pick_width) rest namew=0 badgew=0 authw=0 tkw=0 needs done
  local -A badges sorts authors bots news trees tickets stales ucs states newc waits
  local -a rows prs
  local -A order=(busy 1 waiting 2 idle 3 exited 3 '?' 4)
  local -a names=($(_z_reg_names) ${(k)live})
  local e=$'\e'
  names=(${(u)names})
  # Pass 1: the review badges and sort keys; the name and badge columns get
  # the width of their widest value.
  for n in $names; do
    _z_rg "$n" use_case; uc=$REPLY; ucs[$n]=$uc
    if [[ -n ${live[$n]:-} ]]; then
      st=running act=${ZSE_ACT[$n]:-?}
      sort=${order[$act]}
    else
      st=stopped act=""
      sort=5
    fi
    _z_sgr_r "$n" "$uc"
    _z_review_badge_r "$n" "$REPLY" "$st"; badge=$REPLY
    # Reviews that need attention first in their group, closed / merged last.
    case $REPLY_STATE in
      new) sort=0 ;;
      closed | merged) sort=6 ;;
    esac
    # Stale sessions last in their group, with the name struck through; the
    # reason in the badge column when the review badge does not say it.
    _z_stale "$n"
    case $? in
      0) stales[$n]=1 sort=7; [[ $uc == review* && -n $badge ]] || { _z_cut_r "$REPLY" $ZSE_STATUS_W; badge="${e}[90m$REPLY${e}[39m"; } ;;
      2) [[ -n $badge ]] || { _z_cut_r "$REPLY" $ZSE_STATUS_W; badge="${e}[90m$REPLY${e}[39m"; } ;;
    esac
    # Hibernation (#79): a session the agent stopped shows `⏾ <reason>
    # <age>` (news of the watch instead, bold; a review's own `new` badge
    # stays); a running one it would stop (dry mode) `⏾? <reason>`, but not
    # for the idle rule: STATE already says idle, STATUS stays as it is (the
    # preview names the dry-run stop).
    if [[ $st == stopped ]]; then
      if [[ -n ${ZSE_HIB_NEWS[$n]:-} && $REPLY_STATE != new ]]; then
        _z_cut_r "⏾ ${ZSE_HIB_NEWS[$n]}" $ZSE_STATUS_W; badge="${e}[1m$REPLY${e}[22m" sort=0
      elif [[ $REPLY_STATE != (new|merged|closed) ]]; then
        # A merged or closed review keeps its own badge.
        _z_rg "$n" hib_reason
        if [[ -n $REPLY ]]; then
          rs=$REPLY
          _z_rg "$n" hib_at; _z_age_r "$REPLY"
          _z_cut_r "⏾ $rs $REPLY" $ZSE_STATUS_W; badge="${e}[90m$REPLY${e}[39m"
        fi
      fi
    elif [[ -n ${ZSE_HIB_WOULD[$n]:-} && ${ZSE_HIB_WOULD[$n]} != idle ]]; then
      _z_cut_r "⏾? ${ZSE_HIB_WOULD[$n]}" $ZSE_STATUS_W; badge="${e}[90m$REPLY${e}[39m"
    fi
    # SH review sessions first in reviews.
    if [[ $uc == review ]]; then
      _z_rg "$n" url; u=$REPLY
      [[ -n $u && -n ${shurl[$u]:-} && -z ${stales[$n]:-} ]] && shat[$n]=${shurl[$u]} sort=-1
    fi
    _z_review "$n" # REPLY_* again for the groups below
    badges[$n]=$badge sorts[$n]=$sort states[$n]=$REPLY
    # Approved, then only comments: not done (no grey), no attention.
    [[ $REPLY == approved && $REPLY_LABEL == 'new comments' ]] && states[$n]=approved+
    newc[$n]="${REPLY_NC:-0} ${REPLY_NM:-0} ${REPLY_NR:-0}" waits[$n]=$REPLY_WAIT
    # A review that needs me: the whole row bold.
    [[ $REPLY == new && -z ${stales[$n]:-} ]] && news[$n]=1
    # The PR author in the AUTHOR column: `Sam`; a bot PR: `Alex 🤖`
    # in italics. (C): state files from before the capitals.
    [[ ${REPLY_AUTHOR:l} == ${ZSE_BOT_NAME:l} ]] && REPLY_AUTHOR="$ZSE_BOT_NAME 🤖" REPLY_BOT=1
    [[ -n $REPLY_AUTHOR ]] && authors[$n]=${(C)REPLY_AUTHOR}
    [[ -n $REPLY_BOT ]] && bots[$n]=1
    # The ticket ID: a review's ticket (the group below may replace it), a
    # ticket session's ID from its name.
    [[ -n $REPLY_TICKET ]] && tickets[$n]=$REPLY_TICKET
    [[ $uc == ticket && $n == (#b)*-([A-Z](#c2,6)-[0-9](#c3,))(-*|) ]] && tickets[$n]=$match[1]
    # Review sessions: stacks and ticket groups (pr_groups, below); one jq
    # call for all of them.
    if [[ $uc == review ]]; then
      rh=$REPLY_HEAD rb=$REPLY_BASE rt=$REPLY_TICKET
      _z_rg "$n" owner; ro=$REPLY
      _z_rg "$n" repo; rr=$REPLY
      _z_rg "$n" last_started; rs=$REPLY
      prs+=("$(_z_json_str "$n")	$(_z_json_str "$ro/$rr")	$(_z_json_str "$rh")	$(_z_json_str "$rb")	$(_z_json_str "$rt")	$sort	$(_z_json_str "$rs")")
    fi
    plain=${badge//$e\[[0-9;]#m/}
    ((${(m)#plain} > badgew)) && badgew=${(m)#plain}
  done
  # Review sessions in group order: the position becomes the sort key, with
  # the stack prefix before the name and the ticket ID before the title.
  if (($#prs)); then
    local pn pos tr tg
    while IFS=$'\t' read -r pn pos tr tg; do
      sorts[$pn]=$pos
      [[ $tr != . ]] && trees[$pn]=$tr
      [[ $tg != . ]] && tickets[$pn]=$tg
    done < <(print -rl -- $prs | ${ZSE_JQ:-jq} -Rrs "$ZSE_GROUP_JQ"'
      [split("\n")[] | select(. != "") | split("\t") | map(fromjson? // .)
       | {url: .[0], repo: .[1], head: .[2], base: .[3], ticket: .[4], g: (.[5] | tonumber),
          at: (0 - (.[6] | try fromdate catch 0))}]
      | pr_groups | to_entries[]
      | [.value.url, .key, (if .value.tree == "" then "." else .value.tree end),
         (if .value.tshow == "" then "." else .value.tshow end)] | @tsv' 2>/dev/null)
  fi
  for n in $names; do
    l="${trees[$n]:-}$n"
    ((${(m)#l} > namew)) && namew=${(m)#l}
    _z_width_r "${authors[$n]:-}"
    ((REPLY > authw)) && authw=$REPLY
    ((${#tickets[$n]} > tkw)) && tkw=${#tickets[$n]}
  done
  # STATUS has a fixed width (roadmap #56); a column is at least as wide as
  # its header.
  ((badgew)) && badgew=$ZSE_STATUS_W
  ((namew < 7)) && namew=7
  ((authw && authw < 6)) && authw=6
  ((tkw && tkw < 6)) && tkw=6
  for n in $names; do
    uc=${ucs[$n]}
    if [[ -n ${live[$n]:-} ]]; then
      st=running act=${ZSE_ACT[$n]:-?}
    else
      st=stopped act=""
    fi
    badge=${badges[$n]} sort=${sorts[$n]}
    agents=${ZSE_AGENTS[$n]:-0}
    _z_rg "$n" title; title=$REPLY
    [[ -z $title ]] && { _z_rg "$n" url; title=$REPLY; }
    _z_sgr_r "$n" "$uc"; fg=$REPLY
    icon=${ZSE_ICON[$uc]:-·}
    _z_rg "$n" last_started; started=$REPLY
    _z_age_r "$started"; age=$REPLY
    # A review: how long the author waits for me (roadmap #58); `—` when I
    # reviewed and nothing is new. State files without the wait keep the
    # session age.
    agefrom=$started
    if [[ $uc == review ]]; then
      if [[ -n ${waits[$n]:-} ]]; then
        agefrom=${waits[$n]}; _z_age_r "$agefrom"; age=$REPLY
      elif [[ -n ${states[$n]:-} && ${states[$n]} != new ]]; then
        age='—'
      fi
    fi
    # Same as _z_group (inline: no subshell per row); oncall joins shift.
    g=${${${uc:-code}/#code-resume/code}/#oncall/shift}
    [[ -n $uc && -n ${ZSE_GROUP_LABEL[$g]:-} ]] || g=other
    # Only foreground / weight resets inside the row: a full reset would
    # end the background before the padding.
    l=${trees[$n]:-}
    # The status icon (grey on a stale row); other use cases keep their icon.
    if _z_status_icon_r "$n" "$uc" "${stales[$n]:-}"; then
      icon=$REPLY
    else
      icon="${e}[${fg}m${icon}${e}[39m"
    fi
    # SH review sessions: the red bar in the first cell, and the age of the
    # SH request. Other rows: a blank cell, so all columns line up.
    bar=" " agec=""
    # The shift session: the red SH bar while one of its roles is yours;
    # the on-call session: while you are on call.
    if { [[ $uc == shift ]] && _z_shift_mine; } || { [[ $uc == oncall ]] && _z_oncall_mine; }; then
      _z_hex_fg_r ${ZSE_REQ_TIER_COLOR[sh]}; bar="${REPLY}▊${e}[39m"
    fi
    if [[ -n ${shat[$n]:-} ]]; then
      _z_hex_fg_r ${ZSE_REQ_TIER_COLOR[sh]}; bar="${REPLY}▊${e}[39m"
      _z_age_r "${shat[$n]}"; age=$REPLY
      ((REPLY_SECS > ZSE_REQ_SH_LATE)) && agec=${ZSE_REQ_COLOR[sh]} || { ((REPLY_SECS > ZSE_REQ_SH_WARN)) && agec=ffff5f; }
    fi
    # The activity icon and the STATE word: running / input needed / idle /
    # stopped.
    if [[ $st == stopped ]]; then
      _z_hex_fg_r $ZSE_STOP_COLOR; actcol="${REPLY}${ZSE_STOP_ICON}${e}[39m" stw=stopped
    else
      _z_hex_fg_r ${ZSE_ACT_COLOR[$act]:-8a8a8a}; actcol="${REPLY}${ZSE_ACT_ICON[$act]:-·}${e}[39m"
      stw=${ZSE_ACT_WORD[$act]:-running}
    fi
    # Attention (roadmap #56): a row needs you when its review has something
    # new, its Claude waits for input, or its ticket / project is in
    # progress. Done: approved, merged, closed or stale.
    needs=0 done=0
    if [[ -z ${stales[$n]:-} ]]; then
      [[ $uc == review* && ${states[$n]} == new ]] && needs=1
      [[ $st == running && $act == waiting ]] && needs=1
      if [[ $uc == (ticket|project) ]]; then _z_sg "$n" lin; [[ $REPLY == started ]] && needs=1; fi
    fi
    [[ -n ${stales[$n]:-} || ${states[$n]} == (approved|merged|closed) ]] && done=1 needs=0
    # A row that needs you: an amber bar (SH rows keep their red bar) and
    # bold text. No row background: fzf would keep it on the current row
    # and hide the cursor line (bg+).
    if ((needs)); then
      if [[ -z ${shat[$n]:-} ]]; then _z_hex_fg_r $ZSE_ATT_COLOR; bar="${REPLY}▊${e}[39m"; fi
      # The age of a row that needs you (SH rows keep their own limits).
      if [[ -z ${shat[$n]:-} ]]; then
        _z_age_r "$agefrom"
        ((REPLY_SECS > ZSE_AGE_LATE)) && agec=ff5f5f || { ((REPLY_SECS > ZSE_AGE_WARN)) && agec=ffff5f; }
      fi
    fi
    agefg=""
    [[ -n $agec ]] && { _z_hex_fg_r $agec; agefg=$REPLY; }
    # The repo colour: the repo part of a review's name (`infra-7812`) and
    # the ticket ID.
    _z_rg "$n" repo; rr=$REPLY rc=""
    if [[ -n $rr ]]; then _z_repo_color_r "$rr"; _z_hex_fg_r $REPLY; rc=$REPLY; fi
    nm=$n
    [[ -n $rc && -z ${stales[$n]:-} && $n == (#b)([^-]##-)([^-]##-[0-9]##)(*) ]] \
      && nm="$match[1]${rc}$match[2]${e}[39m$match[3]"
    # The title without the ticket ID (it has its own column).
    tk=${tickets[$n]:-}
    if [[ -n $tk ]]; then
      title=${title//\[$tk\] /}
      title=${title#$tk: }
      title=${title#$tk · }
      title=${title#$tk }
    fi
    # [bar][icon] STATUS  SESSION  AUTHOR  TICKET  [activity] STATE  AGE  TITLE
    head="${bar}${icon} "
    if ((badgew)); then
      plain=${badge//$e\[[0-9;]#m/}
      _z_width_r "$plain"
      head+="${badge}${(l:badgew - REPLY:: :)}  "
      # NEW: only for a review that has something new (dim when done).
      if [[ $uc == review* && ${states[$n]:-} == (new|approved+) ]]; then
        _z_new_cells_r ${=newc[$n]}
        head+="$REPLY  "
      else
        head+="${(l:ZSE_NEW_W:: :)}  "
      fi
    fi
    head+="${l:+${e}[2m$l${e}[22m}${stales[$n]:+${e}[9m}$nm${stales[$n]:+${e}[29m}${(l:namew - ${(m)#l} - ${(m)#n}:: :)}"
    if ((authw)); then
      au=${authors[$n]:-}
      [[ -n $au && -n ${bots[$n]:-} ]] && au="${e}[3m${au}${e}[23m"
      _z_width_r "${authors[$n]:-}"
      head+="  ${au}${(l:authw - REPLY:: :)}"
    fi
    ((tkw)) && head+="  ${tk:+${rc}${tk}${rc:+${e}[39m}}${(l:tkw - ${#tk}:: :)}"
    [[ $stw == 'input needed' ]] && stw="${e}[1m${stw}${e}[22m" plain=$stw || plain=$stw
    plain=${plain//$e\[[0-9;]#m/}
    head+="  ${actcol} ${stw}${(l:13 - ${#plain}:: :)} ${agefg}${(l:4:: :)age}${agec:+${e}[39m}"
    ((agents)) && head+="  [$agents agents]"
    plain=${head//$e\[[0-9;]#m/}
    _z_width_r "$plain"
    rest=$((width - REPLY - 2))
    # TITLE: at most ZSE_TITLE_PCT % of the width, cut with `…`.
    tmax=$(( width * ZSE_TITLE_PCT / 100 ))
    ((rest > tmax)) && rest=$tmax
    ((rest > 0 && ${(m)#title} > rest)) && title="${title[1,rest-1]}…"
    ((rest > 0)) && head+="  ${e}[2m${title[1,rest]}${e}[22m"
    plain=${head//$e\[[0-9;]#m/}
    _z_width_r "$plain"
    rest=$((width - REPLY))
    ((rest > 0)) && head+=${(l:rest:: :)}
    # A done row: grey text on the plain background (readable, no dim). A
    # stopped session: the whole row dimmed (keep dim through the parts
    # that end their own dim or bold).
    if ((done)); then
      _z_hex_fg_r $ZSE_DONE_COLOR
      head=${head//$e\[39m/$REPLY}
      head=${head//$e\[2m/}
      head="${REPLY}${head}${e}[39m"
    elif [[ $st != stopped && -n ${news[$n]:-} ]]; then
      # A review that needs me: the whole row bold (a dim part ends with
      # 22, which also ends bold: turn bold on again after it).
      head=${head//$e\[22m/${e}[22;1m}
      head=${head//;22m/;22;1m}
      head="${e}[1m${head}${e}[22m"
    elif [[ $st == stopped ]]; then
      head=${head//$e\[22m/}
      head=${head//;22m/m}
      head=${head//;22;/;}
      head="${e}[2m${head}${e}[22m"
    fi
    row=$head
    rows+=("${ZSE_GROUPS[(ie)$g]} $sort ${started:-0}	$n	$row")
  done
  # Column header (fzf --header-lines=1: fixed, not selectable)
  head="   "
  ((badgew)) && head+="${(r:badgew:: :):-STATUS}  ${(r:ZSE_NEW_W:: :):-NEW}  "
  head+="${(r:namew:: :):-SESSION}"
  ((authw)) && head+="  ${(r:authw:: :):-AUTHOR}"
  ((tkw)) && head+="  ${(r:tkw:: :):-TICKET}"
  head+="    ${(r:13:: :):-STATE} ${(l:4:: :):-AGE}"
  print -r -- "	${e}[2m${head}  TITLE${e}[22m"
  # The close row of #79 (sessions whose PR is merged or closed) on top.
  _z_hib_close_row
  (($#rows)) || return 0
  # Rows are "group activity last_started<TAB>name<TAB>display": sort by
  # group, activity, then newest first; drop the sort key; a separator
  # before each group.
  local last="" gi label line
  for line in ${(f)"$(print -rl -- $rows | sort -k1,1n -k2,2n -k3,3r)"}; do
    gi=${line%% *}
    if [[ $gi != $last ]]; then
      g=${ZSE_GROUPS[gi]} label="${ZSE_ICON[$g]:+${ZSE_ICON[$g]} }${ZSE_GROUP_LABEL[$g]} "
      _z_width_r "$label"
      rest=$((width - REPLY))
      ((rest > 0)) && label+=${(l:rest::─:)}
      print -r -- "${ZSE_SEP}${g}	${e}[38;5;${ZSE_COLOR[$g]:-245}m${label}${e}[0m"
      last=$gi
    fi
    print -r -- "${line#*	}"
  done
}

# _z_json_str TEXT — TEXT as a JSON string (for one jq call over many rows).
_z_json_str() {
  local t=${1//\\/\\\\}
  t=${t//\"/\\\"}
  t=${t//$'\t'/ }
  print -rn -- "\"${t//$'\n'/ }\""
}

# _z_pick_preview NAME — details for the fzf preview.
_z_pick_preview() {
  emulate -L zsh
  local n=$1 f
  [[ -n $n && $n != ${ZSE_SEP}* ]] || return 0 # a group separator
  if [[ $n == zse:weekly ]]; then
    _z_manual_report
    return 0
  fi
  if [[ $n == zse:improver ]]; then
    _z_improver_preview
    return 0
  fi
  if [[ $n == zse:friction ]]; then
    _z_friction_preview
    return 0
  fi
  if [[ $n == zse:close ]]; then
    _z_hib_view
    print -r -- "Sessions that have been done (PR merged or closed, or marked done) for ${ZSE_HIB_CLOSE_MIN} min or more."
    print -r -- "Enter lists what goes (the rules of zse kill) and asks once; Ctrl-X on a row kills one."
    print
    for f in $(_z_hib_close_names); do print -r -- "  $f (${ZSE_HIB_CLOSE[$f]})"; done
    return 0
  fi
  if [[ $n == https://* ]]; then # a review request
    local src
    for src in $ZSE_REQ_SOURCES; do
      ${ZSE_JQ:-jq} -r --arg u "$n" '.[] | select(.url == $u and .text != null)
        | "\(.source) · \(.from) · \(.at[0:16] | sub("T"; " ")): \(.text)"' \
        "$ZSE_REQ_DIR/$src.json" 2>/dev/null
    done
    print
    gh pr view "$n" 2>/dev/null | head -n 60
    return 0
  fi
  _z_pv_session "$n"
}

# ----- Picker preview of a session (roadmap #84) -----
#
# Labels on top (name, use case, PR, AWS profiles, hint), then the other
# registry fields aligned behind dim dots, then the status lines below a
# rule. Width: FZF_PREVIEW_COLUMNS. NO_COLOR / ZSE_UI=plain: no colours, no
# link, labels as [text].
typeset -gi ZSE_PV_KEYW=14
typeset -g ZSE_PV_DOT=238 ZSE_PV_AWS=ff9900 ZSE_PV_HINT=b4a7d6 ZSE_PV_NAME_FALLBACK=9aa0a6

_z_pv_color() { [[ -z ${NO_COLOR:-} && ${ZSE_UI:-} != plain ]]; }

# _z_rgb_mix_r A B PCT — REPLY "r;g;b": PCT % of A over B (both "r;g;b").
_z_rgb_mix_r() {
  local -a a=(${(s:;:)1}) b=(${(s:;:)2}) o
  local i
  for i in 1 2 3; do o+=$((b[i] + (a[i] - b[i]) * $3 / 100)); done
  REPLY=${(j:;:)o}
}
# _z_hex_rgb_r RRGGBB — REPLY "r;g;b".
_z_hex_rgb_r() { REPLY="$((16#${1[1,2]}));$((16#${1[3,4]}));$((16#${1[5,6]}))"; }

# _z_pv_label_r TEXT RGB [BOLD] — REPLY: TEXT as a label (dark background,
# light text of the same hue); REPLY_W: its width on screen.
_z_pv_label_r() {
  local bg fg
  REPLY_W=$((${(m)#1} + 2))
  if _z_pv_color && [[ -n $2 ]]; then
    _z_rgb_mix_r "$2" "$ZSE_TERM_BG" 30; bg=$REPLY
    _z_rgb_mix_r "$2" "255;255;255" 55; fg=$REPLY
    REPLY=$'\e'"[${3:+1;}48;2;${bg};38;2;${fg}m $1 "$'\e[0m'
  else
    REPLY="[$1]"
  fi
}

# _z_when_r ISO — REPLY: the time as "today at 06:30", "yesterday at
# 14:10", "Mon at 09:00" (the last 6 days), "12 Dec at 09:00" (this year)
# or "12 Dec 2025"; local time. ZSE_NOW: the clock (tests). Fails (REPLY =
# ISO) on a bad date.
_z_when_r() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local LC_ALL=C day tday yday hm d
  local -i t now=${ZSE_NOW:-$EPOCHSECONDS}
  REPLY=$1
  TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$1" 2>/dev/null || return 1
  strftime -s day '%Y-%m-%d' $t
  strftime -s tday '%Y-%m-%d' $now
  strftime -s yday '%Y-%m-%d' $((now - 86400))
  strftime -s hm '%H:%M' $t
  strftime -s d '%d %b' $t
  d=${d#0}
  if [[ $day == $tday ]]; then REPLY="today at $hm"
  elif [[ $day == $yday ]]; then REPLY="yesterday at $hm"
  elif ((t < now && now - t < 6 * 86400)); then strftime -s d '%a' $t; REPLY="$d at $hm"
  elif [[ ${day[1,4]} == ${tday[1,4]} ]]; then REPLY="$d at $hm"
  else REPLY="$d ${day[1,4]}"; fi
}

# _z_pv_tilde PATH — PATH with $HOME as ~.
_z_pv_tilde() { print -r -- "${1/#$HOME/~}"; }

# _z_pv_field KEY VALUE — "KEY:" and dim dots up to column ZSE_PV_KEYW,
# then VALUE; a long VALUE without escapes wraps under its column.
_z_pv_field() {
  emulate -L zsh
  local key=$1 val=$2 dots line w
  local -i pad=$((ZSE_PV_KEYW - ${#key} - 1)) width=$((${FZF_PREVIEW_COLUMNS:-80} - 1 - ZSE_PV_KEYW))
  ((pad < 1)) && pad=1
  dots=${(l:pad::.:)}
  _z_pv_color && dots=$'\e'"[38;5;${ZSE_PV_DOT}m${dots}"$'\e[0m'
  local -a out
  if [[ $val != *$'\e'* ]] && ((width > 10 && ${(m)#val} > width)); then
    line=""
    for w in ${=val}; do
      if [[ -n $line ]] && ((${(m)#line} + 1 + ${(m)#w} > width)); then
        out+=$line
        line=$w
      else
        line+=${line:+ }$w
      fi
    done
    [[ -n $line ]] && out+=$line
  else
    out=("$val")
  fi
  print -r -- "$key:$dots${out[1]}"
  for line in ${out[2,-1]}; do print -r -- "${(l:ZSE_PV_KEYW:: :)}$line"; done
}

# _z_pv_labels NAME — the label line, spread over the width.
_z_pv_labels() {
  emulate -L zsh
  local n=$1 uc shade rgb pr repo aws hint a
  local -a labels widths
  local -i i total=0 W=$((${FZF_PREVIEW_COLUMNS:-80} - 1))
  _z_rg "$n" use_case; uc=$REPLY
  _z_rg "$n" shade; shade=$REPLY
  rgb=${ZSE_SHADE_RGB[$(_z_color_type "$uc")-${shade:-1}]:-}
  [[ -z $rgb ]] && { _z_hex_rgb_r $ZSE_PV_NAME_FALLBACK; rgb=$REPLY; }
  _z_pv_label_r "$n" "$rgb" bold; labels+=$REPLY; widths+=$REPLY_W
  if [[ -n $uc ]]; then
    local base=${ZSE_SHADE_RGB[$(_z_color_type "$uc")-1]:-$rgb}
    _z_pv_label_r "$uc" "$base"; labels+=$REPLY; widths+=$REPLY_W
  fi
  _z_rg "$n" pr; pr=$REPLY
  if [[ -n $pr ]]; then
    _z_rg "$n" repo; repo=$REPLY
    if [[ -n $repo ]]; then
      _z_repo_short_r "$repo"; a="$REPLY#$pr"
      _z_repo_color_r "$repo"; _z_hex_rgb_r $REPLY
    else
      a="#$pr"; _z_hex_rgb_r $ZSE_REPO_COLOR_OTHER
    fi
    _z_pv_label_r "$a" "$REPLY"; labels+=$REPLY; widths+=$REPLY_W
  fi
  _z_rg "$n" aws_profile; aws=$REPLY
  _z_hex_rgb_r $ZSE_PV_AWS; rgb=$REPLY
  for a in ${(s:,:)aws}; do
    _z_pv_label_r "$a" "$rgb"; labels+=$REPLY; widths+=$REPLY_W
  done
  _z_rg "$n" hint; hint=$REPLY
  if [[ -n $hint ]]; then
    _z_hex_rgb_r $ZSE_PV_HINT
    _z_pv_label_r "$hint" "$REPLY"; labels+=$REPLY; widths+=$REPLY_W
  fi
  for i in $widths; do total+=i; done
  local -i n_l=$#labels gap=1 extra=0
  if ((n_l > 1 && total + n_l - 1 <= W)); then
    gap=$(((W - total) / (n_l - 1)))
    extra=$(((W - total) % (n_l - 1)))
  fi
  local line=$labels[1]
  local -i g
  for ((i = 2; i <= n_l; i++)); do
    g=$((gap + (i - 1 <= extra)))
    line+=${(l:g:: :)}$labels[i]
  done
  print -r -- "$line"
}

# _z_pv_session NAME — the preview of a session (see above).
_z_pv_session() {
  emulate -L zsh
  local n=$1 f v dir root wt url t1 t2
  f=$(_z_reg_file "$n")
  if [[ ! -r $f ]]; then
    _z_pv_label_r "$n" ""; print -r -- "$REPLY"
    print
    print "not registered (started without zse)"
  else
    _z_pv_labels "$n"
    print
    _z_rg "$n" title; [[ -n $REPLY ]] && _z_pv_field title "$REPLY"
    _z_rg "$n" ticket; [[ -n $REPLY ]] && _z_pv_field ticket "$REPLY"
    _z_rg "$n" url; url=$REPLY
    if [[ -n $url ]]; then
      if [[ $url =~ '^https://github\.com/[^/]+/([^/]+)/pull/([0-9]+)' ]]; then
        v="$match[1]#$match[2]"
        _z_pv_color && v=$'\e]8;;'"$url"$'\e\\'"$v"$'\e]8;;\e\\'
        _z_pv_field url "$v"
      else
        _z_pv_field url "$url"
      fi
    fi
    _z_rg "$n" dir; dir=$REPLY
    [[ -n $dir ]] && _z_pv_field dir "$(_z_pv_tilde "$dir")"
    root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
    wt=$(_z_worktree_name "$n")
    if [[ -n $root && -n $wt && -d $root/.claude/worktrees/$wt ]]; then
      if [[ ${root:A} == ${dir:A} ]]; then
        _z_pv_field worktree ".claude/worktrees/$wt"
      else
        _z_pv_field worktree "$(_z_pv_tilde "$root/.claude/worktrees/$wt")"
      fi
    else
      _z_rg "$n" wt; [[ -n $REPLY ]] && _z_pv_field wt "$REPLY"
    fi
    _z_rg "$n" created; t1=$REPLY
    _z_rg "$n" last_started; t2=$REPLY
    if [[ -n $t1 ]]; then
      _z_when_r "$t1"; v=$REPLY
      if [[ -n $t2 && $t2 != $t1 ]]; then
        _z_when_r "$t2"
        [[ $REPLY != $v ]] && v+=" · started $REPLY"
      fi
      _z_pv_field created "$v"
    elif [[ -n $t2 ]]; then
      _z_when_r "$t2"; _z_pv_field started "$REPLY"
    fi
    _z_rg "$n" aws_reason; [[ -n $REPLY ]] && _z_pv_field aws_reason "$REPLY"
  fi

  # Status lines, below a rule.
  local -a st
  local hr ic col
  hr=$(_z_reg_get "$n" hib_reason 2>/dev/null)
  _z_hib_view
  [[ -n $hr ]] && st+=("hibernated"$'\t'"$hr, $(_z_age "$(_z_reg_get "$n" hib_at 2>/dev/null)") ago (Enter starts it again)")
  [[ -n ${ZSE_HIB_NEWS[$n]:-} ]] && st+=("news"$'\t'"since the stop: ${ZSE_HIB_NEWS[$n]}")
  [[ -n ${ZSE_HIB_WOULD[$n]:-} ]] && st+=("would stop"$'\t'"${ZSE_HIB_WOULD[$n]} (hibernation dry run)")
  if _z_review "$n"; then
    ic=${ZSE_REVIEW_MARK[$REPLY]:-?}
    col=${ZSE_STATUS_COLOR[rv-$REPLY]:-}
    _z_pv_color && [[ -n $col ]] && ic="$(_z_hex_fg "$col")$ic"$'\e[0m'
    st+=("review"$'\t'"$ic $REPLY${REPLY_LABEL:+ ($REPLY_LABEL)}${REPLY_SUMMARY:+ · $REPLY_SUMMARY since your last review}${REPLY_AT:+ · checked $(_z_age "$REPLY_AT") ago}")
  fi
  zmodload -F zsh/datetime b:strftime
  local rc ghat linat when=""
  _z_stale "$n"; rc=$?
  if ((rc != 1)); then
    ghat=$(_z_stale_get "$n" gh_at) linat=$(_z_stale_get "$n" lin_at)
    ((${ghat:-0} > ${linat:-0})) && linat=$ghat
    [[ -n $linat ]] && when=" · checked $(_z_age "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' "$linat")") ago"
    if ((rc == 0)); then
      st+=("stale"$'\t'"$REPLY$when (Ctrl-X kills it)")
    else
      st+=("no activity"$'\t'"$REPLY")
    fi
  fi
  if (($#st)); then
    local -i rw=$((${FZF_PREVIEW_COLUMNS:-80} - 1))
    local rule=${(l:rw::─:)}
    _z_pv_color && rule=$'\e'"[38;5;${ZSE_PV_DOT}m$rule"$'\e[0m'
    print -r -- "$rule"
    for v in $st; do _z_pv_field "${v%%$'\t'*}" "${v#*$'\t'}"; done
  fi
  return 0
}

# ----- Review requests (roadmap #47) -----
#
# A second view in `zse pick` (Tab): open review requests. Each source
# runs in the background when the view opens, writes
# ~/.cache/zse/requests/<source>.json and, when the picker still shows the
# requests, reloads it through the fzf socket (`--listen-unsafe` on a
# socket in that user-only directory). One lock directory per source stops
# a second run while one runs.
typeset -g ZSE_REQ_DIR="${ZSE_REQ_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/requests}"
# `team`, `bot` and `mine` need a query (ZSE_REQ_QUERY): the work file adds them.
typeset -ga ZSE_REQ_SOURCES=(github rereview slack)
typeset -gA ZSE_REQ_LABEL=(github 'requested from you' mine 'bot for you' team 'team' bot 'bot' rereview 'new commits' slack 'Slack')
typeset -gA ZSE_REQ_TAG=(github gh team team slack slack)
# The requests view: one icon per source (Nerd Font: Slack, GitHub), in
# this order; the rows sort by their score (ZSE_REQ_WEIGHT), then oldest
# first.
# Linear (no logo in the Nerd Font: a circled L), "new commits since my
# review" (a clock with an arrow) and SH requests in your shift (a siren).
# A PR bot PR assigned to you (`mine`): the robot, in the GitHub colour.
typeset -gA ZSE_REQ_ICON=(sh $'\U000f078f' slack $'\uf198' linear $'\U000f0c0d' github $'\uf09b' mine $'\U000f06a9' rereview $'\U000f02da' team '#' bot $'\U000f06a9')
typeset -ga ZSE_REQ_RANK=(sh slack linear github mine rereview team bot)
# Colours (truecolor, for a dark background): one per source icon (none:
# the default colour), and one per tier for the bar in the first cell. A
# row's tier is its source with the highest weight: sh, slack (DM/@),
# direct (GitHub, Linear, bot PRs for you) or other (no bar).
typeset -gA ZSE_REQ_COLOR=(sh ff5f5f slack ffaf00 linear 5e6ad2 github a8b8d8 mine a8b8d8 rereview 5fd7d7 team 808080 bot 808080)
typeset -gA ZSE_REQ_TIER_COLOR=(sh ff5f5f slack ffaf00 direct d7d787)
# The underline of the current row (fzf underlines it; SGR 58 in the row
# sets its colour): by tier, muted; grey for dimmed rows and sessions.
typeset -gA ZSE_REQ_UL_COLOR=(sh d75f5f slack d7af5f direct afaf87 other 8a8a8a dim 6c6c6c)
typeset -gA ZSE_REQ_TIER_LABEL=(sh SH slack DM/@ direct direct other other)
# Group separators in the requests view (roadmap #58), as in the sessions
# view: icon, title, colour.
typeset -gA ZSE_REQ_TIER_TITLE=(sh 'SH requests' slack 'Slack and DMs' direct 'direct requests' other 'other')
typeset -gA ZSE_REQ_TIER_ICON=(sh $'\U000f078f' slack $'\uf198' direct $'\uf09b' other '#')
typeset -gA ZSE_REQ_TIER_SEP_COLOR=(sh ff5f5f slack ffaf00 direct d7d787 other 8a8a8a)
# The age of an SH request: yellow after 4 hours, red after 1 day.
typeset -gi ZSE_REQ_SH_WARN=$((4 * 3600)) ZSE_REQ_SH_LATE=86400
# The order of the rows: a row's score is the sum of the weights of its
# sources, highest first. Each weight is larger than the sum of all lower
# ones, so SH requests in your shift come first (the shift's duty), then
# Slack (DMs, mentions), then the direct requests (Linear, GitHub), then new commits since your review,
# then the team; inside each level, more sources come first.
typeset -gA ZSE_REQ_WEIGHT=(sh 32 slack 16 linear 4 github 4 mine 4 rereview 2 team 1 bot 1)
# SH requests: PR links in the support channel (ZSE_REQ_SH_CHANNEL, for
# example `#support`) count only in your support shifts, from an
# incident.io schedule (ZSE_REQ_SCHEDULE). Both empty: no SH requests.
typeset -g ZSE_REQ_SCHEDULE=${ZSE_REQ_SCHEDULE:-} ZSE_REQ_SH_CHANNEL=${ZSE_REQ_SH_CHANNEL:-}
# The GitHub searches per source. `team`: PRs that request a review from
# your team; `bot`: the same for the PRs of the PR bot; `mine`: the PR
# bot's PRs assigned to you (you asked for them), with or without a review
# request, drafts too (the title starts with `draft ·`). The work file sets
# them, for example
#   ZSE_REQ_QUERY[team]='team-review-requested:example-org/example-team draft:false -author:app/example-bot'
#   ZSE_REQ_QUERY[bot]='team-review-requested:example-org/example-team draft:false author:app/example-bot'
#   ZSE_REQ_QUERY[mine]='author:app/example-bot assignee:@me'
typeset -gA ZSE_REQ_QUERY=(github 'user-review-requested:@me')
# Bot PRs (source `bot`) count only when one of these logins is an
# assignee (the bot assigns the person who asked for the PR).
typeset -ga ZSE_REQ_BOT_OWNERS=(${=ZSE_REQ_BOT_OWNERS:-})
typeset -gi ZSE_REQ_DAYS=7
# Team requests (`team`) from these authors (your squad) count when they
# were updated in the last ZSE_REQ_SQUAD_DAYS days, not only ZSE_REQ_DAYS:
# a squad PR can wait weeks for a review without any activity. Empty:
# the ZSE_REQ_BOT_OWNERS people (read when used, after the work file).
typeset -ga ZSE_REQ_SQUAD=(${=ZSE_REQ_SQUAD:-})
typeset -gi ZSE_REQ_SQUAD_DAYS=${ZSE_REQ_SQUAD_DAYS:-30}
# _z_req_squad — the squad logins, space-separated.
_z_req_squad() {
  if (($#ZSE_REQ_SQUAD)); then print -r -- "${(j: :)ZSE_REQ_SQUAD}"
  else print -r -- "${(j: :)ZSE_REQ_BOT_OWNERS}"; fi
}
# A source whose cache is younger than this (seconds) is not searched again.
typeset -gi ZSE_REQ_MIN_AGE=${ZSE_REQ_MIN_AGE:-20}
# After a rate limit: one retry when the limit resets within
# ZSE_REQ_RETRY_MAX seconds (ZSE_REQ_RETRY=0: none).
typeset -gi ZSE_REQ_RETRY=${ZSE_REQ_RETRY:-1} ZSE_REQ_RETRY_MAX=${ZSE_REQ_RETRY_MAX:-120}
typeset -gi ZSE_REQ_SLACK_TIMEOUT=${ZSE_REQ_SLACK_TIMEOUT:-300}
# Hours without a good Slack search (and a failed last run) before the
# agent alerts once (_z_agent_slack_down); 0 = off.
typeset -gi ZSE_REQ_SLACK_ALERT_H=${ZSE_REQ_SLACK_ALERT_H:-24}
# The Slack and Linear search (claude -p, Haiku, only the tools below). The
# model only runs the calls: zse reads the raw tool results from the
# stream-json output and finds the PR links itself (_z_req_slack_parse).
# BEFORE: the day before the window starts, YYYY-MM-DD (UTC).
typeset -g ZSE_REQ_SLACK_TOOLS=mcp__claude_ai_Slack__slack_search_public_and_private,mcp__claude_ai_Slack__slack_read_user_profile,mcp__claude_ai_Linear__get_notifications
# Linear names a PR only by its title: zse finds it on GitHub with this search.
# The work file can limit it to your organisation (`org:example-org`).
typeset -g ZSE_REQ_LINEAR_SEARCH=${ZSE_REQ_LINEAR_SEARCH:-'is:pr archived:false'}
typeset -g ZSE_REQ_SLACK_PROMPT='Make these tool calls, one after the other, and nothing else. Do not summarise, filter or repeat the results.
1. Read my own Slack profile with the Slack profile tool (no user ID).
2. Run each of these Slack searches with the Slack search tool, with the filters and keywords exactly as given, an empty natural_language_query and include_context false. When a result gives a cursor for the next page, run the same search again with that cursor, until the result says "End of results":
QUERIES
3. Get my Linear notifications with the notifications tool, limit 50. While hasNextPage is true and the last notification was created on or after BEFORE, get the next page with the cursor.
After the last call, reply DONE.'
# The searches that must run: one Slack filter each (the tool's `filters`
# field, with `after:` added), keywords `github` and `pull`; `@me` is no
# filter of the search tool, so it becomes the keyword `<@<your user ID>>`.
# _z_req_slack_queries adds `in:<ZSE_REQ_SH_CHANNEL> `.
typeset -ga ZSE_REQ_SLACK_QUERIES=('is:dm ' 'to:me ' '@me ')

# _z_req_slack_queries — REPLY: the Slack query prefixes, with the SH
# channel when one is set.
_z_req_slack_queries() {
  reply=($ZSE_REQ_SLACK_QUERIES)
  [[ -n $ZSE_REQ_SH_CHANNEL ]] && reply+=("in:$ZSE_REQ_SH_CHANNEL ")
  return 0
}
# A command for fzf actions: run a zse function in a fresh zsh.
typeset -g ZSE_ZCALL='zsh -c '\''source "$ZSE_SOURCE"; "$@"'\'' zse'
# The key of a row that is not a choice (a group separator, the status line
# of the requests view): `zse:sep:<group>`. Never empty: the picker tracks
# the current row across a reload by its key (fzf --track --id-nth=1), and
# fzf 0.72 blocks all input after a reload that starts on a row with an
# empty key (it never finds the empty key again, so Ctrl-R, Ctrl-L, Tab
# and typing do nothing until Esc).
typeset -g ZSE_SEP=zse:sep:

# _z_req_fetch SOURCE — run one source; write its cache, or on a failure
# <source>.error (the time, then a short reason: timeout, rate limit, auth,
# network or the first line of stderr) and log the stderr; then tell the
# picker. Skips the search while the cache is younger than
# ZSE_REQ_MIN_AGE seconds, and after a rate limit plans one retry
# (<source>.retry) for when the limit resets.
# Ticket IDs: 2–6 letters, a dash, at least 3 digits (ABC-16523); not these
# words (UTF-8 has too few digits anyway).
typeset -g ZSE_TICKET_RE='(?:^|[^A-Za-z0-9])([A-Za-z]{2,6}-[0-9]{3,})(?![0-9])'
typeset -ga ZSE_TICKET_NOT=(SHA ISO RFC CVE UTC)

# jq: `pr_groups` — rows ({url, repo, head, base, ticket, g, at}; g: lower
# sorts first) → the same rows in display order, with `tree` (the stack
# prefix: "", "├ " or "└ ", indented by depth) and `tshow` (the ticket ID of
# a row in a group of two or more). A PR whose base branch is the head
# branch of another listed PR in the same repo is stacked on it; a stack is
# one group (base first, by depth), else PRs with the same ticket ID are
# one group (by g, then at). Groups sort by their best g, then the oldest
# `at` among the rows with that g.
typeset -g ZSE_GROUP_JQ='
def pr_groups:
  . as $rows
  | ([$rows[] | select((.head // "") != "") | {key: "\(.repo)|\(.head)", value: .url}] | from_entries) as $byhead
  | ([$rows[] | {key: .url, value: (if (.base // "") != "" then $byhead["\(.repo)|\(.base)"] else null end)}]
     | from_entries) as $par
  | ([$par[] | select(. != null)] | unique) as $parents
  | def up($u; $n): if $n > 20 or $par[$u] == null or $par[$u] == $u then {root: $u, depth: $n} else up($par[$u]; $n + 1) end;
  def kids($u): [$rows[] | select($par[.url] == $u and .url != $u)] | sort_by(.at) | map(.url);
  def dfs($u; $n): if $n > 20 then [] else [$u] + ([kids($u)[] | dfs(.; $n + 1)] | add // []) end;
  map(up(.url; 0) as $x
      | .url as $u | (($par[$u] != null) or ($parents | index([$u]) != null)) as $stacked
      | . + {depth: $x.depth,
             gkey: (if $stacked then "s:" + $x.root elif (.ticket // "") != "" then "t:" + .ticket else "u:" + .url end)})
  | group_by(.gkey)
  | map((map(.g) | min) as $gg | (map(select(.g == $gg) | .at) | min) as $ga
        | (if (.[0].gkey | startswith("s:"))
           then (map({key: .url, value: .}) | from_entries) as $by | [dfs(.[0].gkey[2:]; 0)[] | $by[.] | select(. != null)]
           else sort_by(.g, .at) end)
        | length as $n
        | map(. + {gg: $gg, ga: $ga,
                   tree: (if (.gkey | startswith("s:")) and .depth > 0
                          then ([range(1; .depth)] | map("  ") | join(""))
                               + (if (kids($par[.url]) | last) == .url then "└ " else "├ " end)
                          else "" end),
                   tshow: (if $n > 1 then (.ticket // "") else "" end)}))
  | sort_by(.[0].gg, .[0].ga, .[0].gkey) | flatten;
'

# _z_req_prinfo — a JSON array of requests ({url, …}) on stdin → the same
# entries with `head` and `base` (branch names) and `ticket` (the first
# ticket ID in the head branch, else the title, else the body; upper case),
# from one GraphQL call. On a failed call, the entries come back unchanged.
_z_req_prinfo() {
  emulate -L zsh
  local jq=${ZSE_JQ:-jq} in q i data
  local -a urls
  in=$(cat)
  urls=(${(f)"$(print -r -- "$in" | $jq -r '.[].url' 2>/dev/null)"})
  q='query { viewer { login }'
  for i in {1..$#urls}; do
    [[ $urls[i] =~ '^https://github.com/([^/]+)/([^/]+)/pull/([0-9]+)$' ]] || continue
    q+=" p$i: repository(owner: \"$match[1]\", name: \"$match[2]\") { pullRequest(number: $match[3]) { url headRefName baseRefName title body createdAt"
    q+=" author { login ... on User { name } } assignees(first: 10) { nodes { login name } }"
    q+=" commits(last: 30) { nodes { commit { committedDate } } } reviews(last: 30) { nodes { author { login } submittedAt } } } }"
  done
  q+=' }'
  if ((! $#urls)); then
    print -r -- "$in"
    return 0
  fi
  local errf rc
  errf=$(mktemp "${TMPDIR:-/tmp}/zse-prinfo.XXXXXX")
  data=$(${ZSE_TIMEOUT:-timeout} 30 gh api graphql -f query="$q" 2>"$errf")
  rc=$?
  if ((rc)); then
    _z_log warn req/prinfo "PR details for $#urls PRs failed ($(_z_req_why $rc "$errf")); the rows keep the search data" "$(<"$errf")"
    rm -f "$errf"
    print -r -- "$in"
    return 0
  fi
  rm -f "$errf"
  print -r -- "$in" | $jq -c --argjson d "$data" --arg re "$ZSE_TICKET_RE" --arg not "${(j:|:)ZSE_TICKET_NOT}" \
    --arg affix "$ZSE_NAME_AFFIX" --arg botre "$ZSE_BOT_LOGIN_RE" --arg botname "$ZSE_BOT_NAME" '
    def tickets: [match($re; "g").captures[0].string | ascii_upcase
                  | select(split("-")[0] | test("^(" + $not + ")$") | not)];
    def first_name: ((.name // "" | split(" ") | .[0] // "") as $f
      | if $f != "" then $f else (.login // "" | sub("^app/"; "") | sub("\\[bot\\]$"; "")
          | if $affix != "" then ltrimstr($affix + "-") | rtrimstr("-" + $affix) else . end
          | split("-")[0] | split(".")[0] | split("_")[0]) end
      | ascii_downcase | (.[0:1] | ascii_upcase) + .[1:]);
    ($d.data.viewer.login // "") as $me
    | ([$d.data | to_entries[] | select(.key != "viewer") | .value.pullRequest | select(. != null)
      | ([.reviews.nodes[]? | select(.author.login == $me) | .submittedAt] | max) as $mine
      | {key: .url, value: {head: .headRefName, base: .baseRefName, created: .createdAt,
          ticket: ([(.headRefName // "" | tickets), (.title // "" | tickets), (.body // "" | tickets)]
                   | map(first // empty) | first),
          # The author by first name; a PR of the PR bot (ZSE_BOT_LOGIN_RE):
          # the person it is for, from the footer (`requested by @login`),
          # else ZSE_BOT_NAME (as in zse-ci.jq; assignees come in no fixed order).
          bot: ($botre != "" and ((.author.login // "") | test($botre))),
          name: (if $botre != "" and ((.author.login // "") | test($botre))
                 then (([.body // "" | capture("requested by @(?<l>[A-Za-z0-9-]+)"; "i").l] | first) as $r
                       | if $r == null then {login: $botname}
                         else ([.assignees.nodes[]? | select(.login == $r)] | first // {login: $r}) end
                       | first_name)
                 else (.author | first_name) end),
          mine: $mine,
          first_push: (if $mine == null then null
                       else ([.commits.nodes[]? | .commit.committedDate | select(. > $mine)] | min) end)}}]
      | from_entries) as $p
    # wait: since when the author waits for me: the request (`at`) when I
    # never reviewed or it came after my review, else the first push after
    # my review; null: reviewed, nothing new.
    | map(. + ($p[.url] // {})
          | . + {wait: (if (.mine // null) == null then .at
                        else (.mine as $m | [(.at | select(. > $m)), .first_push] | map(select(. != null)) | min) end)})'
}

# _z_req_why EXIT ERRFILE — a short reason for a failed call: timeout,
# rate limit, auth, network, else the first line of its stderr (or the
# exit status).
_z_req_why() {
  emulate -L zsh
  setopt extended_glob
  local -i rc=$1
  local err='' l
  [[ -r ${2:-} ]] && err=$(<"$2")
  if ((rc == 124)); then
    print -r -- timeout
  elif [[ $err == (#i)*(rate limit|secondary rate|abuse detection|HTTP 429|HTTP 403: API)* ]]; then
    print -r -- 'rate limit'
  elif [[ $err == (#i)*(HTTP 401|bad credentials|gh auth login|not logged in*)* ]]; then
    print -r -- auth
  elif [[ $err == (#i)*(could not resolve|connection refused|connection reset|network is unreachable|no such host|i/o timeout|TLS handshake)* ]]; then
    print -r -- network
  else
    for l in "${(@f)err}"; do
      l=${${l##[[:space:]]#}%%[[:space:]]#}
      [[ -n $l ]] && { print -r -- "${l[1,60]}"; return 0; }
    done
    print -r -- "exit $rc"
  fi
}

# _z_req_retry_r SOURCE — after a rate limit: the seconds until GitHub's
# limit for this source resets (search or GraphQL), at least 5; empty when
# it is more than ZSE_REQ_RETRY_MAX seconds away or unknown.
_z_req_retry_r() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local res=graphql reset
  [[ $1 == (github|mine|team|bot) ]] && res=search
  REPLY=''
  reset=$(${ZSE_TIMEOUT:-timeout} 10 gh api rate_limit --jq ".resources.$res.reset" 2>/dev/null) || return 0
  [[ $reset == <-> ]] || return 0
  local -i w=$((reset - EPOCHSECONDS + 2))
  ((w < 5)) && w=5
  ((w <= ZSE_REQ_RETRY_MAX)) && REPLY=$w
}

_z_req_fetch() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS p:EPOCHREALTIME
  local src=$1 lock="$ZSE_REQ_DIR/$1.lock" q json why='' rf dur note cut
  local -i rc=0
  local -F t0=$EPOCHREALTIME
  mkdir -p "$ZSE_REQ_DIR"
  rf="$ZSE_REQ_DIR/$src.retry"
  # A rate limit with a retry planned: no other call before it.
  if [[ -z ${ZSE_REQ_RETRIED:-} && -r $rf ]] && (($(<"$rf") > EPOCHSECONDS)); then
    _z_log debug req/$src "skipped: rate limit, retry at $(strftime '%H:%M:%S' $(<"$rf"))"
    _z_req_notify
    return 0
  fi
  # A fresh cache and no error: skip, so that a reload right after a search
  # does not run it again (GitHub allows 30 searches a minute, and fewer in
  # a short burst).
  if [[ ! -e $ZSE_REQ_DIR/$src.error && -n $ZSE_REQ_DIR/$src.json(#qN.ms-$ZSE_REQ_MIN_AGE) ]]; then
    _z_log debug req/$src "skipped: cache is younger than ${ZSE_REQ_MIN_AGE}s"
    _z_req_notify
    return 0
  fi
  # A lock older than 5 minutes is left over from a run that died.
  [[ -n $lock(#qN/mm+5) ]] && rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || { _z_log debug req/$src "skipped: a search runs"; return 0; }
  _z_log debug req/$src "search starts${ZSE_REQ_RETRIED:+ (retry)}"
  typeset -g ZSE_REQ_WHY=''
  if [[ $src == slack || $src == rereview ]]; then
    if _z_req_$src "$lock"; then
      _z_req_prinfo <"$ZSE_REQ_DIR/$src.json" >"$lock/info" && [[ -s $lock/info ]] \
        && mv "$lock/info" "$ZSE_REQ_DIR/$src.json"
    else
      why=${ZSE_REQ_WHY:-$(_z_req_why 1 "$lock/err")}
    fi
  else
    q=${ZSE_REQ_QUERY[$src]:-}
    # The window: ZSE_REQ_DAYS; the team search reaches back
    # ZSE_REQ_SQUAD_DAYS and jq keeps older rows only for squad authors.
    cut=$(strftime '%Y-%m-%d' $((EPOCHSECONDS - ZSE_REQ_DAYS * 86400)))
    if [[ $src == team ]]; then
      q+=" updated:>=$(strftime '%Y-%m-%d' $((EPOCHSECONDS - ZSE_REQ_SQUAD_DAYS * 86400)))"
    elif [[ $src == (bot|mine) ]]; then
      q+=" updated:>=$cut"
    fi
    if [[ -z $q ]]; then
      why='no query'
    else
      json=$(${ZSE_TIMEOUT:-timeout} 30 gh search prs --state=open --limit 200 \
        --json url,repository,number,title,author,createdAt,updatedAt,assignees,isDraft -- ${=q} 2>"$lock/err")
      rc=$?
      if ((rc)); then
        why=$(_z_req_why $rc "$lock/err")
      elif ! json=$(print -r -- "$json" | ${ZSE_JQ:-jq} -c --arg s "$src" --arg owners "${(j: :)ZSE_REQ_BOT_OWNERS}" \
        --arg squad "$(_z_req_squad)" --arg cut "$cut" \
        '($owners | split(" ")) as $o | ($squad | split(" ")) as $sq
         | [.[] | select($s != "bot" or ([.assignees[]?.login] | any(. as $a | $o | index($a))))
         | select($s != "team" or (.updatedAt // "") >= $cut or (.author.login as $a | $sq | index($a)))
         | {url, repo: .repository.nameWithOwner, number,
            title: ((if .isDraft == true then "draft · " else "" end) + .title),
                 author: (.author.login // "" | sub("^app/"; "") | sub("\\[bot\\]$"; "")), at: .createdAt, source: $s}]' \
        2>>"$lock/err" | _z_req_prinfo); then
        why='unexpected gh output'
      else
        print -r -- "$json" >"$lock/out" && mv "$lock/out" "$ZSE_REQ_DIR/$src.json"
      fi
    fi
  fi
  printf -v dur '%.1fs' $((EPOCHREALTIME - t0))
  if [[ -z $why ]]; then
    rm -f "$ZSE_REQ_DIR/$src.error" "$rf"
    _z_log info req/$src "$(${ZSE_JQ:-jq} length "$ZSE_REQ_DIR/$src.json" 2>/dev/null || print '?') rows in $dur"
  else
    note=$why
    rm -f "$rf"
    if [[ $why == 'rate limit' && -z ${ZSE_REQ_RETRIED:-} ]] && ((ZSE_REQ_RETRY)); then
      _z_req_retry_r "$src"
      if [[ -n $REPLY ]]; then
        print -r -- $((EPOCHSECONDS + REPLY)) >"$rf"
        note+=", retry $(strftime '%H:%M:%S' $((EPOCHSECONDS + REPLY)))"
        ( sleep $REPLY && rm -f "$rf" && ZSE_REQ_RETRIED=1 _z_req_fetch "$src" ) </dev/null >/dev/null 2>&1 &!
      fi
    fi
    print -rl -- "$(strftime '%H:%M' $EPOCHSECONDS)" "$note" >"$ZSE_REQ_DIR/$src.error"
    _z_log error req/$src "failed after $dur: $note" "$([[ -r $lock/err ]] && <"$lock/err")"
  fi
  rm -rf "$lock"
  _z_req_notify
}

# The shift lookup (claude -p, Haiku, incident.io identity and schedule
# tools only). Claude copies the raw shifts; zse picks yours with jq.
typeset -g ZSE_REQ_SHIFT_PROMPT='Call the incident.io identity_show tool, then schedule_show with id SCHEDULE, from FROM, until UNTIL. Reply with one line of compact JSON and nothing else: {"me":"<user.id from identity_show>","shifts":[<every item of current_shifts, shifts and next_shifts as {"user_id":…,"start_at":…,"end_at":…}>]}. Copy the values exactly; do not filter or merge. If a tool fails, reply ERROR.'

# _z_req_shifts — your support shifts from ZSE_REQ_DAYS days ago
# to tomorrow in shifts.json ([{start, end}]), looked up at most once an
# hour (a swap made during the day shows up the same day). incident.io
# gives the shift that runs now in current_shifts, and may split it, with a
# short piece in shifts: zse joins shifts that touch or overlap.
# Fails (and keeps the old file) when incident.io cannot be read.
_z_req_shifts() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local f="$ZSE_REQ_DIR/shifts.json" out json p
  [[ -n $ZSE_REQ_SCHEDULE ]] || return 1
  [[ -n $f(#qN.mh-1) ]] && return 0
  p=${ZSE_REQ_SHIFT_PROMPT//SCHEDULE/$ZSE_REQ_SCHEDULE}
  p=${p//FROM/$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - ZSE_REQ_DAYS * 86400)))}
  p=${p//UNTIL/$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS + 86400)))}
  out=$(
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    ${ZSE_TIMEOUT:-timeout} 120 claude -p --model haiku \
      --allowedTools mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__schedule_show \
      --output-format text "$p" </dev/null 2>/dev/null
  ) || { _z_log warn req/shifts "incident.io lookup failed (exit $?); SH requests are not filtered by shift"; return 1; }
  json=$(print -r -- "$out" | ${ZSE_JQ:-jq} -Rc 'fromjson? | select(.me and .shifts)
    | .me as $me | [.shifts[] | select(.user_id == $me) | {start: .start_at[0:19], end: .end_at[0:19]}]
    | sort_by(.start)
    | reduce .[] as $s ([]; if length > 0 and $s.start <= .[-1].end
        then .[-1].end = ([.[-1].end, $s.end] | max) else . + [$s] end)' | head -n 1)
  [[ -n $json ]] || { _z_log warn req/shifts "no shifts in the reply" "$out"; return 1; }
  print -r -- "$json" >"$f.tmp" && mv "$f.tmp" "$f"
}

# ----- Shift (roadmap #55) -----

# The Release Manager schedule (incident.io; the support schedule is
# ZSE_REQ_SCHEDULE). Set in the work file; empty: no roles lookup (both
# roles count as yours).
typeset -g ZSE_RM_SCHEDULE=${ZSE_RM_SCHEDULE:-}
# The shift session starts here (the release repo, set in the work file;
# its shell is for hotfix cherry-picks). Empty or missing: $HOME.
typeset -g ZSE_SHIFT_REPO=${ZSE_SHIFT_REPO:-}
# roles.json and the release pane's data (zse-release.sh uses the same dir).
typeset -g ZSE_SHIFT_CACHE=${ZSE_SHIFT_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
# The on-call schedule (incident.io; roadmap #80). Set in the work file;
# empty: the radar counts you as on call.
typeset -g ZSE_ONCALL_SCHEDULE=${ZSE_ONCALL_SCHEDULE:-}
# The roles lookup (claude -p, Haiku, incident.io identity and schedule
# tools only): Claude copies the current shifts; zse decides with jq.
# IDS: the schedule IDs that are set, one schedule_show call each.
typeset -g ZSE_SHIFT_ROLES_PROMPT='Call the incident.io identity_show tool. Then call schedule_show once for each of these schedule ids: IDS; each from FROM until UNTIL. Reply with one line of compact JSON and nothing else: {"me":"<user.id from identity_show>","schedules":{"<schedule id>":[<every item of current_shifts>]}}, with one key per schedule id, each item as {"user_id":…,"user_name":…,"start_at":…,"end_at":…}. Copy the values exactly; do not filter or merge. If a tool fails, reply ERROR.'

# _z_shift_name [EPOCH] — the session name of the ISO week: shift-2026w49.
_z_shift_name() {
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  strftime 'shift-%Gw%V' ${1:-$EPOCHSECONDS}
}

# _z_shift_roles_parse NOW_ISO — the lookup's answer on stdin → roles.json:
# {sh, rm, rm_name, sh_names, until, oncall, oncall_until}. sh / rm /
# oncall: whether you hold the role now (null when the schedule has no
# current shift: unknown counts as yours); rm_name, sh_names: who holds
# it; until: the earliest end of the current shifts (when the roles
# change); oncall_until: the end of your current on-call shift (null when
# you are not on call). Prints nothing on a bad answer.
_z_shift_roles_parse() {
  ${ZSE_JQ:-jq} -Rc --arg now "$1" --arg sh "$ZSE_REQ_SCHEDULE" --arg rm "$ZSE_RM_SCHEDULE" \
    --arg oc "$ZSE_ONCALL_SCHEDULE" '
    fromjson? | select(type == "object" and .me and .schedules)
    | .me as $me
    | def cur: map(select((.start_at // "")[0:19] <= $now[0:19] and (.end_at // "9999")[0:19] > $now[0:19]));
      def mine($c): if ($c | length) == 0 then null else ($c | any(.user_id == $me)) end;
      def z: select(. != null) | .[0:19] + "Z";
    ((.schedules[$sh] // []) | cur) as $s
    | ((.schedules[$rm] // []) | cur) as $r
    | (if $oc == "" then [] else (.schedules[$oc] // []) | cur end) as $o
    | {sh: mine($s), rm: mine($r),
       rm_name: ([$r[].user_name // empty] | unique | join(", ")),
       sh_names: ([$s[].user_name // empty] | unique),
       until: ([$s[].end_at, $r[].end_at, $o[].end_at] | map(z) | min),
       oncall: mine($o),
       oncall_until: ([$o[] | select(.user_id == $me) | .end_at] | map(z) | min)}' | head -n 1
}

# _z_shift_roles — your shift and on-call roles now in
# $ZSE_SHIFT_CACHE/roles.json (_z_shift_roles_parse), looked up at most
# once an hour and once at a time. Reads the schedules that are set
# (ZSE_REQ_SCHEDULE, ZSE_RM_SCHEDULE, ZSE_ONCALL_SCHEDULE). Fails (and
# keeps the old file) when incident.io cannot be read or no schedule ID is
# set.
_z_shift_roles() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local f="$ZSE_SHIFT_CACHE/roles.json" lock="$ZSE_SHIFT_CACHE/roles.lock" out json p now
  local -a ids=($ZSE_REQ_SCHEDULE $ZSE_RM_SCHEDULE $ZSE_ONCALL_SCHEDULE)
  ((${#ids})) || return 1
  [[ -n $f(#qN.mh-1) ]] && return 0
  mkdir -p "$ZSE_SHIFT_CACHE"
  [[ -n $lock(#qN/mm+5) ]] && rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || return 0
  now=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS)
  p=${ZSE_SHIFT_ROLES_PROMPT//IDS/${(j:, :)${(@u)ids}}}
  p=${p//FROM/$now}
  p=${p//UNTIL/$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS + 3600)))}
  out=$(
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    ${ZSE_TIMEOUT:-timeout} 120 claude -p --model haiku \
      --allowedTools mcp__claude_ai_incident_io__identity_show,mcp__claude_ai_incident_io__schedule_show \
      --output-format text "$p" </dev/null 2>/dev/null
  )
  json=$(print -r -- "$out" | _z_shift_roles_parse "$now")
  rm -rf "$lock"
  [[ -n $json ]] || return 1
  print -r -- "$json" >"$f.tmp" && mv "$f.tmp" "$f"
}

# _z_shift_mine — true when roles.json gives you a role now (sh or rm
# true). No file, or no role known: false (the picker shows no bar).
_z_shift_mine() {
  local f="$ZSE_SHIFT_CACHE/roles.json" r
  [[ -r $f ]] || return 1
  r=$(<"$f")
  [[ $r == *'"sh":true'* || $r == *'"rm":true'* ]]
}

# _z_oncall_name [EPOCH] — the on-call session of the ISO week: oncall-2026w49.
_z_oncall_name() {
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  strftime 'oncall-%Gw%V' ${1:-$EPOCHSECONDS}
}

# _z_oncall_mine — true when roles.json says that you are on call now.
# No file, or unknown: false (the picker shows no bar).
_z_oncall_mine() {
  local f="$ZSE_SHIFT_CACHE/roles.json"
  [[ -r $f && $(<"$f") == *'"oncall":true'* ]]
}

# _z_req_slack LOCKDIR — the Slack and Linear source: one search over the
# last ZSE_REQ_DAYS days (_z_req_slack_parse; on a missing call or page the
# reason goes to slack.why and the earlier result stays), merged with the
# earlier entries by PR URL and source; drops requests older than
# ZSE_REQ_DAYS days, your own PRs, PRs that are closed or merged, and SH
# requests (`sh`, ZSE_REQ_SH_CHANNEL) sent outside your support shifts
# (all stay when the shifts are unknown); adds the PR data from GitHub (one
# GraphQL call); writes slack.json and the time of the search.
# _z_req_slack_parse — the stream-json output of the search on stdin → a
# JSON object {error, items}: items has one entry per PR link and source,
# {url, via, from, at, text}; error is set when a call or a page is missing.
#   Slack: every GitHub PR link in the text of a message (not in its
#   context), without the messages you sent and bot messages. via: `dm` in a
#   DM or group DM, `@` when it mentions you, `sh` in ZSE_REQ_SH_CHANNEL; other
#   channel messages (for example user-group mentions) are dropped.
#   Linear: review requests in the Linear inbox (not archived), with the PR
#   title in `title` and no url (_z_req_linear_urls finds the PR).
_z_req_slack_parse() {
  local -a reply
  _z_req_slack_queries
  ${ZSE_JQ:-jq} -Rsc --arg queries "${(pj:\n:)reply}" --arg shchan "$ZSE_REQ_SH_CHANNEL" '
    def body: if type == "array" then map(.text? // "") | join("") elif type == "string" then . else "" end;
    def cap(re): (capture(re)? // {});
    (split("\n") | map(fromjson? // empty)) as $ev
    | ([$ev[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use")
        | {key: .id, value: {name, input}}] | from_entries) as $uses
    | [$ev[] | select(.type == "user") | .message.content[]? | select(.type == "tool_result")
        | {use: ($uses[.tool_use_id] // {name: "", input: {}}), body: (.content | body)}] as $res
    | ([$res[] | select(.use.name | test("slack_read_user_profile")) | .body | cap("User ID: (?<id>[A-Z0-9]+)").id
        | select(. != null)] | first) as $me
    # The search tool takes `filters` and `keywords` (since 2026-12); `query` is the old form.
    | [$res[] | select(.use.name | test("slack_search"))
        | {q: (.use.input.query // ([.use.input.filters // "", (.use.input.keywords // [] | join(" "))] | join(" "))),
           r: (.body | fromjson? // {})}] as $searches
    | [$uses[] | .input.cursor? | select(. != null)] as $cursors
    | ([$searches[] | .r.pagination_info? // "" | cap("cursor `(?<c>[^`]+)`").c | select(. != null)
        | select(. as $c | $cursors | index($c) | not)] | length) as $missing_pages
    # A search counts when its filter is one word of the query, in any order;
    # `@me` also counts as the keyword `<@<my ID>>`.
    | ([$queries | split("\n")[] | . as $p | ($p | rtrimstr(" ")) as $w
        | select([$searches[] | .q | split(" ") | (index($w) != null)
            or ($w == "@me" and $me != null and index("<@" + $me + ">") != null)] | any | not)]) as $missing_queries
    # Claude Code saves a large tool result to a file: its messages are not in the stream.
    | ([$res[] | select(.use.name | test("slack_search")) | select(.body | startswith("<persisted-output>"))]
        | length) as $persisted
    | [$searches[] | (.r.results? // "") | split("\n### Result ")[1:][]
        | cap("\nChannel: (?<chan>[^\n]*)") as $c
        | cap("\nFrom: (?<name>[^\n]*?)(?: <[^>\n]*>)? \\(ID: (?<id>[A-Z0-9]+)\\)(?<rest>[^\n]*)") as $f
        | cap("\nMessage_ts: (?<ts>[0-9]+)") as $t
        | cap("\nText: \n(?<text>[\\s\\S]*?)(?:\nContext (?:before|after): |\n\n---|$)") as $x
        | select($f.id != null and $f.id != $me and ($f.rest | contains("[BOT]") | not) and $t.ts != null)
        | ($x.text // "") as $text
        | ($c.chan // "" | sub(" \\(ID: [^)]*\\)$"; "")) as $chan
        | (if $chan | test("^(DM|Group DM|Multi-party DM|mpdm)"; "i") then "dm"
           elif $me != null and ($text | contains("<@" + $me)) then "@"
           elif $shchan != "" and $chan == $shchan then "sh"
           else empty end) as $via
        | ($text | [scan("https://github\\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+")] | unique[])
        | {url: ., via: $via, from: $f.name, at: ($t.ts | tonumber | todate),
           text: ($text | gsub("(^|\n)>[ ]?"; " ") | gsub("<(?<u>https?://[^|>]+)\\|[^>]*>"; "\(.u)") | ltrimstr(" ") | .[0:120])}] as $slack
    | [$res[] | select(.use.name | test("get_notifications")) | .body | fromjson? | .notifications[]?
        | select((.type // "" | test("ReviewRequested"; "i")) and .archivedAt == null)
        | {url: null, title, via: "linear", from: (.subtitle // "" | sub(" (re-)?requested.*$"; "")),
           at: (.createdAt | sub("\\.[0-9]+Z$"; "Z")), text: ((.subtitle // "") + ": " + (.title // ""))}] as $linear
    | {error: (if $me == null then "no Slack profile"
               elif ($missing_queries | length) > 0 then "missing searches: " + ($missing_queries | join(", "))
               elif $missing_pages > 0 then "\($missing_pages) Slack result pages not fetched"
               elif $persisted > 0 then "\($persisted) Slack result pages too large (saved to a file)"
               elif ([$res[] | select(.use.name | test("get_notifications"))] | length) == 0 then "no Linear notifications"
               else null end),
       items: ($slack | group_by([.url, .via]) | map(if .[0].via == "sh" then .[] else min_by(.at) end)),
       linear: ($linear | group_by(.title) | map(min_by(.at)))}'
}

# _z_req_linear_urls — a JSON array of Linear requests ({title, …}) on
# stdin → the same entries with the GitHub PR url, found by the exact title
# (ZSE_REQ_LINEAR_SEARCH, one GraphQL call); entries without a match drop.
_z_req_linear_urls() {
  emulate -L zsh
  local jq=${ZSE_JQ:-jq} in q vars=() i n
  in=$(cat)
  n=$(print -r -- "$in" | $jq length) || return 1
  if ((n == 0)); then print -r -- '[]'; return 0; fi
  q='query('
  for i in {1..$n}; do q+="\$q$i: String!,"; done
  q="${q%,}) {"
  for i in {1..$n}; do
    q+=" s$i: search(query: \$q$i, type: ISSUE, first: 5) { nodes { ... on PullRequest { url title } } }"
    vars+=(-f "q$i=${ZSE_REQ_LINEAR_SEARCH} in:title \"$(print -r -- "$in" | $jq -r --argjson i $((i - 1)) '.[$i].title | gsub("[\"\\\\]"; " ")')\"")
  done
  q+=' }'
  ${ZSE_TIMEOUT:-timeout} 30 gh api graphql -f query="$q" "${vars[@]}" 2>/dev/null \
    | $jq -c --argjson in "$in" '
        [range(0; $in | length) as $i | $in[$i] as $r
         | (.data["s\($i + 1)"].nodes // [] | map(select(.title == $r.title)) | first) as $m
         | select($m != null) | $r + {url: $m.url} | del(.title)]'
}

_z_req_slack() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local lock=$1 now=$EPOCHSECONDS last since out new old merged q i
  local jq=${ZSE_JQ:-jq}
  # The whole window on every search: one search costs about the same for
  # one day or for ZSE_REQ_DAYS days.
  since=$((now - ZSE_REQ_DAYS * 86400))
  local p qs=() reply
  _z_req_slack_queries
  for q in $reply; do
    if [[ $q == '@me ' ]]; then
      qs+=("   - filters \`after:BEFORE\`, keywords \`[\"github\", \"pull\", \"<@MY_ID>\"]\` (MY_ID: my User ID from step 1)")
    else
      qs+=("   - filters \`${q}after:BEFORE\`, keywords \`[\"github\", \"pull\"]\`")
    fi
  done
  p=${ZSE_REQ_SLACK_PROMPT//QUERIES/${(pj:\n:)qs}}
  p=${p//BEFORE/$(TZ=UTC strftime '%Y-%m-%d' $((since - 86400)))}
  out=$(
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    MAX_MCP_OUTPUT_TOKENS=60000 ${ZSE_TIMEOUT:-timeout} $ZSE_REQ_SLACK_TIMEOUT claude -p --model haiku \
      --allowedTools $ZSE_REQ_SLACK_TOOLS \
      --output-format stream-json --verbose "$p" </dev/null 2>>"$lock/err"
  ) || { ZSE_REQ_WHY="search: $(_z_req_why $? "$lock/err")"; return 1; }
  local parsed err
  parsed=$(print -r -- "$out" | _z_req_slack_parse) || { ZSE_REQ_WHY='search output not readable'; return 1; }
  err=$(print -r -- "$parsed" | $jq -r '.error // empty')
  if [[ -n $err ]]; then
    print -r -- "$err" >"$ZSE_REQ_DIR/slack.why"
    ZSE_REQ_WHY=$err
    return 1
  fi
  rm -f "$ZSE_REQ_DIR/slack.why"
  local linear
  linear=$(print -r -- "$parsed" | $jq -c .linear | _z_req_linear_urls) || return 1
  new=$(print -r -- "$parsed" | $jq -c --argjson l "$linear" '.items + $l') || return 1
  # SH: each message counts only when sent in one of your shifts, before
  # the merge keeps the oldest one per PR (an earlier post outside the
  # shift must not hide a ping in it).
  local shifts=null
  _z_req_shifts && shifts=$(<"$ZSE_REQ_DIR/shifts.json")
  new=$(print -r -- "$new" | $jq -c --argjson shifts "$shifts" '
    [.[] | . as $r | select(.via != "sh" or $shifts == null
      or any($shifts[]; .start <= ($r.at[0:19]) and ($r.at[0:19]) < .end))]') || return 1
  old=$($jq -c '[.[] | {url, via: .source, from, at, text}]' "$ZSE_REQ_DIR/slack.json" 2>/dev/null) || old='[]'
  # One entry per URL and source: the earliest request.
  merged=$($jq -nc --argjson a "$old" --argjson b "$new" \
    --arg cut "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((now - ZSE_REQ_DAYS * 86400)))" '
    $a + $b | map(select(.at >= $cut)) | group_by([.url, .via]) | map(min_by(.at))') || return 1
  # PR data and my latest review, for all PRs in one GraphQL call.
  local -a urls=(${(f)"$(print -r -- "$merged" | $jq -r '[.[].url] | unique[]')"})
  local pr_data='{}'
  if (($#urls)); then
    q='query { viewer { login }'
    for i in {1..$#urls}; do
      [[ $urls[i] =~ '^https://github.com/([^/]+)/([^/]+)/pull/([0-9]+)$' ]] || continue
      q+=" p$i: repository(owner: \"$match[1]\", name: \"$match[2]\") { pullRequest(number: $match[3]) { url title state author { login } reviews(last: 30) { nodes { author { login } submittedAt } } } }"
    done
    q+=' }'
    pr_data=$(${ZSE_TIMEOUT:-timeout} 30 gh api graphql -f query="$q" 2>>"$lock/err") \
      || { ZSE_REQ_WHY="PR data: $(_z_req_why $? "$lock/err")"; return 1; }
    pr_data=$(print -r -- "$pr_data" | $jq -c '.data as $d | ($d.viewer.login) as $me
          | [$d | to_entries[] | select(.key != "viewer") | .value.pullRequest
             | select(. != null and .author.login != $me)
             | {key: .url, value: {title, state, author: (.author.login // "" | sub("\\[bot\\]$"; "")),
                 reviewed: ([.reviews.nodes[] | select(.author.login == $me) | .submittedAt] | max)}}]
          | from_entries') || { ZSE_REQ_WHY='PR data not readable'; return 1; }
  fi
  print -r -- "$merged" | $jq -c --argjson prs "$pr_data" --argjson shifts "$shifts" '
    [.[] | . as $r | $prs[$r.url] as $p | select($p != null and $p.state == "OPEN")
     | select(.via != "sh" or $shifts == null
              or any($shifts[]; .start <= ($r.at[0:19]) and ($r.at[0:19]) < .end))
     | ($r.url | capture("^https://github\\.com/(?<o>[^/]+)/(?<n>[^/]+)/pull/(?<num>[0-9]+)$")) as $m
     | {url, repo: "\($m.o)/\($m.n)", number: ($m.num | tonumber), title: $p.title, author: $p.author,
        at, source: .via, group: (if .via == "linear" or .via == "sh" then .via else "slack" end),
        from, text, reviewed: $p.reviewed}]' >"$lock/out" || return 1
  mv "$lock/out" "$ZSE_REQ_DIR/slack.json"
  print -r -- "$now" >"$ZSE_REQ_DIR/last-slack-search"
}

# _z_req_rereview LOCKDIR — open PRs by others that you reviewed, with
# commits after your latest review (updated in the last ZSE_REQ_DAYS days;
# one GraphQL search). `at` is the newest commit.
_z_req_rereview() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local q json
  q="is:pr is:open reviewed-by:@me -author:@me archived:false updated:>=$(TZ=UTC strftime '%Y-%m-%d' $((EPOCHSECONDS - ZSE_REQ_DAYS * 86400)))"
  json=$(${ZSE_TIMEOUT:-timeout} 30 gh api graphql -f q="$q" -f query='
    query($q: String!) { viewer { login }
      search(type: ISSUE, query: $q, first: 50) { nodes { ... on PullRequest {
        url number title repository { nameWithOwner } author { login }
        commits(last: 1) { nodes { commit { committedDate } } }
        reviews(last: 50) { nodes { author { login } submittedAt } } } } } }' 2>>"$1/err") \
    || { ZSE_REQ_WHY=$(_z_req_why $? "$1/err"); return 1; }
  json=$(print -r -- "$json" | ${ZSE_JQ:-jq} -c '.data.viewer.login as $me | [.data.search.nodes[] | select(.url)
        | ([.reviews.nodes[] | select(.author.login == $me) | .submittedAt] | max) as $mine
        | (.commits.nodes[0].commit.committedDate // "") as $last
        | select($mine != null and $last > $mine)
        | {url, repo: .repository.nameWithOwner, number, title,
           author: (.author.login // "" | sub("^app/"; "") | sub("\\[bot\\]$"; "")),
           at: $last, source: "rereview"}]') || { ZSE_REQ_WHY='unexpected gh output'; return 1; }
  [[ -n $json ]] || { ZSE_REQ_WHY='empty gh output'; return 1; }
  print -r -- "$json" >"$1/out" && mv "$1/out" "$ZSE_REQ_DIR/rereview.json"
}

# _z_req_notify — reload the picker's requests view (no-op without one).
_z_req_notify() {
  [[ -n ${ZSE_FZF_SOCK:-} && -S $ZSE_FZF_SOCK ]] || return 0
  curl -s --max-time 2 --unix-socket "$ZSE_FZF_SOCK" -X POST http://localhost \
    -d "transform:$ZSE_ZCALL _z_req_on_update" >/dev/null 2>&1
}

# fzf actions. The prompt says which view is open.
_z_req_on_update() {
  [[ $FZF_PROMPT == requests* ]] && print -r -- "reload($ZSE_ZCALL _z_req_lines)"
}
_z_req_toggle() {
  if [[ $FZF_PROMPT == requests* ]]; then
    print -r -- "change-prompt(> )+reload($ZSE_ZCALL _z_pick_lines --cached)+change-header:$(_z_pick_header)"
  else
    print -r -- "change-prompt(requests> )+reload($ZSE_ZCALL _z_req_lines --fetch)+change-header:$(_z_req_header)"
  fi
}
_z_req_refresh() {
  if [[ $FZF_PROMPT == requests* ]]; then
    print -r -- "reload($ZSE_ZCALL _z_req_lines --fetch)"
  else
    print -r -- "reload($ZSE_ZCALL _z_pick_lines)"
  fi
}
# The headers: keys, then a short legend (one line: fzf's change-header).
_z_pick_header() {
  # Stopped sessions with news from the hibernation watch (#79): `⏾3`.
  local -i n=0
  [[ $ZSE_HIBERNATE != off && -r $ZSE_HIB_DIR/view.tsv ]] && n=${#${(M)${(f)"$(<$ZSE_HIB_DIR/view.tsv)"}:#news$'\t'*}}
  ((n)) && print -rn -- "⏾$n news · "
  [[ -e $ZSE_CLAUDE_AUTH_FILE ]] && print -rn -- "⚠ Claude sign-in expired: run claude, /login · "
  print -r -- "Enter switch · Tab requests · ^R reload · ^X kill · ^L log │ NEW: ${ZSE_NEW_GLYPH[1]} commits ${ZSE_NEW_GLYPH[2]} comments ${ZSE_NEW_GLYPH[3]} reviews · AGE (review): the author's wait"
}
_z_req_header() {
  print -r -- 'Enter review (dim: open session) · paste a PR URL + Enter: review it · Tab sessions · ^R search · ^L log │ WAIT: the author'"'"'s wait · AGE: PR age'
}

# _z_req_lines [--fetch] — the requests view: a status line, then one row
# per PR ("key<TAB>display"; the key is the PR URL, or the name of its
# review session), grouped by source in ZSE_REQ_SOURCES order (a PR in
# more than one source goes to the first), oldest first. --fetch starts the
# sources in the background first.
_z_req_lines() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  zmodload -F zsh/stat b:zstat
  local src n u e=$'\e'
  # Sources started here count as searching before their lock appears.
  local -A started
  if [[ ${1:-} == --fetch ]]; then
    mkdir -p "$ZSE_REQ_DIR"
    for src in $ZSE_REQ_SOURCES; do
      ( _z_req_fetch "$src" ) </dev/null >/dev/null 2>&1 &!
      started[$src]=1
    done
  fi
  _z_reg_load
  local -i width=$(_z_pick_width) rest
  # Review sessions by PR URL.
  local -A sess
  for n in $(_z_reg_names); do
    _z_rg "$n" use_case; [[ $REPLY == review ]] || continue
    _z_rg "$n" url; u=$REPLY
    [[ -n $u ]] && sess[$u]=$n
  done

  # Status: per source, loading / failed / the age of its cache.
  local -a st mt ef
  for src in $ZSE_REQ_SOURCES; do
    if [[ -n ${started[$src]:-} || -d $ZSE_REQ_DIR/$src.lock ]]; then
      st+="${ZSE_REQ_LABEL[$src]} … searching"
    elif [[ -r $ZSE_REQ_DIR/$src.error ]]; then
      ef=("${(@f)$(<"$ZSE_REQ_DIR/$src.error")}")
      st+="${ZSE_REQ_LABEL[$src]} ✗ failed ${ef[1]}${ef[2]:+ (${ef[2]})}"
    elif [[ -r $ZSE_REQ_DIR/$src.json ]]; then
      zstat -A mt +mtime "$ZSE_REQ_DIR/$src.json"
      _z_age_r "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $mt[1])"
      st+="${ZSE_REQ_LABEL[$src]} ✓ $REPLY"
    else
      st+="${ZSE_REQ_LABEL[$src]} —"
    fi
  done
  local -a files=() rows=()
  for src in $ZSE_REQ_SOURCES; do
    [[ -r $ZSE_REQ_DIR/$src.json ]] && files+="$ZSE_REQ_DIR/$src.json"
  done
  local order weight
  order=$(print -rl -- $ZSE_REQ_RANK | ${ZSE_JQ:-jq} -Rsc 'split("\n") | map(select(. != ""))')
  weight=$(for src in ${(k)ZSE_REQ_WEIGHT}; do print -r -- "$src ${ZSE_REQ_WEIGHT[$src]}"; done \
    | ${ZSE_JQ:-jq} -Rsc 'split("\n") | map(select(. != "") | split(" ") | {key: .[0], value: (.[1] | tonumber)}) | from_entries')
  # Fields: g, url, repo, number, title, author, at, sources, tree, ticket,
  # sh_at (the oldest SH request), reviewed ("." for an empty tree / ticket /
  # sh_at: `read` joins empty fields).
  (($#files)) && rows=(${(f)"$(${ZSE_JQ:-jq} -rs --argjson order "$order" --argjson weight "$weight" "$ZSE_GROUP_JQ"'
      [.[][]] | group_by(.url)
      | map({url: .[0].url, repo: .[0].repo, number: .[0].number, title: .[0].title,
             author: .[0].author, at: (map(.at) | min),
             head: (map(.head // empty) | first), base: (map(.base // empty) | first),
             ticket: (map(.ticket // empty) | first),
             reviewed: (map(.reviewed // empty) | max),
             name: (map(.name // empty) | first), bot: (map(.bot // false) | any),
             created: (map(.created // empty) | first),
             wait: (map(.wait // empty) | min),
             sh_at: (map(select((.group // .source) == "sh") | .at) | min),
             groups: (map(.group // .source) | unique | sort_by(. as $s | $order | index($s)))})
      | map(. + {g: (0 - ([.groups[] | $weight[.] // 0] | add))})
      | pr_groups[]
      | [.g, .url, .repo, .number, (.title | gsub("\t"; " ")), .author, .at, (.groups | join(",")),
         (if .tree == "" then "." else .tree end),
         # The ticket of every PR (as in the sessions view; a group shows it too).
         (if (.tshow // "") != "" then .tshow elif (.ticket // "") != "" then .ticket else "." end),
         (.sh_at // "."),
         (if .reviewed != null and .reviewed > .at then .reviewed else "." end),
         (.name // "."), (if .bot then "1" else "0" end), (.created // "."), (.wait // ".")] | @tsv
    ' $files 2>/dev/null)"})
  # Column widths: VIA fits the row with the most sources; AUTHOR, TICKET
  # and STATE fit their longest value (none: no column).
  local -i iconw=6 n_src tw=0 aw=6 sw=0 secs wsecs
  local -a via f
  local line tk gi repo num title author at tree ticket sh_at reviewed name bot created wait mat
  local -a srcs
  local key state age wage tier bar agec fg icons head plain prc rc au mk label
  local -a out
  local -A count
  # Pass 1: widths; the STATE text of rows with a session or a review.
  local -A stt tiers
  local -A trank=(sh 1 slack 2 direct 3 other 4)
  local -i maxrank=0
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    via=(${(s:,:)f[8]})
    n_src=$#via
    ((2 * n_src > iconw)) && iconw=$((2 * n_src))
    tk=${f[10]}
    [[ $tk != . ]] && ((${#tk} > tw)) && tw=${#tk}
    name=${f[13]}
    if [[ $name == . ]]; then
      name=${f[6]}
      [[ -n $ZSE_NAME_AFFIX ]] && name=${${name%-$ZSE_NAME_AFFIX}#$ZSE_NAME_AFFIX-}
      name=${name%%[-._]*}
    fi
    [[ ${f[14]} == 1 ]] && name+=" 🤖"
    _z_width_r "$name"
    ((REPLY > aw)) && aw=$REPLY
    u=${f[2]}
    if [[ -n ${sess[$u]:-} ]]; then
      _z_review "${sess[$u]}"
      _z_review_badge_r "${sess[$u]}" 39 running
      state="↪ session${REPLY_STATE:+ · ${REPLY//$'\e'\[[0-9;]#m/}}"
    elif [[ ${f[12]} != (.|) ]]; then
      _z_age_r "${f[12]}"; state="☑ reviewed $REPLY ago"
    else
      state=""
    fi
    stt[$u]=$state
    # The tier: the source with the highest weight (sources come in rank
    # order); the rows that need me, per tier, for the group labels.
    case $via[1] in
      sh|slack) tier=$via[1] ;;
      linear|github|mine) tier=direct ;;
      *) tier=other ;;
    esac
    tiers[$u]=$tier
    [[ -z $state && ! ( $via == rereview && -n ${sess[$u]:-} ) ]] && ((count[$tier]++))
    _z_width_r "$state"
    ((REPLY > sw)) && sw=$REPLY
  done
  ((tw && tw < 6)) && tw=6
  ((sw && sw < 5)) && sw=5
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    gi=$f[1] u=$f[2] repo=$f[3] num=$f[4] title=$f[5] author=$f[6] at=$f[7]
    srcs=(${(s:,:)f[8]})
    tree=${f[9]:#.} ticket=${f[10]:#.} sh_at=${f[11]:#.} reviewed=${f[12]:#.}
    name=${f[13]:#.} bot=${f[14]} created=${f[15]:#.} wait=${f[16]:#.}
    # A cache from before the PR info had no wait: count from the request.
    [[ -z $created && -z $reviewed ]] && wait=$at
    key=$u
    # New commits alone (no request) only count without a review session.
    [[ $srcs == rereview && -n ${sess[$u]:-} ]] && continue
    [[ -n ${sess[$u]:-} ]] && key=${sess[$u]}
    state=${stt[$u]:-}
    # A local review (/review-plus:review, not posted) after the wait
    # started: I reviewed, the author does not wait for me any more.
    mk="${XDG_CACHE_HOME:-$HOME/.cache}/zse/reviews/$repo/$num.json"
    if [[ -n $wait && -r $mk ]]; then
      mat=$(${ZSE_JQ:-jq} -r '.at // ""' "$mk" 2>/dev/null)
      [[ -n $mat && $mat > $wait ]] && wait=""
    fi
    tier=${tiers[$u]}
    # A group separator before each tier, with the rows that need me (the
    # cursor skips it). A stack or ticket group stays together in the group
    # of its first PR: a lower tier inside it does not start a new group.
    if ((trank[$tier] > maxrank)); then
      maxrank=${trank[$tier]}
      label="${ZSE_REQ_TIER_ICON[$tier]:+${ZSE_REQ_TIER_ICON[$tier]} }${ZSE_REQ_TIER_TITLE[$tier]}${count[$tier]:+ · ${count[$tier]}} "
      _z_width_r "$label"
      label+=${(l:width - REPLY::─:)}
      _z_hex_fg_r ${ZSE_REQ_TIER_SEP_COLOR[$tier]}
      out+="${ZSE_SEP}${tier}	${REPLY}${label}${e}[39m"
    fi
    # WAIT: since when the author waits for me (an SH row: since the oldest
    # SH request); AGE: the PR's age.
    agec="" wage='—'
    [[ -n $sh_at ]] && wait=$sh_at
    if [[ -n $wait ]]; then
      _z_age_r "$wait"; wage=$REPLY wsecs=$REPLY_SECS
      # Colour only what someone asked me for (not the `other` tier).
      if [[ -z $state && $tier != other ]]; then
        if [[ -n $sh_at ]]; then
          ((wsecs > ZSE_REQ_SH_LATE)) && agec=${ZSE_REQ_COLOR[sh]} || { ((wsecs > ZSE_REQ_SH_WARN)) && agec=ffff5f; }
        else
          ((wsecs > ZSE_AGE_LATE)) && agec=ff5f5f || { ((wsecs > ZSE_AGE_WARN)) && agec=ffff5f; }
        fi
      fi
    fi
    _z_age_r "${created:-$at}"; age=$REPLY
    icons=""
    for src in $srcs; do
      fg=${ZSE_REQ_COLOR[$src]:-}
      [[ -n $fg && -n $state ]] && { _z_hex_mute_r $fg; fg=$REPLY; }
      if [[ -n $fg ]]; then
        _z_hex_fg_r $fg
        icons+="${REPLY}${ZSE_REQ_ICON[$src]:-?}${e}[39m "
      else
        icons+="${ZSE_REQ_ICON[$src]:-?} "
      fi
    done
    bar=" "
    fg=${ZSE_REQ_TIER_COLOR[$tier]:-}
    [[ -n $fg && -n $state ]] && fg=${ZSE_REQ_UL_COLOR[dim]}
    [[ -n $fg ]] && { _z_hex_fg_r $fg; bar="${REPLY}▌${e}[39m"; }
    # The author by first name (from the PR info; older caches: the login).
    if [[ -z $name ]]; then
      name=$author
      [[ -n $ZSE_NAME_AFFIX ]] && name=${${name%-$ZSE_NAME_AFFIX}#$ZSE_NAME_AFFIX-}
      name=${(C)${name%%[-._]*}}
    fi
    au=$name
    [[ $bot == 1 ]] && au="${e}[3m${name} 🤖${e}[23m" name+=" 🤖"
    # The PR (`infra#7812`) and the ticket in the repo colour, as in the
    # sessions view.
    _z_repo_short_r "${repo#*/}"; prc="$REPLY#$num"
    _z_repo_color_r "$repo"; _z_hex_fg_r $REPLY; rc=$REPLY
    head="$bar ${icons}${(l:iconw - 2 * $#srcs:: :)} ${rc}${prc%%\#*}${e}[39m#${prc#*\#}${(l:16 - ${#prc}:: :)} "
    _z_width_r "$name"
    head+="${au}${(l:aw - REPLY:: :)}"
    ((tw)) && head+="  ${ticket:+${rc}${ticket}${e}[39m}${(l:tw - ${#ticket}:: :)}"
    if ((sw)); then
      _z_width_r "$state"
      head+="  ${state}${(l:sw - REPLY:: :)}"
    fi
    if [[ -n $agec ]]; then
      _z_hex_fg_r $agec
      head+="  ${REPLY}${(l:4:: :)wage}${e}[39m"
    else
      head+="  ${(l:4:: :)wage}"
    fi
    head+=" ${e}[2m${(l:4:: :)age}${e}[22m"
    # The title without the ticket ID (it has its own column).
    if [[ -n $ticket ]]; then
      title=${title//\[$ticket\] /}
      title=${title#$ticket: }
      title=${title#$ticket }
    fi
    title="${tree}${title}"
    plain=${head//$e\[[0-9;]#m/}
    _z_width_r "$plain"
    rest=$((width - REPLY - 2))
    ((rest > width * ZSE_TITLE_PCT / 100)) && rest=$((width * ZSE_TITLE_PCT / 100))
    ((rest > 0 && ${(m)#title} > rest)) && title="${title[1,rest-1]}…"
    if ((rest > 0)); then
      if [[ -z $state && ( $tier == sh || $tier == slack ) ]]; then
        head+="  ${e}[1m${title[1,rest]}${e}[22m"
      else
        head+="  ${title[1,rest]}"
      fi
    fi
    if [[ -n $state ]]; then
      _z_hex_ul_r ${ZSE_REQ_UL_COLOR[dim]}
      out+="$key	${REPLY}${e}[2m${head//$e\[22m/}${e}[22m"
    else
      _z_hex_ul_r ${ZSE_REQ_UL_COLOR[$tier]}
      out+="$key	${REPLY}$head"
    fi
  done
  # Column header (fzf --header-lines=1), then the status line: the state
  # of each source (the counts are in the group labels).
  head="  ${(r:iconw:: :):-VIA} ${(r:16:: :):-PR} ${(r:aw:: :):-AUTHOR}"
  ((tw)) && head+="  ${(r:tw:: :):-TICKET}"
  ((sw)) && head+="  ${(r:sw:: :):-STATE}"
  head+="  WAIT  AGE  TITLE"
  print -r -- "	${e}[2m${head}${e}[22m"
  print -r -- "${ZSE_SEP}status	${e}[2m${(j: · :)st}${e}[22m"
  _z_manual_due_r
  # A weekly check is due: one row (Nerd Material flag).
  ((REPLY)) && print -r -- "zse:weekly	  ${e}[1;38;5;214m"$'\U000f023b'" weekly: $REPLY PR${${REPLY:#1}:+s} reviewed by URL to check against the picker rules${e}[22;39m ${e}[2m(Enter: open a session)${e}[22m"
  _z_improver_due_r
  if [[ $REPLY == first ]]; then
    print -r -- "zse:improver	  ${e}[1;38;5;214m"$'\U000f023b'" weekly: review improver, first run over all your reviews${e}[22;39m ${e}[2m(Enter: open a session)${e}[22m"
  elif [[ -n $REPLY ]]; then
    print -r -- "zse:improver	  ${e}[1;38;5;214m"$'\U000f023b'" weekly: review improver, $REPLY review${${REPLY:#1}:+s} recorded since the last check${e}[22;39m ${e}[2m(Enter: open a session)${e}[22m"
  fi
  _z_friction_due_r
  [[ -n $REPLY ]] &&
    print -r -- "zse:friction	  ${e}[1;38;5;214m"$'\U000f023b'" weekly: friction, ${REPLY% *} new / ${REPLY#* } regressed groups${e}[22;39m ${e}[2m(Enter: open a session)${e}[22m"
  # No rows: no line at all (an empty line is a row with an empty key).
  (($#out == 0)) || print -rl -- $out
}

# ----- Reviews by URL (roadmap #61) -----
#
# A PR that the requests view does not list (the search rules leave it
# out) can still be reviewed: paste its URL into the picker and press
# Enter. zse starts the review session and records the PR, with its GitHub
# data at that time, in ZSE_MANUAL_FILE (one JSON object per line). Once a
# week (ZSE_MANUAL_DAYS after the last check) the requests view shows a
# row "weekly: N PRs …"; Enter on it writes the report (`zse
# manual-report`: per PR the rule that most likely left it out) and opens
# a Claude session in ZSE_MANUAL_REPO that proposes rule changes.
typeset -g ZSE_MANUAL_FILE="${ZSE_MANUAL_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/manual-reviews.jsonl}"
typeset -g ZSE_MANUAL_SEEN="${ZSE_MANUAL_SEEN:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/manual-reviews.checked}"
typeset -g ZSE_MANUAL_REPO="${ZSE_MANUAL_REPO:-${ZSE_GITHUB_DIR:-$HOME/github}/juliusblank/nix-configs}"
typeset -gi ZSE_MANUAL_DAYS=${ZSE_MANUAL_DAYS:-7}

# _z_pr_url_r TEXT — REPLY: the PR URL in TEXT (https://github.com/O/R/pull/N,
# without /files, #… or ?…); fails when there is none.
_z_pr_url_r() {
  REPLY=''
  [[ $1 =~ 'https://github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)/pull/([0-9]+)' ]] || return 1
  REPLY="https://github.com/$match[1]/$match[2]/pull/$match[3]"
}

# _z_manual_add URL — record a PR reviewed by URL (once per URL): the time,
# your login, the request sources whose cache lists it, and its GitHub data
# (author, draft, review requests, assignees, labels, dates, state).
_z_manual_add() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local url=$1 src pr me errf
  local -a listed
  [[ -r $ZSE_MANUAL_FILE ]] && ${ZSE_JQ:-jq} -e --arg u "$url" 'select(.url == $u)' "$ZSE_MANUAL_FILE" >/dev/null 2>&1 \
    && return 0
  for src in $ZSE_REQ_SOURCES; do
    ${ZSE_JQ:-jq} -e --arg u "$url" 'any(.[]; .url == $u)' "$ZSE_REQ_DIR/$src.json" >/dev/null 2>&1 && listed+=$src
  done
  errf=$(mktemp "${TMPDIR:-/tmp}/zse-manual.XXXXXX")
  pr=$(${ZSE_TIMEOUT:-timeout} 20 gh pr view "$url" \
    --json author,isDraft,reviewRequests,assignees,labels,createdAt,updatedAt,state,title,baseRefName 2>"$errf") \
    || { _z_log warn manual "no GitHub data for $url" "$(<"$errf")"; pr=null; }
  rm -f "$errf"
  me=$(${ZSE_TIMEOUT:-timeout} 10 gh api user --jq .login 2>/dev/null)
  mkdir -p "${ZSE_MANUAL_FILE:h}"
  ${ZSE_JQ:-jq} -nc --arg u "$url" --arg at "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS)" \
    --arg me "$me" --argjson pr "${pr:-null}" --arg listed "${(j: :)listed}" \
    '{url: $u, at: $at, me: $me, listed: ($listed | split(" ") | map(select(. != ""))),
      pr: (if $pr == null then null else $pr
           | {title, state, isDraft, createdAt, updatedAt, baseRefName,
              author: .author.login,
              reviewRequests: [.reviewRequests[]? | .login // .slug // .name],
              assignees: [.assignees[]?.login], labels: [.labels[]?.name]} end)}' \
    >>"$ZSE_MANUAL_FILE" || return 1
  _z_log info manual "review by URL: $url${listed:+ (listed in: ${(j:, :)listed})}"
}

# _z_manual_since — the epoch of the last weekly check (0: never).
_z_manual_since() {
  local t=0
  [[ -r $ZSE_MANUAL_SEEN ]] && t=$(<"$ZSE_MANUAL_SEEN")
  [[ $t == <-> ]] || t=0
  print -r -- $t
}

# _z_manual_due_r — REPLY: the number of PRs reviewed by URL since the
# last check when a check is due (ZSE_MANUAL_DAYS after the last check, or
# after the oldest new PR when there was none yet), else 0.
_z_manual_due_r() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  REPLY=0
  [[ -s $ZSE_MANUAL_FILE ]] || return 0
  local -i since=$(_z_manual_since) n first
  local out
  out=$(${ZSE_JQ:-jq} -rs --arg s "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $since)" \
    '[.[] | select(.at > $s)] | "\(length) \(map(.at) | min // "")"' "$ZSE_MANUAL_FILE" 2>/dev/null) || return 0
  n=${out%% *}
  ((n)) || return 0
  if ((since)); then
    first=$since
  else
    first=$(TZ=UTC strftime -r '%Y-%m-%dT%H:%M:%SZ' "${out#* }" 2>/dev/null) || return 0
  fi
  ((EPOCHSECONDS - first >= ZSE_MANUAL_DAYS * 86400)) && REPLY=$n
  return 0
}

# zse manual-report [--all] — the PRs reviewed by URL since the last check
# (--all: every one), as Markdown: per PR its data and the picker rule that
# most likely left it out of the requests view.
_z_manual_report() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime
  local since=0
  [[ ${1:-} == --all ]] || since=$(_z_manual_since)
  if [[ ! -s $ZSE_MANUAL_FILE ]]; then
    print -r -- "No PRs reviewed by URL yet ($ZSE_MANUAL_FILE)."
    return 0
  fi
  ${ZSE_JQ:-jq} -rs --arg s "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $since)" \
    --arg team "${${${ZSE_REQ_QUERY[team]#*team-review-requested:}%% *}:l}" \
    --arg owners "${(j: :)ZSE_REQ_BOT_OWNERS}" --argjson days $ZSE_REQ_DAYS \
    --arg botre "$ZSE_BOT_LOGIN_RE" --arg quiet "$ZSE_QUIET_LOGIN_RE" --arg bot "$ZSE_BOT_NAME" \
    --arg mlabel "${ZSE_REQ_LABEL[mine]}" --arg squad "$(_z_req_squad)" --argjson sqdays $ZSE_REQ_SQUAD_DAYS '
    ($owners | split(" ")) as $o | ($squad | split(" ")) as $sq
    | def reasons:
        .me as $me | .pr as $p | .at as $at
        | ($botre != "" and ($p.author // "" | test($botre; "i"))) as $isbot
        | ($isbot and any($p.assignees[]?; . == $me)) as $mine
        | if (.listed | length) > 0 then ["listed in the picker (\(.listed | join(", "))) when you pasted it: no rule change needed"]
          elif $p == null then ["no GitHub data (gh failed when it was added)"]
          else [
            (if $p.isDraft and ($mine | not) then "draft: the team and bot searches skip drafts" else empty end),
            ($p.reviewRequests as $rr
             | if $mine then "\($bot) PR assigned to you: \"\($mlabel)\" should list it (search failed, or not updated in the last \($days) days?)"
               elif any($rr[]; . == $me) then "review requested from you: \"requested from you\" should list it (search failed, or the request came later)"
               elif any($rr[]; ascii_downcase == $team) then
                 (if $isbot then
                    (if any($p.assignees[]; . as $a | $o | index($a)) then "\($bot) PR for a listed owner: should be listed (search failed?)"
                     else "\($bot) PR; assignees (\($p.assignees | join(", ") | if . == "" then "none" else . end)) not in ZSE_REQ_BOT_OWNERS" end)
                  elif $quiet != "" and ($p.author | test($quiet; "i")) then "author \($p.author): an automation account (ZSE_QUIET_LOGIN_RE), excluded from the team search"
                  else (($sq | index($p.author)) != null) as $insq
                       | (if $insq then $sqdays else $days end) as $w
                       | ((($at | fromdateiso8601) - ($p.updatedAt | fromdateiso8601)) / 86400 | floor) as $idle
                       | if $idle >= $w then "review requested from \($team), but not updated for \($idle) days: older than the \($w)-day window\(if $insq then " for squad authors (ZSE_REQ_SQUAD_DAYS)" else " (ZSE_REQ_DAYS)" end)"
                         else "review requested from \($team), updated \($idle) days before: should be listed (search failed?)" end end)
               elif ($rr | length) == 0 then "no open review request (to you or \($team)); found through another channel"
               else "review requested only from: \($rr | join(", "))" end),
            (if ($p.state // "OPEN") != "OPEN" then "state when added: \($p.state)" else empty end)]
          end;
    [.[] | select(.at > $s)]
    | if length == 0 then "No PRs reviewed by URL since the last check."
      else "# PRs reviewed by URL (\(length))\n",
        (.[] | "## \(.pr.title // .url)\n\n- \(.url)\n- added \(.at[0:16] | sub("T"; " ")) UTC"
          + (if .pr then "; author \(.pr.author); review requests: \(.pr.reviewRequests | join(", ") | if . == "" then "none" else . end); assignees: \(.pr.assignees | join(", ") | if . == "" then "none" else . end); labels: \(.pr.labels | join(", ") | if . == "" then "none" else . end); draft: \(.pr.isDraft); created \(.pr.createdAt[0:10])" else "" end)
          + "\n- why not listed: " + (reasons | join("; ")) + "\n")
      end' "$ZSE_MANUAL_FILE"
}

# _z_manual_open — the weekly check: write the report to
# ~/.cache/zse/requests/manual-report-<date>.md, mark the check as done,
# and start a code session in ZSE_MANUAL_REPO whose first prompt asks
# Claude to propose rule changes.
_z_manual_open() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local day=$(strftime '%Y%m%d' $EPOCHSECONDS) report name
  report="$ZSE_REQ_DIR/manual-report-$day.md"
  mkdir -p "$ZSE_REQ_DIR"
  _z_manual_report >"$report" || return 1
  mkdir -p "${ZSE_MANUAL_SEEN:h}"
  print -r -- $EPOCHSECONDS >"$ZSE_MANUAL_SEEN"
  name="code-nix-picker-rules-$day"
  if ! _z_reg_get "$name" use_case >/dev/null 2>&1; then
    _z_code_reg "$name" "$ZSE_MANUAL_REPO" || return 1
    _z_reg_set "$name" names 2
    _z_reg_set "$name" hint "picker-rules-$day"
    _z_reg_set "$name" prompt "Read $report: PRs I reviewed by pasting their URL, because the zse requests view did not list them. For each one, check why the request rules in home/modules/zse.zsh (ZSE_REQ_QUERY, ZSE_REQ_BOT_OWNERS, ZSE_REQ_DAYS, the Slack queries) left it out, using gh for the current PR data. Then propose rule changes (or say none are needed, for example for a one-off), with the trade-off of each (more noise in the list). Outline the plan and wait for my go-ahead before you edit files."
  fi
  _z_log info manual "weekly check: $report, session $name"
  _zse_switch "$name"
}

# ----- Weekly review-improver check (roadmap #68) -----
#
# review-plus (claude-skills) records each review in ZSE_IMPROVER_DIR and
# /review-plus:improve learns from them. Once a week (ZSE_IMPROVER_DAYS
# after its last-check; at once when it never ran) the requests view shows
# a row "weekly: review improver …"; Enter on it opens a code session in
# ZSE_IMPROVER_REPO whose first prompt runs the check. The check writes
# last-check when it ends, so the row stays until one has finished. No row
# while ZSE_IMPROVER_CONF says off.
typeset -g ZSE_IMPROVER_DIR="${ZSE_IMPROVER_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/review-plus}"
typeset -g ZSE_IMPROVER_CONF="${ZSE_IMPROVER_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/review-plus/improver}"
typeset -g ZSE_IMPROVER_REPO="${ZSE_IMPROVER_REPO:-${ZSE_GITHUB_DIR:-$HOME/github}/jbl-taktile/claude-skills}"
typeset -gi ZSE_IMPROVER_DAYS=${ZSE_IMPROVER_DAYS:-7}

# _z_improver_due_r — REPLY: empty when no check is due; else "first"
# (never checked) or the number of reviews recorded since the last check.
_z_improver_due_r() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  REPLY=''
  [[ -r $ZSE_IMPROVER_CONF && ${$(<"$ZSE_IMPROVER_CONF")//[[:space:]]/} == off ]] && return 0
  local lc=$ZSE_IMPROVER_DIR/last-check at
  local -i since
  if [[ ! -s $lc ]]; then
    REPLY=first
    return 0
  fi
  at=$(<"$lc")
  since=$(TZ=UTC strftime -r '%Y-%m-%dT%H:%M:%SZ' "${at//[[:space:]]/}" 2>/dev/null) || since=0
  ((EPOCHSECONDS - since >= ZSE_IMPROVER_DAYS * 86400)) || return 0
  REPLY=0
  [[ -s $ZSE_IMPROVER_DIR/reviews.jsonl ]] &&
    REPLY=$(${ZSE_JQ:-jq} -rs --arg s "${at//[[:space:]]/}" \
      '[.[] | select(.source == "record" and .at > $s)] | length' \
      "$ZSE_IMPROVER_DIR/reviews.jsonl" 2>/dev/null)
  [[ $REPLY == <-> ]] || REPLY=0
  return 0
}

# _z_improver_preview — the preview of the weekly row: what the check
# does, the last report and the dashboard.
_z_improver_preview() {
  emulate -L zsh
  local -a reports=($ZSE_IMPROVER_DIR/report-*.md(N.On))
  print -r -- "# Weekly review-improver check"
  print
  print -r -- "Enter: /review-plus:improve in a session in $ZSE_IMPROVER_REPO."
  print -r -- "It finds patterns in what you asked for or corrected in your reviews"
  print -r -- "and proposes changes to the review commands (only after your OK)."
  print
  if [[ -s $ZSE_IMPROVER_DIR/last-check ]]; then
    print -r -- "last check: $(<"$ZSE_IMPROVER_DIR/last-check")"
  else
    print -r -- "last check: never (the first run scans all review transcripts)"
  fi
  ((${#reports})) && print -r -- "last report: $reports[1]"
  [[ -r $ZSE_IMPROVER_DIR/dashboard.html ]] && print -r -- "dashboard: file://$ZSE_IMPROVER_DIR/dashboard.html"
  return 0
}

# _z_improver_open — start (or switch to) today's improver session.
_z_improver_open() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local day=$(strftime '%Y%m%d' $EPOCHSECONDS) name prompt=/review-plus:improve
  _z_improver_due_r
  [[ $REPLY == first ]] && prompt+=" --all"
  name="code-review-improver-$day"
  if ! _z_reg_get "$name" use_case >/dev/null 2>&1; then
    _z_code_reg "$name" "$ZSE_IMPROVER_REPO" || return 1
    _z_reg_set "$name" names 2
    _z_reg_set "$name" hint "review-improver-$day"
    _z_reg_set "$name" prompt "$prompt"
  fi
  _z_log info improver "weekly check: session $name"
  _zse_switch "$name"
}

# ----- Weekly friction triage (roadmap #83) -----
#
# `zse-friction` (home/modules/zse-friction.sh) collects failures and
# corrections from the transcripts of all Claude sessions into groups; the
# agent tick runs `zse-friction tick` (a scan once a day). Once a week
# (ZSE_FRICTION_DAYS after last-triage; at once when it never ran) and when
# there are new or regressed groups with ZSE_FRICTION_MIN events or more,
# the requests view shows a row "weekly: friction …"; Enter opens a code
# session in ZSE_FRICTION_REPO whose first prompt is /friction. The skill
# writes last-triage when it ends, so the row stays until a triage has
# finished. No row while ZSE_FRICTION_CONF says off.
typeset -g ZSE_FRICTION_DIR="${ZSE_FRICTION_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/friction}"
typeset -g ZSE_FRICTION_CONF="${ZSE_FRICTION_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/friction}"
typeset -g ZSE_FRICTION_REPO="${ZSE_FRICTION_REPO:-${ZSE_GITHUB_DIR:-$HOME/github}/juliusblank/nix-configs}"
typeset -gi ZSE_FRICTION_DAYS=${ZSE_FRICTION_DAYS:-7} ZSE_FRICTION_MIN=${ZSE_FRICTION_MIN:-2}

# _z_friction_due_r — REPLY: empty when no triage is due; else "N M" (new
# and regressed groups).
_z_friction_due_r() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  REPLY=''
  [[ -r $ZSE_FRICTION_CONF && ${$(<"$ZSE_FRICTION_CONF")//[[:space:]]/} == off ]] && return 0
  [[ -s $ZSE_FRICTION_DIR/groups.json ]] || return 0
  local lt=$ZSE_FRICTION_DIR/last-triage at nm
  local -i since
  if [[ -s $lt ]]; then
    at=$(<"$lt")
    since=$(TZ=UTC strftime -r '%Y-%m-%dT%H:%M:%SZ' "${at//[[:space:]]/}" 2>/dev/null) || since=0
    ((EPOCHSECONDS - since >= ZSE_FRICTION_DAYS * 86400)) || return 0
  fi
  nm=$(${ZSE_JQ:-jq} -r --argjson min $ZSE_FRICTION_MIN \
    '[.[] | select(.count >= $min)] | "\(map(select(.state == "new")) | length) \(map(select(.state == "regressed")) | length)"' \
    "$ZSE_FRICTION_DIR/groups.json" 2>/dev/null)
  [[ $nm == <->' '<-> && $nm != '0 0' ]] && REPLY=$nm
  return 0
}

# _z_friction_preview — the preview of the weekly row: what the triage does
# and the top five groups.
_z_friction_preview() {
  emulate -L zsh
  print -r -- "# Weekly friction triage"
  print
  print -r -- "Enter: /friction in a session in $ZSE_FRICTION_REPO."
  print -r -- "It finds the cause of each new or regressed group of failures and"
  print -r -- "corrections, and proposes one fix at a time (a PR only after your OK)."
  print
  local f
  for f in last-triage last-scan; do
    if [[ -s $ZSE_FRICTION_DIR/$f ]]; then
      print -r -- "${f//-/ }: $(<"$ZSE_FRICTION_DIR/$f")"
    else
      print -r -- "${f//-/ }: never"
    fi
  done
  print
  ${ZSE_FRICTION_CMD:-zse-friction} report 2>/dev/null | head -n 6 | cut -c 1-160
  return 0
}

# _z_friction_open — start (or switch to) today's triage session.
_z_friction_open() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local day=$(strftime '%Y%m%d' $EPOCHSECONDS) name
  name="code-friction-$day"
  if ! _z_reg_get "$name" use_case >/dev/null 2>&1; then
    _z_code_reg "$name" "$ZSE_FRICTION_REPO" || return 1
    _z_reg_set "$name" names 2
    _z_reg_set "$name" hint "friction-$day"
    _z_reg_set "$name" prompt /friction
  fi
  _z_log info friction "weekly triage: session $name"
  _zse_switch "$name"
}

# _z_status_icon NAME USE_CASE [STALE] — the coloured status icon of a
# review, ticket or project session (grey when STALE is set; `·` when the
# state is unknown); fails for other use cases.
_z_status_icon() { _z_status_icon_r "$@" || return 1; print -rn -- "$REPLY"; }
# _z_status_icon_r NAME USE_CASE [STALE] — the same in REPLY (no subshell).
_z_status_icon_r() {
  local k="" gh rv e=$'\e'
  case $2 in
    review)
      # The review state (do I need to act?); a merged or closed PR wins.
      _z_review "$1"; rv=$REPLY
      _z_sg "$1" gh; gh=$REPLY
      [[ $gh == (merged|closed) ]] && rv=$gh
      if [[ -n $rv ]]; then k=rv-$rv; elif [[ -n $gh ]]; then k=pr-$gh; fi
      ;;
    ticket | project) _z_sg "$1" lin; k=$REPLY ;;
    *) REPLY=""; return 1 ;;
  esac
  if [[ -z ${ZSE_STATUS_ICON[$k]:-} ]]; then
    REPLY="${e}[90m·${e}[39m"
  elif [[ -n $3 ]]; then
    REPLY="${e}[90m${ZSE_STATUS_ICON[$k]}${e}[39m"
  else
    _z_hex_fg_r ${ZSE_STATUS_COLOR[$k]}
    REPLY="${REPLY}${ZSE_STATUS_ICON[$k]}${e}[39m"
  fi
}

# _z_hex_ul RRGGBB — the SGR sequence for a truecolor underline colour.
_z_hex_ul_r() { REPLY=$'\e'"[58;2;$((16#${1[1,2]}));$((16#${1[3,4]}));$((16#${1[5,6]}))m"; }
_z_hex_ul() { print -rn -- $'\e'"[58;2;$((16#${1[1,2]}));$((16#${1[3,4]}));$((16#${1[5,6]}))m"; }

# _z_width TEXT — the width in cells of plain TEXT. A Nerd Font glyph
# (Private Use Area) is one cell in the font; depending on its wcwidth data,
# zsh counts it as zero or one cell: add one only for those it counts as zero.
# _z_width_r TEXT — the same in REPLY (no subshell).
_z_width_r() {
  local pua=${1//[^$'\ue000'-$'\uf8ff'$'\U000f0000'-$'\U000ffffd']/}
  REPLY=$((${(m)#1} + ${#pua} - ${(m)#pua}))
}
_z_width() { _z_width_r "$1"; print -r -- $REPLY; }

# _z_hex_mute RRGGBB — the colour at 55 % brightness (for dimmed rows).
_z_hex_mute_r() { printf -v REPLY '%02x%02x%02x' $((16#${1[1,2]} * 55 / 100)) $((16#${1[3,4]} * 55 / 100)) $((16#${1[5,6]} * 55 / 100)); }
_z_hex_mute() { printf '%02x%02x%02x' $((16#${1[1,2]} * 55 / 100)) $((16#${1[3,4]} * 55 / 100)) $((16#${1[5,6]} * 55 / 100)); }

# _z_hex_fg RRGGBB — the SGR sequence for a truecolor foreground.
_z_hex_fg_r() { REPLY=$'\e'"[38;2;$((16#${1[1,2]}));$((16#${1[3,4]}));$((16#${1[5,6]}))m"; }
_z_hex_fg() { print -rn -- $'\e'"[38;2;$((16#${1[1,2]}));$((16#${1[3,4]}));$((16#${1[5,6]}))m"; }

# zse pick — fzf over all sessions (Ctrl Space in Zellij); Enter switches
# (a stopped session is restored first), Ctrl-R reloads, Tab shows the
# review requests (Enter starts the review). The list cycles
# (down on the last row goes to the first). Group separators have a
# `zse:sep:` key (ZSE_SEP): the cursor moves over them and Enter on one does
# nothing.
_zse_pick() {
  emulate -L zsh
  local choice key
  # The cursor skips separators: `$skip down` moves on when the row is one.
  local skip="case {1} in '' | $ZSE_SEP*) echo"
  local -A skipto=(down "$skip down ;; esac" up "$skip up ;; esac")
  # Enter: a pasted PR URL in the query starts its review (print-query; the
  # PR may be missing from the list); else the row, not a separator.
  local enter="case {q} in *github.com/*/pull/[0-9]*) echo print-query ;; *) case {1} in '' | $ZSE_SEP*) ;; *) echo accept ;; esac ;; esac"
  mkdir -p "$ZSE_REQ_DIR" && chmod 700 "$ZSE_REQ_DIR"
  # Sockets of pickers that did not close normally.
  rm -f "$ZSE_REQ_DIR"/fzf-*.sock(N=mh+12)
  local -x ZSE_FZF_SOCK="$ZSE_REQ_DIR/fzf-$$.sock"
  rm -f "$ZSE_FZF_SOCK"
  # The list comes from cached data at once; the background jobs reload it
  # through the --listen socket when their data is in.
  (_z_stale_refresh) &>/dev/null &!
  (_z_activity_refresh) &>/dev/null &!
  choice=$(COLUMNS=${COLUMNS:-$(tput cols 2>/dev/null)} _z_pick_lines --cached \
    | fzf --ansi --delimiter=$'\t' --with-nth=2.. --layout=reverse --cycle \
    --color='fg+:bold,bg+:#3d4a66,pointer:#ffaf00' --pointer='▌' \
    --listen-unsafe="$ZSE_FZF_SOCK" --track --id-nth=1 --header-lines=1 \
    --header="$(_z_pick_header)" \
    --preview="zsh -c 'source \"\$ZSE_SOURCE\"; _z_pick_preview \"\$1\"' zse {1}" \
    --preview-window='down,40%,wrap' \
    --bind="result:transform:${skipto[down]}" \
    --bind="down:down+transform:${skipto[down]}" \
    --bind="ctrl-j:down+transform:${skipto[down]}" \
    --bind="ctrl-n:down+transform:${skipto[down]}" \
    --bind="up:up+transform:${skipto[up]}" \
    --bind="ctrl-k:up+transform:${skipto[up]}" \
    --bind="ctrl-p:up+transform:${skipto[up]}" \
    --bind="enter:transform:$enter" \
    --bind="tab:transform:$ZSE_ZCALL _z_req_toggle" \
    --bind="ctrl-r:transform:$ZSE_ZCALL _z_req_refresh" \
    --bind="ctrl-l:execute($ZSE_ZCALL _z_log_view)" \
    --bind="ctrl-x:execute($ZSE_ZCALL _z_pick_kill {1})+transform:$ZSE_ZCALL _z_req_refresh")
  rm -f "$ZSE_FZF_SOCK"
  key=${choice%%$'\t'*}
  [[ -n $key && $key != $ZSE_SEP* ]] || return 0
  if [[ $key == zse:weekly ]]; then
    _z_manual_open
    return
  fi
  if [[ $key == zse:improver ]]; then
    _z_improver_open
    return
  fi
  if [[ $key == zse:friction ]]; then
    _z_friction_open
    return
  fi
  if [[ $key == zse:close ]]; then
    _z_hib_close_open
    return
  fi
  # A pasted URL (the query, no row): record it for the weekly check.
  if [[ $choice != *$'\t'* ]]; then
    _z_pr_url_r "$key" || return 0
    key=$REPLY
    _z_manual_add "$key"
  fi
  if [[ $key == https://* ]]; then
    ZSE_AWS_ASK=0 zse -l review "$key"
  else
    _zse_switch "$key"
  fi
}

# ----- Commands -----

_zse_help() {
  cat <<'EOF'
usage:
  zse [-l USE_CASE] [-a AWS_PROFILE[,…]] [-t HINT] [-r ID] [-C DIR] [NAME]
                                             start NAME, or attach if it runs;
                                             -r: a new session resumes Claude
                                             conversation ID; -C: the start
                                             folder of a new session (a ticket
                                             outside a repo: the repo of its
                                             linked PRs, else a list)
  zse [-l project] --join LINK [SLUG]        new project session that joins a
                                             running project: first prompt
                                             /tktl-eng-delivery:project-join LINK
  zse ls                                     list registered and running sessions
  zse pick                                   pick a session with fzf (Ctrl Space)
  zse color [--all | NAME]                   set Claude's colour in running sessions
  zse stop [NAME | --all [--force]]          stop a session, keep it registered
  zse kill [--yes-safe | --auto] [NAME]      end a session; asks for worktree and conversation
  zse done [--undo] [NAME] [REASON]          mark a session as done (Claude runs it at the end)
  zse restore [NAME...]                      start stopped sessions in the background
  zse restart --all | NAME...                stop running sessions, start them again
  zse switch NAME                            switch to NAME (start it if stopped)
  zse migrate NAME... | --all [--force]      give old-style sessions the new names
  zse log [-f] [-n N]                        show the log (background searches, errors)
  zse manual-report [--all]                  PRs reviewed by URL and why the picker missed them
  zse aws [NAME [PROFILE...]]                show or set a session's AWS profiles (AWS MCP)
  zse stats [--days N] [--by use-case|session] [--json]
                                             memory and CPU per use case or session
                                             (default: 7 days, by use case), from
                                             the agent's samples every 5 min
  zse agent tick                             one run of the background agent (the
                                             launchd agent zse-agent runs it)
  zse shift cover [request | list | accept ID | decline ID | cancel ID]
                                             incident.io cover requests for your
                                             shift roles (default: request; y/N first)
  zse shift incident [ID | none | auto]      the incident of the shift session's
                                             incident tab (no ID: show it; auto:
                                             the open incident you lead)

  USE_CASE   code (default, or $ZSE_LAYOUT), project, ticket, review,
             review-doc, daily, explore, code-resume, shift, oncall. A registered
             session keeps its use case.
  NAME       default: the current directory name; for `ticket`, the ticket ID;
             for `project` / `explore`, the slug; for `review`, a GitHub PR
             URL; for `review-doc`, a Notion URL or a GitHub PR URL.
             An existing session can also be named by its ticket ID or slug.
             stop / kill default to the current session.
  HINT       up to 3 short words in the name. Without -t, zse suggests one
             from the ticket / PR title (Claude, Haiku) and lets you edit it;
             -t '' means no hint.
  AWS_PROFILE  one or more, comma-separated. A *.core-admin-read profile
             goes to the AWS MCP (read-only). At most one write profile: a
             hint only, the MCP uses its read sibling. No pane gets AWS
             credentials at start: run `assume PROFILE` in a shell pane
             (switch with another `assume`, drop with `unassume`).
             Without -a, a new session gets proposed read profiles from
             ~/.config/zse/aws-rules (repo / team / path rules) and account
             names in the ticket or PR text; a terminal start asks first.
             `zse aws NAME PROFILE...` changes the list; in the session,
             `/mcp` reconnect applies it.
  ID         a Claude session ID (/status). It must have run in the session's
             start directory (ticket / explore: the worktree) and no Claude
             may have it open.

  names      ticket tkt-<ID>-<hint>        review  rev-<repo>-<n>-<hint>
             project proj-<slug>           review-doc doc-<title>-<id8> / doc-<repo>-<n>
             explore exp-<slug>            code, daily: unchanged
             shift   shift-<year>w<week>   (ISO week; in $ZSE_SHIFT_REPO)
             oncall  oncall-<year>w<week>  (ISO week; in $HOME)
             Worktree and branch keep the ticket ID / pr-<n> / slug.

  stop vs kill
    stop   Only stops the Zellij session. Its registry entry, worktree and
           Claude conversation stay: `zse NAME`, `zse switch NAME` or
           `zse restore` brings it back from the current layout and resumes
           the conversation.
    kill   Ends it: offers to remove its .claude/worktrees/<name> worktree,
           removes the welcome sentinel and registry entry,
           then deletes the Zellij session.

  stop --all stops every running session except the current one, e.g.
  before a deploy that changes Zellij; `zse restore` brings them back. It
  skips sessions whose Claude is busy or waits for you, or that have
  background agents running; --force stops them too.

  activity (ls, pick) comes from `claude agents --json`:
    ● busy   ◐ waiting for you   ○ idle   · no Claude / unknown
  review state (ls, pick, tab name), from the review status pane:
    ✱ new: not reviewed yet, or new commits / comments since your review
    ↩ submitted (commented, changes requested)   ✔ approved
    ✗ closed   ⇥ merged
  pick lists reviews that need attention first in their group.

  colours: each type has a colour and four shades; a session gets the
  lowest free shade of its type (registry: shade) and a Zellij theme
  with it from the next start. A new conversation starts with Claude's
  /color for the type; `zse color` sets it in older ones (idle only).

  migrate renames sessions from before the name schema. The worktree, branch
  and Claude conversation stay. A running session is stopped and restored
  (it asks; --force does not); sessions with -a are not restored.

  restart picks up a new layout after a deploy: stop, then restore. It
  skips the current session (stopping it would end the command too);
  --all also skips sessions that use -a, so they keep running.
EOF
}

# _z_resume_check ID DIR — true when Claude conversation ID can be resumed
# by a session whose claude starts in DIR: its transcript exists, it ran in
# DIR (`claude --resume` only finds conversations of the current directory)
# and no running Claude uses it. Prints why not.
_z_resume_check() {
  emulate -L zsh
  setopt extended_glob
  local id=$1 dir=$2 cwd pid
  if [[ $id != [0-9a-f](#c8)-[0-9a-f](#c4)-[0-9a-f](#c4)-[0-9a-f](#c4)-[0-9a-f](#c12) ]]; then
    _z_err "'$id' is not a Claude session ID (see /status in that session)."
    return 1
  fi
  local -a f=("${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id".jsonl(N))
  if ((! ${#f})); then
    _z_err "no transcript for conversation $id."
    return 1
  fi
  cwd=$(${ZSE_JQ:-jq} -r 'select(.cwd != null) | .cwd' "$f[1]" 2>/dev/null | head -n 1)
  if [[ -n $cwd && ${cwd:A} != ${dir:A} ]]; then
    _z_err "conversation $id ran in $cwd, not in $dir. Start the session there."
    return 1
  fi
  pid=$(${ZSE_TIMEOUT:-timeout} 5 claude agents --json 2>/dev/null \
    | ${ZSE_JQ:-jq} -r --arg id "$id" '.[] | select(.sessionId == $id) | "\(.pid) (\(.name // "no name"))"' 2>/dev/null | head -n 1)
  if [[ -n $pid ]]; then
    _z_err "conversation $id is open in Claude pid $pid. Quit it first (/exit)."
    return 1
  fi
}

# zse [-l USE_CASE] [-a AWS_PROFILE] [-t HINT] [-r ID] [-C DIR] [NAME] — start or attach.
#
# An existing session wins (`_z_resolve`: its name, a ticket ID, a project /
# explore slug; for a PR URL the session of that PR). A new session gets a
# name `<type>-<repo>-<id>-<hint>` and its name keys in the registry:
#   ticket      tkt-<ID>-<hint>          hint from the Linear title (Claude)
#   review      rev-<repo>-<n>-<hint>    hint from the PR title (Claude)
#   review-doc  doc-<title>-<id8> (Notion URL) / doc-<repo>-<n> (PR URL)
#   project     proj-<slug>
#   explore     exp-<slug>
# In a terminal zse shows the title and lets you edit the hint first;
# -t HINT skips Claude and the prompt (-t '' = no hint).
# -r ID makes a new session resume an existing Claude conversation
# (_z_resume_check; stored as `conv`) instead of starting its own.
# -C DIR is the start folder of a new session (default: the current one).
# A new ticket session outside a git repo starts in the repo of the PRs
# linked to the ticket, else in one picked by hand (_z_ticket_dir_r, #85).
_zse_start() {
  emulate -L zsh
  local -A opts
  zparseopts -D -E -A opts l: a: t: r: C: -join: || return 1
  # `name` may be inherited from a parent nix devShell (`name=nix-shell-env`);
  # `local` makes it function-scoped and the assignment reads $1 first.
  local name
  name="${1:-${PWD:t}}"
  [[ -z $name || $name == nix-shell-env ]] && name="zellij-$$"
  local use_case_opt=${opts[-l]:-}
  # --join LINK: a project session that joins a running project; its first
  # prompt is `/tktl-eng-delivery:project-join LINK`. Without NAME, the slug
  # comes from a Linear project URL (…/project/<slug>-<id>) or is LINK itself.
  local join=${opts[--join]:-}
  if ((${+opts[--join]})); then
    use_case_opt=${use_case_opt:-project}
    if [[ $use_case_opt != project ]]; then
      _z_err "--join only works for a project session (-l project)."
      return 1
    fi
    if [[ -z $join ]]; then
      _z_err "--join needs a Linear project link or slug."
      return 1
    fi
    if [[ -z ${1:-} ]]; then
      if [[ $join =~ '^https?://linear\.app/[^/]+/project/([^/?#]+)' ]]; then
        name=$match[1]
        [[ $name =~ '^(.+)-[0-9a-f]{8,}$' ]] && name=$match[1]
      elif [[ $join != *[/:]* ]]; then
        name=$join
      fi
    fi
  fi
  local uc=${use_case_opt:-${ZSE_LAYOUT:-code}}
  local has_hint=${+opts[-t]} hint_opt=${opts[-t]:-}

  local review_cwd="" url="" existing="" title="" hint="" aws_text="" shift_cwd="" start_cwd=""
  # -C DIR: the start folder of a new session (a registered one keeps its own).
  if [[ -n ${opts[-C]:-} ]]; then
    if [[ ! -d ${opts[-C]} ]]; then
      _z_err "-C ${opts[-C]}: no such directory."
      return 1
    fi
    start_cwd=${opts[-C]:A}
  fi
  local -a aws_paths
  local -A meta # name keys of a new session

  # shift: one session per ISO week (`shift-2026w49`), whatever the name.
  if [[ $uc == shift ]]; then
    [[ $name == shift-<->w<-> ]] || name=$(_z_shift_name)
    shift_cwd=${ZSE_SHIFT_REPO:-$HOME}
    [[ -d $shift_cwd ]] || shift_cwd=$HOME
    # The roles lookup (about a minute) runs while the session starts.
    (_z_shift_roles >/dev/null 2>&1 &)
  fi
  # oncall (roadmap #80): one session per ISO week (`oncall-2026w49`), in
  # $HOME; the same roles lookup (it reads ZSE_ONCALL_SCHEDULE too).
  if [[ $uc == oncall ]]; then
    [[ $name == oncall-<->w<-> ]] || name=$(_z_oncall_name)
    shift_cwd=$HOME
    (_z_shift_roles >/dev/null 2>&1 &)
  fi

  if [[ $name != http(s|)://* ]] && existing=$(_z_resolve "$name"); then
    name=$existing

  elif [[ ($uc == review || $uc == review-doc) \
    && $name =~ '^https?://github\.com/([^/]+)/([^/]+)/pull/([0-9]+)' ]]; then
    # A GitHub PR URL: the session of that PR, started in ~/github/<owner>/<repo>.
    local owner=$match[1] repo=$match[2] pr=$match[3] old
    url=${name%%[?#]*}
    review_cwd="${ZSE_GITHUB_DIR:-$HOME/github}/$owner/$repo"
    if [[ $uc == review ]]; then old="review-$repo-pr$pr"; else old="review-doc-$repo-pr$pr"; fi
    local n
    for n in $(_z_reg_names); do
      if [[ $(_z_reg_get "$n" use_case) == $uc && $(_z_reg_get "$n" pr) == $pr \
        && $(_z_reg_get "$n" owner) == $owner && $(_z_reg_get "$n" repo) == $repo ]]; then
        existing=$n
        break
      fi
    done
    if [[ -n $existing ]]; then
      name=$existing
    elif _z_reg_get "$old" use_case >/dev/null 2>&1 || [[ $(_z_session_state "$old") != none ]]; then
      # A session from before the name schema. Its name has no owner: refuse
      # one for another checkout (alice/docs#1 vs bob/docs#1), which would
      # resume the other review in the other repo.
      local registered_dir
      registered_dir=$(_z_reg_get "$old" dir 2>/dev/null)
      if [[ -n $registered_dir && $registered_dir != $review_cwd ]]; then
        _z_err "session '$old' already belongs to $registered_dir."
        print -u2 -r "     Run 'zse kill $old' to end it before starting this one."
        return 1
      fi
      name=$old
    else
      if [[ ! -d $review_cwd/.git ]]; then
        _z_err "$review_cwd is not a git checkout. Clone $owner/$repo there first."
        return 1
      fi
      if [[ $uc == review ]]; then
        # One call: the title (hint) and, for the AWS proposal (#65), the
        # branch, body and changed files.
        local -a prv
        prv=("${(@f)$(gh pr view "$pr" -R "$owner/$repo" --json title,body,headRefName,files \
          -q '.title, (.headRefName + " " + ((.body // "") | gsub("\\s+"; " "))), (.files[].path)' 2>/dev/null)}")
        title=${prv[1]:-}
        aws_text="${prv[2]:-}" aws_paths=(${prv[3,-1]})
        if ((has_hint)); then
          hint=$(_z_hint_clean "$hint_opt")
        else
          [[ -n $title ]] && hint=$(_z_hint_ai "$title")
          _z_hint_ask "$owner/$repo#$pr" "$title" "$hint"
          hint=$REPLY
        fi
        name=$(_z_name rev "$(_z_repo_short "$repo")-$pr" "$hint")
      else
        name=$(_z_name doc "$(_z_repo_short "$repo")-$pr")
      fi
      meta=(names 2 owner "$owner" repo "$repo" pr "$pr" wt "pr-$pr" title "$title" hint "$hint")
    fi

  elif [[ $uc == review-doc && $name == http(s|)://* ]]; then
    # A Notion URL: `doc-<title>-<id8>`. The ID suffix makes names unique per
    # page; still refuse a registered session that belongs to another page
    # (or another URL when neither has an ID), because it would resume the
    # other review.
    url=$name
    local slug cand reg_url old_id new_id
    slug=$(_z_doc_slug "$url")
    for cand in "doc-$slug" "review-doc-$slug"; do
      reg_url=$(_z_reg_get "$cand" url 2>/dev/null) || continue
      old_id=$(_z_doc_page_id "$reg_url")
      new_id=$(_z_doc_page_id "$url")
      if [[ ${old_id:-${reg_url%%[?#]*}} != ${new_id:-${url%%[?#]*}} ]]; then
        _z_err "session '$cand' already reviews another doc: $reg_url"
        print -u2 -r "     Run 'zse kill $cand' to end that review, or start this one under another name."
        return 1
      fi
      existing=$cand
      break
    done
    if [[ -n $existing ]]; then
      name=$existing
    else
      name="doc-$slug"
      meta=(names 2 slug "$slug")
    fi

  elif [[ $uc == ticket && $name =~ '^[A-Za-z][A-Za-z0-9]*-[0-9]+$' ]]; then
    local id=${name:u} tk_repo="" tk_hint=""
    # Outside a git repo (and without -C), the ticket's repo is the start
    # folder (roadmap #85): from its linked PRs, else picked by hand.
    local need_repo=0
    [[ -z $start_cwd ]] && ! git -C "$PWD" rev-parse --git-dir >/dev/null 2>&1 && need_repo=1
    if ((has_hint && !need_repo)); then
      hint=$(_z_hint_clean "$hint_opt")
    else
      _z_ticket_info "$id"
      title=$REPLY tk_hint=$REPLY_HINT tk_repo=$REPLY_REPO
      if ((need_repo)); then
        _z_ticket_dir_r "$id" "$tk_repo" || return 1
        start_cwd=$REPLY
      fi
      if ((has_hint)); then
        hint=$(_z_hint_clean "$hint_opt")
      else
        _z_hint_ask "$id" "$title" "$tk_hint"
        hint=$REPLY
      fi
    fi
    name=$(_z_name tkt "$id" "$hint")
    meta=(names 2 ticket "$id" wt "$id" title "$title" hint "$hint")

  elif [[ $uc == project || $uc == explore ]]; then
    local slug=${${name#proj-}#exp-}
    if [[ $uc == project ]]; then
      name="proj-$slug"
      meta=(names 2 slug "$slug")
      [[ -n $join ]] && meta[prompt]="/tktl-eng-delivery:project-join $join"
    else
      name="exp-$slug"
      meta=(names 2 slug "$slug" wt "$slug")
    fi
  fi

  local resume=${opts[-r]:-}
  if [[ -n $resume ]] && { _z_reg_get "$name" use_case >/dev/null 2>&1 || [[ $(_z_session_state "$name") != none ]]; }; then
    _z_err "session '$name' already exists; -r only works for a new session."
    return 1
  fi
  if [[ -n $join ]] && { _z_reg_get "$name" use_case >/dev/null 2>&1 || [[ $(_z_session_state "$name") != none ]]; }; then
    _z_err "session '$name' already exists; --join only works for a new session."
    return 1
  fi

  if [[ $(_z_session_state "$name") == live ]]; then
    if [[ -n ${opts[-a]:-} ]]; then
      _z_err "session '$name' already runs; -a ignored (session uses ${$(_z_reg_get "$name" aws_profile 2>/dev/null):-<none>}). Change it: zse aws $name PROFILE..."
    fi
    _z_attach "$name"
    return
  fi

  # Not running. A registered (stopped) session keeps its use case, start
  # directory and AWS profile unless overridden on the command line.
  local reg_uc reg_dir reg_aws
  if reg_uc=$(_z_reg_get "$name" use_case); then
    reg_dir=$(_z_reg_get "$name" dir)
    reg_aws=$(_z_reg_get "$name" aws_profile)
  fi
  local use_case=${use_case_opt:-${reg_uc:-${ZSE_LAYOUT:-code}}}
  local aws=${opts[-a]:-$reg_aws}
  _z_aws_norm_r "$aws"; aws=$REPLY
  _z_aws_check "$aws" || return 1
  local dir=${review_cwd:-${reg_dir:-${shift_cwd:-${start_cwd:-$PWD}}}}
  if [[ ! -d $dir ]]; then
    _z_err "start directory $dir of '$name' no longer exists. Run 'zse kill $name', then start it again."
    return 1
  fi
  # A ticket session runs `claude --worktree`: it needs a git repo.
  if [[ $use_case == ticket ]] && ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    _z_err "a ticket session needs a git repo, but $dir is not one. Start it from the repo, or use -C DIR."
    return 1
  fi

  # A new session without -a: propose read profiles (#65). A registered
  # session keeps its value, also an empty one.
  if [[ -z $reg_uc && -z ${opts[-a]:-} ]]; then
    local aws_repo="" origin
    if [[ -n ${meta[owner]:-} ]]; then
      aws_repo="${meta[owner]}/${meta[repo]}"
    elif origin=$(git -C "$dir" remote get-url origin 2>/dev/null) \
      && [[ $origin =~ '[:/]([^/:]+)/([^/]+)$' ]]; then
      aws_repo="$match[1]/${match[2]%.git}"
    fi
    _z_aws_recommend_r "$aws_repo" "${${meta[ticket]:-}%%-*}" "${title} ${aws_text}" $aws_paths
    if [[ -n $REPLY ]]; then
      local why=$REPLY_WHY
      _z_aws_propose_r "$name" "$REPLY" "$why"
      aws=$REPLY
      if [[ -n $aws ]]; then
        _z_info "AWS for '$name': ${aws//,/, } ($why). Change it: zse aws $name PROFILE... | none"
        meta[aws_reason]=$why
      fi
    fi
  fi

  # Explore store (#82): a repo store when the start repo has
  # docs/explorations/ (worktree on `explore/<slug>`, as before), else a local
  # store outside every repo (ZSE_EXPLORE_DIR): no worktree, no branch. A
  # registered session keeps its store.
  if [[ $use_case == explore ]]; then
    local store
    store=$(_z_reg_get "$name" store 2>/dev/null) || store=""
    if [[ -z $store ]]; then
      local xroot
      if xroot=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) && [[ -d $xroot/docs/explorations ]]; then
        store=repo
      elif [[ -n $reg_uc ]]; then
        store=repo  # registered before #82: keep its worktree
      else
        store=local
      fi
    fi
    meta[store]=$store
    if [[ $store == local ]]; then
      unset 'meta[wt]'
      [[ -z $reg_uc ]] && _z_info "exploration '${meta[slug]}' uses the local store ${ZSE_EXPLORE_DIR:-~/.config/zse/explorations} (no docs/explorations/ in $dir)."
    fi
  fi

  # Ticket / explore / review: create or reuse the worktree before claude
  # starts (`claude --worktree` reuses it as-is). A new branch starts at the
  # fetched origin default branch: ticket `<prefix>/<ID>`
  # (`_z_ticket_worktree`), explore `explore/<slug>`; a review worktree is
  # detached at the PR head (`_z_review_worktree`). Skipped outside a git repo.
  local root wt=${meta[wt]:-$(_z_worktree_name "$name")}
  if [[ $use_case == (ticket|explore|review) && ${meta[store]:-} != local ]] && root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null); then
    case $use_case in
      ticket) _z_ticket_worktree "$root" "$wt" || return 1 ;;
      explore) _z_branch_worktree "$root" "$wt" "explore/$wt" || return 1 ;;
      review) _z_review_worktree "$root" "$wt" "${meta[pr]:-}" ;;
    esac
  fi

  # Code: a new session starts in its own detached worktree (roadmap #90),
  # so it never changes the main checkout under other sessions. Not when it
  # resumes a conversation (Claude finds it by the start folder).
  if [[ $use_case == code && -z $reg_uc && -z $resume && ${ZSE_CODE_WORKTREE:-on} == on ]]; then
    _z_code_worktree_r "$dir" "$wt" || return 1
    [[ $REPLY != $dir ]] && meta[wt]=$wt
    dir=$REPLY
  fi

  if [[ -n $resume ]]; then
    local cwd=$dir
    [[ $use_case == (ticket|explore) && -n $root ]] && cwd="$root/.claude/worktrees/$wt"
    _z_resume_check "$resume" "$cwd" || return 1
    meta[conv]=$resume
  fi

  # The panes read the name keys at start (`zse-meta`): register them first.
  if [[ -n $url ]] || ((${#meta})); then
    _z_reg_write "$name" "$use_case" "$dir" "$aws" "$url"
    local k
    for k in ${(k)meta}; do
      [[ -n ${meta[$k]} ]] && _z_reg_set "$name" "$k" "${meta[$k]}"
    done
  fi
  _z_launch "$name" "$use_case" "$dir" "$aws"
}

# ----- zse ls: the panel view -----

# _z_fit_r TEXT WIDTH — TEXT cut (…) or padded with spaces to WIDTH cells.
_z_fit_r() {
  _z_cut_r "$1" "$2"
  local t=$REPLY
  _z_width_r "$t"
  REPLY="$t${(l:$(($2 - REPLY)):: :)}"
}

# _z_ls_where_r DIR WIDTH — a short place for DIR: the repo under
# ~/github/<owner>/<repo>, a worktree as <short repo>/<id>; else the end of
# the path. At most WIDTH cells.
_z_ls_where_r() {
  emulate -L zsh
  local d=$1 t gh=${ZSE_GITHUB_DIR:-$HOME/github}
  local -i w=$2
  if [[ $d == $gh/*/* ]]; then
    local -a p=(${(s:/:)${d#$gh/}})
    if [[ ${p[3]:-} == .claude && ${p[4]:-} == worktrees && -n ${p[5]:-} ]]; then
      _z_repo_short_r "${p[2]}"
      t="$REPLY/${p[5]}"
    else
      t=${p[2]}
    fi
    _z_cut_r "$t" $w
    return
  fi
  t=${d/#$HOME/~}
  _z_width_r "$t"
  if ((REPLY > w)); then
    while ((REPLY > w - 2)) && [[ $t == */* ]]; do t=${t#*/}; _z_width_r "$t"; done
    t="…/$t"
    _z_cut_r "$t" $w
    return
  fi
  REPLY=$t
}

# _z_ls_panel — `zse ls` in a terminal: a box like the restart panel, at
# most 88 cells wide. One row per session: state mark, use-case icon, name,
# activity, review or stale status, AWS, place. Returns 1 when the terminal
# is too narrow (the caller prints the plain table).
_z_ls_panel() {
  emulate -L zsh
  local e=$'\e'
  local -i cols=${COLUMNS:-$(tput cols 2>/dev/null)} w
  ((cols > 0)) || cols=80
  w=$((cols < 88 ? cols : 88))
  # │ M I name act stat aws where │ = 2+2+2+29+1+15+1+12+1+3+1+dw+2
  local -i dw=$((w - 71))
  ((dw >= 8)) || return 1
  local -A zstate
  local line
  for line in ${(f)"$(zellij list-sessions --no-formatting 2>/dev/null)"}; do
    [[ $line == *EXITED* ]] && zstate[${line%% *}]=exited || zstate[${line%% *}]=live
  done
  _z_activity_load
  local bc="${e}[38;5;240m" rs="${e}[39m" dim="${e}[2m" nd="${e}[22m"
  local -a rows
  local -i run=0 stop=0 orph=0 untr=0 wait=0 busy=0
  local n uc dir aws awsc state mark icon name act stat where col a word rc
  local -i stale
  local -A seen
  for n in $(_z_reg_names) ${(ko)zstate}; do
    [[ -n ${seen[$n]:-} ]] && continue
    seen[$n]=1
    _z_rg "$n" use_case; uc=$REPLY
    _z_rg "$n" dir; dir=$REPLY
    _z_rg "$n" aws_profile; aws=$REPLY
    if [[ -z $uc ]]; then
      [[ ${zstate[$n]} == live ]] && state=untracked || state=old-exited
    elif [[ ${zstate[$n]:-} == live ]]; then
      state=running
    elif [[ ! -d $dir ]]; then
      state=orphan
    else
      state=stopped
    fi
    case $state in
      running) mark="${e}[38;5;78m●${rs}"; ((run++)) ;;
      stopped) mark="${dim}○${nd}"; ((stop++)) ;;
      orphan) mark="${e}[38;5;203m✗${rs}"; ((orph++)) ;;
      *) mark="${e}[38;5;214m?${rs}"; ((untr++)) ;;
    esac
    icon=${ZSE_ICON[$uc]:-·} col=${ZSE_COLOR[$uc]:-245}
    # Activity: icon and word for a live session, else the state.
    if [[ $state == running || $state == untracked ]]; then
      a=${ZSE_ACT[$n]:-?}
      [[ $a == waiting ]] && ((wait++))
      [[ $a == busy ]] && ((busy++))
      _z_fit_r "$(_z_activity_word "$n")" 13; word=$REPLY
      _z_hex_fg_r ${ZSE_ACT_COLOR[$a]:-8a8a8a}
      if [[ $a == idle || $a == '?' || $a == exited ]]; then
        act="${REPLY}${ZSE_ACT_ICON[$a]:-·}${rs} ${dim}${word}${nd}"
      else
        act="${REPLY}${ZSE_ACT_ICON[$a]:-·} ${word}${rs}"
      fi
    else
      _z_fit_r "$state" 15
      [[ $state == orphan ]] && act="${e}[38;5;203m${REPLY}${rs}" || act="${dim}${REPLY}${nd}"
    fi
    # Status: stale reason first (it says the work is done), else the review.
    stat="" rc=245 stale=0
    _z_stale "$n"
    case $? in
      0) stat=$REPLY rc=78 stale=1 ;;
      2) stat=$REPLY rc=214 ;;
    esac
    if [[ -z $stat ]] && _z_review "$n"; then
      stat="${ZSE_REVIEW_MARK[$REPLY]:-?} $REPLY"
      case $REPLY in
        approved) rc=78 ;; submitted) rc=75 ;; new) rc=214 ;; merged) rc=141 ;; *) rc=245 ;;
      esac
    fi
    _z_fit_r "$stat" 12; stat="${e}[38;5;${rc}m${REPLY}${rs}"
    awsc="   "; [[ -n $aws ]] && awsc="${e}[38;5;214maws${rs}"
    _z_ls_where_r "$dir" $dw; _z_fit_r "$REPLY" $dw; where="${dim}${REPLY}${nd}"
    _z_fit_r "$n" 29; name=$REPLY
    if ((stale)) || [[ $state != running && $state != untracked ]]; then
      name="${dim}${name}${nd}"
    else
      _z_sgr_r "$n" "$uc"; name="${e}[${REPLY}m${name}${e}[0m"
    fi
    rows+=("${bc}│${rs} ${mark} ${e}[38;5;${col}m${icon}${rs} ${name} ${act} ${stat} ${awsc} ${where} ${bc}│${rs}")
  done
  local -i total=${#rows}
  # Header: ╭─ zse ls ──── 47 sessions · 41 running ─╮
  local head=" zse ls " right=" $total session${${total:#1}:+s} · $run running "
  print -r -- "${bc}╭─${rs}${e}[1;38;5;75m${head}${e}[22;39m${bc}${(l:$((w - 4 - ${#head} - ${#right}))::─:)}${rs}${dim}${right}${nd}${bc}─╮${rs}"
  print -rl -- $rows
  local left="$run running · $stop stopped"
  ((orph)) && left+=" · ${e}[38;5;203m$orph orphan${rs}"
  ((untr)) && left+=" · ${e}[38;5;214m$untr untracked${rs}"
  local rt="$wait waiting · $busy busy"
  setopt local_options extended_glob
  local plain=${left//$'\e'\[[0-9;]##m/}
  print -r -- "${bc}├${(l:$((w - 2))::─:)}┤${rs}"
  print -r -- "${bc}│${rs} ${left}${(l:$((w - 4 - ${#plain} - ${#rt})):: :)}${dim}${rt}${nd} ${bc}│${rs}"
  print -r -- "${bc}╰${(l:$((w - 2))::─:)}╯${rs}"
}

_zse_ls() {
  emulate -L zsh
  local -A zstate
  _z_ui_fancy 1 && _z_ls_panel && return 0
  local line
  for line in ${(f)"$(zellij list-sessions --no-formatting 2>/dev/null)"}; do
    if [[ $line == *EXITED* ]]; then
      zstate[${line%% *}]=exited
    else
      zstate[${line%% *}]=live
    fi
  done

  _z_activity_load
  local fmt='%-40s %-12s %-10s %-16s %-14s %-12s %-4s %s\n'
  printf "$fmt" NAME USE_CASE STATE ACTIVITY REVIEW STALE AWS DIR
  local n uc dir aws state act review stale
  for n in $(_z_reg_names); do
    uc=$(_z_reg_get "$n" use_case)
    dir=$(_z_reg_get "$n" dir)
    aws=$(_z_reg_get "$n" aws_profile)
    if [[ ${zstate[$n]:-} == live ]]; then
      state=running
    elif [[ ! -d $dir ]]; then
      state=orphan
    else
      state=stopped
    fi
    act=""
    [[ $state == running ]] && act="${ZSE_ACT_ICON[${ZSE_ACT[$n]:-?}]} $(_z_activity_word "$n")"
    review=""
    _z_review "$n" && review="${ZSE_REVIEW_MARK[$REPLY]:-?} $REPLY"
    stale=""
    _z_stale "$n"; (($? != 1)) && stale=$REPLY
    # The name in the session's colour, padded first (escapes have no width).
    local shown=${(r:40:)n}
    [[ -t 1 ]] && shown=$'\e['"$(_z_sgr "$n" "$uc")m$shown"$'\e[0m'
    printf "%s ${fmt#%-40s }" "$shown" "$uc" "$state" "$act" "$review" "$stale" "${aws:+yes}" "${dir/#$HOME/~}"
    unset "zstate[$n]"
  done
  # Sessions Zellij knows but the registry does not: started without zse,
  # or left over from before the registry.
  for n in ${(ko)zstate}; do
    if [[ ${zstate[$n]} == live ]]; then
      state=untracked
    else
      state=old-exited
    fi
    act=""
    [[ $state == untracked ]] && act="${ZSE_ACT_ICON[${ZSE_ACT[$n]:-?}]} $(_z_activity_word "$n")"
    printf "$fmt" "$n" "-" "$state" "$act" "" "" "" ""
  done
}

# _z_target NAME_OR_EMPTY — the session the given name refers to
# (`_z_resolve`: also a ticket ID or a project / explore slug), or the
# current session.
_z_target() {
  local name=${1:-${ZELLIJ_SESSION_NAME:-}}
  if [[ -z $name ]]; then
    _z_err "no session name given and not inside a Zellij session."
    return 1
  fi
  _z_resolve "$name" 2>/dev/null || print -r -- "$name"
}

# zse stop --all [--force] — stop every live session, registered or not
# (e.g. before a deploy that changes the Zellij version or socket dir).
# Skips the current session (stopping it would end this command too) and,
# without --force, every session whose Claude is busy or waiting for you or
# that has background agents running.
_zse_stop_all() {
  emulate -L zsh
  local force=${1:-} n skipped=0
  _z_activity_load
  for n in $(zellij list-sessions --no-formatting --short 2>/dev/null); do
    [[ $(_z_session_state "$n") == live ]] || continue
    if [[ -n ${ZELLIJ:-} && $n == "${ZELLIJ_SESSION_NAME:-}" ]]; then
      _z_warn "'$n' is the current session — skipped. Run 'zse stop' in it, or 'zse stop --all' outside Zellij."
      continue
    fi
    if [[ -z $force ]] && _z_is_active "$n"; then
      _z_warn "skipped '$n': $(_z_activity_word "$n")."
      ((skipped++))
      continue
    fi
    _zse_stop "$n"
  done
  ((skipped)) && _z_warn "$skipped active session(s) kept running — 'zse stop --all --force' stops them too."
  return 0
}

_zse_stop() {
  emulate -L zsh
  if [[ ${1:-} == --all || ${1:-} == --force && ${2:-} == --all ]]; then
    if [[ ${1:-} == --force || ${2:-} == --force ]]; then
      _zse_stop_all --force
    else
      _zse_stop_all
    fi
    return
  fi
  local name
  name=$(_z_target "${1:-}") || return 1
  if ! _z_reg_get "$name" use_case >/dev/null; then
    _z_err "'$name' is not registered — 'zse restore' cannot bring it back."
  fi
  if [[ $(_z_session_state "$name") == none ]]; then
    _z_warn -1 "'$name' is not running."
    return 0
  fi
  zellij kill-session "$name"
}

# zse kill [--yes-safe] [NAME] — end a session and clean up: the Zellij
# session, the registry entry and caches, the worktree (only when
# _z_worktree_safe; kept when another registered session uses it) and the
# session's own Claude conversation. Asks for the worktree and the
# conversation; --yes-safe does not ask (the picker asks first, and names a
# session that waits for input), and then refuses the current session and a
# busy session or one with running agents. A session whose Claude exited
# (state `exited`) is not active. --auto (the zse agent, #93): as
# --yes-safe, but it also refuses when the session's worktree is not safe
# to remove, so the session stays with it.
_zse_kill() {
  emulate -L zsh
  local yes="" auto=""
  [[ ${1:-} == --yes-safe ]] && { yes=1; shift; }
  [[ ${1:-} == --auto ]] && { yes=1 auto=1; shift; }
  local name
  name=$(_z_target "${1:-}") || return 1
  if ! _z_reg_get "$name" use_case >/dev/null && [[ $(_z_session_state "$name") == none ]]; then
    _z_err "no running or registered session '$name'."
    return 1
  fi
  if [[ -n $yes ]]; then
    if [[ $name == ${ZELLIJ_SESSION_NAME:-} ]]; then
      _z_err "'$name' is the current session — not killed."
      return 1
    fi
    _z_activity_load
    if _z_kill_blocked "$name"; then
      _z_warn "'$name' is active ($(_z_activity_word "$name")) — not killed."
      return 1
    fi
  fi

  # Repo root: the registered start dir, else the current repo.
  local root worktree reg_dir uc review=""
  reg_dir=$(_z_reg_get "$name" dir 2>/dev/null)
  uc=$(_z_reg_get "$name" use_case 2>/dev/null)
  [[ $uc == review* ]] && review=--review
  # The main checkout, also when the session starts in its worktree (#90).
  root=$(_z_main_root "${reg_dir:-$PWD}")
  [[ -n $root ]] && worktree="$root/.claude/worktrees/$(_z_worktree_name "$name")"

  # `review-<repo>-pr<n>` and `review-doc-<repo>-pr<n>` share the `pr-<n>`
  # worktree: keep it while another registered session still uses it.
  local other other_dir other_root
  if [[ -n $worktree && -d $worktree ]]; then
    for other in $(_z_reg_names); do
      [[ $other == $name ]] && continue
      other_dir=$(_z_reg_get "$other" dir 2>/dev/null)
      other_root=$(_z_main_root "${other_dir:-/nonexistent}")
      if [[ -n $other_root \
        && "$other_root/.claude/worktrees/$(_z_worktree_name "$other")" == $worktree ]]; then
        _z_warn -1 "keeping worktree $worktree — session '$other' also uses it."
        worktree=""
        break
      fi
    done
  fi

  # Ask first, then remove: the session ends before its worktree and its
  # transcript go, so Claude does not write to them again.
  local reply rm_wt="" rm_conv="" conv
  [[ -n $worktree && ! -d $worktree ]] && worktree=""
  if [[ -n $auto && -n $worktree ]] && ! reply=$(_z_worktree_safe "$worktree" $review); then
    _z_warn "'$name' not killed: its worktree $worktree is not safe to remove ($reply)."
    return 1
  fi
  if [[ -n $worktree ]]; then
    if [[ -n $yes ]]; then
      rm_wt=1
    else
      printf 'zse: remove worktree %s? [y/N] ' "$worktree"
      read -r reply
      [[ $reply == [yY]* ]] && rm_wt=1 || _z_warn -1 "keeping worktree $worktree."
    fi
  fi
  conv=$(_z_conv_file "$name")
  if [[ -n $conv ]]; then
    if [[ -n $yes ]]; then
      rm_conv=1
    else
      printf 'zse: remove Claude conversation %s (%s)? [y/N] ' "${conv:t:r}" "$(du -h "$conv" | cut -f1 | tr -d ' ')"
      read -r reply
      [[ $reply == [yY]* ]] && rm_conv=1 || _z_warn -1 "keeping conversation ${conv:t:r}."
    fi
  fi

  # --force kills a running session first; also removes a leftover exited one.
  if [[ $(_z_session_state "$name") != none ]]; then
    zellij delete-session --force "$name" >/dev/null
  fi
  [[ -n $rm_wt ]] && _z_cleanup_worktree "$worktree" $review
  [[ -n $rm_conv ]] && _z_conv_remove "$conv"
  unset ZSE_REG_LOADED
  rm -f "$ZSE_CACHE_DIR/$name.welcomed" "$ZSE_CACHE_DIR/$name.claude-pane" "$ZSE_CACHE_DIR/$name.convid" "$(_z_reg_file "$name")" \
    "${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity/$name.pr" "$ZSE_STALE_DIR/$name"
  _z_ok "killed '$name'."
}

# _z_kill_blocked NAME — true when `zse kill --yes-safe` must refuse NAME:
# its Claude is busy or it has running agents (after _z_activity_load).
_z_kill_blocked() {
  [[ ${ZSE_ACT[$1]:-} == busy ]] || ((${ZSE_AGENTS[$1]:-0} > 0))
}

# _z_pick_kill NAME — Ctrl-X in zse pick: check first (the current session
# and a busy one are refused before any question), say what goes and the
# Claude state when it is not idle, ask, then `zse kill --yes-safe`. Rows
# without a session name (group separators, requests) do nothing.
_z_pick_kill() {
  emulate -L zsh
  local name=${1:-} reply what state=""
  [[ -n $name && $name != https://* && $name != zse:* ]] || return 0
  if [[ $name == ${ZELLIJ_SESSION_NAME:-} ]]; then
    _z_err "'$name' is the current session — not killed."
    printf 'press a key '; read -rsk1 reply </dev/tty; return 0
  fi
  _z_activity_load
  if _z_kill_blocked "$name"; then
    _z_warn "'$name' is active ($(_z_activity_word "$name")) — not killed."
    printf 'press a key '; read -rsk1 reply </dev/tty; return 0
  fi
  [[ ${ZSE_ACT[$name]:-} == (waiting|exited) ]] && state=" (${ZSE_ACT_WORD[${ZSE_ACT[$name]}]})"
  _z_kill_what_r "$name"; what=$REPLY
  printf 'kill %s%s: %s? [y/N] ' "$name" "$state" "$what"
  read -rk1 reply </dev/tty
  print
  if [[ $reply == [yY] ]]; then
    _zse_kill --yes-safe "$name"
    printf 'press a key '
    read -rsk1 reply </dev/tty
  fi
}

_zse_restore() {
  emulate -L zsh
  local -a names todo
  local all=""
  if (($#)); then
    names=("$@")
  else
    names=($(_z_reg_names)) all=1
  fi
  local n uc dir
  # Which sessions to start; the rest is said now, before the panel.
  for n in $names; do
    if ! uc=$(_z_reg_get "$n" use_case); then
      _z_warn "'$n' is not registered — skipped."
      continue
    fi
    [[ $(_z_session_state "$n") == live ]] && continue
    dir=$(_z_reg_get "$n" dir)
    if [[ ! -d $dir ]]; then
      _z_warn "'$n': start directory $dir is gone — skipped (zse kill $n)."
      continue
    fi
    todo+=("$n")
  done
  ((${#todo})) || return 0
  _z_start_rows "zse restore${all:+ (all)}" $todo
  return 0
}

# _z_start_rows TITLE NAME... — start the sessions in the background: a
# panel for two or more (in a terminal), else one line each. Sessions that
# do not start are listed at the end with the zellij log.
_z_start_rows() {
  emulate -L zsh
  local title=$1 n uc dir rc
  shift
  local -a failed
  local -i i=0 started=0 panel=0
  (($# > 1)) && [[ -z ${P_TITLE:-} ]] && _z_panel_begin "$title" "$@" && panel=1
  {
    for n in "$@"; do
      ((i++))
      uc=$(_z_reg_get "$n" use_case)
      dir=$(_z_reg_get "$n" dir)
      [[ -n ${P_TITLE:-} ]] && _z_panel_set $i run "starting…"
      _z_launch "$n" "$uc" "$dir" "$(_z_reg_get "$n" aws_profile)" bg
      rc=$?
      if ((rc == 0)); then
        ((started++))
        if [[ -n ${P_TITLE:-} ]]; then
          _z_panel_set $i ok started
        else
          _z_ok "started '$n' ($uc) in ${dir/#$HOME/~}"
        fi
      else
        failed+=("$n")
        # The reason follows below the rows.
        [[ -n ${P_TITLE:-} ]] && _z_panel_set $i fail "did not start"
      fi
    done
  } always {
    ((panel)) && _z_panel_end
  }
  if ((${#failed})); then
    print
    for n in $failed; do
      _z_err "'$n' did not start: the zellij server crashed or hung (ZSE_START_TIMEOUT=$(printf %g $ZSE_START_TIMEOUT)s, 2 tries). Try again: zse restore $n"
    done
    _z_info -2 "log: ${${TMPDIR:-/tmp}%/}/zellij-$(id -u)/zellij-log/zellij.log"
  fi
  ((started)) && _z_info "attach with 'zse <name>' or 'zse switch <name>'."
  ((${#failed} == 0))
}

# zse restart --all | NAME... — stop running sessions, then restore them
# from the current layout (e.g. after a deploy). Skips the current session:
# stopping it would end this command too. `--all` takes every running
# registered session except those with an AWS profile (restore cannot start
# them again); a named AWS session is stopped and restore prints its command.
_zse_restart() {
  emulate -L zsh
  local -a names todo
  local all=""
  if [[ ${1:-} == --all ]]; then
    all=1
    names=($(_z_reg_names))
  elif (($#)); then
    names=("$@")
  else
    _z_err "usage: zse restart --all | NAME..."
    return 1
  fi
  local n uc dir rc
  local -a stopped failed
  local -i i=0 panel=0 started=0
  for n in $names; do
    if [[ -n ${ZELLIJ:-} && $n == "${ZELLIJ_SESSION_NAME:-}" ]]; then
      _z_warn "'$n' is the current session — skipped. Run 'zse restart $n' from another session or outside Zellij."
      continue
    fi
    if ! _z_reg_get "$n" use_case >/dev/null; then
      _z_warn "'$n' is not registered — skipped."
      continue
    fi
    [[ $(_z_session_state "$n") == live ]] || continue
    todo+=("$n")
  done
  if ((!${#todo})); then
    _z_info "no running sessions to restart."
    return 0
  fi
  (($#todo > 1)) && _z_panel_begin "zse restart${all:+ --all}" $todo && panel=1
  {
    # Stop them all first, then start them again.
    for n in $todo; do
      ((i++))
      if ((panel)); then
        _z_panel_set $i run "stopping…"
      else
        _z_spin_begin "stopping '$n'"
      fi
      if ! zellij kill-session "$n" >/dev/null 2>&1; then
        ((panel)) && _z_panel_set $i fail "did not stop"
        _z_spin_end
        _z_err "'$n' did not stop."
        continue
      fi
      # Wait until the server is gone, so restore does not attach to it.
      for _ in {1..20}; do
        [[ $(_z_session_state "$n") == none ]] && break
        ${ZSE_UI_TICK:-:}
        sleep 0.25
      done
      _z_spin_end
      ((panel)) && P_ST[$i]=wait P_MSG[$i]=stopped P_T0[$i]=0
      stopped+=("$n")
    done
    # Start: the rows of the stopped sessions in the same panel.
    i=0
    for n in $todo; do
      ((i++))
      ((${stopped[(Ie)$n]})) || continue
      uc=$(_z_reg_get "$n" use_case) dir=$(_z_reg_get "$n" dir)
      ((panel)) && _z_panel_set $i run "starting…"
      _z_launch "$n" "$uc" "$dir" "$(_z_reg_get "$n" aws_profile)" bg
      rc=$?
      if ((rc == 0)); then
        ((started++))
        if ((panel)); then _z_panel_set $i ok restarted; else _z_ok "restarted '$n' ($uc)"; fi
      else
        failed+=("$n")
        ((panel)) && _z_panel_set $i fail "did not start"
      fi
    done
  } always {
    ((panel)) && _z_panel_end
  }
  if ((${#failed})); then
    print
    for n in $failed; do
      _z_err "'$n' did not start: the zellij server crashed or hung (ZSE_START_TIMEOUT=$(printf %g $ZSE_START_TIMEOUT)s, 2 tries). Try again: zse restore $n"
    done
    _z_info -2 "log: ${${TMPDIR:-/tmp}%/}/zellij-$(id -u)/zellij-log/zellij.log"
    return 1
  fi
  return 0
}

# _z_conv_file NAME — the transcript of the session's own Claude
# conversation (the `conv` key, else _z_conv_id), or nothing.
_z_conv_file() { _z_conv_file_r "$1"; [[ -n $REPLY ]] && print -r -- "$REPLY"; return 0; }
# _z_conv_file_r NAME — the same in REPLY. With ZSE_CONV_MAP=1 (set by the
# picker) one glob finds all transcripts for the whole call.
_z_conv_file_r() {
  emulate -L zsh
  local id dir
  REPLY=""
  _z_rg "$1" conv; id=$REPLY
  if [[ -z $id ]]; then
    _z_rg "$1" dir || { REPLY=""; return 0; }
    dir=$REPLY
    # The derived ID costs a shasum: keep it next to the session cache.
    local idf="$ZSE_CACHE_DIR/$1.convid"
    [[ -r $idf ]] && id=$(<"$idf")
    if [[ ${id%% *} != *-* || ${id#* } != "$dir" ]]; then
      id=$(_z_conv_id "$1" "$dir")
      mkdir -p "$ZSE_CACHE_DIR" && print -r -- "$id $dir" >"$idf"
    else
      id=${id%% *}
    fi
  fi
  REPLY=""
  if [[ -n ${ZSE_CONV_MAP:-} ]]; then
    if [[ -z ${ZSE_CONV_LOADED:-} ]]; then
      typeset -gA ZSE_CONV
      typeset -g ZSE_CONV_LOADED=1
      local p
      for p in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/*.jsonl(N); do
        [[ -z ${ZSE_CONV[${p:t:r}]:-} ]] && ZSE_CONV[${p:t:r}]=$p
      done
    fi
    REPLY=${ZSE_CONV[$id]:-}
    return 0
  fi
  local -a f=("${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id".jsonl(N))
  ((${#f})) && REPLY=$f[1]
  return 0
}

# _z_conv_remove FILE — remove a transcript, its sub-agent folder and the
# project folder when it is then empty.
_z_conv_remove() {
  rm -f -- "$1" && rm -rf -- "${1%.jsonl}"
  rmdir -- "${1:h}" 2>/dev/null
  _z_ok "removed conversation ${1:t:r}"
}

# _z_sha256 — SHA-256 of stdin as `<hex>  -`: shasum (macOS), else
# sha256sum from coreutils (NixOS has no shasum without perl, roadmap #95).
_z_sha256() {
  if (($+commands[shasum])); then
    shasum -a 256
  else
    sha256sum
  fi
}

# _z_conv_id NAME DIR — the conversation ID zse-claude derives for a session
# without a `conv` key (keep in sync with zseClaude in zellij.nix).
_z_conv_id() {
  local h
  h=$(printf 'zse:%s:%s' "$1" "$2" | _z_sha256 | cut -c1-32)
  print -r -- "${h[1,8]}-${h[9,12]}-5${h[14,16]}-8${h[18,20]}-${h[21,32]}"
}

# zse migrate NAME... | --all [--force] — give sessions from before the name
# schema a new name and the name keys (see _zse_start). The worktree, branch
# and Claude conversation stay: `conv` keeps the conversation ID derived from
# the old name. A running session is stopped first (asks; --force does not)
# and restored under the new name; sessions with -a are not restored.
_zse_migrate() {
  emulate -L zsh
  local force="" all=""
  local -a names
  while (($#)); do
    case $1 in
      --force) force=1 ;;
      --all) all=1 ;;
      *) names+=("$1") ;;
    esac
    shift
  done
  if [[ -n $all ]]; then
    names=($(_z_reg_names))
  elif ((!${#names})); then
    _z_err "usage: zse migrate NAME... | --all [--force]"
    return 1
  fi

  local n uc dir new title hint live repo pr owner conv cand d k reply
  local -A meta
  for n in $names; do
    uc=$(_z_reg_get "$n" use_case) || { _z_warn "'$n' is not registered — skipped."; continue; }
    [[ -n $(_z_reg_get "$n" names) ]] && { [[ -z $all ]] && _z_warn -1 "'$n' already uses the name schema."; continue; }
    dir=$(_z_reg_get "$n" dir)
    title="" hint="" meta=()
    case $uc in
      ticket)
        if [[ ! $n =~ '^[A-Za-z][A-Za-z0-9]*-[0-9]+$' ]]; then
          _z_warn -1 "'$n' is not a ticket ID — skipped."
          continue
        fi
        _z_ticket_info "${n:u}"
        title=$REPLY
        _z_hint_ask "$n" "$title" "$REPLY_HINT"
        hint=$REPLY
        new=$(_z_name tkt "${n:u}" "$hint")
        meta=(ticket "${n:u}" wt "$n" title "$title" hint "$hint")
        ;;
      review | review-doc)
        if [[ $n =~ '^review(-doc)?-(.+)-pr([0-9]+)$' ]]; then
          repo=$match[2] pr=$match[3] owner=${${dir:h}:t}
          if [[ $uc == review ]]; then
            title=$(gh pr view "$pr" -R "$owner/$repo" --json title -q .title 2>/dev/null)
            [[ -n $title ]] && hint=$(_z_hint_ai "$title")
            _z_hint_ask "$owner/$repo#$pr" "$title" "$hint"
            hint=$REPLY
            new=$(_z_name rev "$(_z_repo_short "$repo")-$pr" "$hint")
            _z_reg_set "$n" url "https://github.com/$owner/$repo/pull/$pr"
          else
            new=$(_z_name doc "$(_z_repo_short "$repo")-$pr")
          fi
          meta=(owner "$owner" repo "$repo" pr "$pr" wt "pr-$pr" title "$title" hint "$hint")
        elif [[ $uc == review-doc && $n == review-doc-* ]]; then
          new="doc-${n#review-doc-}"
          meta=(slug "${n#review-doc-}")
        else
          _z_warn -1 "'$n' has no PR or doc in its name — skipped."
          continue
        fi
        ;;
      project) new="proj-$n" meta=(slug "$n") ;;
      explore) new="exp-$n" meta=(slug "$n" wt "$n") ;;
      *)
        [[ -z $all ]] && _z_warn -1 "'$n' ($uc) keeps its name."
        continue
        ;;
    esac
    if [[ $new == $n ]]; then
      _z_reg_set "$n" names 2
      continue
    fi
    if _z_reg_get "$new" use_case >/dev/null 2>&1 || [[ $(_z_session_state "$new") != none ]]; then
      _z_err "'$new' exists already — '$n' skipped."
      continue
    fi

    # The conversation zse-claude resumed under the old name: the ID from the
    # registered dir, or from its physical path when that is the one with a
    # transcript.
    conv=$(_z_conv_id "$n" "$dir")
    for d in "$dir" "${dir:A}"; do
      cand=$(_z_conv_id "$n" "$d")
      if [[ -n $(print -l "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$cand".jsonl(N)) ]]; then
        conv=$cand
        break
      fi
    done

    live=""
    if [[ $(_z_session_state "$n") == live ]]; then
      if [[ -n ${ZELLIJ:-} && $n == "${ZELLIJ_SESSION_NAME:-}" ]]; then
        _z_warn "'$n' is the current session — skipped. Run 'zse migrate $n' from another session or outside Zellij."
        continue
      fi
      if [[ -z $force ]]; then
        if [[ ! -t 0 ]]; then
          _z_warn "'$n' is running — skipped (--force stops it)."
          continue
        fi
        ((${+ZSE_ACT})) || _z_activity_load
        if _z_is_active "$n"; then
          _z_warn "skipped '$n': $(_z_activity_word "$n") (--force stops it)."
          continue
        fi
        printf "zse: '%s' is running. Stop it, rename it to '%s' and restore it? [y/N] " "$n" "$new"
        read -r reply
        [[ $reply == [yY]* ]] || { _z_warn -1 "'$n' skipped."; continue; }
      fi
      zellij kill-session "$n" || continue
      for _ in {1..20}; do
        [[ $(_z_session_state "$n") == none ]] && break
        sleep 0.25
      done
      live=1
    fi
    [[ $(_z_session_state "$n") == exited ]] && zellij delete-session "$n" >/dev/null 2>&1

    unset ZSE_REG_LOADED
    mv "$(_z_reg_file "$n")" "$(_z_reg_file "$new")" || continue
    [[ -e $ZSE_CACHE_DIR/$n.welcomed ]] && mv "$ZSE_CACHE_DIR/$n.welcomed" "$ZSE_CACHE_DIR/$new.welcomed"
    rm -f "$ZSE_CACHE_DIR/$n.claude-pane"
    local act_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity"
    [[ -e $act_dir/$n.pr ]] && mv "$act_dir/$n.pr" "$act_dir/$new.pr"
    [[ -e $ZSE_STALE_DIR/$n ]] && mv "$ZSE_STALE_DIR/$n" "$ZSE_STALE_DIR/$new"
    for k in ${(k)meta}; do
      [[ -n ${meta[$k]} ]] && _z_reg_set "$new" "$k" "${meta[$k]}"
    done
    _z_reg_set "$new" conv "$conv"
    _z_reg_set "$new" names 2
    _z_ok "'$n' → '$new'"
    if [[ -n $live ]]; then
      _zse_restore "$new"
    fi
  done
}

# zse color [--all | NAME] — set Claude's prompt-bar colour (`/color`) in
# running sessions whose conversation started before #42 phase 3 (new ones
# get it from zse-claude). Types `/color <c>` into the claude pane (ID from
# zse-claude) only when that Claude is idle; others are skipped with the
# reason. The transcript keeps the colour, so once is enough.
_zse_color() {
  emulate -L zsh
  local -a targets
  if [[ ${1:-} == --all ]]; then
    targets=($(_z_reg_names))
  else
    targets=("$(_z_target "${1:-}")") || return 1
  fi
  _z_activity_load
  local n uc c pid
  for n in $targets; do
    [[ $(_z_session_state "$n") == live ]] || { [[ ${1:-} == --all ]] || _z_warn "'$n' is not running."; continue; }
    uc=$(_z_reg_get "$n" use_case 2>/dev/null)
    c=${ZSE_CLAUDE_COLOR[$uc]:-}
    [[ -n $c ]] || { [[ ${1:-} == --all ]] || _z_warn "'$n' ($uc) has no Claude colour."; continue; }
    pid=""
    [[ -r $ZSE_CACHE_DIR/$n.claude-pane ]] && pid=$(<"$ZSE_CACHE_DIR/$n.claude-pane")
    if [[ -z $pid ]]; then
      _z_warn "skipped '$n': no claude pane ID — 'zse restart $n' (it then gets the colour on its next new conversation, or run 'zse color $n' after)."
      continue
    fi
    if [[ ${ZSE_ACT[$n]:-} != idle ]]; then
      _z_warn "skipped '$n': Claude is $(_z_activity_word "$n")."
      continue
    fi
    zellij --session "$n" action write-chars --pane-id "$pid" "/color $c" &&
      sleep 0.3 &&
      zellij --session "$n" action send-keys --pane-id "$pid" Enter &&
      _z_ok "'$n' → $c"
  done
  return 0
}

_zse_switch() {
  emulate -L zsh
  local name=${1:-}
  if [[ -z $name ]]; then
    _z_err "usage: zse switch NAME"
    return 1
  fi
  name=$(_z_resolve "$name" 2>/dev/null || print -r -- "$name")
  if [[ $(_z_session_state "$name") != live ]]; then
    if ! _z_reg_get "$name" use_case >/dev/null; then
      _z_err "no running or registered session '$name'."
      return 1
    fi
    _zse_restore "$name" >/dev/null || return 1
  fi
  _z_attach "$name"
}

# ----- Background agent and resource stats (roadmap #78) -----
#
# `zse agent tick` is one run of the background work. The launchd agent
# `zse-agent` (concinnity, home/modules/zellij.nix) runs it every
# ZSE_AGENT_INTERVAL s (300). One run at a time: a lock dir in
# ZSE_AGENT_DIR; a run longer than ZSE_AGENT_MAX s (60) is stopped and
# logged. On battery below ZSE_AGENT_MIN_BATT % (20) a run does nothing.
#
# A run: (1) samples the resources and appends one JSON line to
# ZSE_METRICS_DIR/res-<YYYY-MM>.jsonl (UTC month):
#   {"at":<epoch s>,
#    "sys":{"pressure":"normal|warn|critical","free_pct":48,"swap_mb":9764,
#           "load1":4.08,"sessions_n":9,"claude_n":11},
#    "sessions":[{"name":"…","use_case":"review","rss_mb":812,"cpu":3.1,
#                 "claude_mb":420,"mcp_mb":250,"mcp_n":4,"procs":17}]}
# A session is the process tree under its Zellij server (`zellij --server
# <socket dir>/<name>`): the server, its panes, Claude and Claude's
# children. `claude_mb` is the Claude processes, `mcp_mb` / `mcp_n` the
# children of Claude that are not shells (MCP servers) and their trees.
# Zellij clients are not in the tree and do not count. A session that is
# not in the registry has the use case `other`. (2) Removes files older
# than ZSE_METRICS_MONTHS months (6). (3) When `zse-hib` (#79) is a
# command: the stale refresh (#49), then `zse-hib tick`. (4) When
# `zse-friction` (#83) is a command: `zse-friction tick` (a transcript scan
# once a day). Errors are logged, never fatal. Commands: ZSE_PS,
# ZSE_SYSCTL, ZSE_MEMPRESSURE, ZSE_PMSET, ZSE_HIB, ZSE_FRICTION_CMD (tests
# stub them).
typeset -g ZSE_AGENT_DIR="${ZSE_AGENT_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/agent}"
typeset -g ZSE_METRICS_DIR="${ZSE_METRICS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/metrics}"
typeset -gi ZSE_AGENT_INTERVAL=${ZSE_AGENT_INTERVAL:-300} ZSE_AGENT_MAX=${ZSE_AGENT_MAX:-60}
typeset -gi ZSE_AGENT_MIN_BATT=${ZSE_AGENT_MIN_BATT:-20} ZSE_METRICS_MONTHS=${ZSE_METRICS_MONTHS:-6}
typeset -gi ZSE_CONFLICT_CHECK_S=${ZSE_CONFLICT_CHECK_S:-1800}
typeset -g ZSE_CONFLICT_QUERY="${ZSE_CONFLICT_QUERY:-is:pr is:open author:@me archived:false}"

# zse agent tick — one run (see above). Returns 0 when another run holds
# the lock.
_zse_agent() {
  case ${1:-} in
    tick) _z_agent_tick ;;
    *) print -u2 -r -- "usage: zse agent tick"; return 2 ;;
  esac
}

# _z_agent_tick — the lock and the time limit around _z_agent_run. With
# ZSE_SOURCE (the launchd agent and every shell have it), the run is a new
# zsh under `timeout`, so that a stuck child (gh, claude -p) is stopped
# too; without it, the run is in this shell, with no limit.
_z_agent_tick() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHREALTIME
  local lock="$ZSE_AGENT_DIR/lock"
  local -i rc
  local -F t0=$EPOCHREALTIME
  mkdir -p "$ZSE_AGENT_DIR" 2>/dev/null || { _z_log error agent "cannot create $ZSE_AGENT_DIR"; return 1; }
  # A lock older than 10 min is left over from a run that was killed.
  rm -rf "$lock"(N/mm+10)
  if ! mkdir "$lock" 2>/dev/null; then
    _z_log info agent "tick skipped: another tick runs"
    return 0
  fi
  {
    if [[ -n ${ZSE_SOURCE:-} && -r $ZSE_SOURCE ]]; then
      ${ZSE_TIMEOUT:-timeout} -k 5 $ZSE_AGENT_MAX ${ZSE_ZSH:-zsh} -fc 'source "$ZSE_SOURCE" && _z_agent_run'
      rc=$?
    else
      _z_agent_run
      rc=$?
    fi
    if ((rc == 124 || rc == 137)); then
      _z_log error agent "tick stopped after ${ZSE_AGENT_MAX}s"
    elif ((rc)); then
      _z_log error agent "tick failed (exit $rc)"
    else
      _z_log debug agent "tick done in $(_z_dur $((EPOCHREALTIME - t0)))"
    fi
  } always {
    rmdir "$lock" 2>/dev/null
  }
  return rc
}

# _z_agent_run — the work of one tick (no lock, no time limit).
_z_agent_run() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  if _z_agent_low_batt; then
    _z_log debug agent "on battery below ${ZSE_AGENT_MIN_BATT}%: skipped"
    return 0
  fi
  local line file
  if line=$(_z_agent_sample) && [[ -n $line ]]; then
    file="$ZSE_METRICS_DIR/res-$(TZ=UTC strftime '%Y-%m' $EPOCHSECONDS).jsonl"
    { mkdir -p "$ZSE_METRICS_DIR" && print -r -- "$line" >>"$file"; } 2>/dev/null \
      || _z_log error agent "cannot write $file"
  else
    _z_log warn agent "no resource sample (ps failed)"
  fi
  _z_agent_prune
  _z_agent_hib
  _z_agent_friction
  _z_agent_conflicts
  _z_agent_slack_down
  return 0
}

# _z_agent_low_batt — true on battery power below ZSE_AGENT_MIN_BATT %.
_z_agent_low_batt() {
  emulate -L zsh
  local out
  out=$(${ZSE_PMSET:-pmset} -g batt 2>/dev/null) || return 1
  [[ $out == *"'Battery Power'"* && $out =~ '([0-9]+)%' ]] || return 1
  ((match[1] < ZSE_AGENT_MIN_BATT))
}

# _z_agent_sample — one JSON line with the system values and one entry per
# running Zellij session (see the top of this section).
_z_agent_sample() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local out l name uc pressure=unknown
  local -i free=-1 swap=0 claude_n=0 n=0
  local load1=0
  local -a f rows
  out=$(LC_ALL=C ${ZSE_PS:-ps} -axww -o pid=,ppid=,rss=,%cpu=,args= 2>/dev/null) || return 1
  [[ -n $out ]] || return 1
  for l in ${(f)"$(print -r -- "$out" | LC_ALL=C awk '
    function cat(p,   q, c) {
      if (p in memo) return memo[p]
      if (p in srv) return memo[p] = "z"
      if (p in isc) return memo[p] = "c"
      q = pp[p]
      if (!(q in pp) || q == p) return memo[p] = "-"
      memo[p] = "-"
      c = cat(q)
      if (c == "c") { if (base[p] ~ shell) c = "p"; else { c = "m"; top[p] = 1 } }
      else if (c == "z") c = "p"
      return memo[p] = c
    }
    function ses(p,   q) {
      if (p in smemo) return smemo[p]
      if (p in srv) return smemo[p] = srv[p]
      q = pp[p]
      if (!(q in pp) || q == p) return smemo[p] = ""
      smemo[p] = ""
      return smemo[p] = ses(q)
    }
    BEGIN { shell = "^-?(zsh|bash|sh|dash|fish|login)$" }
    $1 ~ /^[0-9]+$/ {
      pp[$1] = $2; rss[$1] = $3 + 0; cpu[$1] = $4 + 0
      b = $5; sub(/.*\//, "", b); base[$1] = b
      if (b == "zellij" && $6 == "--server" && $7 != "") { s = $7; sub(/.*\//, "", s); srv[$1] = s }
      else if (b == "claude" || b == ".claude-unwrapped") isc[$1] = 1
    }
    END {
      for (p in pp) {
        if ((p in isc) && !(pp[p] in isc)) claude_n++
        s = ses(p)
        if (s == "") continue
        c = cat(p)
        seen[s] = 1; r[s] += rss[p]; u[s] += cpu[p]; np[s]++
        if (c == "c") cr[s] += rss[p]
        if (c == "m") { mr[s] += rss[p]; if (p in top) mn[s]++ }
      }
      printf "C\t%d\n", claude_n
      for (s in seen)
        printf "S\t%s\t%d\t%.1f\t%d\t%d\t%d\t%d\n", s, (r[s] + 512) / 1024, u[s], (cr[s] + 512) / 1024, (mr[s] + 512) / 1024, mn[s], np[s]
    }')"}; do
    f=("${(@ps:\t:)l}")
    case $f[1] in
      C) claude_n=$f[2] ;;
      S)
        name=$f[2]
        _z_rg "$name" use_case 2>/dev/null; uc=${REPLY:-other}
        rows+=("{\"name\":$(_z_json_str "$name"),\"use_case\":$(_z_json_str "$uc"),\"rss_mb\":$f[3],\"cpu\":$f[4],\"claude_mb\":$f[5],\"mcp_mb\":$f[6],\"mcp_n\":$f[7],\"procs\":$f[8]}")
        ((n++))
        ;;
    esac
  done
  # vm.swapusage, vm.loadavg, kern.memorystatus_vm_pressure_level: one call.
  f=(${(f)"$(${ZSE_SYSCTL:-sysctl} -n vm.swapusage vm.loadavg kern.memorystatus_vm_pressure_level 2>/dev/null)"})
  [[ ${f[1]:-} =~ 'used = ([0-9]+)' ]] && swap=$match[1]
  [[ ${f[2]:-} =~ '([0-9]+[.][0-9]+)' ]] && load1=$match[1]
  case ${f[3]:-} in 1) pressure=normal ;; 2) pressure=warn ;; 4) pressure=critical ;; esac
  [[ $(${ZSE_MEMPRESSURE:-memory_pressure} -Q 2>/dev/null) =~ 'free percentage: ([0-9]+)%' ]] && free=$match[1]
  print -r -- "{\"at\":$EPOCHSECONDS,\"sys\":{\"pressure\":\"$pressure\",\"free_pct\":$( ((free >= 0)) && print $free || print null),\"swap_mb\":$swap,\"load1\":$load1,\"sessions_n\":$n,\"claude_n\":$claude_n},\"sessions\":[${(j:,:)rows}]}"
}

# _z_agent_prune — remove the metrics files of months older than
# ZSE_METRICS_MONTHS.
_z_agent_prune() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local f ym
  local -i cut
  ym=$(TZ=UTC strftime '%Y %m' $EPOCHSECONDS)
  cut=$((${ym% *} * 12 + 10#${ym#* } - 1 - ZSE_METRICS_MONTHS))
  for f in "$ZSE_METRICS_DIR"/*-[0-9](#c4)-[0-9](#c2).jsonl(N); do
    ym=${${f:t:r}#*-}
    ((${ym%-*} * 12 + 10#${ym#*-} - 1 < cut)) && rm -f -- "$f"
  done
  return 0
}

# _z_agent_hib — the hook for automatic hibernation (#79): when `zse-hib`
# is a command, the stale refresh, then `zse-hib tick`. Never fails. While
# hibernation is not `off`, the GitHub part of the stale refresh uses
# ZSE_HIB_GH_TTL (5 min, one GraphQL call for all sessions) instead of
# ZSE_STALE_TTL_GH, so that a merged ticket PR stops its session soon.
_z_agent_hib() {
  emulate -L zsh
  local hib=${ZSE_HIB:-zse-hib} out
  local -i rc
  whence -- "$hib" >/dev/null 2>&1 || return 0
  if [[ $ZSE_HIBERNATE == off ]]; then
    _z_stale_refresh 2>/dev/null
  else
    ZSE_STALE_TTL_GH=$ZSE_HIB_GH_TTL _z_stale_refresh 2>/dev/null
  fi
  out=$("$hib" tick 2>&1)
  rc=$?
  if ((rc)); then
    _z_log error agent "zse-hib tick failed (exit $rc)" "$out"
  elif [[ -n $out ]]; then
    _z_log debug agent "zse-hib tick" "$out"
  fi
  return 0
}

# _z_agent_friction — the friction collector (#83): `zse-friction tick`
# scans once a day (it keeps its own last-scan); errors are logged, never
# fatal. ZSE_FRICTION_CMD: the command (tests stub it).
_z_agent_friction() {
  emulate -L zsh
  local fr=${ZSE_FRICTION_CMD:-zse-friction} out
  local -i rc
  whence -- "$fr" >/dev/null 2>&1 || return 0
  out=$("$fr" tick 2>&1)
  rc=$?
  if ((rc)); then
    _z_log error agent "zse-friction tick failed (exit $rc)" "$out"
  elif [[ -n $out ]]; then
    _z_log debug agent "zse-friction tick" "$out"
  fi
  return 0
}

# _z_agent_conflicts — the PR conflict check (#86): every
# ZSE_CONFLICT_CHECK_S seconds (default 1800; 0 = off), one GraphQL search
# for ZSE_CONFLICT_QUERY (default: my open PRs in every repo). A PR that is
# CONFLICTING and was not before gives one sticky zse-notify alert; a click
# switches to its zse session when the registry has one (owner, repo, pr).
# $ZSE_AGENT_DIR/conflicts holds the URLs known to conflict, so a PR alerts
# again only after it was mergeable in between. UNKNOWN (GitHub has not
# computed it yet) changes nothing. A failed search is logged and retried
# at the next tick. ZSE_GH, ZSE_NOTIFY: tests stub them.
_z_agent_conflicts() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  ((ZSE_CONFLICT_CHECK_S > 0)) || return 0
  local at="$ZSE_AGENT_DIR/conflicts-at" known="$ZSE_AGENT_DIR/conflicts"
  local out l url state n k sess msg errf
  local -a f keep new old
  local -i last=0
  [[ -r $at ]] && last=$(<$at)
  ((EPOCHSECONDS - last >= ZSE_CONFLICT_CHECK_S)) || return 0
  errf=$(mktemp "${TMPDIR:-/tmp}/zse-conflicts.XXXXXX") || return 0
  out=$(${ZSE_TIMEOUT:-timeout} 20 ${ZSE_GH:-gh} api graphql -f q="$ZSE_CONFLICT_QUERY" -f query='
    query($q: String!) {
      search(query: $q, type: ISSUE, first: 100) {
        nodes { ... on PullRequest { url mergeable } }
      }
    }' --jq '.data.search.nodes[] | select(.url) | "\(.url)\t\(.mergeable)"' 2>$errf)
  if (($?)); then
    _z_log warn agent "PR conflict check failed" "$(<$errf)"
    rm -f -- "$errf"
    return 0
  fi
  rm -f -- "$errf"
  print -r -- $EPOCHSECONDS >|$at
  [[ -r $known ]] && old=(${(f)"$(<$known)"})
  for l in ${(f)out}; do
    url=${l%%$'\t'*} state=${l#*$'\t'}
    case $state in
      CONFLICTING) keep+=($url); ((${old[(Ie)$url]})) || new+=($url) ;;
      UNKNOWN) ((${old[(Ie)$url]})) && keep+=($url) ;;
    esac
  done
  print -rl -- $keep >|$known
  ((${#new})) || return 0
  _z_log info agent "PRs with new merge conflicts" "${(F)new}"
  # One alert per tick; with one PR, a click opens its session.
  if ((${#new} == 1)); then
    f=("${(@s:/:)new[1]}")  # https: '' github.com OWNER REPO pull N
    msg="$f[4]/$f[5]#$f[7] has merge conflicts"
    _z_reg_load
    for k in ${(k)ZSE_REG[(I)*:pr]}; do
      n=${k%:pr}
      [[ $ZSE_REG[$k] == $f[7] && $ZSE_REG[${n}:repo] == $f[5] \
        && ${ZSE_REG[${n}:owner]:-$f[4]} == $f[4] ]] && { sess=$n; break; }
    done
  else
    f=(${${new[@]#https://github.com/}/\/pull\//#})
    msg="${#new} PRs have merge conflicts: ${(j:, :)f}"
  fi
  ${ZSE_NOTIFY:-zse-notify} --sticky ${sess:+--session} ${sess:+$sess} \
    --title "zse: PR conflict" --message "$msg" >/dev/null 2>&1 \
    || _z_log warn agent "zse-notify failed for the PR conflict alert"
  return 0
}

# _z_agent_slack_down — one zse-notify banner when the Slack request
# source has had no good run for ZSE_REQ_SLACK_ALERT_H hours (default 24;
# 0 = off) and its last run failed (slack.error). The source runs only while
# the requests view is open, so an old last-slack-search alone is no
# outage. One alert per outage: $ZSE_AGENT_DIR/slack-down holds the time of
# the last good run that the alert was for. ZSE_NOTIFY: tests stub it.
_z_agent_slack_down() {
  emulate -L zsh
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  ((ZSE_REQ_SLACK_ALERT_H > 0)) && ((${ZSE_REQ_SOURCES[(Ie)slack]})) || return 0
  local errf=$ZSE_REQ_DIR/slack.error state=$ZSE_AGENT_DIR/slack-down why since
  [[ -r $errf ]] || return 0
  local -i last=0
  [[ -r $ZSE_REQ_DIR/last-slack-search ]] && last=$(<$ZSE_REQ_DIR/last-slack-search)
  ((EPOCHSECONDS - last >= ZSE_REQ_SLACK_ALERT_H * 3600)) || return 0
  [[ -r $state && $(<$state) == $last ]] && return 0
  print -r -- $last >|$state
  why=${${(f)"$(<$errf)"}[2]}
  ((last)) && since="since $(strftime '%a %H:%M' $last)" || since="no good run yet"
  _z_log warn agent "Slack requests down ($since): $why"
  ${ZSE_NOTIFY:-zse-notify} --title "zse: Slack requests down" \
    --message "No Slack review requests $since: $why" >/dev/null 2>&1 \
    || _z_log warn agent "zse-notify failed for the Slack alert"
  return 0
}

# ----- Automatic hibernation (roadmap #79) -----
#
# `zse-hib tick` (home/modules/zse-hib.sh, run by the agent tick above)
# stops sessions that do not need a running Claude, watches stopped
# reviews and tickets for news, and lists merged or closed sessions for the
# close row of the picker. zse.zsh gives it the facts (_z_hib_facts) and
# shows its results: `⏾ <reason> <age>` in STATUS for a session it stopped,
# `⏾? <reason>` for a running session it would stop (dry mode; not for the
# idle rule, which STATE already shows), the news of
# a stopped session, and the close row. The agent kills a session only when
# ZSE_DONE_KILL_DAYS is above 0 (#93).
#
# Values (work file; a minutes value of 0 turns its rule off):
#   ZSE_HIBERNATE         dry (default): log and show, stop nothing; on:
#                         stop; off: no rules, no watch, no close row
#   ZSE_HIB_APPROVED_MIN  a review I approved, nothing new since (60)
#   ZSE_HIB_CHANGES_MIN   a review where I asked for changes, nothing new (240)
#   ZSE_HIB_IDLE_MIN      no client, Claude idle / exited / waiting, no
#                         transcript write (480)
#   ZSE_HIB_CLOSE_MIN     a review or ticket whose PR is merged or closed:
#                         the close row after this long (120)
#   ZSE_HIB_KEEP          sessions never stopped: names or globs (array)
# Never stopped either: a session with a client attached, a busy Claude or
# running agents, the shift and on-call sessions of the current week.
typeset -g ZSE_HIBERNATE=${ZSE_HIBERNATE:-dry}
typeset -gi ZSE_HIB_APPROVED_MIN=${ZSE_HIB_APPROVED_MIN:-60} ZSE_HIB_CHANGES_MIN=${ZSE_HIB_CHANGES_MIN:-240}
typeset -gi ZSE_HIB_IDLE_MIN=${ZSE_HIB_IDLE_MIN:-480} ZSE_HIB_CLOSE_MIN=${ZSE_HIB_CLOSE_MIN:-120}
typeset -gi ZSE_HIB_GH_TTL=${ZSE_HIB_GH_TTL:-300}
(( ${+ZSE_HIB_KEEP} )) || typeset -ga ZSE_HIB_KEEP=()
# zse-hib's state (state.json) and its results for the picker (view.tsv:
# `would|news|close<TAB>name<TAB>text` lines).
typeset -g ZSE_HIB_DIR="${ZSE_HIB_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/hib}"

# _z_hib_facts — what zse-hib decides on, as one JSON object:
#   {now, mode, cfg: {approved_min, changes_min, idle_min, close_min, kill_days},
#    dirs: {reg, activity, hib, metrics},
#    sessions: [{name, uc, live, clients, act, agents, started, conv_mtime,
#                keep, rv: {state, label, summary, base_at}, gh, gh_done_at,
#                lin, hib_reason, hib_at, done, url, title, repo, branch}]}
# done: {reason: done | merged | closed, why, at} when _z_done says so (#93),
# else null.
# One entry per registered session. Times are epoch seconds (0: unknown).
# clients: Zellij clients attached (-1: unknown, counts as attached). act:
# busy / waiting / idle / exited / ? (no Claude) from one full
# `claude agents` load. keep: why the session is never stopped, else "".
# repo and branch: a stopped ticket session's GitHub repo and worktree
# branch (for the watch). ZSE_NOW: a fixed clock (tests).
_z_hib_facts() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  zmodload -F zsh/stat b:zstat
  local -i now=${ZSE_NOW:-$EPOCHSECONDS} t clients
  local n uc l keep g root wt branch remote repo
  local -a rows m cl
  local -A live
  _z_activity_load
  _z_reg_load
  local ZSE_CONV_MAP=1
  for l in ${(f)"$(zellij list-sessions --no-formatting --short 2>/dev/null)"}; do live[$l]=1; done
  local shift_now oncall_now
  shift_now=$(_z_shift_name $now) oncall_now=$(_z_oncall_name $now)
  for n in $(_z_reg_names); do
    _z_rg "$n" use_case; uc=$REPLY
    clients=0
    if [[ -n ${live[$n]:-} ]]; then
      # `list-clients` prints a header, then one line per client.
      if l=$(zellij --session "$n" action list-clients 2>/dev/null) && [[ $l == CLIENT_ID* ]]; then
        cl=(${(f)l})
        clients=$((${#cl} - 1))
      else
        clients=-1
      fi
    fi
    keep=""
    [[ $n == ($shift_now|$oncall_now) ]] && keep="${uc:-shift} session of this week"
    for g in ${=ZSE_HIB_KEEP}; do
      [[ $n == ${~g} ]] && { keep="ZSE_HIB_KEEP ($g)"; break; }
    done
    _z_rg "$n" last_started; t=0
    [[ -n $REPLY ]] && TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$REPLY" 2>/dev/null
    l="{\"name\":$(_z_json_str "$n"),\"uc\":$(_z_json_str "$uc"),\"live\":$([[ -n ${live[$n]:-} ]] && print true || print false)"
    l+=",\"clients\":$clients,\"act\":$(_z_json_str "${ZSE_ACT[$n]:-?}"),\"agents\":${ZSE_AGENTS[$n]:-0},\"started\":$t"
    _z_conv_file_r "$n"; t=0
    [[ -n $REPLY ]] && zstat -A m +mtime -- "$REPLY" 2>/dev/null && t=$m[1]
    l+=",\"conv_mtime\":$t,\"keep\":$(_z_json_str "$keep")"
    if _z_review "$n"; then
      t=0
      [[ -n $REPLY_BASEAT ]] && TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$REPLY_BASEAT" 2>/dev/null
      l+=",\"rv\":{\"state\":$(_z_json_str "$REPLY"),\"label\":$(_z_json_str "$REPLY_LABEL"),\"summary\":$(_z_json_str "$REPLY_SUMMARY"),\"base_at\":$t}"
    else
      l+=",\"rv\":null"
    fi
    _z_sg "$n" gh; l+=",\"gh\":$(_z_json_str "$REPLY")"
    _z_sg "$n" gh_done_at; l+=",\"gh_done_at\":${REPLY:-0}"
    _z_sg "$n" lin; l+=",\"lin\":$(_z_json_str "$REPLY")"
    _z_rg "$n" hib_reason; l+=",\"hib_reason\":$(_z_json_str "$REPLY")"
    _z_rg "$n" hib_at; t=0
    [[ -n $REPLY ]] && TZ=UTC strftime -r -s t '%Y-%m-%dT%H:%M:%SZ' "$REPLY" 2>/dev/null
    l+=",\"hib_at\":$t"
    if _z_done "$n"; then
      l+=",\"done\":{\"reason\":$(_z_json_str "$REPLY"),\"why\":$(_z_json_str "$REPLY_WHY"),\"at\":$REPLY_AT}"
    else
      l+=",\"done\":null"
    fi
    _z_rg "$n" url; l+=",\"url\":$(_z_json_str "$REPLY")"
    _z_rg "$n" title; l+=",\"title\":$(_z_json_str "$REPLY")"
    # A stopped ticket: its PR is found by the worktree's branch.
    repo="" branch=""
    if [[ $uc == ticket && -z ${live[$n]:-} ]]; then
      _z_rg "$n" dir
      root=$(git -C "${REPLY:-/nonexistent}" rev-parse --show-toplevel 2>/dev/null)
      wt="$root/.claude/worktrees/$(_z_worktree_name "$n")"
      [[ -n $root && -d $wt ]] && branch=$(git -C "$wt" symbolic-ref --short -q HEAD 2>/dev/null)
      remote=$(git -C "${root:-/nonexistent}" remote get-url origin 2>/dev/null)
      remote=${${remote%.git}#*github.com[:/]}
      [[ $remote == [^/]##/[^/]## ]] && repo=$remote
    fi
    l+=",\"repo\":$(_z_json_str "$repo"),\"branch\":$(_z_json_str "$branch")}"
    rows+=("$l")
  done
  print -r -- "{\"now\":$now,\"mode\":$(_z_json_str "$ZSE_HIBERNATE"),\"cfg\":{\"approved_min\":$ZSE_HIB_APPROVED_MIN,\"changes_min\":$ZSE_HIB_CHANGES_MIN,\"idle_min\":$ZSE_HIB_IDLE_MIN,\"close_min\":$ZSE_HIB_CLOSE_MIN,\"kill_days\":$ZSE_DONE_KILL_DAYS},\"dirs\":{\"reg\":$(_z_json_str "$ZSE_STATE_DIR"),\"activity\":$(_z_json_str "${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity"),\"hib\":$(_z_json_str "$ZSE_HIB_DIR"),\"metrics\":$(_z_json_str "$ZSE_METRICS_DIR")},\"sessions\":[${(j:,:)rows}]}"
}

# _z_hib_view — zse-hib's results for the picker (ZSE_HIB_DIR/view.tsv)
# into ZSE_HIB_WOULD, ZSE_HIB_NEWS, ZSE_HIB_CLOSE (name → text). Empty while
# hibernation is off.
_z_hib_view() {
  typeset -gA ZSE_HIB_WOULD ZSE_HIB_NEWS ZSE_HIB_CLOSE
  ZSE_HIB_WOULD=() ZSE_HIB_NEWS=() ZSE_HIB_CLOSE=()
  [[ $ZSE_HIBERNATE != off && -r $ZSE_HIB_DIR/view.tsv ]] || return 0
  local k n v
  while IFS=$'\t' read -r k n v; do
    [[ -n $n ]] || continue
    case $k in
      would) ZSE_HIB_WOULD[$n]=$v ;;
      news) ZSE_HIB_NEWS[$n]=$v ;;
      close) ZSE_HIB_CLOSE[$n]=$v ;;
    esac
  done <"$ZSE_HIB_DIR/view.tsv"
}

# _z_hib_close_names — the sessions of the close row: the view's close
# list, registered sessions only (a killed one drops out at once).
_z_hib_close_names() {
  emulate -L zsh
  local n
  for n in ${(ko)ZSE_HIB_CLOSE}; do
    [[ -r $ZSE_STATE_DIR/$n ]] && print -r -- "$n"
  done
}

# _z_hib_close_row — the close row at the top of the sessions view
# (`zse:close<TAB>display`), when the agent lists sessions to close. After
# _z_hib_view.
_z_hib_close_row() {
  emulate -L zsh
  local -a names=($(_z_hib_close_names))
  ((${#names})) || return 0
  local n e=$'\e'
  local -i merged=0 closed=0 done=0
  for n in $names; do
    case ${ZSE_HIB_CLOSE[$n]} in
      closed) ((closed++)) ;;
      done) ((done++)) ;;
      *) ((merged++)) ;;
    esac
  done
  local what=()
  ((merged)) && what+=("$merged merged")
  ((done)) && what+=("$done done")
  ((closed)) && what+=("$closed closed")
  print -r -- "zse:close	 ${e}[38;5;245m✗${e}[39m ${e}[1mclose:${e}[22m ${#names} session$( ((${#names} > 1)) && print s) done (${(j:, :)what}) ${e}[2m· Enter lists what goes${e}[22m"
}

# _z_kill_what_r NAME — what `zse kill --yes-safe NAME` removes, in REPLY:
# `session, worktree, conversation (2.1 MB)`, or why the worktree stays.
_z_kill_what_r() {
  emulate -L zsh
  local name=$1 what=session root uc review="" wt why conv
  root=$(_z_main_root "$(_z_reg_get "$name" dir 2>/dev/null || print /nonexistent)")
  uc=$(_z_reg_get "$name" use_case 2>/dev/null)
  [[ $uc == review* ]] && review=--review
  wt="$root/.claude/worktrees/$(_z_worktree_name "$name")"
  if [[ -n $root && -d $wt ]]; then
    if why=$(_z_worktree_safe "$wt" $review); then
      what+=", worktree"
    else
      what+=" (worktree stays: $why)"
    fi
  fi
  conv=$(_z_conv_file "$name")
  [[ -n $conv ]] && what+=", conversation ($(du -h "$conv" | cut -f1 | tr -d ' '))"
  REPLY=$what
}

# _z_hib_close_open — Enter on the close row: list each session with what
# goes (the rules of `zse kill`), one y/N for all, then `zse kill
# --yes-safe` for each. The current session and a busy one stay.
_z_hib_close_open() {
  emulate -L zsh
  _z_hib_view
  local -a names=($(_z_hib_close_names)) go
  local n reply
  if ((${#names} == 0)); then
    _z_info "nothing to close."
    sleep 1
    return 0
  fi
  _z_activity_load
  print -r -- "close: ${#names} session(s) that are done (PR merged or closed, or marked done):"
  for n in $names; do
    if [[ $n == ${ZELLIJ_SESSION_NAME:-} ]]; then
      print -r -- "  $n (${ZSE_HIB_CLOSE[$n]}): stays — the current session"
    elif _z_kill_blocked "$n"; then
      print -r -- "  $n (${ZSE_HIB_CLOSE[$n]}): stays — $(_z_activity_word "$n")"
    else
      _z_kill_what_r "$n"
      print -r -- "  $n (${ZSE_HIB_CLOSE[$n]}): $REPLY"
      go+=("$n")
    fi
  done
  local tty=${ZSE_TTY:-/dev/tty}
  if ((${#go} == 0)); then
    printf 'nothing to kill. press a key '
    read -rsk1 reply <$tty
    return 0
  fi
  printf 'kill these %d session(s)? [y/N] ' ${#go}
  read -rk1 reply <$tty
  print
  if [[ $reply == [yY] ]]; then
    for n in $go; do _zse_kill --yes-safe "$n"; done
    printf 'press a key '
    read -rsk1 reply <$tty
  fi
}

# zse stats [--days N] [--by use-case|session] [--json] — memory and CPU of
# the zse sessions from the agent's samples (#78 part 1): per use case or
# per session, run time (samples × ZSE_AGENT_INTERVAL), average and peak
# RSS, average CPU; a use case's RSS and CPU are the sums over its sessions
# per sample. Below: all sessions and the system (memory pressure, free
# memory, swap, load).
_zse_stats() {
  emulate -L zsh
  setopt extended_glob
  zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
  local by=use-case f ym out l
  local -i days=7 json=0 since cut
  local -a files
  while (($#)); do
    case $1 in
      --days) [[ ${2:-} == <1-> ]] || { _z_err "--days takes a number of days"; return 2; }; days=$2; shift ;;
      --by) [[ ${2:-} == (use-case|session) ]] || { _z_err "--by takes use-case or session"; return 2; }; by=$2; shift ;;
      --json) json=1 ;;
      *) print -u2 -r -- "usage: zse stats [--days N] [--by use-case|session] [--json]"; return 2 ;;
    esac
    shift
  done
  since=$((EPOCHSECONDS - days * 86400))
  ym=$(TZ=UTC strftime '%Y %m' $since)
  cut=$((${ym% *} * 12 + 10#${ym#* } - 1))
  for f in "$ZSE_METRICS_DIR"/res-[0-9](#c4)-[0-9](#c2).jsonl(N); do
    ym=${${f:t:r}#res-}
    ((${ym%-*} * 12 + 10#${ym#*-} - 1 >= cut)) && files+=("$f")
  done
  if ((${#files} == 0)); then
    _z_info "no stats yet: the zse agent writes them every $((ZSE_AGENT_INTERVAL / 60)) min ($ZSE_METRICS_DIR)"
    return 0
  fi
  out=$(cat -- $files | ${ZSE_JQ:-jq} -n --argjson since $since --argjson iv $ZSE_AGENT_INTERVAL --argjson days $days --arg by $by '
    def r1: (. * 10 | round) / 10;
    def avg: if length == 0 then 0 else add / length end;
    [inputs | select((.at // 0) >= $since)] as $t
    | [$t | to_entries[] | .key as $i | (.value.sessions // [])[] | . + {tick: $i}] as $rows
    | def agg($key): group_by(.[$key]) | map(
        (group_by(.tick) | map({rss: (map(.rss_mb) | add), cpu: (map(.cpu) | add)})) as $per
        | {key: .[0][$key], use_case: .[-1].use_case, sessions: (map(.name) | unique | length),
           hours: (length * $iv / 3600 | r1),
           rss_avg: ($per | map(.rss) | avg | round), rss_peak: ($per | map(.rss) | max),
           cpu_avg: ($per | map(.cpu) | avg | r1), mcp_max: (map(.mcp_n) | max)})
        | sort_by(-.rss_avg);
    {days: $days, by: $by, samples: ($t | length), interval: $iv,
     rows: ($rows | agg(if $by == "session" then "name" else "use_case" end)),
     all: ($rows | {key: "all", sessions: (map(.name) | unique | length), hours: (length * $iv / 3600 | r1)}
           + (group_by(.tick) | map({rss: (map(.rss_mb) | add), cpu: (map(.cpu) | add)})
              | {rss_avg: (map(.rss) | avg | round), rss_peak: (map(.rss) | max // 0), cpu_avg: (map(.cpu) | avg | r1)})),
     sys: {warn_pct: (if ($t | length) == 0 then 0 else ([$t[] | select(.sys.pressure == "warn")] | length) * 100 / ($t | length) | round end),
           critical_pct: (if ($t | length) == 0 then 0 else ([$t[] | select(.sys.pressure == "critical")] | length) * 100 / ($t | length) | round end),
           free_min: ([$t[].sys.free_pct | numbers] | min),
           swap_peak: ([$t[].sys.swap_mb | numbers] | max),
           load_avg: ([$t[].sys.load1 | numbers] | avg | r1)}}' 2>&1) || {
    _z_err "cannot read the stats in $ZSE_METRICS_DIR"
    _z_log error stats "jq failed" "$out"
    return 1
  }
  # Hibernation (#79): the agent's stops, wakes and dry-run stops, and the
  # memory of the stopped sessions in their last sample.
  local -a hfiles
  local hib='{"stops":0,"wakes":0,"would":0,"freed_mb":0}'
  for f in "$ZSE_METRICS_DIR"/hib-[0-9](#c4)-[0-9](#c2).jsonl(N); do
    ym=${${f:t:r}#hib-}
    ((${ym%-*} * 12 + 10#${ym#*-} - 1 >= cut)) && hfiles+=("$f")
  done
  if ((${#hfiles})); then
    hib=$(cat -- $hfiles | ${ZSE_JQ:-jq} -sc --argjson since $since '[.[] | select((.at // 0) >= $since)]
      | {stops: map(select(.event == "stop")) | length, wakes: map(select(.event == "wake")) | length,
         would: map(select(.event == "would")) | length,
         freed_mb: (map(select(.event == "stop") | .rss_mb // 0) | add // 0)}' 2>/dev/null) \
      || hib='{"stops":0,"wakes":0,"would":0,"freed_mb":0}'
  fi
  out=$(print -r -- "$out" | ${ZSE_JQ:-jq} --argjson hib "$hib" '. + {hib: $hib}')
  if ((json)); then
    print -r -- "$out"
    return 0
  fi
  local -a lines
  lines=(${(f)"$(print -r -- "$out" | ${ZSE_JQ:-jq} -r '
    def mb: if . == null then "-" elif . >= 1024 then (. / 1024 * 10 | round) as $x | "\($x / 10 | floor).\($x % 10) GB" else "\(.) MB" end;
    "\(.days)\t\(.samples)\t\(.interval / 60)",
    (.rows[], .all | [.key, (.use_case // ""), .sessions, "\(.hours)h", (.rss_avg | mb), (.rss_peak | mb), "\(.cpu_avg)%", (.mcp_max // "")] | @tsv),
    (.sys | "warn \(.warn_pct)% · critical \(.critical_pct)% of samples · free min \(.free_min // "-")% · swap peak \(.swap_peak | mb) · load \(.load_avg)")')"})
  local -a h=("${(@ps:\t:)lines[1]}") c
  print -r -- "zse stats · last $h[1] days · $h[2] samples every $h[3] min · by ${by/-/ }"
  if [[ $by == session ]]; then
    printf '%-40s %-10s %7s %8s %8s %6s %4s\n' SESSION 'USE CASE' 'RUN' 'AVG RSS' 'PEAK' 'CPU' MCP
  else
    printf '%-12s %8s %8s %8s %8s %6s\n' 'USE CASE' SESSIONS 'RUN' 'AVG RSS' 'PEAK' 'CPU'
  fi
  for l in "${(@)lines[2,-2]}"; do
    c=("${(@ps:\t:)l}")
    if [[ $by == session ]]; then
      [[ $c[1] == all ]] && c[2]="$c[3] sessions" c[8]=""
      printf '%-40s %-10s %7s %8s %8s %6s %4s\n' "${c[1][1,40]}" "$c[2]" "$c[4]" "$c[5]" "$c[6]" "$c[7]" "$c[8]"
    else
      printf '%-12s %8s %8s %8s %8s %6s\n' "${c[1][1,12]}" "$c[3]" "$c[4]" "$c[5]" "$c[6]" "$c[7]"
    fi
  done
  print -r -- "system: memory pressure ${lines[-1]}"
  print -r -- "$out" | ${ZSE_JQ:-jq} -r '.hib | select(.stops + .wakes + .would > 0)
    | def mb: if . >= 1024 then (. / 1024 * 10 | round) as $x | "\($x / 10 | floor).\($x % 10) GB" else "\(.) MB" end;
      "hibernation: \(.stops) stop\(if .stops == 1 then "" else "s" end) (\(.freed_mb | mb) freed) · \(.wakes) wake\(if .wakes == 1 then "" else "s" end) · \(.would) dry-run stop\(if .would == 1 then "" else "s" end)"'
}

zse() {
  case ${1:-} in
    ls) shift; _zse_ls "$@" ;;
    stop) shift; _zse_stop "$@" ;;
    kill) shift; _zse_kill "$@" ;;
    done) shift; _zse_done "$@" ;;
    restore) shift; _zse_restore "$@" ;;
    restart) shift; _zse_restart "$@" ;;
    switch) shift; _zse_switch "$@" ;;
    migrate) shift; _zse_migrate "$@" ;;
    pick) shift; _zse_pick "$@" ;;
    log) shift; _zse_log "$@" ;;
    manual-report) shift; _z_manual_report "$@" ;;
    aws) shift; _zse_aws "$@" ;;
    stats) shift; _zse_stats "$@" ;;
    agent) shift; _zse_agent "$@" ;;
    color) shift; _zse_color "$@" ;;
    shift) shift; _zse_shift "$@" ;;
    -h | --help | help) _zse_help ;;
    --) shift; _zse_start "$@" ;;
    *) _zse_start "$@" ;;
  esac
}

# ----- Deprecated aliases (remove in a later release) -----

zsek() {
  if [[ ${1:-} == -k ]]; then
    print -u2 "zsek -k is deprecated: use 'zse stop'."
    _zse_stop
  else
    print -u2 "zsek is deprecated: use 'zse kill' (or 'zse stop' to keep the session)."
    _zse_kill
  fi
}
zss() {
  print -u2 "zss is deprecated: use 'zse switch'."
  _zse_switch "$@"
}
zsep() {
  print -u2 "zsep is deprecated: use 'zse -l code-resume NAME'."
  _zse_start -l code-resume "$@"
}

# ----- Completion -----

# Running sessions plus registered ones.
# zse shift cover [request | list | accept ID | decline ID | cancel ID] —
# incident.io cover requests for your shift roles (zse-shift-cover; default
# request). Every action asks y/N first.
# zse shift incident [ID | none | auto] — the incident of the incident tab
# (zse-inc choose; no ID shows it).
_zse_shift() {
  case ${1:-} in
    cover) shift; ${ZSE_SHIFT_COVER:-zse-shift-cover} "${@:-request}" ;;
    incident) shift; ${ZSE_INC:-zse-inc} choose "$@" ;;
    *)
      print -u2 -r "usage: zse shift cover [request | list | accept ID | decline ID | cancel ID]
       zse shift incident [ID | none | auto]"
      return 2
      ;;
  esac
}

_zse_names() {
  local -a names
  names=(${(u)${(f)"$(zellij list-sessions --short 2>/dev/null; _z_reg_names)"}})
  _describe -t sessions 'zse session' names
}

_zse() {
  local -a verbs
  verbs=(
    'ls:list registered and running sessions'
    'pick:pick a session with fzf'
    'color:set Claude colour in running sessions'
    'stop:stop a session, keep it registered'
    'kill:end a session and clean up'
    'done:mark a session as done'
    'restore:start stopped sessions in the background'
    'restart:stop running sessions and start them again'
    'switch:switch to a session'
    'migrate:give old-style sessions the new names'
    'log:show the zse log'
    'manual-report:PRs reviewed by URL and why the picker missed them'
    'aws:show or set the AWS profiles of a session'
    'stats:memory and CPU per use case or session'
    'agent:background agent (zse agent tick)'
    'shift:shift cover requests and the incident tab (zse shift cover | incident)'
    'help:show usage'
  )
  case ${words[2]:-} in
    color)
      ((CURRENT == 3)) && compadd -- --all
      ((CURRENT >= 3)) && _zse_names
      return
      ;;
    kill | switch | restore)
      ((CURRENT >= 3)) && _zse_names
      return
      ;;
    stop)
      ((CURRENT >= 3)) && compadd -- --all --force
      ((CURRENT >= 3)) && _zse_names
      return
      ;;
    restart)
      ((CURRENT == 3)) && compadd -- --all
      ((CURRENT >= 3)) && _zse_names
      return
      ;;
    migrate)
      ((CURRENT >= 3)) && compadd -- --all --force
      ((CURRENT >= 3)) && _zse_names
      return
      ;;
    log)
      ((CURRENT >= 3)) && compadd -- -f -n
      return
      ;;
    manual-report)
      ((CURRENT == 3)) && compadd -- --all
      return
      ;;
    aws)
      ((CURRENT == 3)) && _zse_names
      ((CURRENT >= 4)) && compadd -- ${(f)"$(sed -n 's/^\[profile \(.*\)\]$/\1/p' ~/.aws/config 2>/dev/null)"}
      return
      ;;
    shift)
      ((CURRENT == 3)) && compadd -- cover incident
      ((CURRENT == 4)) && [[ ${words[3]} == cover ]] && compadd -- request list accept decline cancel
      ((CURRENT == 4)) && [[ ${words[3]} == incident ]] && compadd -- none auto
      return
      ;;
    stats)
      ((CURRENT >= 3)) && compadd -- --days --by --json use-case session
      return
      ;;
    agent)
      ((CURRENT == 3)) && compadd -- tick
      return
      ;;
    ls | pick | help) return ;;
  esac
  ((CURRENT == 2)) && _describe -t verbs 'zse command' verbs
  _arguments \
    '-l[layout / use case]:use case:(code project ticket review review-doc daily explore code-resume shift oncall)' \
    '-a[AWS profiles, comma-separated]:profile:' \
    '-t[hint in the name]:hint:' \
    '--join[join a running project (Linear project link or slug)]:link:' \
    '*:session name:_zse_names'
}

# The work settings (see "Work settings" at the top) win over the defaults.
[[ -r $ZSE_WORK_CONFIG ]] && source "$ZSE_WORK_CONFIG"
# The explore panes (and the /explore skill in them) read the local store from
# the environment (#82).
[[ -n ${ZSE_EXPLORE_DIR:-} ]] && export ZSE_EXPLORE_DIR

if (( $+functions[compdef] )); then
  compdef _zse zse
  compdef _zse_names zss
fi
