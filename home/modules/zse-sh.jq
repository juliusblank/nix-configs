# zse-sh.jq — jq definitions for the `zse-sh` pane (roadmap #55, the
# `support` tab).
#
# Only `def`s: zse-sh.sh puts zse-release.jq (for ts, dur and window) and
# this file before a filter (`jq "$(cat zse-release.jq zse-sh.jq) rows_tsv($now; $d)"`).
# The inputs are the cached answers of the read-only Haiku calls (see the
# prompts in zse-sh.sh); times are epoch seconds.
#
# $d: {cfg, inc, req, pr, triage, covers, seen, err}
#   cfg     {urgent_re, inhours_min, week0, warn, late, done, team, labels}
#   inc     {me, pages[], missed[], incidents[], alerts[]} (incident.io)
#   req     {items[]} (Slack: user-group mentions and the support channel)
#   pr      the picker's SH rows (requests view, slack.json with source sh)
#   triage  {issues[]} (Linear)
#   covers  covers.json of zse-shift-cover
#   seen    IDs of missed pages that you opened
#   err     {source: reason} for a source whose last call failed

def sh_cfg_default: {urgent_re: "urgent", inhours_min: 5, week0: 0, warn: 14400, late: 86400,
  done: ["white_check_mark"], team: [], labels: []};
def sh_cfg($c): sh_cfg_default + ($c // {});

# A row. rank sorts (lower first), style is the colour (see style_sgr in
# zse-sh.sh), notify: a macOS notification once per id during your shift.
def row($rank; $style; $class; $text; $at; $link; $id; $notify):
  {rank: $rank, style: $style, class: $class, text: ($text | gsub("[\t\n]+"; " ")), at: ($at // 0),
   link: ($link // ""), id: ($id // "" | tostring), notify: $notify};

# The severity's number: the first digit of its name (P1, SEV-2), or null.
def sevnum: (. // "") | (capture("(?<n>[0-9])").n | tonumber)? // null;

# A slug of a label: `CI Flake` → `ci-flake`.
def slug: ascii_downcase | gsub("[^a-z0-9]+"; "-") | sub("^-"; "") | sub("-$"; "");

# ----- incident.io -----

# Pages to you that wait for an ack: Urgent bold red blinking, In-hours
# yellow blinking with the time left before they expire.
def page_rows($now; $cfg; $inc):
  ($inc.pages // [])[] | select((.status // "") | IN("triggered", "pending"))
  | (.created_at | ts) as $c
  | if ((.urgency // "") | test($cfg.urgent_re; "i")) then
      row(10; "rb"; "page"; "Page (urgent): \(.title)"; $c; .url; "page:\(.id)"; true)
    else
      ($c + $cfg.inhours_min * 60 - $now) as $left
      | row(11; "yb"; "page";
          "Page (in-hours, \(if $left > 0 then "\($left | dur) left" else "expiring" end)): \(.title)";
          $c; .url; "page:\(.id)"; true)
    end;

# Open incidents (triage, active, paused) by severity; post-incident grey.
def incident_rows($inc):
  ($inc.me // "") as $me
  | ($inc.incidents // [])[]
  | (.severity | sevnum) as $s
  | (.status_category // "") as $cat
  | (.reference // .id) as $ref
  | "\($ref)\(if .severity then " \(.severity)" else "" end) \(.status // $cat): \(.name)" as $text
  | (.created_at | ts) as $c
  | if $cat == "post-incident" then row(60; "g"; "incident"; $text; $c; .url; $ref; false)
    elif ($cat | IN("triage", "active", "paused") | not) then empty
    elif $s == 0 then row(20; "rb"; "incident"; $text; $c; .url; $ref; true)
    elif $s == 1 then row(21; "rk"; "incident"; $text; $c; .url; $ref; true)
    elif $s == 2 then row(22; "r"; "incident"; $text; $c; .url; $ref; false)
    elif $s == null and $cat == "triage" and $me != "" and .lead_id == $me then
      row(23; "r"; "incident"; "\($text) (you lead, no severity)"; $c; .url; $ref; false)
    elif $s == 3 then row(24; "o"; "incident"; $text; $c; .url; $ref; false)
    else row(27; "g"; "incident"; $text; $c; .url; $ref; false) end;

# Firing Urgent alerts without an incident: red, dim.
def alert_rows($inc):
  ($inc.alerts // [])[]
  | row(25; "rd"; "alert"; "Urgent alert without an incident: \(.title)"; (.created_at | ts); .url; "alert:\(.id)"; false);

# Missed (expired) pages since the start of the shift week, until opened.
def missed_rows($cfg; $inc; $seen):
  ($inc.missed // [])[] | select((.status // "expired") == "expired")
  | (.created_at | ts) as $c | select($c >= $cfg.week0)
  | "missed:\(.id)" as $id | select(($seen | index($id)) == null)
  | row(30; "y"; "missed-page"; "Missed page: \(.title)"; $c; .url; $id; false);

# ----- Slack -----

# The type of a request from its text: pr-review, access, aws, ops-alert
# (a bot), question.
def req_type:
  if .bot == true then "ops-alert"
  elif (.text // "") | test("github\\.com/[^/ ]+/[^/ ]+/pull/[0-9]+") then "pr-review"
  elif (.text // "") | test("\\b(access|grant|permission|role for|add me|invite)\\b"; "i") then "access"
  elif (.text // "") | test("\\b(aws|account|quota|limit|lambda|stack|bucket|iam)\\b"; "i") then "aws"
  else "question" end;

# Done: a done reaction, or a thread reply from the team (cfg.team: Slack
# user IDs; empty: anyone but the poster).
def req_done($cfg):
  ([(.reactions // [])[] | ascii_downcase] as $r | $cfg.done | any(. as $d | $r | index($d | ascii_downcase))) as $react
  | (.from_id // "") as $from
  | ((.reply_user_ids // []) | if ($cfg.team | length) > 0 then any(. as $u | $cfg.team | index($u))
                               else any(. != $from) end) as $reply
  | $react or $reply;

# An open request: yellow after cfg.warn, red after cfg.late (the ages of
# the picker's SH rows); notify when younger than 2 hours.
def req_style($now; $cfg; $at):
  ($now - $at) as $age | if $age >= $cfg.late then "r" elif $age >= $cfg.warn then "y" else "w" end;

# SH requests: the Slack search (any type) and the picker's SH rows (PR
# reviews, also kept in the requests view of `zse pick`). A Slack PR-review
# message whose PR is a picker row is left out (the picker row wins).
def request_rows($now; $cfg; $req; $pr):
  ([($pr // [])[] | .url]) as $prurls
  | (($req.items // [])[]
      | ((.ts | tonumber? | floor) // (.at | ts) // 0) as $at
      | . as $m | req_type as $type
      | select($type != "pr-review" or ([$prurls[] | . as $u | $m.text | contains($u)] | any | not))
      | "\($type): \(.from // "?")\(if (.channel // "") != "" then " in \(.channel)" else "" end): \(.text // "" | .[0:100])" as $text
      | if req_done($cfg) then
          (if $now - $at < 86400 then row(80; "g"; "request"; "done · \($text)"; $at; .permalink; "req:\(.permalink // .ts)"; false) else empty end)
        else row(40; req_style($now; $cfg; $at); "request"; $text; $at; .permalink; "req:\(.permalink // .ts)"; ($now - $at < 7200)) end),
    (($pr // [])[] | select(.source == "sh")
      | (.at | ts) as $at
      | if .reviewed then empty else
          row(40; req_style($now; $cfg; $at); "request"; "pr-review: \(.from // .author // "?"): \(.title // .url)"; $at; .url; "req:\(.url)"; ($now - $at < 7200))
        end);

# ----- Linear -----

def open_issue: ((.statusType // "") | IN("completed", "canceled", "cancelled", "duplicate") | not);

# The class of a ticket: the first of the counted labels it has (else any
# label), as `triage-<slug>`.
def issue_class($cfg):
  (.labels // []) as $l
  | ([$cfg.labels[] | select(. as $x | $l | index($x))] + $l | first) as $f
  | if $f then "triage-\($f | slug)" else "triage" end;

# Tickets with a breached SLA (red), then high risk (orange), oldest first;
# tickets in a review state grey.
def triage_rows($now; $cfg; $tri):
  ($tri.issues // [])[] | select(open_issue)
  | (.createdAt | ts) as $c
  | (.slaBreachesAt | ts) as $b | (.slaHighRiskAt | ts) as $h
  | "\(.identifier // .id) \(.title)\(if (.labels // []) | length > 0 then " [\(.labels | join(", "))]" else "" end)" as $text
  | if $b != null and $b <= $now then row(50; "r"; issue_class($cfg); "SLA breached: \($text)"; $c; .url; .identifier; false)
    elif $h != null and $h <= $now then row(51; "o"; issue_class($cfg); "SLA high risk: \($text)"; $c; .url; .identifier; false)
    elif (.status // "") | test("review"; "i") then row(60; "g"; issue_class($cfg); "\(.status): \($text)"; $c; .url; .identifier; false)
    else empty end;

# The triage count line: open tickets per counted label (cfg.labels; empty:
# every label), in that order.
def triage_counts($cfg; $tri):
  [($tri.issues // [])[] | select(open_issue) | (.labels // [])[]] as $all
  | (if ($cfg.labels | length) > 0 then $cfg.labels else ($all | unique) end) as $names
  | [$names[] | . as $n | "\($n) \([$all[] | select(. == $n)] | length)"] | join(" · ");

# ----- Covers -----

# Cover requests that ask you (red, keys y / d) and your own (grey, key x).
def sh_cover_rows($now; $covers):
  ($covers.items // [])[] | select((.end_at | ts) > $now)
  | if .me_as == "candidate" and .state == "created" then
      row(29; "r"; "cover-request"; "Cover request from \(.requester) (\(.role | ascii_upcase) \(window))"; (.start_at | ts); ""; .id; true)
    elif .me_as == "requester" then
      row(90; "g"; "cover-own"; "My cover request (\(.role | ascii_upcase) \(window)): \(.state)"; (.start_at | ts); ""; .id; false)
    else empty end;

# ----- All rows -----

def sh_rows($now; $d):
  sh_cfg($d.cfg) as $cfg
  | [page_rows($now; $cfg; $d.inc // {}),
     incident_rows($d.inc // {}),
     alert_rows($d.inc // {}),
     missed_rows($cfg; $d.inc // {}; $d.seen // []),
     sh_cover_rows($now; $d.covers // {}),
     request_rows($now; $cfg; $d.req // {}; $d.pr // []),
     triage_rows($now; $cfg; $d.triage // {}),
     (($d.err // {}) | to_entries[] | row(95; "g"; "info"; "\(.key): \(.value)"; null; ""; "err:\(.key)"; false))]
  | sort_by(.rank, .at);

# Rows as TSV: rank, at, class, text, link, id, style, notify.
def rows_tsv($now; $d):
  sh_rows($now; $d)[] | [.rank, .at, .class, .text, .link, .id, .style, (if .notify then 1 else 0 end)] | @tsv;
