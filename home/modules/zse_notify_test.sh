#!/usr/bin/env bash
# Unit checks for zse-notify.sh (no real notification: alerter, osascript
# and zse are stubs on PATH that record their arguments).
# Run: bash home/modules/zse_notify_test.sh   (bash 4.2 or later)

set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Never touch the real zse state.
export HOME=$tmp/home XDG_STATE_HOME=$tmp/state
unset ZSE_LOG ZSE_LOG_LEVEL ZSE_SOURCE ZSE_ALERTER ZSE_NOTIFY_STICKY_S ZSE_NOTIFY_BANNER_S ZELLIJ
mkdir -p "$HOME" "$tmp/bin" "$tmp/zsebin"
LOGF=$tmp/state/zse/zse.log
CALLS=$tmp/calls.log
export CALLS

# Stubs. alerter: ALERTER_OUT is its output, ALERTER_RC its exit code,
# ALERTER_SLEEP a wait before it answers.
cat >"$tmp/bin/alerter" <<'SH'
#!/usr/bin/env bash
printf 'alerter' >>"$CALLS"; printf ' [%s]' "$@" >>"$CALLS"; echo >>"$CALLS"
sleep "${ALERTER_SLEEP:-0}"
printf '%s\n' "${ALERTER_OUT-@TIMEOUT}"
exit "${ALERTER_RC:-0}"
SH
cat >"$tmp/bin/osascript" <<'SH'
#!/usr/bin/env bash
printf 'osascript' >>"$CALLS"; printf ' [%s]' "$@" >>"$CALLS"; echo >>"$CALLS"
SH
cat >"$tmp/zsebin/zse" <<'SH'
#!/usr/bin/env bash
echo "zse(path) $*" >>"$CALLS"
SH
chmod +x "$tmp/bin"/* "$tmp/zsebin"/*
# A fake ZSE_SOURCE: `zse` as a zsh function, as the real one defines it.
cat >"$tmp/zse-source.zsh" <<'ZSH'
zse() { print -r -- "zse(source) $*" >>"$CALLS"; }
ZSH
base_path=$PATH
export PATH=$tmp/bin:$tmp/zsebin:$base_path

fails=0
check() {
  if [[ $2 == "$3" ]]; then
    printf 'ok   %s\n' "$1"
  else
    printf "FAIL %s: got '%s', want '%s'\n" "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}
notify() { bash "$here/zse-notify.sh" "$@"; }
reset() { rm -f "$CALLS" "$LOGF"; touch "$CALLS"; }
has() { grep -cF -- "$1" "$CALLS"; }

# ----- Arguments -----
reset
notify --title T >/dev/null 2>&1
check "no message: usage" "$?" 2
notify --message M >/dev/null 2>&1
check "no title: usage"   "$?" 2
notify --title T --message M --bogus >/dev/null 2>&1
check "unknown option"    "$?" 2
notify --title T --message >/dev/null 2>&1
check "missing value"     "$?" 2
check "usage: no notice"  "$(wc -l <"$CALLS" | tr -d ' ')" 0

# ----- alerter: sticky, sound, click -----
export ZSE_NOTIFY_FG=1
reset
ALERTER_OUT=@CONTENTCLICKED notify --sticky --sound --session oncall-2026w49 --title 'zse on-call' --message 'API "down" · High'
check "sticky args"       "$(head -n 1 "$CALLS")" "alerter [--title] [zse on-call] [--message] [API \"down\" · High] [--timeout] [3600] [--sound] [default]"
check "click switches"    "$(has 'zse(path) switch oncall-2026w49')" 1
check "no banner"         "$(has osascript)" 0
check "click logged"      "$(grep -c "INFO notify \[[0-9]*\] clicked: switched to 'oncall-2026w49'" "$LOGF")" 1

reset
ZSE_NOTIFY_STICKY_S=600 ALERTER_OUT=@ACTIONCLICKED ZSE_SOURCE=$tmp/zse-source.zsh \
  notify --sticky --session rev-x-1 --title T --message M
check "sticky timeout env" "$(has '[--timeout] [600]')" 1
check "no sound"          "$(has '[--sound]')" 0
check "switch via source" "$(has 'zse(source) switch rev-x-1')" 1
check "source wins"       "$(has 'zse(path)')" 0

reset
notify --title T --message M
check "banner timeout"    "$(has '[--timeout] [10]')" 1
check "timeout: no switch" "$(has 'zse(')" 0

reset
ALERTER_OUT=@CLOSED notify --sticky --session s1 --title T --message M
check "closed: no switch" "$(has 'zse(')" 0
ALERTER_OUT=@CONTENTCLICKED notify --title T --message M
check "no session: no switch" "$(has 'zse(')" 0

reset
PATH=$tmp/bin:$base_path ALERTER_OUT=@CONTENTCLICKED notify --session s1 --title T --message M
check "no zse: logged"    "$(grep -c "WARN notify .* no zse to switch to 's1'" "$LOGF")" 1

# ----- Fallback: alerter missing or failing -----
reset
# A missing alerter by name, so that an installed one never runs here.
ZSE_ALERTER=$tmp/no-alerter notify --sticky --sound --session s1 --title 'zse on-call' --message 'it "broke"'
check "missing: banner"   "$(has 'osascript [-e] [on run argv] [-e] [display notification (item 2 of argv) with title (item 1 of argv) sound name "Sosumi"] [-e] [end run] [zse on-call] [it "broke"]')" 1
check "missing: logged"   "$(grep -c 'INFO notify \[[0-9]*\] no alerter, banner only: zse on-call: it "broke"' "$LOGF")" 1
check "log mode 600"      "$(find "$LOGF" -perm 600 | wc -l | tr -d ' ')" 1

reset
ZSE_ALERTER=$tmp/no-alerter notify --title T --message M
check "missing: no sound" "$(has '[display notification (item 2 of argv) with title (item 1 of argv)]')" 1

reset
ALERTER_RC=1 ALERTER_OUT='error: no permission' notify --session s1 --title T --message M
check "fails: banner"     "$(has 'osascript')" 1
check "fails: logged"     "$(grep -c 'WARN notify .* alerter failed (exit 1: error: no permission): T: M' "$LOGF")" 1
check "fails: no switch"  "$(has 'zse(')" 0

reset
ALERTER_OUT='' notify --title T --message M
check "no answer: banner" "$(has 'osascript')" 1

reset
ZSE_LOG_LEVEL=error ALERTER_RC=1 notify --title T --message M
check "log level"         "$([[ -e $LOGF ]] && grep -c . "$LOGF" || echo 0)" 0

# ----- Background: the caller does not block -----
unset ZSE_NOTIFY_FG
reset
start=$(date +%s)
out=$(ALERTER_SLEEP=3 ALERTER_OUT=@CONTENTCLICKED notify --sticky --session bg-1 --title T --message M)
check "returns at once"   "$(($(date +%s) - start < 2))" 1
check "no output"         "$out" ""
for _ in $(seq 1 50); do
  grep -qF 'zse(path) switch bg-1' "$CALLS" && break
  sleep 0.1
done
check "background click"  "$(has 'zse(path) switch bg-1')" 1

echo
((fails)) && { echo "$fails check(s) failed"; exit 1; }
echo "all checks passed"
