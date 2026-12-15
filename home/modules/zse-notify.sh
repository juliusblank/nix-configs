# zse-notify — one macOS notification for zse (roadmap #79 and #80).
#
# Plain bash, run by the `zse-notify` wrapper in zellij.nix, which sets
# ZSE_SOURCE (zse, for `zse switch`).
#
#   zse-notify [--sticky] [--sound] [--session NAME] --title TITLE --message MSG
#
#   --sticky        an alert that stays until clicked; without it a banner
#                   that goes away by itself
#   --sound         with the default notification sound
#   --session NAME  a click on the notification runs `zse switch NAME`
#
# With `alerter` (home/modules/alerter.nix) the notification and the wait
# for the click run in the background: the caller never blocks. alerter
# prints `@CONTENTCLICKED` or `@ACTIONCLICKED` on a click, then zse-notify
# runs the switch. A sticky alert closes after ZSE_NOTIFY_STICKY_S seconds
# (default 3600): alerter 26.5 leaks memory while it waits (upstream issue
# 77), so no alert waits forever. A banner closes after ZSE_NOTIFY_BANNER_S
# (default 10).
#
# Without alerter, or when alerter fails: `osascript` `display
# notification` (a banner; no click action) and a line in the zse log
# (ZSE_LOG, default ~/.local/state/zse/zse.log).
#
# The switch: `zse switch NAME` in zsh with ZSE_SOURCE; else `zse` on PATH.
# It switches the Zellij client of the session that called zse-notify
# (ZELLIJ and ZELLIJ_SESSION_NAME of the caller).
#
# Test hooks: ZSE_ALERTER (the alerter command, default `alerter`),
# ZSE_NOTIFY_FG=1 (wait for the notification and the click in the
# foreground).

set -uo pipefail

usage() {
  echo "usage: zse-notify [--sticky] [--sound] [--session NAME] --title TITLE --message MSG" >&2
  exit 2
}

# log LEVEL MESSAGE — one line in the zse log, in the format of _z_log
# (zse.zsh). Never fails.
log() {
  local level=$1 msg=$2 f
  local -A rank=([debug]=1 [info]=2 [warn]=3 [error]=4)
  ((${rank[$level]:-2} >= ${rank[${ZSE_LOG_LEVEL:-info}]:-2})) || return 0
  f=${ZSE_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/zse.log}
  if [[ ! -e $f ]]; then
    mkdir -p "$(dirname "$f")" 2>/dev/null && (umask 077 && : >>"$f") 2>/dev/null || return 0
  fi
  printf '%s %s notify [%s] %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" \
    "$(tr '[:lower:]' '[:upper:]' <<<"$level")" "$$" "${msg//$'\n'/ }" >>"$f" 2>/dev/null
  return 0
}

# banner — the fallback: an osascript banner. Title and message go in as
# arguments, so quotes in them need no escaping.
banner() {
  local -a script=(-e 'on run argv')
  if ((sound)); then
    script+=(-e 'display notification (item 2 of argv) with title (item 1 of argv) sound name "Sosumi"')
  else
    script+=(-e 'display notification (item 2 of argv) with title (item 1 of argv)')
  fi
  script+=(-e 'end run')
  osascript "${script[@]}" "$title" "$message" >/dev/null 2>&1
}

# switch_to NAME — `zse switch NAME`.
switch_to() {
  if [[ -n ${ZSE_SOURCE:-} && -r $ZSE_SOURCE ]]; then
    # shellcheck disable=SC2016 # expanded by zsh, not here
    zsh -fc 'source "$ZSE_SOURCE"; zse switch "$1"' zse-notify "$1" >/dev/null 2>&1
  elif command -v zse >/dev/null 2>&1; then
    zse switch "$1" >/dev/null 2>&1
  else
    log warn "no zse to switch to '$1' (ZSE_SOURCE is not set)"
    return 1
  fi
}

# run_alerter — show the notification with alerter, wait for it, act on a
# click; the fallback when alerter fails.
run_alerter() {
  local out rc timeout
  local -a args=(--title "$title" --message "$message")
  if ((sticky)); then timeout=${ZSE_NOTIFY_STICKY_S:-3600}; else timeout=${ZSE_NOTIFY_BANNER_S:-10}; fi
  args+=(--timeout "$timeout")
  ((sound)) && args+=(--sound default)
  out=$("$alerter" "${args[@]}" 2>&1)
  rc=$?
  if ((rc != 0)) || [[ $out != @* ]]; then
    log warn "alerter failed (exit $rc: ${out:0:200}): $title: $message"
    banner
    return 0
  fi
  case $out in
    @CONTENTCLICKED* | @ACTIONCLICKED*)
      [[ -n $session ]] && switch_to "$session" && log info "clicked: switched to '$session'"
      ;;
  esac
  return 0
}

sticky=0 sound=0 session="" title="" message=""
while (($#)); do
  case $1 in
    --sticky) sticky=1 ;;
    --sound) sound=1 ;;
    --session) (($# > 1)) || usage; session=$2; shift ;;
    --title) (($# > 1)) || usage; title=$2; shift ;;
    --message) (($# > 1)) || usage; message=$2; shift ;;
    -h | --help) usage ;;
    *) usage ;;
  esac
  shift
done
[[ -n $title && -n $message ]] || usage

alerter=${ZSE_ALERTER:-alerter}
if ! command -v "$alerter" >/dev/null 2>&1; then
  log info "no alerter, banner only: $title: $message"
  banner
  exit 0
fi

if [[ ${ZSE_NOTIFY_FG:-} == 1 ]]; then
  run_alerter
else
  # Detached: no shared stdin, stdout or stderr, so that a caller that
  # reads our output (for example `$(zse-notify …)`) does not wait either.
  run_alerter </dev/null >/dev/null 2>&1 &
  disown
fi
exit 0
