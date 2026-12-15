# zse-ci — the review status pane of the `review` layout (roadmap #44).
#
# Plain bash, run by the `zse-ci` wrapper in zellij.nix, which sets:
#   ZSE_META   zse-meta (session keys: pr, owner, repo)
#   ZSE_CI_JQ  zse-ci.jq (gh JSON → summary)
#   JQ, TIMEOUT
#
# Every $ZSE_CI_INTERVAL seconds (default 30), from `gh` only (HTTPS, no SSH,
# no Claude): PR state, review decision, mergeable state, CI summary, and
# what is new since my last review or comment (commits, reviews and comments
# by others). A local review by /review-plus:review (a marker in
# ~/.cache/zse/reviews/<owner>/<repo>/<n>.json, see zse-ci.jq) counts as a
# review too. The review state (zse-ci.jq: new, submitted, approved, closed,
# merged) goes to ~/.cache/zse/activity/<session>.pr on every poll, for the
# zse picker and `zse ls`, and as a marker at the end of the tab name:
# ☐ new (you need to act) · ☑ submitted · 󰸞 approved · ✗ closed ·  merged.
#
# Keys: r refresh, t ticket status (Linear, through `claude -p`), q quit.
#
# The work file (ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh; zsh
# syntax) gives zse-ci.jq the name affix, the PR bot and the quiet logins.

set -uo pipefail

work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
if [[ -r $work ]]; then
  # The maps that the work file fills are declared first: an assignment
  # to an undeclared map stops the file, and the values after it are lost.
  # shellcheck disable=SC2016 # expanded by zsh, not here
  eval "$(zsh -c 'typeset -A ZSE_REPO_SHORT ZSE_REPO_COLOR ZSE_REQ_LABEL ZSE_REQ_QUERY ZSE_REQ_WEIGHT
    source "$1" >/dev/null 2>&1
    for v in ZSE_NAME_AFFIX ZSE_BOT_LOGIN_RE ZSE_BOT_NAME ZSE_QUIET_LOGIN_RE; do
      [[ -n ${(P)v:-} ]] && print -r -- "export $v=${(qq)${(P)v}}"
    done' zse "$work" 2>/dev/null)"
fi

session=${ZELLIJ_SESSION_NAME:-}
pr=$("$ZSE_META" pr)
if [[ -z $pr ]]; then
  echo "zse-ci: no PR number for session '$session'"
  exec zsh
fi
owner=$("$ZSE_META" owner)
repo=$("$ZSE_META" repo)
repo_args=()
[[ -n $owner && -n $repo ]] && repo_args=(-R "$owner/$repo")
interval=${ZSE_CI_INTERVAL:-30}
state_file="${XDG_CACHE_HOME:-$HOME/.cache}/zse/activity/$session.pr"
review_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zse/reviews"
mkdir -p "${state_file%/*}"

bold=$'\e[1m' dim=$'\e[2m' red=$'\e[31m' green=$'\e[32m' yellow=$'\e[33m'
hl=$'\e[1;30;43m' reset=$'\e[0m'

me=$(gh api user -q .login 2>/dev/null)
ticket_line=""

# This pane's tab ID (rename-tab-by-id works in background sessions too).
tab_id=$(zellij action list-panes --tab --json 2>/dev/null \
  | "$JQ" -r --arg id "${ZELLIJ_PANE_ID:-}" \
    '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' | head -n 1)

# Tab-name markers per review state (the same in zse.zsh, ZSE_REVIEW_MARK).
# Nerd Font glyphs for the short summary: oct-git_commit, oct-comment,
# oct-code_review.
glyph_commit=$'\uf417' glyph_comment=$'\uf41f' glyph_review=$'\uf4af'
declare -A mark=([new]='☐' [submitted]='☑' [approved]=$'\U000f0e1e' [closed]='✗' [merged]=$'\uf419')
# The marks of older versions, removed from tab names too.
old_marks=('✱' '↩' '✔' '⇥')

# set_badge STATE|off — put the state's marker at the end of the tab name
# (" ✱"), replacing any marker from before.
set_badge() {
  [[ -n $tab_id ]] || return 0
  local name want m
  name=$(zellij action list-tabs --json 2>/dev/null \
    | "$JQ" -r --argjson id "$tab_id" '.[] | select(.tab_id == $id) | .name')
  [[ -n $name ]] || return 0
  want=$name
  for m in "${mark[@]}" "${old_marks[@]}"; do want=${want% "$m"}; done
  [[ -n ${mark[$1]:-} ]] && want="$want ${mark[$1]}"
  [[ $want == "$name" ]] || zellij action rename-tab-by-id "$tab_id" "$want" >/dev/null 2>&1
}

# write_state STATE LABEL [SUMMARY] — the state file for the picker.
write_state() {
  {
    printf 'state=%s\n' "$1"
    printf 'label=%s\n' "$2"
    [[ -n $author ]] && printf 'author=%s\n' "$author"
    [[ $bot == true ]] && printf 'bot=1\n'
    # For the stacks and ticket groups of the picker (SPEC #47)
    [[ -n $branch ]] && printf 'head=%s\n' "$branch"
    [[ -n $base ]] && printf 'base=%s\n' "$base"
    [[ -n $ticket ]] && printf 'ticket=%s\n' "$ticket"
    [[ -n ${3:-} ]] && printf 'summary=%s\n' "$3"
    # The picker's NEW and AGE columns (zse.zsh): counts since my last
    # review, and since when the author waits for me.
    printf 'commits=%s\ncomments=%s\nreviews=%s\n' "${n_commits:-0}" "${n_comments:-0}" "${n_reviews:-0}"
    [[ -n ${wait_since:-} ]] && printf 'wait_since=%s\n' "$wait_since"
    # When I last reviewed or commented (the hibernation rules, #79).
    [[ -n ${base_at:-} ]] && printf 'base_at=%s\n' "$base_at"
    printf 'at=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  } >"$state_file.tmp" && mv "$state_file.tmp" "$state_file"
  set_badge "$1"
}

# ticket_status ID — one line from Linear, through `claude -p` (Haiku) with
# only the Linear connector's get_issue; run in $HOME without the pane's
# session markers.
ticket_status() {
  (
    cd "$HOME" || exit 1
    unset DELIVERY_SESSION ZSE_USE_CASE CLAUDECODE CLAUDE_CODE_ENTRYPOINT \
      CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
    "$TIMEOUT" 45 claude -p --model haiku --allowedTools mcp__claude_ai_Linear__get_issue \
      --output-format text \
      "Read Linear issue $1 with the get_issue tool. Reply with exactly one line and nothing else: <status> · <assignee or unassigned> · <title>. If you cannot read the issue, reply ERROR." \
      </dev/null 2>/dev/null | head -n 1
  )
}

render() {
  local json s
  if ! json=$(gh pr view "$pr" "${repo_args[@]}" --json \
    url,createdAt,title,body,author,assignees,state,isDraft,reviewDecision,mergeable,headRefName,baseRefName,headRefOid,commits,reviews,comments,statusCheckRollup 2>&1); then
    clear
    printf 'PR #%s\n%s\n\n%s · every %ss · r refresh · q quit\n' "$pr" "$json" "$(date '+%H:%M:%S')" "$interval"
    return
  fi
  # The local review marker of /review-plus:review (owner and repo from the
  # PR URL when the registry has none); null when missing or not JSON.
  local slug marker
  slug=$(printf '%s' "$json" | "$JQ" -r '.url // "" | capture("github.com/(?<s>[^/]+/[^/]+)/pull/").s // ""')
  marker=null
  [[ -n $slug && -r $review_dir/$slug/$pr.json ]] \
    && marker=$("$JQ" -c 'if type == "object" then . else null end' "$review_dir/$slug/$pr.json" 2>/dev/null)
  [[ -n $marker ]] || marker=null
  if ! s=$(printf '%s' "$json" | "$JQ" --arg me "$me" --argjson local "$marker" -f "$ZSE_CI_JQ" 2>&1); then
    clear
    printf 'zse-ci: cannot read the PR data: %s\n' "$s"
    return
  fi
  q() { printf '%s' "$s" | "$JQ" -r "$1"; }

  local title state draft decision mergeable
  title=$(q .title)
  state=$(q .state)
  draft=$(q .draft)
  decision=$(q '.decision | ascii_downcase | gsub("_"; " ")')
  mergeable=$(q '.mergeable | ascii_downcase')
  branch=$(q .branch) base=$(q '.base_branch // ""') ticket=$(q '.ticket // ""')
  author=$(q .author)
  bot=$(q '.bot // false')

  clear
  printf '%sPR #%s%s  %s\n' "$bold" "$pr" "$reset" "$title"
  local status_line="$state"
  [[ $draft == true ]] && status_line+=" · draft"
  [[ -n $decision ]] && status_line+=" · $decision"
  [[ -n $mergeable && $mergeable != unknown ]] && status_line+=" · $mergeable"
  printf '%s%s%s\n' "$dim" "$status_line" "$reset"

  # CI
  local pass fail pending skip cancel
  pass=$(q .ci.pass) fail=$(q .ci.fail) pending=$(q .ci.pending) skip=$(q .ci.skip) cancel=$(q '.ci.cancel // 0')
  printf 'CI  %s✓ %s%s' "$green" "$pass" "$reset"
  ((fail)) && printf '  %s✗ %s%s' "$red" "$fail" "$reset"
  ((pending)) && printf '  %s… %s%s' "$yellow" "$pending" "$reset"
  ((skip)) && printf '  %sskipped %s%s' "$dim" "$skip" "$reset"
  ((cancel)) && printf '  %s⊘ %s cancelled%s' "$dim" "$cancel" "$reset"
  printf '\n'
  ((fail)) && q '.ci.failing[] | "    ✗ " + .' | sed "s/^/$red/;s/\$/$reset/"
  ((cancel)) && q '.ci.cancelled[] | "    ⊘ " + .' | sed "s/^/$dim/;s/\$/$reset/"
  ((pending)) && q '.ci.running[0:3][] | "    … " + .'
  printf '\n'

  # Review state, and what is new since my last review / comment
  local rstate my_review
  rstate=$(q .review_state)
  n_commits=$(q .counts.commits) n_comments=$(q .counts.comments) n_reviews=$(q .counts.reviews)
  wait_since=$(q '.wait_since // ""')
  base_at=$(q '.base_at // ""')
  my_review=$(q .my_review)
  case $rstate in
    merged | closed)
      printf '%s%s the PR is %s%s\n' "$dim" "${mark[$rstate]}" "$rstate" "$reset"
      write_state "$rstate" "$rstate"
      ;;
    new)
      if [[ $(q '.base == null') == true ]]; then
        printf '%s ☐ not reviewed yet %s\n' "$hl" "$reset"
        write_state new pending pending
      else
        local nc ncm nrv summary
        nc=$(q '.new_commits | length')
        ncm=$(q '[.new_others[] | select(.kind == "comment")] | length')
        nrv=$(q '[.new_others[] | select(.kind != "comment")] | length')
        # Short, for the fixed-width STATUS column of the picker: +N commits,
        # comments, reviews (comments and reviews only when someone else
        # wrote them). New commits after my approval or change request:
        # `re-review` (my review is superseded).
        local parts=()
        if ((nc)) && [[ $my_review == approved || $my_review == "changes requested" ]]; then
          parts+=(re-review)
        elif ((nc)); then
          parts+=("+$nc $glyph_commit")
        fi
        ((ncm)) && parts+=("+$ncm $glyph_comment")
        ((nrv)) && parts+=("+$nrv $glyph_review")
        summary=${parts[0]}
        local pt
        for pt in "${parts[@]:1}"; do summary+=" | $pt"; done
        printf '%s ☐ new since your %s (%s UTC): %s %s\n' "$hl" "$(q .base.kind)" "$(q .base.at)" "$summary" "$reset"
        q '.new_commits[-5:][] | "  + " + .oid + " " + .line'
        ((nc > 5)) && printf '  … %s more\n' "$((nc - 5))"
        q '.new_others[-3:][] | "  @" + .author + " (" + .kind + ", " + .at + "): " + .line'
        write_state new "new" "$summary"
      fi
      ;;
    approved)
      if ((n_comments > 0)); then
        # Approved; since then only comments (no need to act).
        printf '%s✓ approved by you · +%s %s since your %s (%s UTC)%s\n' "$green" "$n_comments" "$glyph_comment" "$(q .base.kind)" "$(q .base.at)" "$reset"
        q '.new_others[-3:][] | "  @" + .author + " (" + .kind + ", " + .at + "): " + .line'
        write_state approved "new comments"
      else
        printf '%s✓ approved by you · nothing new since your %s (%s UTC)%s\n' "$green" "$(q .base.kind)" "$(q .base.at)" "$reset"
        write_state approved approved
      fi
      ;;
    *)
      printf '%s☑ submitted (%s) · nothing new since your %s (%s UTC)%s\n' "$dim" "${my_review:-comment}" "$(q .base.kind)" "$(q .base.at)" "$reset"
      local label=commented
      [[ $my_review == "changes requested" ]] && label="chg requested"
      # Reviewed with /review-plus:review, but nothing posted: the author
      # still waits for me.
      if [[ $(q .local) == true ]]; then
        label="not posted"
        printf '%s  not posted on GitHub: the author does not see this review%s\n' "$dim" "$reset"
      fi
      write_state submitted "$label"
      ;;
  esac

  [[ -n $ticket_line ]] && printf '\n%s\n' "$ticket_line"
  printf '\n%s%s · every %ss · r refresh · t ticket · q quit%s\n' \
    "$dim" "$(date '+%H:%M:%S')" "$interval" "$reset"
}

branch="" base="" ticket="" author=""
while :; do
  render
  key=""
  # Status > 128: the timeout. Any other failure (no terminal, EOF) would
  # return at once and spin the loop: wait instead.
  read -rsn1 -t "$interval" key
  rc=$?
  ((rc != 0 && rc <= 128)) && sleep "$interval"
  case $key in
    q) set_badge off; exit 0 ;;  # the state file stays for the picker
    t)
      id=$ticket
      if [[ -z $id ]]; then
        ticket_line="Ticket: no ticket ID in the PR branch, title or body."
      else
        printf '\n%sReading %s from Linear (about 10 s) …%s\n' "$dim" "$id" "$reset"
        line=$(ticket_status "$id")
        if [[ -z $line || $line == ERROR ]]; then
          ticket_line="Ticket $id: Claude could not read it ($(date '+%H:%M'))."
        else
          ticket_line="Ticket $id: $line ($(date '+%H:%M'))"
        fi
      fi
      ;;
  esac
done
