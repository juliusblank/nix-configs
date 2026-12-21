#!/usr/bin/env zsh
# Unit checks for the zse name helpers (no Zellij, no Claude, no network).
# Run: zsh home/modules/zse_test.zsh

emulate -L zsh
# Never touch the real zse state: every zse directory defaults to these
# temporary roots, also when a test sources zse.zsh again.
export XDG_STATE_HOME=$(mktemp -d) XDG_CACHE_HOME=$(mktemp -d)
# The weekly review-improver row (#68) stays out of the request-view checks;
# its own checks below turn it on.
export ZSE_IMPROVER_CONF=$XDG_STATE_HOME/improver-conf
print off >$ZSE_IMPROVER_CONF
typeset -gA ZSE_REPO_SHORT=(acme-services ws example-infra infra claude_code_fleet fleet nix-configs nix)
# Work settings from a test work file, never ~/.config/zse/work.zsh; a
# second `source zse.zsh` reads the same file.
export ZSE_WORK_CONFIG=$XDG_STATE_HOME/work.zsh
cat >"$ZSE_WORK_CONFIG" <<'WORK'
ZSE_NAME_AFFIX=example ZSE_BOT_LOGIN_RE=example-bot ZSE_BOT_NAME=Botty
ZSE_QUIET_LOGIN_RE='^example-bot$|^example-automation$'
ZSE_REQ_SOURCES=(github mine team bot rereview slack)
ZSE_REQ_LABEL[team]=example-team ZSE_REQ_LABEL[bot]=Botty ZSE_REQ_LABEL[mine]='Botty for you'
ZSE_REQ_QUERY[mine]='author:app/example-bot assignee:@me'
ZSE_REQ_QUERY[team]='team-review-requested:example-org/example-team draft:false -author:app/example-bot -author:app/example-automation'
ZSE_REQ_QUERY[bot]='team-review-requested:example-org/example-team draft:false author:app/example-bot'
ZSE_REQ_BOT_OWNERS=(max-owner kim-lee-example)
ZSE_REQ_SCHEDULE=SCHEDULE1 ZSE_REQ_SH_CHANNEL='#support'
ZSE_RM_SCHEDULE=SCHEDULE2 ZSE_SHIFT_REPO=/nonexistent/example-services
ZSE_ONCALL_SCHEDULE=SCHEDULE3
WORK
ZSE_TEST_SRC="${0:A:h}/zse.zsh"
source "$ZSE_TEST_SRC"
# No `git fetch` of a real remote: only the #90 block turns code worktrees on.
ZSE_CODE_WORKTREE=off
zmodload zsh/datetime

typeset -i fails=0
check() {
  if [[ $2 == "$3" ]]; then
    print -r "ok   $1"
  else
    print -r "FAIL $1: got '$2', want '$3'"
    ((fails++))
  fi
}

# Repo short names
check "map ws"            "$(_z_repo_short acme-services)" ws
check "map infra"         "$(_z_repo_short example-infra)"      infra
check "map fleet"         "$(_z_repo_short claude_code_fleet)"  fleet
check "rule affix"     "$(_z_repo_short example-skills)"     skills
check "rule initials"     "$(_z_repo_short hackathon-athens-2026)" ha2
check "rule cut 8"        "$(_z_repo_short devshell-configs)"   devshell
check "rule short"        "$(_z_repo_short metadev)"            metadev

# Hint cleaning and the rule-based hint
check "clean"             "$(_z_hint_clean 'Cache TTL / Entity reads!')"   cache-ttl-entity
check "clean cut"         "$(_z_hint_clean 'containerization images')"     containe-images
check "rule feat:"        "$(_z_hint_rule 'feat(home): add the zse picker for sessions')" zse-picker-sessions
check "rule [ABC]"        "$(_z_hint_rule '[ABC] Fix cache TTL for entity reads')"        fix-cache-ttl
check "rule PEP:"         "$(_z_hint_rule 'PEP: make container images the default packaging')" containe-images-default
check "rule empty"        "$(_z_hint_rule '')" ""

# Names and the 40-char limit
check "name"              "$(_z_name tkt ABC-15554 cache-ttl)"          tkt-ABC-15554-cache-ttl
check "name no hint"      "$(_z_name proj platform-ha)"                 proj-platform-ha
check "name fits"         "$(_z_name rev ws-20650 retrying-backoffs-everywhe)" rev-ws-20650-retrying-backoffs-everywhe
check "name cut words"    "$(_z_name rev ws-20650 aaaaaaaaaaaa-bbbbbbbbbbbb-cccccccccccc)" rev-ws-20650-aaaaaaaaaaaa-bbbbbbbbbbbb
n=$(_z_name rev ws-20650 aaaaaaaa-bbbbbbbb-cccccccc)
check "name <= 40"        "$(( ${#n} <= 40 ))" 1
check "name keeps id"     "$(_z_name doc very-long-notion-page-title-that-goes-on-12345678 x)" doc-very-long-notion-page-title-that-goes-on-12345678

# Conversation ID (same formula as zse-claude)
check "conv id shape"     "$([[ $(_z_conv_id foo /tmp) =~ '^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}$' ]] && print 1)" 1

# Registry: keys survive _z_reg_write; _z_find / _z_resolve
ZSE_STATE_DIR=$(mktemp -d)
_z_session_state() { print none; }
_z_reg_write tkt-ABC-1-x ticket /tmp ""
_z_reg_set tkt-ABC-1-x ticket ABC-1
_z_reg_set tkt-ABC-1-x wt ABC-1
_z_reg_write tkt-ABC-1-x ticket /tmp ""
check "reg keeps keys"    "$(_z_reg_get tkt-ABC-1-x wt)"     ABC-1
check "reg one wt line"   "$(grep -c '^wt=' "$ZSE_STATE_DIR/tkt-ABC-1-x")" 1
check "find"              "$(_z_find ticket ABC-1)"          tkt-ABC-1-x
check "resolve id"        "$(_z_resolve abc-1)"              tkt-ABC-1-x
_z_reg_write proj-plat project /tmp ""
check "resolve slug"      "$(_z_resolve plat)"               proj-plat
check "resolve exact"     "$(_z_resolve proj-plat)"          proj-plat
check "resolve none"      "$(_z_resolve nothing || print none)" none
check "worktree from reg" "$(_z_worktree_name tkt-ABC-1-x)"  ABC-1
check "worktree old rev"  "$(_z_worktree_name review-example-infra-pr7569)" pr-7569
check "worktree old tkt"  "$(_z_worktree_name ABC-15554)"    ABC-15554

# Shades: lowest free per colour type, stored; code-resume shares code
_z_reg_write tkt-a ticket /tmp ""
_z_reg_write tkt-b ticket /tmp ""
check "shade first"       "$(_z_shade tkt-a ticket)"         1
check "shade stored"      "$(_z_reg_get tkt-a shade)"        1
check "shade next"        "$(_z_shade tkt-b ticket)"         2
check "shade kept"        "$(_z_shade tkt-a ticket)"         1
_z_reg_set tkt-a shade ""
sed -i.bak '/^shade=$/d' "$ZSE_STATE_DIR/tkt-a"; rm -f "$ZSE_STATE_DIR/tkt-a.bak"
_z_reg_write tkt-c ticket /tmp ""
check "shade fills gap"   "$(_z_shade tkt-c ticket)"         1
check "shade other type"  "$(_z_shade proj-plat project)"    1
_z_reg_write code-x code /tmp ""
_z_reg_write code-y code-resume /tmp ""
_z_shade code-x code >/dev/null
check "shade code-resume" "$(_z_shade code-y code-resume)"   2
ZSE_SHADE_RGB=(ticket-1 '255;194;75')
check "sgr rgb"           "$(_z_sgr tkt-c ticket)"           "38;2;255;194;75"
check "sgr fallback"      "$(_z_sgr code-x code)"            "38;5;69"
check "tint mix"          "$(ZSE_TINT_PCT=50 _z_tint tkt-c ticket)" "48;2;146;115;57"
check "tint no shade rgb" "$(_z_tint code-x code)"           ""
check "tint no use case"  "$(_z_tint loose '')"              ""
check "term hex"          "$(ZSE_TERM_TINT_PCT=50 _z_term_hex tkt-c ticket)" "92/73/39"
check "term hex off"      "$(ZSE_TERM_TINT_PCT=0 _z_term_hex tkt-c ticket)" ""
check "term hex no rgb"   "$(_z_term_hex code-x code)"       ""
# Client map: the tint writes OSC 11 and remembers the session per tty
ZSE_CLIENT_DIR=$(mktemp -d)
fake_tty=$(mktemp -d)/ttys001; : >"$fake_tty"
ZSE_TERM_TINT_PCT=50 _z_tty_tint "$fake_tty" tkt-c
check "tty tint osc"      "$(<"$fake_tty")"                  $'\e]11;rgb:92/73/39\e\\'
check "tty tint map"      "$(<"$ZSE_CLIENT_DIR/ttys001")"    tkt-c
ps() { print -rl -- 'ttys001 zellij' 'ttys002 /nix/store/x/bin/zellij' '?? zellij' 'ttys003 zsh'; }
check "clients mapped"    "$(_z_client_ttys tkt-c)"          /dev/ttys001
check "clients unmapped"  "$(_z_client_ttys other | wc -l | tr -d ' ')" 0
ps() { print -rl -- 'ttys004 zellij'; }
check "clients only one"  "$(_z_client_ttys other)"          /dev/ttys004
unfunction ps
_z_tty_reset "$fake_tty"
check "tty reset map"     "$([[ -e $ZSE_CLIENT_DIR/ttys001 ]] && print kept || print gone)" gone
rm -rf "$ZSE_CLIENT_DIR" "${fake_tty:h}"
check "group review"      "$(_z_group review)"               review
check "group code-resume" "$(_z_group code-resume)"          code
check "group none"        "$(_z_group '')"                   other
rm -f "$ZSE_STATE_DIR"/(tkt-[abc]|code-[xy])

# Review worktree: detached at the PR head before claude starts; an
# existing one stays; a failed fetch only warns.
() {
  local t=$(mktemp -d) head
  git init -q -b main "$t/origin" && git -C "$t/origin" commit -q --allow-empty -m base
  git -C "$t/origin" commit -q --allow-empty -m pr
  head=$(git -C "$t/origin" rev-parse HEAD)
  git -C "$t/origin" update-ref refs/pull/7/head "$head"
  git -C "$t/origin" reset -q --hard HEAD~1
  git clone -q "$t/origin" "$t/repo"
  _z_review_worktree "$t/repo" pr-7 7 >/dev/null
  check "review wt head"    "$(git -C "$t/repo/.claude/worktrees/pr-7" rev-parse HEAD 2>/dev/null)" "$head"
  check "review wt detached" "$(git -C "$t/repo/.claude/worktrees/pr-7" symbolic-ref -q HEAD || print detached)" detached
  check "review wt fail ok" "$(_z_review_worktree "$t/repo" pr-8 8 >/dev/null 2>&1; print $?; [[ -e $t/repo/.claude/worktrees/pr-8 ]] && print exists)" 0
  rm -rf "$t"
}

# Age
check "age bad"           "$(_z_age nonsense)" -
check "age min"           "$(_z_age "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 300)))")" 5m
check "age days"          "$(_z_age "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 200000)))")" 2d

# Activity from `claude agents --json` (stubbed)
_z_reg_write proj-plat project /work/plat ""
claude() {
  print -r -- '[
    {"name":"tkt-ABC-1-x","kind":"interactive","status":"busy","cwd":"/tmp"},
    {"name":"proj-plat","kind":"interactive","status":"idle","waitingFor":"permission","cwd":"/work/plat"},
    {"name":"","kind":"background","status":"busy","cwd":"/work/plat/.claude/worktrees/ABC-2"},
    {"name":"","kind":"background","status":"idle","cwd":"/elsewhere"},
    {"name":"code-x","kind":"interactive","status":"idle","cwd":"/tmp"}
  ]'
}
_no_timeout() { shift; "$@"; }
ZSE_TIMEOUT=_no_timeout
# Searches always run here (no throttle, no rate-limit retry); the checks
# for both are below.
ZSE_REQ_MIN_AGE=0 ZSE_REQ_RETRY=0
# No real Zellij: the exit check finds no pane, so the states stay as reported.
zellij() { :; }
_z_activity_load
check "act busy"          "${ZSE_ACT[tkt-ABC-1-x]}"          busy
check "act waiting"       "${ZSE_ACT[proj-plat]}"            waiting
check "act agents"        "${ZSE_AGENTS[proj-plat]:-0}"      1
check "act word"          "$(_z_activity_word proj-plat)"    "waiting, 1 agent"
check "active busy"       "$(_z_is_active tkt-ABC-1-x && print 1)" 1
check "inactive idle"     "$(_z_is_active code-x || print 0)" 0
check "inactive unknown"  "$(_z_is_active nothing || print 0)" 0
check "kill blocked agents" "$(_z_kill_blocked proj-plat && print 1)" 1
check "kill blocked busy" "$(_z_kill_blocked tkt-ABC-1-x && print 1)" 1

# A Claude that hangs on exit keeps "waiting" in `claude agents`; its pane
# shows the exit message, so zse records `exited` (also in the cache).
functions -c claude _test_claude_orig
claude() {
  print -r -- '[
    {"name":"rev-gone","kind":"interactive","status":"waiting","waitingFor":"input needed","cwd":"/tmp"},
    {"name":"rev-ask","kind":"interactive","status":"waiting","waitingFor":"input needed","cwd":"/tmp"}
  ]'
}
zellij() {
  case "$*" in
    "--session rev-gone action list-panes") print -rl -- "PANE_ID  TYPE  TITLE" "terminal_0  terminal  claude" "terminal_1  terminal  shell" ;;
    "--session rev-gone action dump-screen --pane-id terminal_0") print -rl -- "" "Resume this session with:" "claude --resume abc" "" ;;
    "--session rev-ask action list-panes") print -rl -- "terminal_0  terminal  claude" ;;
    "--session rev-ask action dump-screen --pane-id terminal_0") print -rl -- "❯ 1. Keep" "Enter to select" ;;
  esac
}
_z_activity_load
check "act exited"        "${ZSE_ACT[rev-gone]}"             exited
check "act still waiting" "${ZSE_ACT[rev-ask]}"              waiting
check "inactive exited"   "$(_z_is_active rev-gone || print 0)" 0
check "exited word"       "${ZSE_ACT_WORD[exited]}"          "Claude exited"
check "kill ok exited"    "$(_z_kill_blocked rev-gone || print 0)" 0
check "kill ok waiting"   "$(_z_kill_blocked rev-ask || print 0)" 0
zellij() { :; }
_z_activity_load --cached
check "exited cached"     "${ZSE_ACT[rev-gone]}"             exited
functions -c _test_claude_orig claude
_z_activity_load

setopt extended_glob
# Picker: groups in ZSE_GROUPS order, a separator (empty name) before each,
# rows padded to the width
zellij() { print -rl -- tkt-ABC-1-x code-x; }
_z_reg_write code-x code /tmp ""
lines=("${(@f)$(FZF_COLUMNS=83 _z_pick_lines)}")
check "pick names"        "${(j:,:)${lines[@]%%$'\t'*}}"     ",zse:sep:ticket,tkt-ABC-1-x,zse:sep:project,proj-plat,zse:sep:code,code-x"
hdr=${${lines[1]#*$'\t'}//$'\e'\[[0-9;]#m/}
row=${${lines[3]#*$'\t'}//$'\e'\[[0-9;]#m/}
check "pick header"       "${hdr[1,10]}"                     "   SESSION"
check "pick header align" "${#${hdr%%STATE*}}"               "${#${row%%running*}}"
check "pick sep label"    "${${lines[2]#*$'\t'}//$'\e'\[[0-9;]#m/}" "◆ tickets ${(l:70::─:)}"
plain=${${lines[5]#*$'\t'}//$'\e'\[[0-9;]#m/}
check "pick row width"    "$(_z_width "$plain")"               80
# The state column starts at the same place for short and long names
s1=${${lines[3]#*$'\t'}//$'\e'\[[0-9;]#m/}; s1=${s1%% (running|idle|input needed|stopped) *}
s2=${${lines[7]#*$'\t'}//$'\e'\[[0-9;]#m/}; s2=${s2%% (running|idle|input needed|stopped) *}
check "pick name column"  "$(_z_width "$s1")"                "$(_z_width "$s2")"
# An oncall session sits in the shifts group, first, not in "other"
zellij() { print -rl -- code-x oncall-2026w51; }
_z_reg_write oncall-2026w51 oncall /tmp ""
lines=("${(@f)$(FZF_COLUMNS=83 _z_pick_lines)}")
names=(${lines[@]%%$'\t'*}); names=(${${names:#}:#$ZSE_SEP*})
check "pick oncall first" "${names[1]}"                      oncall-2026w51
check "pick oncall group" "${${${lines[2]#*$'\t'}//$'\e'\[[0-9;]#m/}%% ─*}" "${ZSE_ICON[shift]:+${ZSE_ICON[shift]} }shifts"
rm -f "$(_z_reg_file oncall-2026w51)"; unset ZSE_REG_LOADED; unfunction zellij
check "width nerd glyph"   "$(_z_width $'+2 \uf417 | +1 \uf41f')"  11
check "width md glyph"     "$(_z_width $'\U000f04b2 x')"         3
check "width emoji"        "$(_z_width $'\U0001f916 R')"         4
unfunction zellij

# Review states (the zse-ci state file)
export XDG_CACHE_HOME=$(mktemp -d)
mkdir -p "$XDG_CACHE_HOME/zse/activity"
printf 'state=submitted\nlabel=changes requested\nauthor=theo\nat=2026-11-01T10:00:00Z\n' >"$XDG_CACHE_HOME/zse/activity/rev-a.pr"
_z_review rev-a
check "review state"      "$REPLY"                           submitted
check "review label"      "$REPLY_LABEL"                     "changes requested"
check "review badge run"  "${$(_z_review_badge rev-a 32 running)//$'\e'\[[0-9;]#m/}" "chg requested"
check "review badge stop" "${$(_z_review_badge rev-a 32 stopped)//$'\e'\[[0-9;]#m/}" "chg requested"
_z_cut_r "+12 x | +3 y | +2 z | more" 18
check "status cut"        "$REPLY" "+12 x | +3 y | +2…"
printf 'new=2\nsummary=2 commits\n' >"$XDG_CACHE_HOME/zse/activity/rev-b.pr"
_z_review rev-b
check "review old file"   "$REPLY/$REPLY_SUMMARY"            "new/2 commits"
check "review none"       "$(_z_review rev-none || print none)" none
zellij() { print -rl -- rev-a rev-b; }
_z_reg_write rev-a review /tmp ""
_z_reg_write rev-b review /tmp ""
lines=("${(@f)$(FZF_COLUMNS=120 _z_pick_lines)}")
picked=(${lines[@]%%$'\t'*})
row_a=${(M)lines:#rev-a$'\t'*}; row_a=${${row_a#*$'\t'}//$'\e'\[[0-9;]#m/}
row_b=${(M)lines:#rev-b$'\t'*}; row_b=${${row_b#*$'\t'}//$'\e'\[[0-9;]#m/}
check "pick author"       "${${${row_a#*rev-a }## #}%% *}"   "Theo"
check "pick author align" "${#${row_a%%running*}}"           "${#${row_b%%running*}}"
check "pick new first"    "${(j:,:)${(@M)picked:#rev-*}}"     "rev-b,rev-a"
_z_hex_fg_r $ZSE_ATT_COLOR; att="${REPLY}▊"
check "attention bar"     "$([[ ${(M)lines:#rev-b$'\t'*} == *"$att"* ]] && print yes)" yes
check "no bar waiting"    "$([[ ${(M)lines:#rev-a$'\t'*} == *"$att"* ]] || print yes)" yes
check "no row background" "$([[ ${(j::)lines} == *$'\e[48;2;'* ]] || print yes)" yes
unfunction zellij
rm -rf "$XDG_CACHE_HOME"; unset XDG_CACHE_HOME
# Stacks and ticket groups in the sessions view (review sessions)
export XDG_CACHE_HOME=$(mktemp -d)
mkdir -p "$XDG_CACHE_HOME/zse/activity"
printf 'state=submitted\nlabel=commented\nhead=x/base\nbase=main\nticket=ABC-100\n' >"$XDG_CACHE_HOME/zse/activity/rev-s1.pr"
printf 'state=submitted\nlabel=commented\nhead=x/top\nbase=x/base\nticket=ABC-100\n' >"$XDG_CACHE_HOME/zse/activity/rev-s2.pr"
printf 'state=submitted\nlabel=commented\nhead=y\nbase=main\nticket=OPT-555\n' >"$XDG_CACHE_HOME/zse/activity/rev-s3.pr"
printf 'state=submitted\nlabel=commented\nhead=z\nbase=main\nticket=OPT-555\n' >"$XDG_CACHE_HOME/zse/activity/rev-s4.pr"
zellij() { :; }
for n in rev-s1 rev-s2 rev-s3 rev-s4; do
  _z_reg_write $n review /tmp ""
  _z_reg_set $n owner o; _z_reg_set $n repo s
done
_z_reg_set rev-s1 last_started 2026-11-20T00:00:00Z
_z_reg_set rev-s2 last_started 2026-11-26T00:00:00Z
_z_reg_set rev-s3 last_started 2026-11-21T00:00:00Z
_z_reg_set rev-s4 last_started 2026-11-25T00:00:00Z
_z_reg_set rev-s4 title "Four"
lines=("${(@f)$(FZF_COLUMNS=140 _z_pick_lines)}")
picked=(${lines[@]%%$'\t'*})
check "pick stack order"  "${(j:,:)${(@M)picked:#rev-s*}}" "rev-s1,rev-s2,rev-s4,rev-s3"
row=${(M)lines:#rev-s2$'\t'*}; row=${${row#*$'\t'}//$'\e'\[[0-9;]#m/}
check "pick stack tree"   "${${row#*└ }%% *}" "rev-s2"
row=${(M)lines:#rev-s4$'\t'*}; row=${${row#*$'\t'}//$'\e'\[[0-9;]#m/}
check "pick ticket col"   "$([[ $row == *"  OPT-555  "*"  Four"* && $row != *"OPT-555 · Four"* ]] && print yes)" yes
for n in rev-s1 rev-s2 rev-s3 rev-s4; do rm -f "$ZSE_STATE_DIR/$n"; done
unfunction zellij
rm -rf "$XDG_CACHE_HOME"; unset XDG_CACHE_HOME
# Review requests (#47): merge by URL, groups, review sessions by URL.
# _t_rl COLUMNS [ARGS] — the requests view without the group separators
# (rows with an empty key after the two header lines).
_t_rl() {
  local -a l=("${(@f)$(FZF_COLUMNS=$1 _z_req_lines ${@:2})}")
  print -rl -- "${l[1]}" "${l[2]}" ${${(M)l[3,-1]:#[^$'\t']*}:#$ZSE_SEP*}
}
ZSE_REQ_DIR=$(mktemp -d)
gh() {
  case "$*" in
    *user-review-requested*) print -r '[{"url":"https://github.com/o/r1/pull/1","repository":{"nameWithOwner":"o/r1"},"number":1,"title":"Fix A","author":{"login":"theo"},"createdAt":"2026-11-20T10:00:00Z"},{"url":"https://github.com/o/r2/pull/2","repository":{"nameWithOwner":"o/r2"},"number":2,"title":"Add B","author":{"login":"app/bot[bot]"},"createdAt":"2026-11-25T10:00:00Z"}]' ;;
    *"assignee:@me"*) print -r '[{"url":"https://github.com/o/r22/pull/22","repository":{"nameWithOwner":"o/r22"},"number":22,"title":"Bot for me","author":{"login":"app/example-bot"},"assignees":[{"login":"me"}],"isDraft":true,"createdAt":"2026-11-27T10:00:00Z"}]' ;;
    *" author:app/example-bot"*) print -r '[{"url":"https://github.com/o/r20/pull/20","repository":{"nameWithOwner":"o/r20"},"number":20,"title":"Bot for Max","author":{"login":"app/example-bot"},"assignees":[{"login":"max-owner"}],"createdAt":"2026-11-27T10:00:00Z"},{"url":"https://github.com/o/r21/pull/21","repository":{"nameWithOwner":"o/r21"},"number":21,"title":"Bot for others","author":{"login":"app/example-bot"},"assignees":[{"login":"someone"}],"createdAt":"2026-11-27T10:00:00Z"}]' ;;
    *team-review-requested*) print -r '[{"url":"https://github.com/o/r2/pull/2","repository":{"nameWithOwner":"o/r2"},"number":2,"title":"Add B","author":{"login":"app/bot[bot]"},"createdAt":"2026-11-25T10:00:00Z","updatedAt":"2099-01-01T00:00:00Z"},{"url":"https://github.com/o/r3/pull/3","repository":{"nameWithOwner":"o/r3"},"number":3,"title":"Team C","author":{"login":"ann"},"createdAt":"2026-11-10T10:00:00Z","updatedAt":"2099-01-01T00:00:00Z"}]' ;;
    *) return 1 ;;
  esac
}
_z_reg_write rev-r3-3-x review /tmp "" https://github.com/o/r3/pull/3
_z_req_fetch github
_z_req_fetch team
lines=("${(@f)$(_t_rl 100)}")
check "req keys"          "${(j:,:)${lines[@]%%$'\t'*}}" ",zse:sep:status,https://github.com/o/r2/pull/2,https://github.com/o/r1/pull/1,rev-r3-3-x"
plain=${${lines[3]#*$'\t'}//$'\e'\[[0-9;]#m/}
hdr=${${lines[1]#*$'\t'}//$'\e'\[[0-9;]#m/}
check "req icons"         "${plain[(w)1]} ${plain[(w)2]} ${plain[(w)3]}" $'▌ \uf09b #'
check "req author column" "${plain[(w)5]}"                  "Bot"
check "req bar direct"    "$([[ ${lines[3]} == *"$(_z_hex_fg d7d787)▌"* ]] && print 1)" 1
check "req team grey"     "$([[ ${lines[3]} == *"$(_z_hex_fg 808080)#"* ]] && print 1)" 1
check "req dim muted"     "$([[ ${lines[5]} == *"$(_z_hex_fg $(_z_hex_mute 808080))#"* ]] && print 1)" 1
check "req header align"  "${#${hdr%%PR *}} ${#${hdr%%AUTHOR*}}" "${#${plain%%r2#2*}} ${#${plain%%Bot *}}"
check "req session state" "$([[ ${lines[5]//$'\e'\[[0-9;]#m/} == *"↪ session"* ]] && print 1)" 1
locks=($ZSE_REQ_DIR/*.lock(N))
check "req no lock left"  "${#locks}" 0
ZSE_REQ_QUERY[github]='broken'
_z_req_fetch github
check "req error kept"    "$([[ -r $ZSE_REQ_DIR/github.error && -r $ZSE_REQ_DIR/github.json ]] && print 1)" 1
check "req status failed" "${${(f)$(FZF_COLUMNS=100 _z_req_lines)}[2]//$'\e'\[[0-9;]#m/}" "zse:sep:status	requested from you ✗ failed ${${(f)$(<$ZSE_REQ_DIR/github.error)}[1]} (exit 1) · Botty for you — · example-team ✓ 0m · Botty — · new commits — · Slack —"
check "req error logged"  "$(command grep -c 'ERROR req/github .* failed after .*: exit 1' "$ZSE_LOG")" 1
# The reason, from gh's stderr, in the status and the log
gh_ok=$functions[gh]
gh() { [[ $1 == search ]] && { print -u2 'HTTP 403: API rate limit exceeded for user ID 1. (https://docs.github.com/rest)'; return 1; }; eval "$gh_ok"; }
_z_req_fetch github
check "req why rate"      "${${(f)$(<$ZSE_REQ_DIR/github.error)}[2]}" "rate limit"
check "req status why"    "$([[ $(FZF_COLUMNS=100 _z_req_lines) == *"requested from you ✗ failed "[0-9:]##" (rate limit)"* ]] && print 1)" 1
check "req log stderr"    "$(command grep -c '^  | HTTP 403: API rate limit exceeded' "$ZSE_LOG")" 1
# One retry when the limit resets soon: planned in github.retry; no search
# before it.
() {
  local ZSE_REQ_RETRY=1
  local -a ef
  gh() {
    case $1 in
      api) print $((EPOCHSECONDS + 30)) ;;
      search) print -u2 'API rate limit exceeded'; print x >>"$ZSE_REQ_DIR/calls"; return 1 ;;
    esac
  }
  sleep() { return 1; }  # the planned retry does not run in the test
  _z_req_fetch github
  ef=("${(@f)$(<$ZSE_REQ_DIR/github.error)}")
  check "req retry planned" "$([[ $ef[2] =~ '^rate limit, retry [0-9]{2}:[0-9]{2}:[0-9]{2}$' ]] && print 1)" 1
  check "req retry file"    "$(( $(<$ZSE_REQ_DIR/github.retry) - EPOCHSECONDS >= 30 ))" 1
  _z_req_fetch github
  check "req retry waits"   "$(wc -l <"$ZSE_REQ_DIR/calls" | tr -d ' ')" 1
  unfunction sleep
  rm -f "$ZSE_REQ_DIR/github.retry" "$ZSE_REQ_DIR/calls"
}
eval "gh() { $gh_ok }"
# A fresh cache is not searched again (ZSE_REQ_MIN_AGE)
ZSE_REQ_QUERY[github]='user-review-requested:@me'
_z_req_fetch github
() {
  local ZSE_REQ_MIN_AGE=60
  gh() { print x >>"$ZSE_REQ_DIR/calls"; return 1; }
  _z_req_fetch github
  check "req throttle"      "$([[ ! -e $ZSE_REQ_DIR/calls && ! -e $ZSE_REQ_DIR/github.error ]] && print 1)" 1
}
eval "gh() { $gh_ok }"
_z_req_fetch bot
check "bot owners only"   "$(${ZSE_JQ:-jq} -r '[.[].url] | join(",")' "$ZSE_REQ_DIR/bot.json")" "https://github.com/o/r20/pull/20"
check "bot icon"          "$([[ $(FZF_COLUMNS=100 _z_req_lines) == *$'\U000f06a9'* ]] && print 1)" 1
rm -f "$ZSE_REQ_DIR/bot.json"
# Bot PRs assigned to you: drafts too, in the direct tier
_z_req_fetch mine
check "mine draft title"  "$(${ZSE_JQ:-jq} -r '[.[].title] | join(",")' "$ZSE_REQ_DIR/mine.json")" "draft · Bot for me"
check "mine direct bar"   "$([[ ${(M)${(f)"$(FZF_COLUMNS=100 _z_req_lines)"}:#*r22/pull/22*} == *"$(_z_hex_fg d7d787)▌"* ]] && print 1)" 1
rm -f "$ZSE_REQ_DIR/mine.json"
# Team: older than ZSE_REQ_DAYS only for squad authors (ZSE_REQ_SQUAD_DAYS)
() {
  local -a ZSE_REQ_SQUAD=(sq)
  rm -f "$ZSE_REQ_DIR/team.json"
  gh() { [[ $1 == search ]] || return 1; print -r -- "$*" >"$ZSE_REQ_DIR/q"; print -r '[{"url":"https://github.com/o/r30/pull/30","repository":{"nameWithOwner":"o/r30"},"number":30,"title":"Old squad","author":{"login":"sq"},"createdAt":"2020-01-01T00:00:00Z","updatedAt":"2020-01-01T00:00:00Z"},{"url":"https://github.com/o/r31/pull/31","repository":{"nameWithOwner":"o/r31"},"number":31,"title":"Old other","author":{"login":"ot"},"createdAt":"2020-01-01T00:00:00Z","updatedAt":"2020-01-01T00:00:00Z"},{"url":"https://github.com/o/r32/pull/32","repository":{"nameWithOwner":"o/r32"},"number":32,"title":"New other","author":{"login":"ot"},"createdAt":"2020-01-01T00:00:00Z","updatedAt":"2099-01-01T00:00:00Z"}]'; }
  _z_req_fetch team
  check "team squad window" "$(${ZSE_JQ:-jq} -r '[.[].number] | join(",")' "$ZSE_REQ_DIR/team.json")" "30,32"
  check "team search days"  "$([[ $(<$ZSE_REQ_DIR/q) == *"updated:>=$(strftime '%Y-%m-%d' $((EPOCHSECONDS - ZSE_REQ_SQUAD_DAYS * 86400)))"* ]] && print 1)" 1
  rm -f "$ZSE_REQ_DIR/team.json" "$ZSE_REQ_DIR/q"
}
eval "gh() { $gh_ok }"
# Score: the sum of the source weights, highest first, then oldest first
() {
  local ZSE_REQ_DIR=$(mktemp -d) n src
  _t_req() {  # FILE NUMBER AT GROUP
    ${ZSE_JQ:-jq} -nc --arg n $2 --arg at $3 --arg g $4 \
      '{url: "https://github.com/o/s/pull/\($n)", repo: "o/s", number: ($n | tonumber), title: "T\($n)", author: "a", at: $at, source: $g, group: $g}' >>"$ZSE_REQ_DIR/$1.tmp"
  }
  _t_req slack 8 2026-11-23T00:00:00Z sh               # 32
  _t_req slack 1 2026-11-20T00:00:00Z slack            # 16
  _t_req slack 2 2026-11-21T00:00:00Z slack; _t_req github 2 2026-11-21T00:00:00Z github   # 20
  _t_req github 3 2026-11-19T00:00:00Z github; _t_req team 3 2026-11-19T00:00:00Z team; _t_req slack 3 2026-11-22T00:00:00Z linear   # 9
  _t_req github 4 2026-11-18T00:00:00Z github          # 4
  _t_req team 5 2026-11-17T00:00:00Z team              # 1
  _t_req rereview 6 2026-11-17T00:00:00Z rereview; _t_req team 6 2026-11-17T00:00:00Z team   # 3
  _t_req github 7 2026-11-17T00:00:00Z github          # 4, older than 4
  for src in slack github team rereview; do
    ${ZSE_JQ:-jq} -sc . "$ZSE_REQ_DIR/$src.tmp" >"$ZSE_REQ_DIR/$src.json"
  done
  lines=("${(@f)$(_t_rl 100)}")
  local -a keys=("${(@)${(@)lines[3,-1]%%$'\t'*}##*/}")
  check "req score order" "${(j:,:)keys}" "8,2,1,3,7,4,6,5"
  rm -rf "$ZSE_REQ_DIR"
  unfunction _t_req
}
# Stacks and ticket groups in the requests view
() {
  local ZSE_REQ_DIR=$(mktemp -d)
  print -r -- '[
    {"url":"https://github.com/o/s/pull/1","repo":"o/s","number":1,"title":"Base","author":"a","at":"2026-11-20T00:00:00Z","source":"github","head":"x/base","base":"main","ticket":"ABC-100"},
    {"url":"https://github.com/o/s/pull/2","repo":"o/s","number":2,"title":"Top","author":"a","at":"2026-11-21T00:00:00Z","source":"github","head":"x/top","base":"x/base","ticket":"ABC-100"},
    {"url":"https://github.com/o/s/pull/3","repo":"o/s","number":3,"title":"Alone","author":"a","at":"2026-11-19T00:00:00Z","source":"github","head":"y","base":"main"},
    {"url":"https://github.com/o/s/pull/4","repo":"o/s","number":4,"title":"Tick A","author":"a","at":"2026-11-18T00:00:00Z","source":"team","head":"z1","base":"main","ticket":"OPT-555"},
    {"url":"https://github.com/o/s/pull/5","repo":"o/s","number":5,"title":"Tick B","author":"a","at":"2026-11-22T00:00:00Z","source":"github","head":"z2","base":"main","ticket":"OPT-555"}]' >"$ZSE_REQ_DIR/github.json"
  lines=("${(@f)$(_t_rl 120)}")
  local -a keys=("${(@)${(@)lines[3,-1]%%$'\t'*}##*/}")
  check "group order"       "${(j:,:)keys}" "3,1,2,5,4"
  local top=${${lines[5]#*$'\t'}//$'\e'\[[0-9;]#m/} hdr=${${lines[1]#*$'\t'}//$'\e'\[[0-9;]#m/}
  check "group tree"        "${top##*d  }" "└ Top"
  check "group ticket col"  "${#${hdr%%TICKET*}} ${#${hdr%%TITLE*}}" "${#${top%%ABC-100*}} ${#${top%%└*}}"
  check "group alone"       "${${${lines[3]#*$'\t'}//$'\e'\[[0-9;]#m/}##*  }" "Alone"
  rm -rf "$ZSE_REQ_DIR"
}
# Slack and Linear: zse reads the raw tool results (stream-json) and finds
# the links itself; own and bot messages, other channels, closed and old
# PRs drop; SH requests only during a shift; Linear PRs by exact title.
_t_n=0
# _t_call NAME INPUT-JSON RESULT-TEXT — one tool call and its result
_t_call() {
  ((++_t_n))
  ${ZSE_JQ:-jq} -nc --arg id t$_t_n --arg name $1 --argjson input $2 \
    '{type: "assistant", message: {content: [{type: "tool_use", id: $id, name: $name, input: $input}]}}'
  ${ZSE_JQ:-jq} -nc --arg id t$_t_n --arg text $3 \
    '{type: "user", message: {content: [{type: "tool_result", tool_use_id: $id, content: [{type: "text", text: $text}]}]}}'
}
# _t_msg CHANNEL FROM-NAME FROM-ID TIME TEXT [BOT] — one search result
_t_msg() {
  print -r -- "Channel: $1 (ID: C1)
From: $2 <x@example.com> (ID: $3) ${6:+ [BOT]}
Time: $4
Message_ts: $(${ZSE_JQ:-jq} -nr --arg t $4 '$t | fromdate').000100
Permalink: [link](https://example.slack.com/archives/C1/p1)
Text: 
> $5
Context after: 
- From: Zed (ID: U9) 
  > not this one <https://github.com/o/r99/pull/99|ctx>
"
}
# _t_search FILTERS CURSOR PAGINATION MSG… — a Slack search call
_t_search() {
  local q=$1 c=$2 pag=$3 body="# Search Results for: $1" i=0 input
  shift 3
  for m; do body+=$'\n### Result '"$((++i)) of $#"$'\n'"$m"$'\n---\n'; done
  input=$(${ZSE_JQ:-jq} -nc --arg q "$q" --arg c "$c" '(if ($q | startswith("@me ")) then {filters: ($q | ltrimstr("@me ")), keywords: ["github", "pull", "<@U1>"]}
    else {filters: $q, keywords: ["github", "pull"]} end) + {natural_language_query: "", include_context: false} + (if $c == "" then {} else {cursor: $c} end)')
  _t_call mcp__claude_ai_Slack__slack_search_public_and_private "$input" \
    "$(${ZSE_JQ:-jq} -nc --arg r "$body" --arg p "$pag" '{results: $r, pagination_info: $p}')"
}
# The fixtures have fixed dates (from 2026-11-23): the window reaches back
# to the day before them, however late the tests run.
ZSE_REQ_DAYS=$(( (EPOCHSECONDS - $(TZ=UTC strftime -r '%Y-%m-%d' 2026-11-22)) / 86400 + 1 ))
_t_stream() {
  local end='End of results - No more pages available.' w="after:$(TZ=UTC strftime '%Y-%m-%d' $((EPOCHSECONDS - (ZSE_REQ_DAYS + 1) * 86400)))"
  _t_call mcp__claude_ai_Slack__slack_read_user_profile '{}' $'User ID: U1\nUsername: me'
  _t_search "is:dm $w" "" 'For the next page of results use cursor `C2`' \
    "$(_t_msg DM Theo U2 2026-11-26T10:00:00Z 'stamp? <https://github.com/o/r1/pull/1/files#diff|github.com/o/r1/pull/1/files>')" \
    "$(_t_msg DM Me U1 2026-11-26T10:00:00Z 'mine <https://github.com/o/r11/pull/11|x>')" \
    "$(_t_msg DM Botty U3 2026-11-26T10:00:00Z 'digest <https://github.com/o/r12/pull/12|x>' bot)"
  _t_search "is:dm $w" C2 "$end" \
    "$(_t_msg DM Bo U4 2026-11-25T10:00:00Z 'closed one <https://github.com/o/r5/pull/5|x>')" \
    "$(_t_msg DM Bot U5 2026-11-25T10:00:00Z 'my own <https://github.com/o/r7/pull/7|x>')" \
    "$(_t_msg DM Cy U6 $old_iso 'old <https://github.com/o/r6/pull/6|x>')" \
    "$(_t_msg DM Gab U7 2026-11-26T15:30:57Z 'small PRs
> • <https://github.com/o/ws/pull/31|a>
> • <https://github.com/o/ws/pull/26/changes|b>
> • <https://github.com/o/ws/pull/32/changes#diff-b2|c> and <https://github.com/o/ws/issues/9|d>')"
  _t_search "to:me $w" "" "$end"
  _t_search "@me $w" "" "$end" \
    "$(_t_msg '#proj-x' Ann U8 2026-11-25T10:00:00Z 'review please <@U1|me> <https://github.com/o/r4/pull/4|x>')" \
    "$(_t_msg '#proj-y' Ann U8 2026-11-25T10:00:00Z 'group mention <!subteam^S1> <https://github.com/o/r13/pull/13|x>')"
  _t_search "in:#support $w" "" "$end" \
    "$(_t_msg '#support' Dan U10 2026-11-24T10:00:00Z 'SH: review? <https://github.com/o/r8/pull/8|x>')" \
    "$(_t_msg '#support' Eve U11 2026-11-25T10:00:00Z 'SH: not my shift <https://github.com/o/r9/pull/9|x>')" \
    "$(_t_msg '#support' Fay U12 2026-11-23T10:00:00Z 'SH: before my shift <https://github.com/o/r12/pull/12|x>')" \
    "$(_t_msg '#support' Fay U12 2026-11-24T12:00:00Z 'SH: ping in my shift <https://github.com/o/r12/pull/12|x>')"
  _t_call mcp__claude_ai_Linear__get_notifications '{"limit":50}' '{"notifications":[
    {"type":"pullRequestReviewRequested","title":"Ten","subtitle":"Kim Lee requested your review","createdAt":"2026-11-23T10:00:00.000Z","archivedAt":null},
    {"type":"pullRequestReviewRequested","title":"Gone","subtitle":"Kim Lee requested your review","createdAt":"2026-11-23T10:00:00.000Z","archivedAt":"2026-11-24T10:00:00.000Z"},
    {"type":"issueNewComment","title":"Eleven","subtitle":"Kim Lee commented","createdAt":"2026-11-23T10:00:00.000Z","archivedAt":null}],"hasNextPage":false}'
}
now_iso=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS)
old_iso=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - (ZSE_REQ_DAYS + 2) * 86400)))
claude() {
  if [[ $* == *schedule_show* ]]; then
    print -r -- x >>"$ZSE_REQ_DIR/shift-calls"
    print -r -- "$*" >"$ZSE_REQ_DIR/shift-prompt"
    print -r -- '{"me":"U1","shifts":[{"user_id":"U1","start_at":"2026-11-24T00:00:04Z","end_at":"2026-11-25T00:00:00Z"},{"user_id":"U1","start_at":"2026-11-24T00:00:00Z","end_at":"2026-11-24T00:00:04Z"},{"user_id":"U1","start_at":"2026-11-24T00:00:04Z","end_at":"2026-11-25T00:00:00Z"},{"user_id":"U2","start_at":"2026-11-25T00:00:00Z","end_at":"2026-11-26T00:00:00Z"}]}'
    return
  fi
  print -r -- "$*" >"$ZSE_REQ_DIR/prompt"
  _t_stream
}
gh() {
  [[ $1 == api ]] || return 1
  if [[ $* == *'s1: search('* ]]; then
    print -r -- '{"data":{"s1":{"nodes":[{"url":"https://github.com/o/r10/pull/10","title":"Ten"},{"url":"https://github.com/o/r14/pull/14","title":"Ten more"}]}}}'
    return
  fi
  print -r -- '{"data":{"viewer":{"login":"me"},
    "p1":{"pullRequest":{"url":"https://github.com/o/r1/pull/1","title":"Fix A","state":"OPEN","author":{"login":"theo"},"reviews":{"nodes":[{"author":{"login":"me"},"submittedAt":"2026-11-26T12:00:00Z"}]}}},
    "p2":{"pullRequest":{"url":"https://github.com/o/r4/pull/4","title":"Four","state":"OPEN","author":{"login":"ann"},"reviews":{"nodes":[]}}},
    "p3":{"pullRequest":{"url":"https://github.com/o/r5/pull/5","title":"Five","state":"CLOSED","author":{"login":"bo"},"reviews":{"nodes":[]}}},
    "p4":{"pullRequest":{"url":"https://github.com/o/r6/pull/6","title":"Six","state":"OPEN","author":{"login":"cy"},"reviews":{"nodes":[]}}},
    "p5":{"pullRequest":{"url":"https://github.com/o/r7/pull/7","title":"Mine","state":"OPEN","author":{"login":"me"},"reviews":{"nodes":[]}}},
    "p6":{"pullRequest":{"url":"https://github.com/o/r8/pull/8","title":"Eight","state":"OPEN","author":{"login":"dan"},"reviews":{"nodes":[]}}},
    "p7":{"pullRequest":{"url":"https://github.com/o/r9/pull/9","title":"Nine","state":"OPEN","author":{"login":"eve"},"reviews":{"nodes":[]}}},
    "p9":{"pullRequest":{"url":"https://github.com/o/r12/pull/12","title":"Twelve","state":"OPEN","author":{"login":"fay"},"reviews":{"nodes":[]}}},
    "p8":{"pullRequest":{"url":"https://github.com/o/r10/pull/10","title":"Ten","state":"OPEN","author":{"login":"kim-lee-example"},"reviews":{"nodes":[]}}}}}'
}
parsed=$(_t_stream | _z_req_slack_parse)
check "slack parse error" "$(print -r -- "$parsed" | ${ZSE_JQ:-jq} -r '.error')" null
check "slack parse urls"  "$(print -r -- "$parsed" | ${ZSE_JQ:-jq} -r '[.items[] | "\(.url | sub(".*github.com/"; "")) \(.via)"] | join(",")')" "o/r1/pull/1 dm,o/r12/pull/12 sh,o/r12/pull/12 sh,o/r4/pull/4 @,o/r5/pull/5 dm,o/r6/pull/6 dm,o/r7/pull/7 dm,o/r8/pull/8 sh,o/r9/pull/9 sh,o/ws/pull/26 dm,o/ws/pull/31 dm,o/ws/pull/32 dm"
check "slack parse text"  "$(print -r -- "$parsed" | ${ZSE_JQ:-jq} -r '.items[0].text')" "stamp? https://github.com/o/r1/pull/1/files#diff"
check "slack parse at"    "$(print -r -- "$parsed" | ${ZSE_JQ:-jq} -r '.items[0].at')" 2026-11-26T10:00:00Z
check "linear parse"      "$(print -r -- "$parsed" | ${ZSE_JQ:-jq} -c '[.linear[] | [.title, .from]]')" '[["Ten","Kim Lee"]]'
check "slack page missing" "$(_t_stream | ${ZSE_JQ:-jq} -c 'select(.message.content[0].input.cursor? != "C2")' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" "1 Slack result pages not fetched"
check "slack query missing" "$(_t_stream | ${ZSE_JQ:-jq} -c 'select((.message.content[0].input.filters? // "") | startswith("to:me") | not)' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" "missing searches: to:me "
check "slack old query" "$(_t_stream | ${ZSE_JQ:-jq} -c '(.message.content[0] | select(.input.filters?) | .input) |= {query: ((if (.keywords | index("<@U1>")) then "@me " else "" end) + (.filters | sub("after:"; "github.com/ pull after:")))} + (if .cursor then {cursor} else {} end)' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" null
check "slack filter order" "$(_t_stream | ${ZSE_JQ:-jq} -c '(.message.content[0].input | select(.filters?) | .filters) |= (split(" ") | reverse | join(" "))' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" null
check "slack mention missing" "$(_t_stream | ${ZSE_JQ:-jq} -c '(.message.content[0].input | select(.keywords?) | .keywords) |= map(select(. != "<@U1>"))' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" "missing searches: @me "
check "slack persisted" "$(_t_stream | ${ZSE_JQ:-jq} -c '(select(.type == "user") | .message.content[0] | select(.content | tostring | contains("Ann")) | .content) |= "<persisted-output> Output too large (51.7KB)."' | _z_req_slack_parse | ${ZSE_JQ:-jq} -r .error)" "1 Slack result pages too large (saved to a file)"
check "slack prompt filters" "$(_z_req_slack_queries; [[ $ZSE_REQ_SLACK_PROMPT == *'filters and keywords exactly'* ]] && print 1)" 1
rm -f "$ZSE_REQ_DIR"/*.json(N) "$ZSE_REQ_DIR"/*.error(N)
_z_req_fetch slack
check "slack urls"        "$(${ZSE_JQ:-jq} -r '[.[].url] | join(",")' "$ZSE_REQ_DIR/slack.json")" "https://github.com/o/r1/pull/1,https://github.com/o/r10/pull/10,https://github.com/o/r12/pull/12,https://github.com/o/r4/pull/4,https://github.com/o/r8/pull/8"
check "slack shifts"      "$(${ZSE_JQ:-jq} -c . "$ZSE_REQ_DIR/shifts.json")" '[{"start":"2026-11-24T00:00:00","end":"2026-11-25T00:00:00"}]'
check "sh ping in shift"   "$(${ZSE_JQ:-jq} -r '.[] | select(.number == 12) | .at' "$ZSE_REQ_DIR/slack.json")" 2026-11-24T12:00:00Z
check "shifts current"    "$([[ $(<$ZSE_REQ_DIR/shift-prompt) == *current_shifts* ]] && print 1)" 1
check "slack window"      "$([[ $(<$ZSE_REQ_DIR/prompt) =~ 'after:([0-9-]+)' ]] && print $match[1])" "$(TZ=UTC strftime '%Y-%m-%d' $((EPOCHSECONDS - (ZSE_REQ_DAYS + 1) * 86400)))"
check "slack last search" "$(( $(<$ZSE_REQ_DIR/last-slack-search) >= EPOCHSECONDS - 5 ))" 1
lines=("${(@f)$(_t_rl 100)}")
check "slack keys"        "${(j:,:)${lines[@]%%$'\t'*}}" ",zse:sep:status,https://github.com/o/r8/pull/8,https://github.com/o/r12/pull/12,https://github.com/o/r4/pull/4,https://github.com/o/r1/pull/1,https://github.com/o/r10/pull/10"
plain=${${lines[7]#*$'\t'}//$'\e'\[[0-9;]#m/}
check "linear icon"       "${plain[(w)2]}"                  $'\U000f0c0d'
check "linear author"     "${plain[(w)4]}"                  "Kim"
check "sh icon"           "${${${lines[3]#*$'\t'}//$'\e'\[[0-9;]#m/}[(w)2]}" $'\U000f078f'
check "slack icon"        "${${${lines[5]#*$'\t'}//$'\e'\[[0-9;]#m/}[(w)2]}" $'\uf198'
check "sh bar red"        "$([[ ${lines[3]} == *"$(_z_hex_fg ff5f5f)▌"* ]] && print 1)" 1
check "sh age red"        "$([[ ${lines[3]} =~ $'\e\\[38;2;255;95;95m *[0-9]+d\e\\[39m' ]] && print 1)" 1
check "sh title bold"     "$([[ ${lines[3]} == *$'\e[1m'Eight* ]] && print 1)" 1
check "slack bar amber"   "$([[ ${lines[5]} == *"$(_z_hex_fg ffaf00)▌"* ]] && print 1)" 1
local -a seps=(${(M)${(@f)"$(FZF_COLUMNS=100 _z_req_lines)"}:#$ZSE_SEP*─*})
check "req group labels"  "${${(j:,:)${(@)${(@)seps#*$'\t'}//$'\e'\[[0-9;]#m/}//[─ ]#/}}" $'\U000f078fSHrequests·2,\uf198SlackandDMs·1,\uf09bdirectrequests·1'
plain=${${lines[6]#*$'\t'}//$'\e'\[[0-9;]#m/}
check "slack reviewed"    "$([[ $plain == *"☑ reviewed $(_z_age 2026-11-26T12:00:00Z) ago"* ]] && print 1)" 1
check "slack preview via" "$(_z_pick_preview https://github.com/o/r4/pull/4 | head -n 1)" "@ · Ann · 2026-11-25 10:00: review please <@U1|me> https://github.com/o/r4/pull/4"
# A failed search keeps the earlier entries and gives the reason
claude() { _t_stream | ${ZSE_JQ:-jq} -c 'select((.message.content[0].input.filters? // "") | startswith("to:me") | not)'; }
_z_req_fetch slack
check "slack keeps old"   "$(${ZSE_JQ:-jq} length "$ZSE_REQ_DIR/slack.json")" 5
check "slack why"         "$(<$ZSE_REQ_DIR/slack.why)" "missing searches: to:me "
check "shifts cached"     "$(wc -l <"$ZSE_REQ_DIR/shift-calls" | tr -d ' ')" 1
claude() { print ERROR; }
_z_req_fetch slack
check "slack error"       "$([[ -r $ZSE_REQ_DIR/slack.error ]] && ${ZSE_JQ:-jq} length "$ZSE_REQ_DIR/slack.json")" 5
# New commits since my review: kept only with a commit after my latest
# review; a row from this source alone is hidden when a session exists.
rm -f "$ZSE_REQ_DIR"/*.json(N) "$ZSE_REQ_DIR"/*.error(N)
gh() {
  [[ $* == *reviewed-by* ]] || return 1
  print -r -- '{"data":{"viewer":{"login":"me"},"search":{"nodes":[
    {"url":"https://github.com/o/r11/pull/11","number":11,"title":"Eleven","repository":{"nameWithOwner":"o/r11"},"author":{"login":"ann"},
     "commits":{"nodes":[{"commit":{"committedDate":"2026-11-26T10:00:00Z"}}]},"reviews":{"nodes":[{"author":{"login":"me"},"submittedAt":"2026-11-25T10:00:00Z"}]}},
    {"url":"https://github.com/o/r12/pull/12","number":12,"title":"Twelve","repository":{"nameWithOwner":"o/r12"},"author":{"login":"bo"},
     "commits":{"nodes":[{"commit":{"committedDate":"2026-11-24T10:00:00Z"}}]},"reviews":{"nodes":[{"author":{"login":"me"},"submittedAt":"2026-11-25T10:00:00Z"}]}},
    {"url":"https://github.com/o/r13/pull/13","number":13,"title":"Thirteen","repository":{"nameWithOwner":"o/r13"},"author":{"login":"cy"},
     "commits":{"nodes":[{"commit":{"committedDate":"2026-11-26T10:00:00Z"}}]},"reviews":{"nodes":[{"author":{"login":"me"},"submittedAt":"2026-11-25T10:00:00Z"}]}}]}}}'
}
_z_req_fetch rereview
check "rereview urls"     "$(${ZSE_JQ:-jq} -r '[.[].url] | join(",")' "$ZSE_REQ_DIR/rereview.json")" "https://github.com/o/r11/pull/11,https://github.com/o/r13/pull/13"
_z_reg_write rev-r13-13-x review /tmp "" https://github.com/o/r13/pull/13
lines=("${(@f)$(_t_rl 100)}")
check "rereview no sess"  "${(j:,:)${lines[@]%%$'\t'*}}"  ",zse:sep:status,https://github.com/o/r11/pull/11"
rm -f "$ZSE_STATE_DIR/rev-r13-13-x"
unfunction gh
rm -rf "$ZSE_REQ_DIR" "$ZSE_STATE_DIR/rev-r3-3-x"
ZSE_REQ_DAYS=7
unfunction claude
# Worktree safety, conversation file and kill guards
() {
  local t=$(mktemp -d) wt
  git -c init.defaultBranch=main init -q --bare "$t/remote.git"
  git -c init.defaultBranch=main init -q "$t/repo"
  cd -q "$t/repo"
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  git commit -q --allow-empty -m base
  git remote add origin "$t/remote.git"; git push -q origin main 2>/dev/null
  git fetch -q origin
  wt="$t/repo/.claude/worktrees/T-1"
  git worktree add -q -b u/T-1 "$wt" origin/main 2>/dev/null
  check "wt safe clean"     "$(_z_worktree_safe "$wt" && print ok)" ok
  : >"$wt/new"
  check "wt dirty"          "$(_z_worktree_safe "$wt")" "it has uncommitted changes"
  check "wt dirty review"   "$(_z_worktree_safe "$wt" --review)" "it has uncommitted changes"
  (cd -q "$wt" && git add new && git -c commit.gpgsign=false commit -q -m one)
  ZSE_GH=false
  check "wt local commit"   "$(_z_worktree_safe "$wt")" "it has 1 commit on no remote branch"
  check "wt review commit"  "$(_z_worktree_safe "$wt" --review && print ok)" ok
  local head=$(git -C "$wt" rev-parse HEAD)
  gh_merged() { print -r -- "$head"; }
  ZSE_GH=gh_merged
  check "wt squash merged"  "$(_z_worktree_safe "$wt" && print ok)" ok
  ZSE_GH=false
  (cd -q "$wt" && git push -q origin u/T-1 2>/dev/null)
  check "wt pushed"         "$(_z_worktree_safe "$wt" && print ok)" ok
  unset ZSE_GH; unfunction gh_merged
  cd -q /
  rm -rf "$t"
}

() {
  local CLAUDE_CONFIG_DIR=$(mktemp -d) id f
  _z_reg_write conv-a code /tmp/conv-a ""
  id=$(_z_conv_id conv-a /tmp/conv-a)
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/-tmp-conv-a/$id" "$CLAUDE_CONFIG_DIR/projects/-tmp-other"
  : >"$CLAUDE_CONFIG_DIR/projects/-tmp-conv-a/$id.jsonl"
  : >"$CLAUDE_CONFIG_DIR/projects/-tmp-other/keep.jsonl"
  f=$(_z_conv_file conv-a)
  check "conv file"         "$f" "$CLAUDE_CONFIG_DIR/projects/-tmp-conv-a/$id.jsonl"
  _z_conv_remove "$f" >/dev/null
  check "conv removed"      "$([[ -e $CLAUDE_CONFIG_DIR/projects/-tmp-conv-a ]] && print left || print gone)" gone
  check "conv other kept"   "$([[ -e $CLAUDE_CONFIG_DIR/projects/-tmp-other/keep.jsonl ]] && print kept)" kept
  check "conv none"         "$(_z_conv_file conv-a)" ""
  check "kill current"      "$(ZELLIJ_SESSION_NAME=conv-a _zse_kill --yes-safe conv-a 2>&1)" "zse: 'conv-a' is the current session — not killed."
  claude() { print -r -- '[{"name":"conv-a","kind":"interactive","status":"busy"}]'; }
  check "kill active"       "$(ZELLIJ_SESSION_NAME=x _zse_kill --yes-safe conv-a 2>&1)" "zse: 'conv-a' is active (busy) — not killed."
  unfunction claude
  rm -rf "$CLAUDE_CONFIG_DIR" "$ZSE_STATE_DIR/conv-a"
}

# Stale rules, refresh and display
() {
  local ZSE_STALE_DIR=$(mktemp -d) XDG_CACHE_HOME=$(mktemp -d) CLAUDE_CONFIG_DIR=$(mktemp -d)
  local old=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 20 * 86400)))
  local now=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS)
  _z_reg_write rev-s1 review /tmp "" https://github.com/o/r/pull/1
  _z_reg_write tkt-s2 ticket /tmp ""
  _z_reg_set tkt-s2 ticket T-2
  _z_reg_set tkt-s2 title "T-2 title"
  _z_reg_write proj-s3 project /tmp ""
  _z_reg_set proj-s3 slug s3
  _z_reg_write code-s4 code /tmp ""
  _z_reg_set code-s4 last_started "$old"
  _z_reg_set rev-s1 last_started "$now"; _z_reg_set tkt-s2 last_started "$now"; _z_reg_set proj-s3 last_started "$now"
  mkdir -p "$XDG_CACHE_HOME/zse/activity"
  print -l state=approved >"$XDG_CACHE_HOME/zse/activity/rev-s1.pr"
  _z_stale rev-s1; check "stale approved"   "$? $REPLY" "0 ✓ approved"
  _z_stale_set rev-s1 gh merged gh_at 1
  _z_stale rev-s1; check "stale merged wins" "$? $REPLY" "0 ✓ merged"
  _z_stale tkt-s2; check "ticket not stale" "$?" 1
  _z_stale_set tkt-s2 lin completed
  _z_stale tkt-s2; check "ticket done"      "$? $REPLY" "0 ✓ done"
  _z_stale_set proj-s3 lin canceled
  _z_stale proj-s3; check "project canceled" "$? $REPLY" "0 ⊘ canceled"
  _z_stale code-s4; check "idle"            "$? $REPLY" "2 idle 20d"
  _z_stale_set rev-s1 gh_at 0
  rm -f "$ZSE_STALE_DIR/tkt-s2" "$ZSE_STALE_DIR/proj-s3"
  # Refresh: stubbed GraphQL and Linear answers
  gh_stub() { print -r -- '{"data":{"p0":{"state":"CLOSED"}}}'; }
  local _t_claude_p=$functions[_z_claude_p]
  _z_claude_p() { print -r -- "$2" >"$ZSE_STALE_DIR/lin-prompt"; print -r -- $'issue T-2\tCompleted\nproject s3\tstarted\tproj-uuid-1'; }
  ZSE_GH=gh_stub _z_stale_refresh
  check "refresh gh"        "$(_z_stale_get rev-s1 gh)" closed
  check "refresh issue"     "$(_z_stale_get tkt-s2 lin)" completed
  check "refresh project"   "$(_z_stale_get proj-s3 lin)" started
  check "refresh lock gone" "$([[ -e $ZSE_STALE_DIR/.lock ]] && print left)" ""
  check "refresh lproj"     "$(_z_reg_get proj-s3 lproj)" proj-uuid-1
  _z_stale_set proj-s3 lin_at 0
  ZSE_GH=gh_stub _z_stale_refresh
  check "refresh by id"     "$(grep -c '^project-id proj-uuid-1$' "$ZSE_STALE_DIR/lin-prompt")" 1
  # Status icons
  _z_reg_write rev-s5 review /tmp "" https://github.com/o/r/pull/5
  _z_stale_set rev-s5 gh draft gh_at $EPOCHSECONDS
  check "icon draft"        "$(_z_status_icon rev-s5 review)" "$(_z_hex_fg 8b949e)"$'\uf4dd\e[39m'
  check "icon stale grey"   "$(_z_status_icon rev-s5 review 1)" $'\e[90m\uf4dd\e[39m'
  check "icon ticket"       "$(_z_status_icon tkt-s2 ticket)" "$(_z_hex_fg 5e6ad2)"$'\U000f05e0\e[39m'
  check "icon unknown"      "$(_z_status_icon tkt-x ticket)" $'\e[90m·\e[39m'
  check "icon other"        "$(_z_status_icon code-s4 code || print none)" none
  # SH review session: red bar, first in reviews
  _z_stale_set rev-s5 gh open
  local ZSE_REQ_DIR=$(mktemp -d)
  print -r -- '[{"url":"https://github.com/o/r/pull/5","group":"sh","source":"sh","at":"2026-11-30T08:00:00Z"}]' >"$ZSE_REQ_DIR/slack.json"
  # Display: struck-through name, stale rows last in their group
  zellij() { :; }
  claude() { print '[]'; }
  local out=$(FZF_COLUMNS=100 _z_pick_lines)
  check "struck through"    "$([[ $out == *$'\e[9m'tkt-s2$'\e[29'* ]] && print yes)" yes
  check "status header"     "$([[ ${${(f)out}[1]} == *STATUS* ]] && print yes)" yes
  local -a ol=("${(@f)out}")
  check "sh first"          "${ol[3]%%$'\t'*}" rev-s5
  check "sh bar"            "$([[ ${ol[3]} == *"$(_z_hex_fg ff5f5f)▊"* ]] && print yes)" yes
  check "stopped icon dim"  "$([[ ${ol[3]} == *$'\e[2m'*"$(_z_hex_fg f85149)"$ZSE_STOP_ICON*stopped* ]] && print yes)" yes
  plain=${${ol[2]#*$'\t'}//$'\e'\[[0-9;]#m/}
  check "heading icon"      "${plain[1,9]}" "✓ reviews"
  unfunction gh_stub zellij claude
  functions[_z_claude_p]=$_t_claude_p
  rm -rf "$ZSE_STALE_DIR" "$XDG_CACHE_HOME" "$CLAUDE_CONFIG_DIR" "$ZSE_REQ_DIR" "$ZSE_STATE_DIR"/{rev-s1,tkt-s2,proj-s3,code-s4,rev-s5}
}

# -r: resume an existing conversation
() {
  local CLAUDE_CONFIG_DIR=$(mktemp -d) id=11111111-2222-3333-4444-555555555555 d=$(mktemp -d)
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/x"
  print -r -- '{"type":"mode","cwd":null}' >"$CLAUDE_CONFIG_DIR/projects/x/$id.jsonl"
  print -r -- "{\"type\":\"user\",\"cwd\":\"$d\"}" >>"$CLAUDE_CONFIG_DIR/projects/x/$id.jsonl"
  claude() { print '[]'; }
  check "resume bad id"     "$(_z_resume_check nope "$d" 2>&1)" "zse: 'nope' is not a Claude session ID (see /status in that session)."
  check "resume no file"    "$(_z_resume_check ${id/1/9} "$d" 2>&1)" "zse: no transcript for conversation ${id/1/9}."
  check "resume ok"         "$(_z_resume_check $id "$d" 2>&1 && print ok)" ok
  check "resume other dir"  "$(_z_resume_check $id /tmp 2>&1)" "zse: conversation $id ran in $d, not in /tmp. Start the session there."
  claude() { print -r -- "[{\"pid\":42,\"name\":\"x\",\"sessionId\":\"$id\"}]"; }
  check "resume open"       "$(_z_resume_check $id "$d" 2>&1)" "zse: conversation $id is open in Claude pid 42 (x). Quit it first (/exit)."
  unfunction claude
  _z_reg_write r-exists code /tmp ""
  check "resume existing"   "$(_zse_start -r $id r-exists 2>&1)" "zse: session 'r-exists' already exists; -r only works for a new session."
  rm -rf "$CLAUDE_CONFIG_DIR" "$d" "$ZSE_STATE_DIR/r-exists"
}

# --join (#71): a new project session whose first prompt joins a running
# project; the slug comes from NAME, a Linear project URL, or the link itself
() {
  local d; d=$(mktemp -d)
  local u=https://linear.app/acme/project/cache-ttl-1a2b3c4d5e6f/overview
  local launched=""
  _z_launch() { launched="$1|$2"; }
  _t_join() {
    (cd "$d" && ZSE_AWS_CONFIG=$d/none ZSE_AWS_RULES=$d/none _zse_start "$@" >/dev/null 2>&1 </dev/null
     print -r -- "$launched|$(_z_reg_get "${launched%%|*}" prompt 2>/dev/null)")
  }
  check "join url slug"     "$(_t_join --join $u)" "proj-cache-ttl|project|/tktl-eng-delivery:project-join $u"
  check "join name wins"    "$(_t_join -l project --join $u billing)" "proj-billing|project|/tktl-eng-delivery:project-join $u"
  check "join plain slug"   "$(_t_join --join search)" "proj-search|project|/tktl-eng-delivery:project-join search"
  check "join other layout" "$(_zse_start -l code --join $u x 2>&1)" "zse: --join only works for a project session (-l project)."
  check "join existing"     "$(_zse_start --join $u 2>&1 </dev/null)" "zse: session 'proj-cache-ttl' already exists; --join only works for a new session."
  check "no join no prompt" "$(_t_join -l project plain)" "proj-plain|project|"
  rm -rf "$ZSE_STATE_DIR"/{proj-cache-ttl,proj-billing,proj-search,proj-plain} "$d"
  unfunction _z_launch _t_join
  source "$ZSE_TEST_SRC"
}

# Explore store (#82): a repo with docs/explorations/ gets the repo store and
# the `explore/<slug>` worktree; any other start directory the local store,
# with no worktree and no `wt` key; a session registered before #82 keeps its
# worktree.
() {
  local d; d=$(mktemp -d)
  mkdir -p "$d/withdocs/docs/explorations" "$d/plain"
  git -C "$d/withdocs" init -q && git -C "$d/plain" init -q
  local wts=""
  _z_launch() { :; }
  _z_branch_worktree() { wts+="$3;"; }
  _t_exp() {
    (cd "$1" && ZSE_AWS_CONFIG=$d/none ZSE_AWS_RULES=$d/none _zse_start -l explore "$2" >/dev/null 2>&1 </dev/null
     print -r -- "$(_z_reg_get "exp-$2" store)|$(_z_reg_get "exp-$2" wt 2>/dev/null)|$wts")
  }
  check "explore repo store"  "$(_t_exp "$d/withdocs" dj-a)" "repo|dj-a|explore/dj-a;"
  check "explore local store" "$(_t_exp "$d/plain" work-b)" "local||"
  check "explore no repo"     "$(_t_exp "$d" work-c)" "local||"
  _z_reg_write exp-old explore "$d/plain" ""
  _z_reg_set exp-old slug old
  _z_reg_set exp-old wt old
  check "explore pre-82 keeps" "$(_t_exp "$d/plain" old)" "repo|old|explore/old;"
  rm -rf "$ZSE_STATE_DIR"/exp-{dj-a,work-b,work-c,old} "$d"
  unfunction _z_launch _z_branch_worktree _t_exp
  source "$ZSE_TEST_SRC"
}

# Ticket start folder (#85): outside a git repo, the repo of the linked
# PRs; else an error without a terminal; -C DIR; a ticket never starts
# outside a git repo.
() {
  local d; d=$(mktemp -d); d=${d:A}
  local ZSE_STATE_DIR=$d/sessions ZSE_GITHUB_DIR=$d/gh launched=""
  unset ZSE_REG_LOADED
  mkdir -p $ZSE_STATE_DIR $d/gh/acme/web $d/gh/acme/api $d/plain
  git -C $d/gh/acme/web init -q; git -C $d/gh/acme/api init -q
  _z_launch() { launched="$1|$3"; }
  _z_ticket_worktree() { :; }
  local _t_out=$'Delete the redirect\ndelete-redirect\nacme/web'
  _z_claude_p() { print -r -- "$_t_out"; }
  _t_tk() {
    (cd "$1" && shift && ZSE_AWS_CONFIG=$d/none ZSE_AWS_RULES=$d/none _zse_start "$@" 2>&1 </dev/null
     print -r -- "|$launched")
  }
  check "ticket info repo"   "$(_z_ticket_info ABC-1 2>/dev/null; print -r -- "$REPLY|$REPLY_HINT|$REPLY_REPO")" "Delete the redirect|delete-redirect|acme/web"
  check "ticket linked repo" "$(_t_tk $d/plain -l ticket ABC-1 | tail -n 1)" "|tkt-ABC-1-delete-redirect|$d/gh/acme/web"
  _t_out=$'Other\nother\nNONE'
  check "ticket no repo"     "$(_t_tk $d/plain -l ticket -t x ABC-2 | grep -v reading | head -n 1)" "zse: ABC-2: not in a git repo, and no checkout found for the ticket. Start it from the repo, or use -C DIR."
  _t_out=$'Other\nother\nacme/gone'
  check "ticket repo absent" "$(_t_tk $d/plain -l ticket -t x ABC-3 | grep -v reading | head -n 1)" "zse: ABC-3: not in a git repo, and no checkout found for the ticket (acme/gone). Start it from the repo, or use -C DIR."
  check "ticket -C"          "$(_t_tk $d/plain -l ticket -t x -C $d/gh/acme/api ABC-4 | tail -n 1)" "|tkt-ABC-4-x|$d/gh/acme/api"
  check "ticket in repo"     "$(_t_tk $d/gh/acme/api -l ticket -t y ABC-5 | tail -n 1)" "|tkt-ABC-5-y|$d/gh/acme/api"
  check "-C missing dir"     "$(_t_tk $d/plain -l code -C $d/nope c1 | head -n 1)" "zse: -C $d/nope: no such directory."
  check "ticket -C no repo"  "$(_t_tk $d/gh -l ticket -t z -C $d/plain ABC-6 | head -n 1)" "zse: a ticket session needs a git repo, but $d/plain is not one. Start it from the repo, or use -C DIR."
  check "code -C"            "$(_t_tk $d/gh -l code -C $d/plain c2)" "|c2|$d/plain"
  unfunction _z_launch _z_ticket_worktree _z_claude_p _t_tk
  source "$ZSE_TEST_SRC"
  rm -rf $d
}

# Speed (#53): the cached sessions view uses no `claude agents` call and
# stays under 0.3 s with 30 sessions; a fetch shows its sources as searching
() {
  local ZSE_STATE_DIR=$(mktemp -d) XDG_CACHE_HOME=$(mktemp -d) ZSE_STALE_DIR=$(mktemp -d)
  local ZSE_REQ_DIR=$(mktemp -d) i
  for i in {1..30}; do
    _z_reg_write rev-t$i review /tmp "" https://github.com/o/r/pull/$i
    _z_reg_set rev-t$i conv 11111111-2222-3333-4444-$(printf '%012d' $i)
  done
  mkdir -p "$XDG_CACHE_HOME/zse/activity"
  print -r -- '[{"name":"rev-t1","kind":"interactive","status":"busy","cwd":"/tmp"}]' >"$XDG_CACHE_HOME/zse/activity/agents.json"
  zellij() { print -r -- rev-t1; }
  claude() { print -r -- called >>"$XDG_CACHE_HOME/claude-calls"; print '[]'; }
  local -F t0=$EPOCHREALTIME
  local out=$(FZF_COLUMNS=100 _z_pick_lines --cached)
  local -F dt=$((EPOCHREALTIME - t0))
  check "cached no claude"  "$([[ -e $XDG_CACHE_HOME/claude-calls ]] && print called)" ""
  local row3=${${${(f)out}[3]#*$'\t'}//$'\e'\[[0-9;]#m/}
  check "cached activity"   "$([[ $row3 == *"${ZSE_ACT_ICON[busy]} running"* ]] && print yes) ${${(f)out}[3]%%$'\t'*}" "yes rev-t1"
  check "cached fast"       "$((dt < 0.3))" 1
  ((dt < 0.3)) || print -r -- "     (took ${dt}s)"
  gh() { sleep 1; return 1; }
  local -a lines=("${(@f)$(_t_rl 100 --fetch)}")
  check "fetch searching"   "$([[ ${lines[2]} == *"requested from you … searching"* ]] && print 1)" 1
  unfunction zellij claude gh
  rm -rf "$ZSE_STATE_DIR" "$XDG_CACHE_HOME" "$ZSE_STALE_DIR" "$ZSE_REQ_DIR"
}

# Alignment (#58): every row's TITLE starts at the header's TITLE column,
# with a bot author (emoji), NEW glyphs, tickets and repo colours.
() {
  setopt local_options extended_glob
  local XDG_CACHE_HOME=$(mktemp -d) ZSE_STATE_DIR=$(mktemp -d) e=$'\e' n i plain hdr
  local ZSE_STALE_DIR=$XDG_CACHE_HOME/stale ZSE_REQ_DIR=$XDG_CACHE_HOME/req
  mkdir -p "$XDG_CACHE_HOME/zse/activity" "$ZSE_REQ_DIR"
  zellij() { [[ $1 == list-sessions ]] && print -rl -- rev-ws-1-a rev-infra-22-b; return 0; }
  claude() { return 1; }
  _z_reg_write rev-ws-1-a review /tmp "" https://github.com/o/acme-services/pull/1
  _z_reg_write rev-infra-22-b review /tmp "" https://github.com/o/example-infra/pull/22
  _z_reg_write rev-x-333-c review /tmp "" https://github.com/o/x/pull/333
  _z_reg_set rev-ws-1-a title "Title one"; _z_reg_set rev-infra-22-b title "Title two"; _z_reg_set rev-x-333-c title "Title three"
  _z_reg_set rev-ws-1-a repo acme-services; _z_reg_set rev-infra-22-b repo example-infra
  printf 'state=new\nlabel=new\nsummary=+2\nauthor=Rory 🤖\nbot=1\ncommits=2\ncomments=1\nreviews=10\nwait_since=2026-11-30T10:00:00Z\nticket=ABC-12345\n' >"$XDG_CACHE_HOME/zse/activity/rev-ws-1-a.pr"
  printf 'state=submitted\nlabel=commented\nauthor=Kim\n' >"$XDG_CACHE_HOME/zse/activity/rev-infra-22-b.pr"
  printf 'state=new\nlabel=pending\nsummary=pending\nauthor=Gabrielscinteie\nwait_since=2026-11-29T10:00:00Z\n' >"$XDG_CACHE_HOME/zse/activity/rev-x-333-c.pr"
  local -a lines=("${(@f)$(FZF_COLUMNS=180 _z_pick_lines --cached)}")
  hdr=${${lines[1]#*$'\t'}//$e\[[0-9;]#m/}
  _z_width_r "${hdr%%TITLE*}"; local -i want=$REPLY bad=0 rows=0
  for i in {2..$#lines}; do
    [[ ${lines[i]%%$'\t'*} == rev-* ]] || continue
    plain=${${lines[i]#*$'\t'}//$e\[[0-9;]#m/}
    _z_width_r "${plain%%Title*}"
    ((rows++)); ((REPLY == want)) || { ((bad++)); print -r -- "     $REPLY != $want: $plain"; }
  done
  check "align sessions rows"  "$rows" 3
  check "align sessions title" "$bad" 0
  check "sessions bot after"   "$([[ ${(M)lines:#rev-ws-1-a*} == *"Rory 🤖"* ]] && print 1)" 1
  check "sessions wait dash"   "$([[ ${${(M)lines:#rev-infra-22-b*}//$e\[[0-9;]#m/} == *" — "* ]] && print 1)" 1
  # Requests view: a bot PR, a session, a reviewed PR, a long author
  print -r -- '[
    {"url":"https://github.com/o/acme-services/pull/1","repo":"o/acme-services","number":1,"title":"Title one","author":"app/example-bot","name":"Rory","bot":true,"created":"2026-11-20T00:00:00Z","wait":"2026-11-30T00:00:00Z","at":"2026-11-20T00:00:00Z","source":"github","ticket":"ABC-12345"},
    {"url":"https://github.com/o/example-infra/pull/7","repo":"o/example-infra","number":7,"title":"Title two","author":"kim-l","name":"Kim","created":"2026-11-21T00:00:00Z","wait":null,"reviewed":"2026-11-25T00:00:00Z","at":"2026-11-21T00:00:00Z","source":"github"},
    {"url":"https://github.com/o/x/pull/333","repo":"o/x","number":333,"title":"Title three","author":"gabriel","name":"Gabrielscinteie","created":"2026-11-01T00:00:00Z","wait":"2026-11-29T00:00:00Z","at":"2026-11-01T00:00:00Z","source":"team"}]' >"$ZSE_REQ_DIR/github.json"
  lines=("${(@f)$(FZF_COLUMNS=180 _z_req_lines)}")
  hdr=${${lines[1]#*$'\t'}//$e\[[0-9;]#m/}
  _z_width_r "${hdr%%TITLE*}"; want=$REPLY bad=0 rows=0
  for i in {3..$#lines}; do
    [[ -n ${lines[i]%%$'\t'*} && ${lines[i]} != $ZSE_SEP* ]] || continue
    plain=${${lines[i]#*$'\t'}//$e\[[0-9;]#m/}
    _z_width_r "${plain%%Title*}"
    ((rows++)); ((REPLY == want)) || { ((bad++)); print -r -- "     $REPLY != $want: $plain"; }
  done
  check "align requests rows"  "$rows" 3
  check "align requests title" "$bad" 0
  check "requests bot after"   "$([[ ${lines[*]} == *"Rory 🤖"* ]] && print 1)" 1
  unfunction zellij claude
  rm -rf "$XDG_CACHE_HOME" "$ZSE_STATE_DIR"
}

# CLI output (#57): plain messages, the start timeout, the panel
() {
  setopt local_options extended_glob
  local out e=$'\e'
  check "say plain err"     "$(_z_err "'a' did not start." 2>&1)" "zse: 'a' did not start."
  check "say plain glyph"   "$(_z_warn "⚠ x" 2>&1)"               "zse: ⚠ x"
  check "say plain stdout"  "$(_z_ok "started 'a'" 2>/dev/null)"  "zse: started 'a'"
  check "say err to fd 2"   "$(_z_err x 2>/dev/null)"             ""
  check "say warn -1"       "$(_z_warn -1 x 2>/dev/null)"         "zse: x"
  # Coloured (a terminal faked): own mark, no `zse:`, bold names
  out=$(_z_ui_fancy() { true; }; _z_warn -1 "⚠ '$e' is gone")
  out=$(_z_ui_fancy() { true; }; _z_ok "started 'abc' in /tmp")
  check "say colour"        "${out//$e\[[0-9;]#m/}"               "✓ started abc in /tmp"
  check "say colour bold"   "$out"                                "${e}[38;5;78m✓${e}[39m started ${e}[1mabc${e}[22m in /tmp"
  out=$(NO_COLOR=1 _z_ok x)
  check "say NO_COLOR"      "$out"                                "zse: x"
  out=$(_z_ui_fancy() { true; }; _z_spin_begin "starting 'abc'" >/dev/null; print -r -- "$ZSE_SPIN_TEXT")
  check "spinner bold name" "$out"                                "starting ${e}[1mabc${e}[22m"
  check "dur short"         "$(_z_dur 1.44)"                      "1.4s"
  check "dur long"          "$(_z_dur 75.2)"                      "1:15"

  # A zellij server that never comes up: the start times out, retries once,
  # and restore goes on with the next session.
  local live=$(mktemp)
  : >"$live"
  zellij() {
    case $1 in
      list-sessions) cat "$live" ;;
      delete-session) ;;
      *)
        local a
        for a in "$@"; do
          case $a in
            s-hang) exec sleep 30 ;;
            s-ok) print "s-ok [Created 1s ago]" >>"$live"; return 0 ;;
          esac
        done
        ;;
    esac
  }
  _z_reg_write s-hang code /tmp ""
  _z_reg_write s-ok code /tmp ""
  local -F t0=$EPOCHREALTIME
  out=$(ZSE_START_TIMEOUT=0.5 _zse_restore s-hang s-ok 2>&1)
  local -F took=$((EPOCHREALTIME - t0))
  check "restore hang ends"  "$((took < 6))"                                   1
  check "restore hang msg"   "$(print -r -- "$out" | command grep -c "zse: 's-hang' did not start: the zellij server crashed or hung")" 1
  check "restore next ok"    "$(print -r -- "$out" | command grep -c "zse: started 's-ok' (code) in /tmp")" 1
  check "restore no orphan"  "$(pgrep -f 'sleep 30' | while read p; do ps -o ppid= -p $p; done | command grep -c "^ *$$\$")" 0
  check "bg start timeout"   "$(ZSE_START_TIMEOUT=0.3 _z_bg_start s-hang code; print $?)" 124
  unfunction zellij
  rm -f "$live" "$ZSE_STATE_DIR/s-hang" "$ZSE_STATE_DIR/s-ok"

  # The panel: every line has the panel width
  out=$(
    _z_ui_fancy() { true; }
    _z_rg() { REPLY=code; }
    COLUMNS=60
    _z_panel_begin "zse restore" one two-a-rather-long-session-name-that-is-cut
    _z_panel_set 1 ok started
    _z_panel_set 2 fail "did not start"
    _z_panel_end
  )
  out=${out//$e\[[0-9;?]#[A-Za-z]/}
  local l bad=0 n=0
  local -a frame=(${(f)out})
  frame=(${frame[-6,-1]})
  for l in $frame; do ((n++)); ((${#l} == 60)) || ((bad++)); done
  check "panel frames"       "$(( ${#${(f)out}} % 6 ))" 0
  check "panel width"        "$bad" 0
  check "panel counts"       "$(print -rl -- $frame | command grep -c '1/2 done  1 failed')" 1
}

# The log: format, level, detail lines, rotation, mode, `zse log`
() {
  local ZSE_LOG=$(mktemp -d)/zse/zse.log ZSE_LOG_LEVEL=info
  local -i ZSE_LOG_MAX=200
  local -a l
  _z_log debug t "hidden"
  _z_log error req/x "boom"$'\e[1m' "$(print -l a{1..25})"
  l=("${(@f)$(<$ZSE_LOG)}")
  check "log line"          "$([[ $l[1] =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}[+-][0-9]{4} ERROR req/x \[[0-9]+\] boom$' ]] && print 1)" 1
  check "log level"         "$(command grep -c hidden "$ZSE_LOG")" 0
  check "log detail"        "${#l} $l[2] $l[-1]" "22   | a1   | … 5 more lines"
  check "log mode"          "$(stat -c %a "$ZSE_LOG" 2>/dev/null || stat -f %Lp "$ZSE_LOG")" 600
  _z_warn "careful 'x'" 2>/dev/null
  check "log cli"           "$(command grep -c "WARN cli .* careful 'x'" "$ZSE_LOG")" 1
  _z_log info t "after rotation"
  # Over ZSE_LOG_MAX after the error entry: the next one starts a new file.
  check "log rotated"       "$(command grep -c boom "$ZSE_LOG.1") $(wc -l <"$ZSE_LOG" | tr -d ' ')" "1 2"
  check "zse log"           "$(zse log -n 1)" "$(tail -n 1 "$ZSE_LOG")"
}
# Short reasons for a failed call
() {
  local f=$(mktemp)
  print -r -- 'error connecting to api.github.com: dial tcp: lookup api.github.com: no such host' >$f
  check "why network"       "$(_z_req_why 1 $f)" network
  print -r -- 'HTTP 401: Bad credentials (https://api.github.com/graphql)' >$f
  check "why auth"          "$(_z_req_why 1 $f)" auth
  print -r -- 'You have exceeded a secondary rate limit.' >$f
  check "why secondary"     "$(_z_req_why 1 $f)" "rate limit"
  check "why timeout"       "$(_z_req_why 124 $f)" timeout
  print -rl -- '' '  something odd happened  ' >$f
  check "why first line"    "$(_z_req_why 1 $f)" "something odd happened"
  : >$f
  check "why exit"          "$(_z_req_why 3 $f)" "exit 3"
  rm -f $f
}
# STATUS words: what is new, most important first; approved + comments
# only: plain `new comments`, no attention.
() {
  setopt local_options extended_glob
  local XDG_CACHE_HOME=$(mktemp -d) e=$'\e' f
  mkdir -p "$XDG_CACHE_HOME/zse/activity"
  f=$XDG_CACHE_HOME/zse/activity
  printf 'state=new\nlabel=new\nsummary=+1 c | +2 m\ncommits=1\ncomments=2\nreviews=0\n' >"$f/a.pr"
  printf 'state=new\nlabel=new\nsummary=+1 r\ncommits=0\ncomments=3\nreviews=1\n' >"$f/b.pr"
  printf 'state=new\nlabel=new\nsummary=+1 m\ncommits=0\ncomments=1\nreviews=0\n' >"$f/c.pr"
  printf 'state=approved\nlabel=new comments\ncommits=0\ncomments=1\nreviews=0\n' >"$f/d.pr"
  printf 'state=new\nlabel=pending\nsummary=pending\n' >"$f/e.pr"
  local n out=""
  for n in a b c d e; do _z_review_badge_r $n; out+="${REPLY//$e\[[0-9;]#m/},"; done
  check "status words"      "$out" "new commits,new review,new comments,new comments,pending,"
  _z_review_badge_r d
  check "approved+ plain"   "$REPLY" "new comments"
  local ZSE_STATE_DIR=$(mktemp -d)
  _z_reg_write d review /tmp ""; _z_reg_write g review /tmp ""
  printf 'state=approved\nlabel=approved\n' >"$f/g.pr"
  _z_stale d; check "approved+ not stale" "$?" 1
  _z_stale g; check "approved stale"      "$?" 0
  rm -rf "$ZSE_STATE_DIR"
  rm -rf "$XDG_CACHE_HOME"
}

# Reviews by URL (#61): record, report, weekly row and session
() {
  local d=$(mktemp -d)
  local ZSE_MANUAL_FILE=$d/manual.jsonl ZSE_MANUAL_SEEN=$d/checked ZSE_REQ_DIR=$d/req ZSE_MANUAL_REPO=$d/repo
  local -a l
  mkdir -p $ZSE_REQ_DIR
  _z_pr_url_r 'see https://github.com/o/r/pull/12/files#diff-1 please'
  check "url norm"          "$REPLY" "https://github.com/o/r/pull/12"
  check "url none"          "$(_z_pr_url_r 'https://github.com/o/r/issues/3' || print none)" none
  gh() {
    case "$*" in
      "api user"*) print me ;;
      *pull/1*) print -r '{"author":{"login":"app/example-bot"},"isDraft":false,"reviewRequests":[{"__typename":"Team","name":"Example Team","slug":"example-org/example-team"}],"assignees":[{"login":"someone"}],"labels":[{"name":"infra"}],"createdAt":"2026-11-20T10:00:00Z","updatedAt":"2026-11-21T10:00:00Z","state":"OPEN","title":"Bot PR","baseRefName":"main"}' ;;
      *pull/4*) print -r '{"author":{"login":"app/example-bot"},"isDraft":true,"reviewRequests":[],"assignees":[{"login":"me"}],"labels":[],"createdAt":"2026-11-20T10:00:00Z","updatedAt":"2026-11-21T10:00:00Z","state":"OPEN","title":"Mine","baseRefName":"main"}' ;;
      *pull/5*) print -r '{"author":{"login":"sq"},"isDraft":false,"reviewRequests":[{"__typename":"Team","name":"Example Team","slug":"example-org/example-team"}],"assignees":[],"labels":[],"createdAt":"2020-01-01T10:00:00Z","updatedAt":"2020-01-01T10:00:00Z","state":"OPEN","title":"Old","baseRefName":"main"}' ;;
      *pull/2*) print -r '{"author":{"login":"ann"},"isDraft":true,"reviewRequests":[{"__typename":"Team","name":"Other","slug":"example-org/other-team"}],"assignees":[],"labels":[],"createdAt":"2026-11-20T10:00:00Z","updatedAt":"2026-11-21T10:00:00Z","state":"OPEN","title":"Draft PR","baseRefName":"main"}' ;;
      *) print -u2 'HTTP 404: Not Found'; return 1 ;;
    esac
  }
  print -r '[{"url":"https://github.com/o/r/pull/3"}]' >$ZSE_REQ_DIR/team.json
  _z_manual_add https://github.com/o/r/pull/1
  _z_manual_add https://github.com/o/r/pull/1
  _z_manual_add https://github.com/o/r/pull/2
  _z_manual_add https://github.com/o/r/pull/3
  _z_manual_add https://github.com/o/r/pull/9
  check "manual once"       "$(wc -l <$ZSE_MANUAL_FILE | tr -d ' ')" 4
  # Two more for the report only (removed before the weekly checks)
  cp $ZSE_MANUAL_FILE $d/base
  _z_manual_add https://github.com/o/r/pull/4
  ZSE_REQ_SQUAD=(sq) _z_manual_add https://github.com/o/r/pull/5
  l=("${(@f)$(ZSE_REQ_SQUAD=(sq) _z_manual_report)}")
  check "report mine"       "$(print -rl -- $l | command grep -c 'why not listed: Botty PR assigned to you: "Botty for you" should list it')" 1
  check "report window"     "$(print -rl -- $l | command grep -c 'why not listed: review requested from example-org/example-team, but not updated for [0-9]* days: older than the 30-day window for squad authors')" 1
  mv $d/base $ZSE_MANUAL_FILE
  check "manual data"       "$(jq -sc '.[0] | [.me, .pr.author, .pr.reviewRequests[0], .pr.labels[0]]' $ZSE_MANUAL_FILE)" '["me","app/example-bot","example-org/example-team","infra"]'
  check "manual listed"     "$(jq -sc '.[2].listed' $ZSE_MANUAL_FILE)" '["team"]'
  check "manual no data"    "$(jq -sc '.[3].pr' $ZSE_MANUAL_FILE)" null
  l=("${(@f)$(_z_manual_report)}")
  check "report count"      "$l[1]" "# PRs reviewed by URL (4)"
  check "report botty"   "$(print -rl -- $l | command grep -c 'why not listed: Botty PR; assignees (someone) not in ZSE_REQ_BOT_OWNERS')" 1
  check "report draft"      "$(print -rl -- $l | command grep -c 'why not listed: draft: .*; review requested only from: example-org/other-team')" 1
  check "report listed"     "$(print -rl -- $l | command grep -c 'listed in the picker (team)')" 1
  check "report no data"    "$(print -rl -- $l | command grep -c 'no GitHub data')" 1
  # Due 7 days after the oldest new entry (no check yet), then 7 days after
  # the last check.
  _z_manual_due_r
  check "due not yet"       "$REPLY" 0
  jq -c '.at = "2026-01-01T00:00:00Z"' $ZSE_MANUAL_FILE >$d/x && mv $d/x $ZSE_MANUAL_FILE
  _z_manual_due_r
  check "due"               "$REPLY" 4
  check "weekly row"        "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:weekly	.*weekly: 4 PRs reviewed by URL')" 1
  check "weekly preview"    "$(_z_pick_preview zse:weekly | head -n 1)" "# PRs reviewed by URL (4)"
  _zse_switch() { print -r -- "switch $1" >$d/switched; }
  _z_manual_open
  local name=$(<$d/switched)
  name=${name#switch }
  check "open session"      "$name" "code-nix-picker-rules-$(strftime '%Y%m%d' $EPOCHSECONDS)"
  check "open use case"     "$(_z_reg_get $name use_case) $(_z_reg_get $name dir)" "code $ZSE_MANUAL_REPO"
  check "open prompt"       "$([[ $(_z_reg_get $name prompt) == "Read $ZSE_REQ_DIR/manual-report-"*".md: PRs I reviewed"* ]] && print 1)" 1
  check "open report"       "$(head -n 1 $ZSE_REQ_DIR/manual-report-*.md)" "# PRs reviewed by URL (4)"
  _z_manual_due_r
  check "checked"           "$REPLY" 0
  check "report since"      "$(_z_manual_report)" "No PRs reviewed by URL since the last check."
  check "report all"        "$(_z_manual_report --all | head -n 1)" "# PRs reviewed by URL (4)"
  rm -f "$(_z_reg_file $name)"
  unfunction gh _zse_switch
  source "$ZSE_TEST_SRC"  # brings back the real _zse_switch
  rm -rf $d
}

# Picker preview of a session (#84): labels, aligned fields, times, plain
# mode.
() {
  local d=$(mktemp -d)
  local ZSE_STATE_DIR=$d/sessions HOME=$d/home FZF_PREVIEW_COLUMNS=60 NO_COLOR=1
  local -i ZSE_NOW
  unset ZSE_REG_LOADED
  mkdir -p $ZSE_STATE_DIR $HOME/repo/.claude/worktrees/pr-7
  git -C $HOME/repo init -q
  # 2026-12-17 12:00 UTC is a Thursday.
  ZSE_NOW=1797508800
  TZ=UTC _z_when_r 2026-12-17T06:30:00Z; check "when today"     "$REPLY" "today at 06:30"
  TZ=UTC _z_when_r 2026-12-16T14:10:00Z; check "when yesterday" "$REPLY" "yesterday at 14:10"
  TZ=UTC _z_when_r 2026-12-14T09:00:00Z; check "when this week" "$REPLY" "Mon at 09:00"
  TZ=UTC _z_when_r 2026-12-02T09:05:00Z; check "when this year" "$REPLY" "2 Dec at 09:05"
  TZ=UTC _z_when_r 2025-12-12T09:00:00Z; check "when older"     "$REPLY" "12 Dec 2025"
  TZ=UTC _z_when_r nonsense;             check "when bad"       "$?:$REPLY" "1:nonsense"
  {
    print use_case=review; print dir=$HOME/repo; print pr=7; print repo=r
    print url=https://github.com/o/r/pull/7; print wt=pr-7; print hint=fix-it
    print aws_profile=a.read,b.read
    print title='A very long title that does not fit into the narrow preview of this test'
    print created=2026-12-17T06:30:00Z; print last_started=2026-12-16T14:10:00Z
  } >$ZSE_STATE_DIR/rev-r-7-fix-it
  local -a out=("${(@f)$(TZ=UTC _z_pick_preview rev-r-7-fix-it)}")
  check "pv labels tight"    "$out[1]" "[rev-r-7-fix-it]  [review] [r#7] [a.read] [b.read] [fix-it]"
  check "pv labels too wide" "$(FZF_PREVIEW_COLUMNS=40 _z_pv_labels rev-r-7-fix-it)" "[rev-r-7-fix-it] [review] [r#7] [a.read] [b.read] [fix-it]"
  check "pv title wraps"     "$out[3]" "title:........A very long title that does not fit into the"
  check "pv title wrap 2"    "$out[4]" "              narrow preview of this test"
  check "pv url"             "$out[5]" "url:..........r#7"
  check "pv dir tilde"       "$out[6]" "dir:..........~/repo"
  check "pv worktree"        "$out[7]" "worktree:......claude/worktrees/pr-7"
  check "pv no wt"           "$(print -l $out | grep -c '^wt:')" 0
  check "pv created started" "$out[8]" "created:......today at 06:30 · started yesterday at 14:10"
  {
    print use_case=code; print dir=$HOME/repo; print wt=gone
    print created=2026-12-17T06:30:00Z; print last_started=2026-12-17T06:30:20Z
  } >$ZSE_STATE_DIR/c
  out=("${(@f)$(TZ=UTC _z_pick_preview c)}")
  check "pv labels spread"   "$out[1]" "[c]${(l:50:: :)}[code]"
  check "pv wt without tree" "$out[4]" "wt:...........gone"
  check "pv same time once"  "$out[5]" "created:......today at 06:30"
  check "pv empty fields"    "$(print -l $out | grep -c -e '^aws' -e '^title' -e '^url')" 0
  check "pv unregistered"    "$(TZ=UTC _z_pick_preview nope | sed -n 3p)" "not registered (started without zse)"
  rm -rf $d
}

# Weekly review-improver check (#68): off, first run, not due, due; row,
# preview and session
() {
  local d=$(mktemp -d)
  local ZSE_IMPROVER_DIR=$d/state ZSE_IMPROVER_CONF=$d/conf ZSE_IMPROVER_REPO=$d/repo
  mkdir -p $ZSE_IMPROVER_DIR
  print off >$ZSE_IMPROVER_CONF
  _z_improver_due_r
  check "improver off"      "$REPLY" ""
  check "improver off row"  "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:improver')" 0
  print on >$ZSE_IMPROVER_CONF
  _z_improver_due_r
  check "improver first"    "$REPLY" first
  check "improver first row" "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:improver	.*weekly: review improver, first run')" 1
  rm -f $ZSE_IMPROVER_CONF # no config file: on
  print -r -- "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 2 * 86400)))" >$ZSE_IMPROVER_DIR/last-check
  _z_improver_due_r
  check "improver not due"  "$REPLY" ""
  local old=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 8 * 86400)))
  print -r -- "$old" >$ZSE_IMPROVER_DIR/last-check
  {
    print -r '{"source":"record","at":"2020-01-01T00:00:00Z","pr":1}'
    print -r '{"source":"record","at":"2099-01-01T00:00:00Z","pr":2}'
    print -r '{"source":"record","at":"2099-01-02T00:00:00Z","pr":3}'
    print -r '{"source":"scan","start":"2099-01-01T00:00:00Z","session":"s"}'
  } >$ZSE_IMPROVER_DIR/reviews.jsonl
  _z_improver_due_r
  check "improver due"      "$REPLY" 2
  check "improver due row"  "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:improver	.*weekly: review improver, 2 reviews recorded since the last check')" 1
  check "improver preview"  "$(_z_pick_preview zse:improver | command grep -c "^last check: $old")" 1
  _zse_switch() { print -r -- "switch $1" >$d/switched; }
  _z_improver_open
  local name=$(<$d/switched)
  name=${name#switch }
  check "improver session"  "$name" "code-review-improver-$(strftime '%Y%m%d' $EPOCHSECONDS)"
  check "improver use case" "$(_z_reg_get $name use_case) $(_z_reg_get $name dir)" "code $ZSE_IMPROVER_REPO"
  check "improver prompt"   "$(_z_reg_get $name prompt)" "/review-plus:improve"
  rm -f "$(_z_reg_file $name)" $ZSE_IMPROVER_DIR/last-check
  _z_improver_open
  check "improver prompt all" "$(_z_reg_get $name prompt)" "/review-plus:improve --all"
  rm -f "$(_z_reg_file $name)"
  unfunction _zse_switch
  source "$ZSE_TEST_SRC"  # brings back the real _zse_switch
  rm -rf $d
}

# Weekly friction triage (#83): off, no groups, never triaged, not due,
# due; row, preview and session
() {
  local d=$(mktemp -d)
  local ZSE_FRICTION_DIR=$d/state ZSE_FRICTION_CONF=$d/conf ZSE_FRICTION_REPO=$d/repo
  local ZSE_FRICTION_CMD=_t_fr
  _t_fr() { print -r -- "SIG      STATE"; print -r -- "abcd1234 new"; }
  mkdir -p $ZSE_FRICTION_DIR
  _z_friction_due_r
  check "friction no groups" "$REPLY" ""
  print -r -- '{"a":{"state":"new","count":3},"b":{"state":"new","count":1},"c":{"state":"regressed","count":2},"d":{"state":"fixed","count":9}}' >$ZSE_FRICTION_DIR/groups.json
  print off >$ZSE_FRICTION_CONF
  _z_friction_due_r
  check "friction off"      "$REPLY" ""
  check "friction off row"  "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:friction')" 0
  rm -f $ZSE_FRICTION_CONF
  _z_friction_due_r
  check "friction first"    "$REPLY" "1 1"
  check "friction row"      "$(FZF_COLUMNS=120 _z_req_lines | command grep -c '^zse:friction	.*weekly: friction, 1 new / 1 regressed groups')" 1
  print -r -- "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 2 * 86400)))" >$ZSE_FRICTION_DIR/last-triage
  _z_friction_due_r
  check "friction not due"  "$REPLY" ""
  local old=$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 8 * 86400)))
  print -r -- "$old" >$ZSE_FRICTION_DIR/last-triage
  _z_friction_due_r
  check "friction due"      "$REPLY" "1 1"
  print -r -- '{"d":{"state":"fixed","count":9},"b":{"state":"new","count":1}}' >$ZSE_FRICTION_DIR/groups.json
  _z_friction_due_r
  check "friction nothing open" "$REPLY" ""
  check "friction preview"  "$(_z_pick_preview zse:friction | command grep -c -e "^last triage: $old" -e '^last scan: never' -e '^abcd1234 new')" 3
  _zse_switch() { print -r -- "switch $1" >$d/switched; }
  _z_friction_open
  local name=$(<$d/switched)
  name=${name#switch }
  check "friction session"  "$name" "code-friction-$(strftime '%Y%m%d' $EPOCHSECONDS)"
  check "friction use case" "$(_z_reg_get $name use_case) $(_z_reg_get $name dir)" "code $ZSE_FRICTION_REPO"
  check "friction prompt"   "$(_z_reg_get $name prompt)" "/friction"
  rm -f "$(_z_reg_file $name)"
  unfunction _zse_switch _t_fr
  source "$ZSE_TEST_SRC"  # brings back the real _zse_switch
  rm -rf $d
}

# Requests view (_z_req_prinfo): a Botty PR names the requester from its
# footer, not the first assignee; no footer: Botty.
() {
  local out
  gh() {
    print -r -- '{"data":{"viewer":{"login":"me"},
      "p1":{"pullRequest":{"url":"https://github.com/o/r/pull/1","headRefName":"b","baseRefName":"main","title":"t","createdAt":"2026-11-20T00:00:00Z",
        "body":"x\n🤖 Generated with Botty · <sub>requested by @val-r</sub>","author":{"login":"example-bot"},
        "assignees":{"nodes":[{"login":"max-m","name":"Max M"},{"login":"val-r","name":"Val R"}]},"commits":{"nodes":[]},"reviews":{"nodes":[]}}},
      "p2":{"pullRequest":{"url":"https://github.com/o/r/pull/2","headRefName":"b","baseRefName":"main","title":"t","createdAt":"2026-11-20T00:00:00Z",
        "body":"Software factory build","author":{"login":"example-bot"},
        "assignees":{"nodes":[{"login":"max-m","name":"Max M"}]},"commits":{"nodes":[]},"reviews":{"nodes":[]}}}}}'
  }
  _no_timeout() { shift; "$@"; }
  out=$(print -r -- '[{"url":"https://github.com/o/r/pull/1","at":"2026-11-20T00:00:00Z"},{"url":"https://github.com/o/r/pull/2","at":"2026-11-20T00:00:00Z"}]' \
    | ZSE_TIMEOUT=_no_timeout _z_req_prinfo | ${ZSE_JQ:-jq} -r '[.[].name] | join(",")')
  check "prinfo requester"  "$out" "Val,Botty"
  unfunction gh
}

# AWS profiles (#59): read profiles only reach the MCP; one write profile at most.
() {
  local REPLY out
  _z_aws_write_r "a.core-admin-read,b.core-engineer"; check "aws write"      "$REPLY" "b.core-engineer"
  _z_aws_write_r "a.core-admin-read,c.core-admin-read"; check "aws no write" "$REPLY" ""
  _z_aws_norm_r " a.core-admin-read , b.x" "a.core-admin-read,,c.y"; check "aws norm" "$REPLY" "a.core-admin-read,b.x,c.y"
  _z_aws_check "a.x,b.y" 2>/dev/null; check "aws two write"  "$?" 1
  _z_aws_check "a.x,b.core-admin-read"; check "aws one write"  "$?" 0
  _z_reg_write aws-s code /tmp ""
  _z_session_state() { print none; }
  check "aws show none"     "$(_zse_aws aws-s)" "<none>"
  _zse_aws aws-s a.core-admin-read,b.core-admin-read c.core-admin-read >/dev/null
  check "aws set"           "$(_z_reg_get aws-s aws_profile)" "a.core-admin-read,b.core-admin-read,c.core-admin-read"
  _zse_aws aws-s x.admin y.admin >/dev/null 2>&1; check "aws set refused" "$?" 1
  check "aws kept"          "$(_z_reg_get aws-s aws_profile)" "a.core-admin-read,b.core-admin-read,c.core-admin-read"
  _zse_aws aws-s none >/dev/null; check "aws cleared" "$(_z_reg_get aws-s aws_profile)" ""
  _zse_aws nope a.x >/dev/null 2>&1; check "aws unknown" "$?" 1
  # _z_aws_recommend_r (#65): rules and text, read profiles only, a limit.
  local rd; rd=$(mktemp -d)
  printf '%s\n' '[profile alpha.core-admin-read]' '[profile alpha.core-engineer]' \
    '[profile bravo.core-admin-read]' '[profile cat.core-admin-read]' \
    '[profile delta-dev.core-admin-read]' '[profile echo.core-admin-read]' >"$rd/config"
  printf '%s\n' '# comment' 'repo acme/infra* alpha.core-engineer' 'team PLT bravo.core-admin-read' \
    'path terraform/echo/* echo.core-admin-read' 'repo acme/other nope.core-admin-read' >"$rd/rules"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _z_aws_recommend_r "Acme/Infra-Live" "" ""
  check "rec repo rule→read" "$REPLY|$REPLY_WHY" "alpha.core-admin-read|repo rule"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _z_aws_recommend_r "" "plt" ""
  check "rec team rule"      "$REPLY" "bravo.core-admin-read"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _z_aws_recommend_r "" "" "" "README.md" "terraform/echo/main.tf"
  check "rec path rule"      "$REPLY" "echo.core-admin-read"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _z_aws_recommend_r "" "" "Fix Delta-Dev alarms; cat alphabet bravo2"
  check "rec text words"     "$REPLY|$REPLY_WHY" "delta-dev.core-admin-read|ticket/PR text"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _z_aws_recommend_r "acme/infra" "PLT" "echo delta-dev" "terraform/echo/x"
  check "rec union max 3"    "$REPLY" "alpha.core-admin-read,bravo.core-admin-read,echo.core-admin-read"
  ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/none _z_aws_recommend_r "acme/infra" "" "nothing here"
  check "rec none"           "$REPLY" ""
  ZSE_AWS_ASK=0 _z_aws_propose_r x "a.core-admin-read" "why" </dev/null
  check "propose no tty"     "$REPLY" "a.core-admin-read"
  # _zse_start: a new session gets the proposal (no question without a
  # terminal) and the reason; a registered session keeps its empty value.
  local gd; gd=$(mktemp -d)
  git -C "$gd" init -q && git -C "$gd" remote add origin git@github.com:acme/infra-live.git
  local launched=""
  _z_launch() { launched="$1|$4"; }
  (cd "$gd" && ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _zse_start -l code awsnew >/dev/null 2>&1 </dev/null
   print -r -- "$launched|$(_z_reg_get awsnew aws_reason)") >"$gd/out"
  check "start proposes"     "$(<"$gd/out")" "awsnew|alpha.core-admin-read|repo rule"
  _z_reg_write awsold code "$gd" ""
  (cd "$gd" && ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _zse_start awsold >/dev/null 2>&1 </dev/null
   print -r -- "$launched") >"$gd/out"
  check "start keeps empty"  "$(<"$gd/out")" "awsold|"
  (cd "$gd" && ZSE_AWS_CONFIG=$rd/config ZSE_AWS_RULES=$rd/rules _zse_start -l code -a bravo.core-admin-read awsflag >/dev/null 2>&1 </dev/null
   print -r -- "$launched") >"$gd/out"
  check "start -a wins"      "$(<"$gd/out")" "awsflag|bravo.core-admin-read"
  unfunction _z_launch
  source "$ZSE_TEST_SRC"
  rm -rf "$gd/.git"; rm -f "$gd/out"; rmdir "$gd"
  rm -f "$rd/config" "$rd/rules"; rmdir "$rd"

  # _z_launch (#63): no profile starts through assume; a write profile starts
  # inside Zellij too; no pane inherits AWS credentials from the starting shell.
  local calls; calls=$(mktemp)
  assume() { print -r -- "assume $1" >>"$calls"; }
  _z_bg_start() { print -r -- "bg $1 ${ZSE_AWS_PROFILES:-} key=${AWS_ACCESS_KEY_ID:-} vault=${AWS_VAULT:-} prof=${AWS_PROFILE:-}" >>"$calls"; }
  _z_attach() { :; }
  local d; d=$(mktemp -d)
  ZELLIJ=1 AWS_ACCESS_KEY_ID=AKIAFAKE AWS_VAULT=x.admin AWS_PROFILE=x.admin \
    _z_launch aws-r code "$d" "a.core-admin-read,b.core-admin-read" >/dev/null 2>&1
  check "launch read bg"    "$(<"$calls")" "bg aws-r a.core-admin-read b.core-admin-read key= vault= prof="
  : >"$calls"
  ZELLIJ=1 _z_launch aws-w code "$d" "a.core-engineer" >/dev/null 2>&1; check "launch write in zellij" "$?" 0
  check "launch write no assume" "$(<"$calls")" "bg aws-w a.core-engineer key= vault= prof="
  check "launch reg list"   "$(_z_reg_get aws-r aws_profile)" "a.core-admin-read,b.core-admin-read"
  rm -f "$calls"; rmdir "$d"
  unfunction assume _z_bg_start _z_attach _z_session_state
  source "$ZSE_TEST_SRC"  # brings back the real functions
}

# Shift (roadmap #55): the week's name, the roles from the lookup's answer.
check "shift name"        "$(TZ=UTC _z_shift_name 1764583200)" shift-2025w49
check "shift name iso yr" "$(TZ=UTC _z_shift_name 1798761600)" shift-2026w53
check "group shift"       "$(_z_group shift)"                shift
check "oncall name"       "$(TZ=UTC _z_oncall_name 1764583200)" oncall-2025w49
check "group oncall"      "$(_z_group oncall)"               shift
check "oncall icon"       "${ZSE_ICON[oncall]}"              $'\U000f0437'
_fake_cover() { print -r -- "$*"; }
check "shift cover"       "$(ZSE_SHIFT_COVER=_fake_cover zse shift cover)" request
check "shift cover args"  "$(ZSE_SHIFT_COVER=_fake_cover zse shift cover accept CR1)" "accept CR1"
check "shift usage"       "$(zse shift 2>/dev/null; print $?)" 2
_fake_inc() { print -r -- "$*"; }
check "shift incident"    "$(ZSE_INC=_fake_inc zse shift incident EXAMPLE-INC-1)" "choose EXAMPLE-INC-1"
check "shift incident show" "$(ZSE_INC=_fake_inc zse shift incident)" "choose"
check "shift work values" "$ZSE_RM_SCHEDULE $ZSE_SHIFT_REPO" "SCHEDULE2 /nonexistent/example-services"
() {
  local sh=$ZSE_REQ_SCHEDULE rm=$ZSE_RM_SCHEDULE out
  local ans='{"me":"U1","schedules":{"'$sh'":[{"user_id":"U1","user_name":"Me","start_at":"2026-11-30T08:00:00Z","end_at":"2026-12-07T08:00:00Z"},{"user_id":"U2","user_name":"Ann","start_at":"2026-11-30T08:00:00Z","end_at":"2026-12-07T08:00:00Z"}],"'$rm'":[{"user_id":"U3","user_name":"Bob","start_at":"2026-11-30T08:00:00Z","end_at":"2026-12-07T09:00:00Z"},{"user_id":"U1","user_name":"Me","start_at":"2026-12-07T09:00:00Z","end_at":"2026-12-14T09:00:00Z"}]}}'
  out=$(print -r -- "Here you go:
$ans" | _z_shift_roles_parse 2026-12-01T10:00:00Z)
  check "roles parse"       "$out" '{"sh":true,"rm":false,"rm_name":"Bob","sh_names":["Ann","Me"],"until":"2026-12-07T08:00:00Z","oncall":null,"oncall_until":null}'
  out=$(print -r -- '{"me":"U1","schedules":{}}' | _z_shift_roles_parse 2026-12-01T10:00:00Z)
  check "roles unknown"     "$out" '{"sh":null,"rm":null,"rm_name":"","sh_names":[],"until":null,"oncall":null,"oncall_until":null}'
  # On call (roadmap #80): yours now, with the end of your shift.
  local oc='{"me":"U1","schedules":{"SCHEDULE3":[{"user_id":"U1","user_name":"Me","start_at":"2026-12-01T08:00:00Z","end_at":"2026-12-02T08:00:00.000Z"},{"user_id":"U2","user_name":"Ann","start_at":"2026-12-02T08:00:00Z","end_at":"2026-12-03T08:00:00Z"}]}}'
  check "roles oncall"      "$(print -r -- "$oc" | _z_shift_roles_parse 2026-12-01T10:00:00Z | ${ZSE_JQ:-jq} -r '[.oncall, .oncall_until, .until] | @tsv')" $'true\t2026-12-02T08:00:00Z\t2026-12-02T08:00:00Z'
  check "roles not oncall"  "$(print -r -- "$oc" | _z_shift_roles_parse 2026-12-02T10:00:00Z | ${ZSE_JQ:-jq} -r '[.oncall, .oncall_until] | @tsv')" $'false\t'
  check "roles no oncall id" "$(print -r -- "$oc" | ZSE_ONCALL_SCHEDULE= _z_shift_roles_parse 2026-12-01T10:00:00Z | ${ZSE_JQ:-jq} -r .oncall)" null
  check "roles error"       "$(print -r -- ERROR | _z_shift_roles_parse 2026-12-01T10:00:00Z)" ""
  # The lookup: claude stubbed, its answer cached in roles.json.
  local ZSE_SHIFT_CACHE=$(mktemp -d)
  claude() { print -r -- "${@[-1]}" >"$ZSE_SHIFT_CACHE/prompt"; print -r -- "$ans"; }
  _no_timeout() { shift; "$@"; }
  ZSE_TIMEOUT=_no_timeout _z_shift_roles
  check "roles ids"         "$([[ $(<$ZSE_SHIFT_CACHE/prompt) == *'schedule ids: SCHEDULE1, SCHEDULE2, SCHEDULE3;'* ]] && print 1)" 1
  check "roles file"        "$(${ZSE_JQ:-jq} -r '[.sh, .rm] | @tsv' "$ZSE_SHIFT_CACHE/roles.json" 2>/dev/null)" "$(print -r -- "$ans" | _z_shift_roles_parse "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS)" | ${ZSE_JQ:-jq} -r '[.sh, .rm] | @tsv')"
  claude() { print -r -- called >>"$ZSE_SHIFT_CACHE/calls"; }
  ZSE_TIMEOUT=_no_timeout _z_shift_roles
  check "roles cached 1h"   "$([[ -e $ZSE_SHIFT_CACHE/calls ]] && print called)" ""
  rm -f "$ZSE_SHIFT_CACHE/roles.json"
  ZSE_REQ_SCHEDULE= ZSE_RM_SCHEDULE= ZSE_ONCALL_SCHEDULE= ZSE_TIMEOUT=_no_timeout _z_shift_roles
  check "roles no schedule" "$?/$([[ -e $ZSE_SHIFT_CACHE/calls ]] && print called)" "1/"
  print -r -- '{"sh":false,"rm":true}' >"$ZSE_SHIFT_CACHE/roles.json"
  check "shift mine rm"     "$(_z_shift_mine && print 1)" 1
  print -r -- '{"sh":false,"rm":false}' >"$ZSE_SHIFT_CACHE/roles.json"
  check "shift not mine"    "$(_z_shift_mine || print 0)" 0
  check "oncall not mine"   "$(_z_oncall_mine || print 0)" 0
  print -r -- '{"sh":false,"rm":false,"oncall":true}' >"$ZSE_SHIFT_CACHE/roles.json"
  check "oncall mine"       "$(_z_oncall_mine && print 1)" 1
  check "oncall not shift"  "$(_z_shift_mine || print 0)" 0
  unfunction claude
  rm -rf "$ZSE_SHIFT_CACHE"
}

# Only ever remove temporary directories.
[[ $ZSE_STATE_DIR == ${TMPDIR:-/tmp}* || $ZSE_STATE_DIR == /tmp/* || $ZSE_STATE_DIR == /private/* ]] \
  && rm -rf "$ZSE_STATE_DIR"
# zse ls panel: cells fit, short places, every row exactly the box width
() {
  _z_fit_r abc 5;                    check "ls fit pad"   "[$REPLY]" "[abc  ]"
  _z_fit_r abcdefgh 5;               check "ls fit cut"   "$REPLY" "abcd…"
  _z_ls_where_r $HOME/github/o/web-app 17;  check "ls where repo" "$REPLY" web-app
  _z_ls_where_r $HOME/github/o/acme-services/.claude/worktrees/ABC-1 17
  check "ls where worktree" "$REPLY" ws/ABC-1
  _z_ls_where_r /var/tmp/a/very/long/path/somewhere 12; check "ls where tail" "$REPLY" "…/somewhere"
  local d=$(mktemp -d)
  local ZSE_STATE_DIR=$d/reg ZSE_STALE_DIR=$d/stale
  mkdir -p $ZSE_STATE_DIR $d/w
  print -l use_case=ticket dir=$d/w aws_profile=dev >$ZSE_STATE_DIR/tkt-ABC-1-a-very-long-session-name-here
  print -l use_case=code dir=$d/gone >$ZSE_STATE_DIR/code-x
  unset ZSE_REG_LOADED
  zellij() { [[ $1 == list-sessions ]] && print -l tkt-ABC-1-a-very-long-session-name-here other; return 0; }
  setopt local_options extended_glob
  local out line
  local -a widths
  out=$(COLUMNS=120 _z_ls_panel)
  for line in ${(f)out}; do
    line=${line//$'\e'\[[0-9;]##m/}
    _z_width_r "$line"; widths+=($REPLY)
  done
  check "ls panel rows"   "${#widths}" 7
  check "ls panel width"  "${(j: :)${(@u)widths}}" 88
  check "ls panel aws"    "$(print -r -- ${out//$'\e'\[[0-9;]##m/} | command grep -c ' aws ')" 1
  check "ls panel orphan" "$(print -r -- ${out//$'\e'\[[0-9;]##m/} | command grep -c 'code-x .*orphan')" 1
  check "ls panel foot"   "$(print -r -- ${${(f)out}[6]//$'\e'\[[0-9;]##m/} | command grep -c '1 running · 0 stopped · 1 orphan · 1 untracked')" 1
  widths=()
  for line in ${(f)"$(COLUMNS=80 _z_ls_panel)"}; do
    line=${line//$'\e'\[[0-9;]##m/}; _z_width_r "$line"; widths+=($REPLY)
  done
  check "ls panel narrow" "${(j: :)${(@u)widths}}" 80
  check "ls panel too narrow" "$(COLUMNS=70 _z_ls_panel; print $?)" 1
  unfunction zellij
  unset ZSE_REG_LOADED
  rm -rf $d
}

# Slack outage alert: fake zse-notify, temp state, fixed times.
() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local d=$(mktemp -d)
  local ZSE_REQ_DIR=$d/req ZSE_AGENT_DIR=$d/agent ZSE_LOG=$d/zse.log ZSE_NOTIFY=_t_sn
  local -a ZSE_REQ_SOURCES=(github slack)
  local -i ZSE_REQ_SLACK_ALERT_H=24
  mkdir -p $ZSE_REQ_DIR $ZSE_AGENT_DIR
  _t_sn() { print -r -- "notify $*" >>$d/calls; }
  print $((EPOCHSECONDS - 2 * 3600)) >$ZSE_REQ_DIR/last-slack-search
  print -l 10:00 'missing searches: @me ' >$ZSE_REQ_DIR/slack.error
  _z_agent_slack_down
  check "slack down young"  "$([[ -e $d/calls ]] && print called || print none)" none
  print $((EPOCHSECONDS - 30 * 3600)) >$ZSE_REQ_DIR/last-slack-search
  rm $ZSE_REQ_DIR/slack.error
  _z_agent_slack_down
  check "slack down no err" "$([[ -e $d/calls ]] && print called || print none)" none
  print -l 10:00 'missing searches: @me ' >$ZSE_REQ_DIR/slack.error
  _z_agent_slack_down
  check "slack down alert"  "$([[ $(<$d/calls) == *'--title zse: Slack requests down'*'missing searches: @me'* ]] && print 1)" 1
  _z_agent_slack_down
  check "slack down once"   "$(wc -l <$d/calls | tr -d ' ')" 1
  ZSE_REQ_SLACK_ALERT_H=0 rm -f $ZSE_AGENT_DIR/slack-down
  ZSE_REQ_SLACK_ALERT_H=0 _z_agent_slack_down
  check "slack down off"    "$(wc -l <$d/calls | tr -d ' ')" 1
  rm -rf $d
}

# PR conflict check (#86): fake gh and zse-notify; temp state; no network.
() {
  emulate -L zsh
  zmodload -F zsh/datetime p:EPOCHSECONDS
  local d=$(mktemp -d)
  local ZSE_STATE_DIR=$d/sessions ZSE_AGENT_DIR=$d/agent ZSE_LOG=$d/zse.log
  local ZSE_GH=_t_cgh ZSE_NOTIFY=_t_cn ZSE_TIMEOUT=_t_cto
  local -i ZSE_CONFLICT_CHECK_S=1800 _t_cgh_rc=0
  local _t_prs=""
  mkdir -p $ZSE_STATE_DIR $ZSE_AGENT_DIR
  unset ZSE_REG_LOADED
  print -l use_case=review owner=o repo=r pr=7 >$ZSE_STATE_DIR/review-r-pr7
  _t_cto() { shift; "$@"; }
  _t_cgh() { print -r -- "gh $*" >>$d/gh; ((_t_cgh_rc)) && { print -u2 boom; return $_t_cgh_rc; }; [[ -n $_t_prs ]] && print -r -- "$_t_prs"; return 0; }
  _t_cn() { print -r -- "notify $*" >>$d/calls; }
  _t_prs=$'https://github.com/o/r/pull/7\tCONFLICTING\nhttps://github.com/o/r/pull/8\tMERGEABLE'

  _z_agent_conflicts
  check "conflict query"     "$(command grep -c 'q=is:pr is:open author:@me' $d/gh)" 1
  check "conflict alert"     "$(<$d/calls)" "notify --sticky --session review-r-pr7 --title zse: PR conflict --message o/r#7 has merge conflicts"
  check "conflict known"     "$(<$ZSE_AGENT_DIR/conflicts)" "https://github.com/o/r/pull/7"

  # Within 30 min: no query.
  _z_agent_conflicts
  check "conflict interval"  "$(command grep -c '^gh ' $d/gh)" 1

  # Still conflicting: no second alert. UNKNOWN keeps it known.
  rm -f $d/calls; print 0 >$ZSE_AGENT_DIR/conflicts-at
  _z_agent_conflicts
  check "conflict no repeat" "$([[ -e $d/calls ]] && print called || print none)" none
  _t_prs=$'https://github.com/o/r/pull/7\tUNKNOWN'
  print 0 >$ZSE_AGENT_DIR/conflicts-at
  _z_agent_conflicts
  check "conflict unknown"   "$(<$ZSE_AGENT_DIR/conflicts)" "https://github.com/o/r/pull/7"

  # Mergeable, then conflicting again: a new alert. Two new PRs: one
  # alert without a session.
  _t_prs=$'https://github.com/o/r/pull/7\tMERGEABLE'
  print 0 >$ZSE_AGENT_DIR/conflicts-at
  _z_agent_conflicts
  check "conflict cleared"   "$(<$ZSE_AGENT_DIR/conflicts)" ""
  _t_prs=$'https://github.com/o/r/pull/7\tCONFLICTING\nhttps://github.com/x/y/pull/3\tCONFLICTING'
  print 0 >$ZSE_AGENT_DIR/conflicts-at
  _z_agent_conflicts
  check "conflict two"       "$(<$d/calls)" "notify --sticky --title zse: PR conflict --message 2 PRs have merge conflicts: o/r#7, x/y#3"

  # gh fails: logged, the stamp stays, the next tick tries again.
  rm -f $d/calls; print 0 >$ZSE_AGENT_DIR/conflicts-at; _t_cgh_rc=1
  _z_agent_conflicts
  check "conflict gh fail"   "$(command grep -c 'WARN agent .*PR conflict check failed' $ZSE_LOG)" 1
  check "conflict retry"     "$(<$ZSE_AGENT_DIR/conflicts-at)" 0

  # Off.
  _t_cgh_rc=0; rm -f $d/gh
  ZSE_CONFLICT_CHECK_S=0 _z_agent_conflicts
  check "conflict off"       "$([[ -e $d/gh ]] && print called || print none)" none
  unfunction _t_cto _t_cgh _t_cn
  unset ZSE_REG_LOADED
  rm -rf $d
}

# Background agent and resource stats (#78): fake ps, sysctl,
# memory_pressure and pmset; temp state dirs; no launchd, no real zse-hib.
() {
  local d=$(mktemp -d) out f
  local ZSE_STATE_DIR=$d/sessions ZSE_METRICS_DIR=$d/metrics ZSE_AGENT_DIR=$d/agent ZSE_LOG=$d/zse.log
  local ZSE_PS=_t_ps ZSE_SYSCTL=_t_sysctl ZSE_MEMPRESSURE=_t_mp ZSE_PMSET=_t_pmset ZSE_HIB=_t_hib ZSE_SOURCE=
  local ZSE_FRICTION_CMD=_t_fr ZSE_CONFLICT_CHECK_S=0
  local -i _t_fr_rc=0
  local _t_batt="Now drawing from 'AC Power'"$'\n'" -InternalBattery-0 (id=1)	10%; charging"
  local -i _t_hib_rc=0
  unset ZSE_REG_LOADED
  mkdir -p $ZSE_STATE_DIR
  print use_case=review >$ZSE_STATE_DIR/rev-a
  _t_ps() {
    cat <<'PS'
    1     0   1000   0.0 /sbin/launchd
  100     1  20480   1.0 /etc/profiles/per-user/u/bin/zellij --server /Users/u/.cache/zj/contract_version_1/rev-a
  101   100 409600   5.5 claude --remote-control rev-a --name rev-a --resume x
  102   101 102400   0.5 node /nix/store/x-mcp/server.js --stdio
  103   102  51200   0.0 npm exec some-mcp
  107   101  10240   0.0 uvx other-mcp
  104   101   2048   0.0 /bin/zsh -c ls
  105   100   4096   0.1 -zsh
  106   100   8192   0.0 /etc/profiles/per-user/u/bin/tig status
  200     1  10240   0.2 /etc/profiles/per-user/u/bin/zellij --server /Users/u/.cache/zj/contract_version_1/loose
  201   200 204800   2.0 /nix/store/abc/bin/.claude-unwrapped --resume y
  300     1 300000   9.0 claude -n outside
  301     1  50000   0.0 /etc/profiles/per-user/u/bin/zellij attach rev-a
PS
  }
  _t_sysctl() { print -l 'total = 11264.00M  used = 9764.19M  free = 1499.81M  (encrypted)' '{ 4.08 5.65 6.26 }' 2; }
  _t_mp() { print -l 'The system has 38654705664 (2359296 pages with a page size of 16384).' 'System-wide memory free percentage: 48%'; }
  _t_pmset() { print -r -- "$_t_batt"; }
  _t_hib() { print -r -- "hib $*" >>$d/calls; print "hib says hi"; return $_t_hib_rc; }
  _t_fr() { print -r -- "friction $*" >>$d/calls; return $_t_fr_rc; }
  _z_stale_refresh() { print stale >>$d/calls; }

  out=$(_z_agent_sample)
  check "agent sample json"  "$(print -r -- $out | jq -r '.sys | [.pressure, .free_pct, .swap_mb, .load1, .sessions_n, .claude_n] | @tsv')" $'warn\t48\t9764\t4.08\t2\t3'
  check "agent rev-a"        "$(print -r -- $out | jq -r '.sessions[] | select(.name == "rev-a") | [.use_case, .rss_mb, .cpu, .claude_mb, .mcp_mb, .mcp_n, .procs] | @tsv')" $'review\t594\t7.1\t400\t160\t2\t8'
  check "agent unregistered" "$(print -r -- $out | jq -r '.sessions[] | select(.name == "loose") | [.use_case, .rss_mb, .claude_mb] | @tsv')" $'other\t210\t200'
  check "agent no client"    "$(print -r -- $out | jq '[.sessions[] | .procs] | add')" 10

  # A run: one line, the hook (stale refresh, then zse-hib tick).
  _z_agent_run
  f=($ZSE_METRICS_DIR/res-*.jsonl(N))
  check "agent run file"     "${f:t}" "res-$(TZ=UTC strftime %Y-%m $EPOCHSECONDS).jsonl"
  check "agent run line"     "$(wc -l <$f | tr -d ' ')" 1
  check "agent hib hook"     "$(<$d/calls)" $'stale\nhib tick\nfriction tick'
  _t_hib_rc=3 _t_fr_rc=4; rm -f $d/calls
  _z_agent_run
  check "agent hib fail ok"  "$(wc -l <$f | tr -d ' ')" 2
  check "agent hib fail log" "$(grep -c 'ERROR agent .*zse-hib tick failed (exit 3)' $ZSE_LOG)" 1
  check "agent hib output"   "$(grep -c '  | hib says hi' $ZSE_LOG)" 1
  check "agent friction fail" "$(grep -c 'ERROR agent .*zse-friction tick failed (exit 4)' $ZSE_LOG)" 1
  _t_fr_rc=0
  rm -f $d/calls
  ZSE_HIB=_t_no_such_hib ZSE_FRICTION_CMD=_t_no_such_fr _z_agent_run
  check "agent no hib"       "$([[ -e $d/calls ]] && print called || print none)" none

  # On battery below 20 %: nothing; on battery above: a sample.
  _t_batt="Now drawing from 'Battery Power'"$'\n'" -InternalBattery-0 (id=1)	12%; discharging"
  _z_agent_run
  check "agent low battery"  "$(wc -l <$f | tr -d ' ')" 3
  _t_batt="Now drawing from 'Battery Power'"$'\n'" -InternalBattery-0 (id=1)	80%; discharging"
  _z_agent_run
  check "agent battery ok"   "$(wc -l <$f | tr -d ' ')" 4

  # Retention: months older than ZSE_METRICS_MONTHS go.
  : >$ZSE_METRICS_DIR/res-2001-01.jsonl
  _z_agent_prune
  check "agent prune old"    "$([[ -e $ZSE_METRICS_DIR/res-2001-01.jsonl ]] && print kept || print gone)" gone
  check "agent prune keep"   "$([[ -e $f ]] && print kept || print gone)" kept

  # Lock: a second tick while one runs does nothing.
  mkdir -p $ZSE_AGENT_DIR/lock
  _zse_agent tick
  check "agent lock rc"      "$?" 0
  check "agent lock skip"    "$(wc -l <$f | tr -d ' ')" 4
  check "agent lock log"     "$(grep -c 'tick skipped: another tick runs' $ZSE_LOG)" 1
  rmdir $ZSE_AGENT_DIR/lock
  _zse_agent tick
  check "agent tick"         "$(wc -l <$f | tr -d ' ')" 5
  check "agent lock freed"   "$([[ -d $ZSE_AGENT_DIR/lock ]] && print held || print free)" free
  check "agent usage"        "$(_zse_agent nope 2>&1; print $?)" $'usage: zse agent tick\n2'

  # Time limit: a run in a new zsh (ZSE_SOURCE) that takes too long is stopped.
  if whence -p timeout >/dev/null; then
    print -r -- "source ${(q)ZSE_TEST_SRC}; _z_agent_run() { sleep 5; }" >$d/source.zsh
    ZSE_SOURCE=$d/source.zsh ZSE_AGENT_MAX=1 ZSE_TIMEOUT=timeout _zse_agent tick
    check "agent timeout rc"   "$?" 124
    check "agent timeout log"  "$(grep -c 'ERROR agent .*tick stopped after 1s' $ZSE_LOG)" 1
    check "agent timeout lock" "$([[ -d $ZSE_AGENT_DIR/lock ]] && print held || print free)" free
  fi

  # zse stats: by use case, by session, JSON; samples outside the window
  # do not count.
  local -i now=$EPOCHSECONDS
  rm -f $ZSE_METRICS_DIR/*.jsonl
  {
    print -r -- "{\"at\":$((now - 9 * 86400)),\"sys\":{\"pressure\":\"critical\",\"free_pct\":2,\"swap_mb\":20000,\"load1\":30},\"sessions\":[{\"name\":\"rev-a\",\"use_case\":\"review\",\"rss_mb\":9000,\"cpu\":90,\"mcp_n\":9}]}"
    print -r -- "{\"at\":$((now - 600)),\"sys\":{\"pressure\":\"normal\",\"free_pct\":40,\"swap_mb\":1000,\"load1\":2},\"sessions\":[{\"name\":\"rev-a\",\"use_case\":\"review\",\"rss_mb\":1000,\"cpu\":2,\"mcp_n\":2},{\"name\":\"rev-b\",\"use_case\":\"review\",\"rss_mb\":500,\"cpu\":1,\"mcp_n\":1},{\"name\":\"tkt-X-1\",\"use_case\":\"ticket\",\"rss_mb\":300,\"cpu\":4,\"mcp_n\":3}]}"
    print -r -- "{\"at\":$((now - 300)),\"sys\":{\"pressure\":\"warn\",\"free_pct\":20,\"swap_mb\":3000,\"load1\":4},\"sessions\":[{\"name\":\"rev-a\",\"use_case\":\"review\",\"rss_mb\":2000,\"cpu\":4,\"mcp_n\":2}]}"
  } >$ZSE_METRICS_DIR/res-$(TZ=UTC strftime %Y-%m $now).jsonl
  out=$(_zse_stats --json)
  check "stats samples"      "$(print -r -- $out | jq .samples)" 2
  check "stats review"       "$(print -r -- $out | jq -r '.rows[0] | [.key, .sessions, .hours, .rss_avg, .rss_peak, .cpu_avg] | @tsv')" $'review\t2\t0.3\t1750\t2000\t3.5'
  check "stats ticket"       "$(print -r -- $out | jq -r '.rows[1] | [.key, .rss_avg, .mcp_max] | @tsv')" $'ticket\t300\t3'
  check "stats all"          "$(print -r -- $out | jq -r '.all | [.sessions, .rss_avg, .rss_peak] | @tsv')" $'3\t1900\t2000'
  check "stats sys"          "$(print -r -- $out | jq -r '.sys | [.warn_pct, .critical_pct, .free_min, .swap_peak, .load_avg] | @tsv')" $'50\t0\t20\t3000\t3'
  check "stats by session"   "$(_zse_stats --by session --json | jq -r '[.rows[].key] | join(",")')" rev-a,rev-b,tkt-X-1
  check "stats days 10"      "$(_zse_stats --days 10 --json | jq '.samples')" 3
  out=$(_zse_stats)
  check "stats table head"   "${${(f)out}[1]}" "zse stats · last 7 days · 2 samples every 5 min · by use case"
  check "stats table row"    "$(print -r -- ${${(f)out}[3]} | tr -s ' ')" "review 2 0.3h 1.7 GB 2.0 GB 3.5%"
  check "stats table all"    "$(print -r -- ${${(f)out}[5]} | tr -s ' ')" "all 3 0.3h 1.9 GB 2.0 GB 5.5%"
  check "stats table sys"    "${${(f)out}[-1]}" "system: memory pressure warn 50% · critical 0% of samples · free min 20% · swap peak 2.9 GB · load 3"
  check "stats session row"  "$(_zse_stats --by session | sed -n 4p | tr -s ' ')" "rev-b review 0.1h 500 MB 500 MB 1% 1"
  check "stats bad arg"      "$(_zse_stats --by model 2>&1 >/dev/null; print $?)" $'zse: --by takes use-case or session\n2'
  rm -f $ZSE_METRICS_DIR/*.jsonl
  check "stats none"         "$(NO_COLOR=1 _zse_stats)" "zse: no stats yet: the zse agent writes them every 5 min ($ZSE_METRICS_DIR)"
  unfunction _t_ps _t_sysctl _t_mp _t_pmset _t_hib _z_stale_refresh
  source "$ZSE_TEST_SRC"
  rm -rf $d
}

# Automatic hibernation (#79): the facts for zse-hib, the picker's view
# (⏾, ⏾?, news, the close row), a start clears the hibernation keys, the
# agent hook's TTL, the stale refresh's done time, the stats line. Stubbed
# zellij, claude and gh; temp dirs; a fixed clock.
() {
  local d=$(mktemp -d) out plain
  local ZSE_STATE_DIR=$d/sessions ZSE_HIB_DIR=$d/hib ZSE_METRICS_DIR=$d/metrics ZSE_STALE_DIR=$d/stale
  local XDG_CACHE_HOME=$d/cache CLAUDE_CONFIG_DIR=$d/claude ZSE_CACHE_DIR=$d/zcache ZSE_LOG=$d/zse.log
  local ZSE_REQ_DIR=$d/req ZSE_NOW=1765800000 ZSE_HIBERNATE=dry
  local -a ZSE_HIB_KEEP=('keep-*')
  unset ZSE_REG_LOADED
  mkdir -p $ZSE_STATE_DIR $ZSE_HIB_DIR $XDG_CACHE_HOME/zse/activity $ZSE_REQ_DIR
  _z_reg_write rev-h review /tmp "" https://github.com/o/r/pull/3
  _z_reg_set rev-h last_started 2025-12-15T10:00:00Z
  _z_reg_set rev-h title "Fix the cache"
  _z_reg_write code-h code /tmp ""
  _z_reg_write keep-h code /tmp ""
  _z_reg_write shift-2025w51 shift /tmp ""
  _z_reg_write rev-stop review /tmp "" https://github.com/o/r/pull/4
  _z_reg_set rev-stop hib_reason approved
  _z_reg_set rev-stop hib_at "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $((EPOCHSECONDS - 7200)))"
  _z_reg_write tkt-h ticket /nonexistent ""
  print -l state=approved label=approved base_at=2025-12-15T11:00:00Z >$XDG_CACHE_HOME/zse/activity/rev-h.pr
  print -l state=approved label=approved >$XDG_CACHE_HOME/zse/activity/rev-stop.pr
  _z_stale_set tkt-h gh merged gh_at 1 gh_done_at 1765700000
  zellij() {
    case "$*" in
      list-sessions*) print -l rev-h code-h keep-h shift-2025w51 ;;
      "--session rev-h action list-clients") print 'CLIENT_ID ZELLIJ_PANE_ID RUNNING_COMMAND'; print '1         terminal_1     N/A' ;;
      "--session code-h action list-clients" | "--session keep-h action list-clients") print 'CLIENT_ID ZELLIJ_PANE_ID RUNNING_COMMAND' ;;
      *list-clients*) return 1 ;;
    esac
  }
  claude() { print '[{"name":"rev-h","kind":"interactive","status":"idle"},{"name":"code-h","kind":"interactive","status":"busy"}]'; }
  out=$(_z_hib_facts)
  check "hib facts json"     "$(print -r -- $out | jq -r '[.now, .mode, .cfg.idle_min, .cfg.close_min] | @tsv' 2>&1)" $'1765800000\tdry\t480\t120'
  check "hib facts dirs"     "$(print -r -- $out | jq -r '.dirs.hib')" "$ZSE_HIB_DIR"
  check "hib facts rev-h"    "$(print -r -- $out | jq -r '.sessions[] | select(.name == "rev-h") | [.uc, .live, .clients, .act, .started, .rv.state, .rv.base_at, .url, .title] | @tsv')" \
    $'review\ttrue\t1\tidle\t1765792800\tapproved\t1765796400\thttps://github.com/o/r/pull/3\tFix the cache'
  check "hib facts busy"     "$(print -r -- $out | jq -r '.sessions[] | select(.name == "code-h") | [.clients, .act, .rv] | @tsv')" $'0\tbusy\t'
  check "hib facts keep"     "$(print -r -- $out | jq -r '.sessions[] | select(.name == "keep-h") | .keep')" "ZSE_HIB_KEEP (keep-*)"
  check "hib facts shift"    "$(print -r -- $out | jq -r '.sessions[] | select(.name == "shift-2025w51") | [.keep, .clients] | @tsv')" $'shift session of this week\t-1'
  check "hib facts stopped"  "$(print -r -- $out | jq -r '.sessions[] | select(.name == "tkt-h") | [.live, .clients, .gh, .gh_done_at] | @tsv')" $'false\t0\tmerged\t1765700000'
  check "hib facts reason"   "$(print -r -- $out | jq -r '.sessions[] | select(.name == "rev-stop") | .hib_reason')" approved
  # The picker: ⏾ for the stopped session, ⏾? for the dry-run stop, the
  # close row on top, the news count in the header.
  print -l $'would\trev-h\tapproved' $'would\tkeep-h\tidle' $'close\ttkt-h\tmerged' $'close\tgone-h\tclosed' $'news\tcode-h\tx' >$ZSE_HIB_DIR/view.tsv
  zellij() { [[ $1 == list-sessions ]] && print -l rev-h code-h keep-h shift-2025w51; return 0; }
  out=$(FZF_COLUMNS=140 _z_pick_lines --cached)
  local -a ol=("${(@f)out}")
  plain=${ol[2]//$'\e'\[[0-9;]#m/}
  check "hib close row"      "$plain" $'zse:close\t ✗ close: 1 session done (1 merged) · Enter lists what goes'
  plain=${(M)${(@)ol//$'\e'\[[0-9;]#m/}:#rev-h$'\t'*}
  check "hib would badge"    "$([[ $plain == *'⏾? approved'* ]] && print yes)" yes
  # The idle rule in dry mode: no badge, STATUS stays empty (STATE says it).
  plain=${(M)${(@)ol//$'\e'\[[0-9;]#m/}:#keep-h$'\t'*}
  plain=${${plain#*$'\t'}%%keep-h*}
  check "hib would idle"     "$([[ $plain == *(idle|⏾)* ]] && print noise || print quiet)" quiet
  plain=${(M)${(@)ol//$'\e'\[[0-9;]#m/}:#rev-stop$'\t'*}
  check "hib stopped badge"  "$([[ $plain == *'⏾ approved 2h'* ]] && print yes)" yes
  check "hib header count"   "$(_z_pick_header | cut -c1-12)" "⏾1 news · En"
  check "hib preview close"  "$(_z_pick_preview zse:close | tail -n 1)" "  tkt-h (merged)"
  check "hib preview stop"   "$(NO_COLOR=1 _z_pick_preview rev-stop | grep -c '^hibernated:\.*approved, 2h ago')" 1
  check "hib preview would"  "$(NO_COLOR=1 _z_pick_preview rev-h | grep -c '^would stop:\.*approved (hibernation dry run)')" 1
  check "hib preview idle"   "$(NO_COLOR=1 _z_pick_preview keep-h | grep -c '^would stop:\.*idle (hibernation dry run)')" 1
  out=$(ZSE_HIBERNATE=off _z_pick_lines --cached)
  check "hib off: no row"    "$(print -r -- $out | grep -c 'zse:close')" 0
  check "hib off: no count"  "$(ZSE_HIBERNATE=off _z_pick_header | cut -c1-5)" "Enter"
  # The close dialog: what goes, one question for all (answer n here).
  out=$(ZSE_TTY=/dev/null _z_hib_close_open 2>&1)
  check "hib close lists"    "$(print -r -- $out | grep -c '^  tkt-h (merged): session')" 1
  # A start clears the hibernation keys.
  _z_reg_write rev-stop review /tmp ""
  check "hib start clears"   "$(grep -c '^hib_' $ZSE_STATE_DIR/rev-stop)" 0
  # The agent hook: the stale refresh with the short TTL unless off.
  _z_stale_refresh() { print -r -- "ttl $ZSE_STALE_TTL_GH" >>$d/calls; }
  _t_hib() { :; }
  ZSE_HIB=_t_hib _z_agent_hib
  ZSE_HIBERNATE=off ZSE_HIB=_t_hib _z_agent_hib
  check "hib agent ttl"      "$(<$d/calls)" $'ttl 300\nttl 3600'
  unfunction _z_stale_refresh _t_hib
  source "$ZSE_TEST_SRC"
  # The stale refresh keeps when the PR was merged or closed.
  ZSE_REG_LOADED= ZSE_STALE_TTL_GH=0
  gh_done() { print -r -- '{"data":{"p0":{"state":"MERGED","isDraft":false,"closedAt":"2025-12-15T09:00:00Z"}}}'; }
  rm -rf $ZSE_STALE_DIR; ZSE_GH=gh_done _z_stale_refresh
  check "hib gh_done_at"     "$(_z_stale_get rev-h gh) $(_z_stale_get rev-h gh_done_at)" "merged 1765789200"
  # zse stats: the hibernation line.
  mkdir -p $ZSE_METRICS_DIR
  print -r -- "{\"at\":$EPOCHSECONDS,\"sys\":{},\"sessions\":[]}" >$ZSE_METRICS_DIR/res-$(TZ=UTC strftime %Y-%m $EPOCHSECONDS).jsonl
  print -l "{\"at\":$EPOCHSECONDS,\"event\":\"stop\",\"rss_mb\":900}" "{\"at\":$EPOCHSECONDS,\"event\":\"stop\",\"rss_mb\":300}" \
    "{\"at\":$EPOCHSECONDS,\"event\":\"wake\"}" "{\"at\":$EPOCHSECONDS,\"event\":\"would\",\"rss_mb\":5}" \
    >$ZSE_METRICS_DIR/hib-$(TZ=UTC strftime %Y-%m $EPOCHSECONDS).jsonl
  check "hib stats line"     "$(_zse_stats | tail -n 1)" "hibernation: 2 stops (1.2 GB freed) · 1 wake · 1 dry-run stop"
  check "hib stats json"     "$(_zse_stats --json | jq -c .hib)" '{"stops":2,"wakes":1,"would":1,"freed_mb":1200}'
  unfunction zellij claude gh_done
  zellij() { :; }
  rm -rf $d
}

# Picker keys: fzf --track --id-nth=1 blocks all input (Ctrl-R, Ctrl-L,
# Tab, typing) after a reload that starts on a row with an empty key. So
# every row after the header has a key: separators and the status line get
# a zse:sep: key, and a view without rows has no empty line.
() {
  local ZSE_REQ_DIR=$(mktemp -d) d=$(mktemp -d) line
  local -i empty
  _t_nokey() {
    empty=0
    "$@" >$d/out
    { IFS= read -r line; while IFS= read -r line; do [[ -n ${line%%$'\t'*} ]] || ((empty++)); done } <$d/out
    print -r -- $empty
  }
  check "keys req empty"     "$(FZF_COLUMNS=100 _t_nokey _z_req_lines)" 0
  print -r -- '[{"url":"https://github.com/o/k/pull/1","repo":"o/k","number":1,"title":"One","author":"a","at":"2026-11-20T00:00:00Z","source":"github"},
    {"url":"https://github.com/o/k/pull/2","repo":"o/k","number":2,"title":"Two","author":"a","at":"2026-11-21T00:00:00Z","source":"team"}]' >$ZSE_REQ_DIR/github.json
  check "keys req rows"      "$(FZF_COLUMNS=100 _t_nokey _z_req_lines)" 0
  check "keys req seps"      "$(FZF_COLUMNS=100 _z_req_lines | command grep -c "^$ZSE_SEP")" 3
  _z_reg_write tkt-KEY-9-x ticket /tmp ""; _z_reg_write code-key code /tmp ""; unset ZSE_REG_LOADED
  check "keys pick rows"     "$(FZF_COLUMNS=100 _t_nokey _z_pick_lines --cached)" 0
  check "keys pick seps"     "$(FZF_COLUMNS=100 _z_pick_lines --cached | command grep -c "^${ZSE_SEP}ticket")" 1
  check "keys sep preview"   "$(_z_pick_preview ${ZSE_SEP}ticket)" ""
  rm -f "$(_z_reg_file tkt-KEY-9-x)" "$(_z_reg_file code-key)"; unset ZSE_REG_LOADED
  # fzf itself (skipped without fzf, curl or zpty): a reload from the
  # --listen socket, as a request source sends it, leaves the input free.
  rm -f $ZSE_REQ_DIR/github.json
  FZF_COLUMNS=100 _z_req_lines >$d/lines
  if (($+commands[fzf] && $+commands[curl])) && zmodload zsh/zpty 2>/dev/null; then
    local q='' c sock=$d/f.sock
    zpty zse_fzf "stty rows 30 cols 100; FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE= fzf --listen-unsafe=$sock \
      --delimiter='	' --with-nth=2.. --header-lines=1 --track --id-nth=1 <$d/lines"
    # fzf blocks on a full pty: read its output while waiting.
    _t_drain() { repeat ${1:-1}; do while zpty -r -t zse_fzf c; do :; done; sleep 0.05; done; }
    repeat 100; do _t_drain; [[ -S $sock ]] && break; done
    curl -s --max-time 2 --unix-socket $sock -X POST http://localhost -d "reload(cat $d/lines)"
    _t_drain 10
    zpty -w -n zse_fzf x
    repeat 40; do
      _t_drain
      q=$(curl -s --max-time 2 --unix-socket $sock 'http://localhost?limit=0' | ${ZSE_JQ:-jq} -r .query)
      [[ $q == x ]] && break
    done
    check "fzf reload no block" "$q" x
    zpty -d zse_fzf
    unfunction _t_drain
  else
    print -r -- "skip fzf reload no block (no fzf, curl or zpty)"
  fi
  unfunction _t_nokey
  rm -rf $ZSE_REQ_DIR $d
}

# Code sessions in a worktree (#90): a new code session in a main checkout
# starts in `.claude/worktrees/<name>`, detached at the fetched origin
# default branch; the main checkout keeps its branch; a linked worktree or a
# folder outside git starts as-is; a failed fetch stops with no worktree;
# a picker row registers the worktree; kill removes a clean one and keeps one
# with a local commit.
() {
  local t=${$(mktemp -d):A} launched="" ZSE_CODE_WORKTREE=on
  git -c init.defaultBranch=main init -q --bare "$t/remote.git"
  git -c init.defaultBranch=main init -q "$t/repo"
  git -C "$t/repo" config user.email t@t; git -C "$t/repo" config user.name t
  git -C "$t/repo" config commit.gpgsign false
  git -C "$t/repo" commit -q --allow-empty -m base
  git -C "$t/repo" remote add origin "$t/remote.git"
  git -C "$t/repo" push -q origin main 2>/dev/null
  git -C "$t/repo" remote set-head origin main
  git -C "$t/repo" switch -q -c feature
  mkdir -p "$t/plain"
  _z_launch() { launched="$3"; }
  _t_code() { # _t_code DIR NAME — launch dir|wt key|main checkout branch
    (cd -q "$1" && ZSE_AWS_CONFIG=$t/none ZSE_AWS_RULES=$t/none _zse_start -l code "$2" >/dev/null 2>&1 </dev/null
     print -r -- "$launched|$(_z_reg_get "$2" wt 2>/dev/null)|$(git -C "$t/repo" branch --show-current)")
  }
  local w="$t/repo/.claude/worktrees/code-a"
  check "code wt start"      "$(_t_code "$t/repo" code-a)" "$w|code-a|feature"
  check "code wt detached"   "$(git -C "$w" rev-parse --abbrev-ref HEAD)|$(git -C "$w" rev-parse HEAD)" \
    "HEAD|$(git -C "$t/repo" rev-parse origin/main)"
  check "code in worktree"   "$(_t_code "$w" code-b)" "$w||feature"
  check "code outside git"   "$(_t_code "$t/plain" code-c)" "$t/plain||feature"
  git -C "$t/repo" remote set-url origin "$t/missing.git"
  check "code fetch fails"   "$(_t_code "$t/repo" code-d)|$([[ -e $t/repo/.claude/worktrees/code-d ]] && print wt)" "||feature|"
  git -C "$t/repo" remote set-url origin "$t/remote.git"
  _z_code_reg code-e "$t/repo" >/dev/null 2>&1
  check "code picker row"    "$(_z_reg_get code-e dir)|$(_z_reg_get code-e wt)" "$t/repo/.claude/worktrees/code-e|code-e"
  _zse_kill --yes-safe code-e >/dev/null 2>&1
  check "code kill clean"    "$([[ -e $t/repo/.claude/worktrees/code-e ]] && print kept || print removed)" removed
  (cd -q "$w" && git switch -q -c fix/x && git commit -q --allow-empty -m one)
  _zse_kill --yes-safe code-a >/dev/null 2>&1
  check "code kill commit"   "$([[ -e $w ]] && print kept || print removed)" kept
  rm -rf "$ZSE_STATE_DIR"/code-{a,b,c,d,e} "$t"
  unfunction _z_launch _t_code
  source "$ZSE_TEST_SRC"
}

# Done sessions (#93): `zse done` and --undo, the marker as a stale reason,
# its expiry after a later transcript write, the code rule (merged PR, safe
# worktree, quiet transcript), the ticket PR search by ID, the expired
# marker clean-up, `zse kill --auto` and the close row counts.
() {
  local t=${$(mktemp -d):A} ZSE_STATE_DIR=$(mktemp -d) ZSE_STALE_DIR=$(mktemp -d) CLAUDE_CONFIG_DIR=$(mktemp -d)
  local -i ZSE_NOW=$EPOCHSECONDS
  local id tr gql headoid
  _z_reg_write done-a code /tmp/done-a ""
  check "done usage"         "$(ZELLIJ_SESSION_NAME= _zse_done x >/dev/null 2>&1; print $?)" 2
  ZELLIJ_SESSION_NAME=done-a _zse_done "PR #5 merged" >/dev/null
  check "done marker"        "$(_z_reg_get done-a done_reason)|$(_z_reg_get done-a done_at)" "PR #5 merged|$ZSE_NOW"
  _z_stale done-a; check "done stale"  "$? $REPLY" "0 ✓ done: PR #5 merged"
  _zse_done done-a "${(l:80::x:)}" >/dev/null
  check "done reason cut"    "${#$(_z_reg_get done-a done_reason)}" 60
  _zse_done done-a $'two\tparts' >/dev/null
  check "done reason tab"    "$(_z_reg_get done-a done_reason)" "two parts"
  _zse_done done-a >/dev/null
  check "done default"       "$(_z_reg_get done-a done_reason)" finished
  _zse_done --undo done-a >/dev/null
  check "done undo"          "$(_z_reg_get done-a done_at 2>/dev/null)|$(_z_reg_get done-a use_case)" "|code"
  # Expiry: a transcript write within ZSE_DONE_GRACE_MIN keeps the marker.
  id=$(_z_conv_id done-a /tmp/done-a)
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/-tmp-done-a"
  tr="$CLAUDE_CONFIG_DIR/projects/-tmp-done-a/$id.jsonl"
  : >"$tr"
  _z_reg_set done-a done_at $((ZSE_NOW - 3600)); _z_reg_set done-a done_reason x
  touch -t "$(strftime '%Y%m%d%H%M.%S' $((ZSE_NOW - 3600 + 5 * 60)))" "$tr"
  _z_done done-a; check "done in grace"   "$? $REPLY $REPLY_AT" "0 done $((ZSE_NOW - 3600))"
  touch -t "$(strftime '%Y%m%d%H%M.%S' $((ZSE_NOW - 3600 + 20 * 60)))" "$tr"
  _z_done done-a; check "done expired"    "$?" 1

  # A code session in its own worktree, and a ticket session elsewhere.
  git -c init.defaultBranch=main init -q "$t/repo"
  git -C "$t/repo" config user.email t@t; git -C "$t/repo" config user.name t
  git -C "$t/repo" config commit.gpgsign false
  git -C "$t/repo" commit -q --allow-empty -m base
  git -C "$t/repo" remote add origin https://github.com/o/r.git
  local w="$t/repo/.claude/worktrees/code-w"
  git -C "$t/repo" worktree add -q -b feat/w "$w" 2>/dev/null
  git -C "$w" commit -q --allow-empty -m work
  headoid=$(git -C "$w" rev-parse HEAD)
  _z_reg_write code-w code "$w" ""; _z_reg_set code-w wt code-w
  _z_reg_write tkt-w ticket /tmp ""; _z_reg_set tkt-w ticket PCS-1
  gql='{"data":{"p0":{"pullRequests":{"nodes":[{"state":"CLOSED","mergedAt":null,"closedAt":"2025-12-14T09:00:00Z"},{"state":"MERGED","mergedAt":"2025-12-15T09:00:00Z","closedAt":"2025-12-15T09:00:00Z"}]}},
    "p1":{"nodes":[{"state":"MERGED","mergedAt":"2025-12-15T09:00:00Z","closedAt":"2025-12-15T09:00:00Z","headRefName":"me/PCS-1","title":"x","body":""},
                   {"state":"OPEN","mergedAt":null,"closedAt":null,"headRefName":"me/PCS-10","title":"PCS-10 other","body":""},{}]}}}'
  gh_t() {
    if [[ $1 == api ]]; then print -r -- "${@[-1]}" >"$t/query"; print -r -- "$gql"; else print -r -- "$headoid"; fi
  }
  _z_claude_p() {
    print -r -- "$2" >"$t/lin-prompt"
    [[ $2 == *$'\nissue-title PCS-1'* ]] && print -r -- $'issue-title PCS-1\tunknown\tQuota for \tregions'
  }
  ZSE_GH=gh_t _z_stale_refresh
  check "done code pr"       "$(_z_stale_get code-w gh) $(_z_stale_get code-w gh_done_at) $(_z_stale_get code-w wt_safe)" "merged 1765789200 1"
  check "done code query"    "$(grep -c 'headRefName: "feat/w"' "$t/query")" 1
  check "done ticket search" "$(grep -c 'is:pr author:@me PCS-1"' "$t/query")" 1
  check "done ticket merged" "$(_z_stale_get tkt-w gh)" merged
  _z_stale tkt-w; check "done ticket stale" "$? $REPLY" "0 ✓ merged"
  check "ticket title filled" "$(_z_reg_get tkt-w title)" "Quota for  regions"
  check "ticket title asked"  "$(grep -c '^issue-title PCS-1$' "$t/lin-prompt")" 1
  # Linear decides: a merged PR of an open ticket is not done.
  _z_stale_set tkt-w lin started
  _z_stale tkt-w; check "ticket merged, Linear open" "$?" 1
  _z_stale_set tkt-w lin completed
  _z_stale tkt-w; check "ticket Linear done" "$? $REPLY" "0 ✓ done"
  _z_stale_set tkt-w lin unknown
  check "done marker gone"   "$(_z_reg_get done-a done_at 2>/dev/null)|$(_z_reg_get done-a use_case)" "|code"
  _z_done code-w; check "done code rule"  "$? $REPLY $REPLY_AT" "0 merged 1765789200"
  _z_stale code-w; check "done code stale" "$? $REPLY" "0 ✓ merged"
  # A transcript write in the last ZSE_DONE_QUIET_MIN: not done yet.
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/-code-w"
  : >"$CLAUDE_CONFIG_DIR/projects/-code-w/$(_z_conv_id code-w "$w").jsonl"
  _z_done code-w; check "done code quiet" "$?" 1
  # One open PR keeps a ticket open; a dirty worktree is not safe.
  gql='{"data":{"p0":{"pullRequests":{"nodes":[{"state":"MERGED","mergedAt":"2025-12-15T09:00:00Z","closedAt":"2025-12-15T09:00:00Z"}]}},
    "p1":{"nodes":[{"state":"MERGED","mergedAt":"2025-12-15T09:00:00Z","closedAt":"2025-12-15T09:00:00Z","headRefName":"me/PCS-1","title":"x","body":""},
                   {"state":"OPEN","mergedAt":null,"closedAt":null,"headRefName":"other","title":"x","body":"Part of PCS-1."}]}}}'
  print x >"$w/dirty"
  local ZSE_STALE_TTL_GH=0
  ZSE_GH=gh_t _z_stale_refresh
  check "done ticket open"   "$(_z_stale_get tkt-w gh)" open
  check "done code dirty"    "$(_z_stale_get code-w wt_safe)" 0
  _z_done code-w; check "done dirty no"   "$?" 1
  # zse kill --auto keeps a session whose worktree is not safe.
  zellij() { :; }
  claude() { print '[]'; }
  check "done kill auto"     "$(ZSE_GH=gh_t _zse_kill --auto code-w 2>&1 | grep -c 'not safe to remove')|$([[ -r $ZSE_STATE_DIR/code-w ]] && print kept)" "1|kept"
  rm -f "$w/dirty"
  ZSE_GH=gh_t _zse_kill --auto code-w >/dev/null 2>&1
  check "done kill auto ok"  "$([[ -e $w || -r $ZSE_STATE_DIR/code-w ]] && print left || print gone)" gone
  # Close row counts.
  local -A ZSE_HIB_CLOSE=(c-a merged c-b done c-c closed c-d done)
  for id in c-a c-b c-c c-d; do _z_reg_write $id code /tmp ""; done
  check "done close row"     "$(_z_hib_close_row | grep -c '4 sessions done (1 merged, 2 done, 1 closed)')" 1
  unfunction gh_t _z_claude_p zellij claude
  rm -rf "$t" "$ZSE_STATE_DIR" "$ZSE_STALE_DIR" "$CLAUDE_CONFIG_DIR"
  source "$ZSE_TEST_SRC"
}

# claude -p sign-in backoff (friction 12613bde): an auth failure stops
# further calls for ZSE_CLAUDE_AUTH_PAUSE and shows in the picker header.
() {
  local -i calls=0
  local ZSE_CLAUDE_AUTH_FILE=$XDG_STATE_HOME/zse/claude-auth-failed
  rm -f "$ZSE_CLAUDE_AUTH_FILE"
  claude() { print -r -- 'Failed to authenticate: OAuth session expired and could not be refreshed'; return 1; }
  check "auth fail"          "$(_z_claude_p "" hi; print $?)" 1
  check "auth file"          "$([[ -e $ZSE_CLAUDE_AUTH_FILE ]] && print yes)" yes
  check "auth logged"        "$(grep -c 'Claude sign-in failed' "$ZSE_LOG")" 1
  check "auth header"        "$(_z_pick_header | grep -c 'Claude sign-in expired')" 1
  claude() { print -r -- answer; }
  check "auth paused"        "$(_z_claude_p "" hi; print $?)" 1
  ZSE_CLAUDE_AUTH_PAUSE=0
  check "auth retry ok"      "$(_z_claude_p "" hi)" answer
  _z_claude_p "" hi >/dev/null
  check "auth file gone"     "$([[ -e $ZSE_CLAUDE_AUTH_FILE ]] || print gone)" gone
  check "header clean"       "$(_z_pick_header | grep -c 'Claude sign-in expired')" 0
  claude() { print -r -- 'Failed to authenticate: x' >&2; return 1; }
  _z_claude_p "" hi >/dev/null
  check "auth stderr"        "$([[ -e $ZSE_CLAUDE_AUTH_FILE ]] && print yes)" yes
  claude() { print -r -- 'other'; return 2; }
  rm -f "$ZSE_CLAUDE_AUTH_FILE"
  check "other error"        "$(_z_claude_p "" hi; print $?)|$([[ -e $ZSE_CLAUDE_AUTH_FILE ]] || print none)" "2|none"
  unfunction claude
  ZSE_CLAUDE_AUTH_PAUSE=3600
}

rm -rf "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

print
((fails)) && { print -r "$fails check(s) failed"; exit 1; }
print -r "all checks passed"
