# zse-ci: a GitHub PR (gh pr view --json …) → the review status summary.
# --arg me <login>, --argjson local <marker or null>. "Since my last
# review": after my latest review (its commit), my latest comment, or my
# latest local review, whichever is newer.
#
# The local review marker (~/.cache/zse/reviews/<owner>/<repo>/<n>.json) is
# written by /review-plus:review when I answer "Post the comments?":
#   {head: <full sha>, at: <ISO UTC>, outcome: "posted" | "local",
#    event: "APPROVE" | "COMMENT" | "REQUEST_CHANGES" | ""}
# It counts like a review of `head` at `at`. A local review (nothing posted)
# that is the newest base sets `local: true` in the output.
#
# review_state (the picker, `zse ls` and the tab name show it):
#   merged / closed  the PR is merged or closed
#   new              I have not reviewed or commented yet, or there are new
#                    commits or comments / reviews by others since then
#   approved         my latest review approves, nothing new since
#   submitted        my latest review comments or requests changes (or I
#                    only commented), nothing new since

# Ticket IDs as in zse.zsh (ZSE_TICKET_RE / ZSE_TICKET_NOT; keep in sync).
def tickets: [match("(?:^|[^A-Za-z0-9])([A-Za-z]{2,6}-[0-9]{3,})(?![0-9])"; "g").captures[0].string | ascii_upcase
              | select(split("-")[0] | test("^(SHA|ISO|RFC|CVE|UTC)$") | not)];
def first_line: (. // "" | gsub("<!--[\\s\\S]*?-->"; "") | split("\n") | map(select(test("\\S"))) | .[0] // "" | .[0:90]);
def outcome:
  ((if (.conclusion // "") != "" then .conclusion else (.state // .status // "") end) | ascii_upcase)
  | if . == "SUCCESS" or . == "NEUTRAL" then "pass"
    elif . == "SKIPPED" then "skip"
    elif . == "CANCELLED" then "cancel"
    elif . == "FAILURE" or . == "ERROR" or . == "TIMED_OUT"
      or . == "ACTION_REQUIRED" or . == "STARTUP_FAILURE" then "fail"
    else "pending" end;

(.reviews // []) as $rv
| (.comments // []) as $cm
| (.commits // []) as $commits
| (
    [$rv[] | select(.author.login == $me)
      | {kind: "review", at: .submittedAt, oid: (.commit.oid // null), state: (.state | ascii_downcase)}]
    + [$cm[] | select(.author.login == $me)
      | {kind: "comment", at: .createdAt, oid: null, state: null}]
    + (if ($local | type) == "object" and ($local.at // "") != "" then
         [{kind: "local review", at: $local.at, oid: ($local.head // null),
           state: ({APPROVE: "approved", COMMENT: "commented", REQUEST_CHANGES: "changes_requested"}[$local.event // ""] // null),
           outcome: ($local.outcome // "local")}]
       else [] end)
    | sort_by(.at) | last
  ) as $base
| (
    if $base == null then []
    elif $base.oid != null then
      ([$commits[].oid] | index($base.oid)) as $i
      | if $i == null then [$commits[] | select(.committedDate > $base.at)] else $commits[$i + 1:] end
    else [$commits[] | select(.committedDate > $base.at)]
    end
  ) as $new_commits
| (
    if $base == null then []
    else
      [$rv[] | select(.author.login != $me and .submittedAt > $base.at)
        | {author: .author.login, kind: ("review " + (.state | ascii_downcase)), at: .submittedAt, line: (.body | first_line)}]
      # PR comments from bots (the factory's status notes, CI, Linear) are
      # not news; bot reviews are (a PR bot answers in review threads).
      # ZSE_QUIET_LOGIN_RE (work file): more automation logins.
      + [$cm[] | select(.author.login != $me and .createdAt > $base.at)
        | select(.author.login // "" | test("\\[bot\\]$|^app/|^github-actions$|^linear-|^cursor"
            + (if ($ENV.ZSE_QUIET_LOGIN_RE // "") != "" then "|" + $ENV.ZSE_QUIET_LOGIN_RE else "" end); "i") | not)
        | {author: .author.login, kind: "comment", at: .createdAt, line: (.body | first_line)}]
      | sort_by(.at)
    end
  ) as $new_others
# My review state: a newer local review with an event wins over GitHub.
| ([$rv[] | select(.author.login == $me)] | sort_by(.submittedAt) | last | .state // "") as $gh_review
| (if $base.kind == "local review" and $base.state != null then ($base.state | ascii_upcase) else $gh_review end) as $my_review
| (($new_commits | length) + ($new_others | length)) as $new
| (
    if .state == "MERGED" then "merged"
    elif .state == "CLOSED" then "closed"
    # Approved, and since then only comments: no need to act (the picker
    # shows it without the attention bar; label `new comments`).
    elif $base != null and $my_review == "APPROVED" and ($new_commits | length) == 0
         and ([$new_others[] | select(.kind != "comment")] | length) == 0 then "approved"
    elif $base == null or $new > 0 then "new"
    elif $my_review == "APPROVED" then "approved"
    else "submitted"
    end
  ) as $review_state
# The newest run of each check only (as GitHub shows it): a re-run or a
# run that a newer push or a concurrency group cancelled stays in the rollup.
| ([(.statusCheckRollup // [])[] | {wf: (.workflowName // ""), name: (.name // .context // "?"),
     at: (.startedAt // .createdAt // ""), o: outcome}]
   | group_by([.wf, .name]) | map(max_by(.at))) as $ci
| {
    title,
    # The author's first name, capitalised (the login without a name). A
    # PR of the PR bot (ZSE_BOT_LOGIN_RE): the person who asked for it, from
    # the footer's `requested by @login` (their name when they are an
    # assignee), with a robot after it: "Alex 🤖". No footer: "<ZSE_BOT_NAME> 🤖".
    # Assignees are not used: GitHub returns them in no fixed order, and
    # anyone can assign themselves.
    author: (def first_name: ((.name // "" | split(" ") | .[0] // "") as $f
               | if $f != "" then $f else (.login // "" | sub("^app/"; "") | sub("\\[bot\\]$"; "") | ($ENV.ZSE_NAME_AFFIX // "") as $a | (if $a != "" then ltrimstr($a + "-") | rtrimstr("-" + $a) else . end) | split("-")[0] | split(".")[0] | split("_")[0]) end
               | ascii_downcase | (.[0:1] | ascii_upcase) + .[1:]);
      ($ENV.ZSE_BOT_LOGIN_RE // "") as $botre
      | if $botre != "" and ((.author.login // "") | test($botre))
      then (([.body // "" | capture("requested by @(?<l>[A-Za-z0-9-]+)"; "i").l] | first) as $r
            | if $r == null then {login: ($ENV.ZSE_BOT_NAME // "bot")}
              else ([(.assignees // [])[] | select(.login == $r)] | first // {login: $r}) end
            | first_name) + " 🤖"
      else (.author | first_name) end),
    bot: (($ENV.ZSE_BOT_LOGIN_RE // "") as $botre | $botre != "" and ((.author.login // "") | test($botre))),
    state, draft: .isDraft, decision: (.reviewDecision // ""), mergeable: (.mergeable // ""),
    branch: .headRefName, base_branch: (.baseRefName // ""), head: (.headRefOid[0:7]),
    ticket: ([(.headRefName // "" | tickets), (.title // "" | tickets), (.body // "" | tickets)] | map(first // empty) | first),
    ci: {
      pass: ([$ci[] | select(.o == "pass")] | length),
      fail: ([$ci[] | select(.o == "fail")] | length),
      pending: ([$ci[] | select(.o == "pending")] | length),
      skip: ([$ci[] | select(.o == "skip")] | length),
      cancel: ([$ci[] | select(.o == "cancel")] | length),
      failing: [$ci[] | select(.o == "fail") | .name],
      cancelled: [$ci[] | select(.o == "cancel") | .name],
      running: [$ci[] | select(.o == "pending") | .name]
    },
    base: (if $base == null then null else ($base + {at: ($base.at[0:16] | sub("T"; " "))}) end),
    # The time of my last review or comment as GitHub gives it (ISO UTC), for
    # the hibernation rules of #79 (approved / changes requested since).
    base_at: (if $base == null then null else $base.at end),
    new_commits: [$new_commits[] | {oid: .oid[0:7], line: .messageHeadline[0:80]}],
    new_others: [$new_others[] | . + {at: (.at[0:16] | sub("T"; " "))}],
    # Counts for the picker's NEW column.
    counts: {commits: ($new_commits | length),
             comments: ([$new_others[] | select(.kind == "comment")] | length),
             reviews: ([$new_others[] | select(.kind != "comment")] | length)},
    # Since when the author waits for me (ISO UTC; null: not waiting): the
    # PR's creation when I never reviewed or commented, else the first new
    # commit after my last review (or the first new comment / review by
    # others). Reset by my next review or comment.
    wait_since: (if $review_state != "new" then null
                 elif $base == null then (.createdAt // null)
                 elif ($new_commits | length) > 0 then ($new_commits[0].committedDate // null)
                 else ($new_others[0].at // null) end),
    new: $new,
    review_state: $review_state,
    local: ($base.kind == "local review" and $base.outcome != "posted"),
    my_review: ($my_review | ascii_downcase | gsub("_"; " "))
  }
