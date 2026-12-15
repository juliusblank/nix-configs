# zse-release.jq — jq definitions for the `zse-release` pane (roadmap #55).
#
# Only `def`s: zse-release.sh puts a filter after them
# (`jq "$(cat zse-release.jq) board($now)"`). Inputs are the raw `gh` JSON
# and the pipeline's pages data; times are epoch seconds. The work values
# (repos, release days and times, the QA check) come in as `cfg` (see
# cfg_json in zse-release.sh; cfg_default below without them).

# The release settings without a work file: release days (ISO weekday
# digits), times in minutes since midnight UTC, the soak in seconds.
def cfg_default: {ws: "", cp: "", infra: "", qa_check: "", days: "12345",
  tag: 300, canary: 360, full: 540, cutoff: 1020, soak: 3600};
def cfg($c): cfg_default + ($c // {});

# ISO time (with or without fractional seconds) → epoch seconds; null stays null.
def ts: if . == null or . == "" then null
  else sub("\\.[0-9]+"; "") | sub("(?<z>[+-]00:00)$"; "Z") | fromdateiso8601 end;

# Seconds → "5m", "3h", "2d".
def dur: if . == null then "-"
  elif . < 3600 then "\((. / 60) | floor)m"
  elif . < 86400 then "\((. / 3600) | floor)h"
  else "\((. / 86400) | floor)d" end;

# Epoch → "HH:MM" UTC.
def hhmm: if . == null then "--:--" else todate[11:16] end;

# Minutes since midnight → "HH:MM".
def mhm: def p2: tostring | if length < 2 then "0" + . else . end;
  "\((. / 60 | floor) | p2):\(. % 60 | p2)";

# Day of week of an epoch (UTC): 1 = Monday … 7 = Sunday.
def dow: (((. / 86400) | floor) + 3) % 7 + 1;

# The start of the UTC day of an epoch.
def day0: . - (. % 86400);

# A run's state in one word: success, failure, cancelled, running.
def runstate: if .status != "completed" then "running" else (.conclusion // "unknown") end;

def pad($n): tostring | if length >= $n then .[0:$n] else . + (" " * ($n - length)) end;

# ----- Pipeline board (pages data) -----

# One line per stage: key, ref (else short sha), age, waiting PRs, a deploy
# in progress; for the released repo also the prod workspace counts and the
# names of failed / stopped workspaces (at most 3). Input: one pages file.
def board($now):
  (.repo // "?" | sub("^[^/]*/"; "")) as $repo
  | (.generatedAt | ts) as $gen
  | "\($repo)  \u001b[2mdata \(if $gen then ($now - $gen | dur) else "?" end) old\(if .refreshFailed then " · refresh failed" else "" end)\u001b[22m",
    (.stages[]?
     | "  \(.key | pad(7)) \((.ref // (.sha // "-")[0:7]) | pad(28)) \((if (.at | ts) then ($now - (.at | ts)) else null end) | dur | pad(4))"
       + (if (.items | length) > 0 and (.key | IN("main", "dev", "stg")) then "  \(.items | length) PRs" else "" end)
       + (if .deploying then "  \u001b[33m→ deploying \(.deploying.ref // (.deploying.sha // "")[0:7])\u001b[39m" else "" end)),
    (.workspaces.prod.rows? // empty | select(length > 0)
     | (group_by(.status) | map({key: .[0].status, value: length}) | from_entries) as $c
     | "  prod ws: updated \($c.updated // 0) · deploying \($c.deploying // 0) · "
       + (if ($c.failed // 0) > 0 then "\u001b[31mfailed \($c.failed)\u001b[39m" else "failed 0" end)
       + " · excluded \($c.excluded // 0)"
       + (if ($c.stopped // 0) > 0 then " · stopped \($c.stopped)" else "" end)
       + ([.[] | select(.status | IN("failed", "stopped")) | .name][0:3]
          | if length > 0 then "  \u001b[2m(\(join(", ")))\u001b[22m" else "" end));

# The prod rollout of the pages data: {failed, stopped, names, live}.
def stragglers:
  (.workspaces.prod.rows // []) as $r
  | {failed: ([$r[] | select(.status == "failed")] | length),
     stopped: ([$r[] | select(.status == "stopped")] | length),
     names: [$r[] | select(.status | IN("failed", "stopped")) | .name][0:3],
     live: (.workspaces.prod.rollout.live // false),
     url: (.workspaces.prod.rollout.url // "")};

# ----- Release state (gh) -----

# Release scheduler runs (gh run list JSON) → today's runs with a stage.
# A scheduled run before the full cron ($cfg.full) is the canary, later the
# full one. A dispatched run has no stage in its title: it counts as the
# canary until a canary succeeded today, then as the full run.
def sched_today($now; $cfg):
  ($now | day0) as $d0
  | (cfg($cfg).full * 60) as $full
  | [.[] | select((.createdAt | ts) >= $d0)] | sort_by(.createdAt)
  | reduce .[] as $r ({canary_done: false, runs: []};
      ($r.createdAt | ts) as $c
      | (if $r.event == "schedule" then (if $c - $d0 < $full then "canary" else "full" end)
         elif .canary_done then "full" else "canary" end) as $stage
      | .runs += [{id: $r.databaseId, stage: $stage, state: ($r | runstate), event: $r.event,
                   start: $c, end: ($r.updatedAt | ts), url: ($r.url // ""), attempt: ($r.attempt // 1)}]
      | if $stage == "canary" and ($r | runstate) == "success" then .canary_done = true else . end)
  | .runs;

# The last run of a stage today, or null.
def stage_run($runs; $stage): [$runs[] | select(.stage == $stage)] | last;

# Today's tag (`vYYYY-MM-DD`, `vYYYY-MM-DD.N`) from the tags list: the
# highest one, or null.
def today_tag($now):
  ($now | todate[0:10]) as $day
  | [.[]? | .name | select(test("^v" + $day + "(\\.[0-9]+)?$"))]
  | sort_by(if test("\\.") then (split(".")[-1] | tonumber) else 0 end) | last;

# Infra deploy runs → {latest, green, failing}: the newest
# completed run, the newest green one, and whether the newest completed run
# failed (a newer green run means main is applied).
def infra_state:
  ([.[] | select(.status == "completed")] | sort_by(.createdAt) | reverse) as $done
  | ([$done[] | select(.conclusion == "success")] | first) as $green
  | {latest: ($done | first), green: $green,
     running: ([.[] | select(.status != "completed")] | length),
     failing: (($done | first | .conclusion) == "failure")};

# The open E2E PR (the E2E label) of the last 36 hours → {number, title,
# url, created, qa, qa_url, failing, pending, passing} or null; qa is the
# state of the QA check ($cfg.qa_check). Older open PRs are left-overs of
# past releases.
def e2e_pr($now; $cfg):
  cfg($cfg).qa_check as $qname
  | [.[]? | select(.state == "OPEN" and (.createdAt | ts) >= $now - 36 * 3600)] | sort_by(.createdAt) | last
  | if . == null then null else
      (.statusCheckRollup // []) as $c
      | def st: (.conclusion // .state // .status // "" | ascii_downcase);
      ([$c[] | select($qname != "" and (.name // .context) == $qname)] | last) as $qa
      | {number, title, url, created: (.createdAt | ts),
         qa: (if $qa then ($qa | st) else "none" end),
         qa_url: ($qa.detailsUrl // ""),
         failing: [$c[] | select((.name // .context) != $qname)
                   | select(st | IN("failure", "error", "timed_out", "cancelled", "action_required")) | (.name // .context)],
         pending: [$c[] | select(st | IN("", "pending", "queued", "in_progress", "expected"))] | length,
         passing: [$c[] | select(st | IN("success", "skipped", "neutral"))] | length}
    end;

# ----- Problems -----

# Default priority per problem class (1 = most urgent). Priority 2 means
# "today's release is blocked": after the cut-off, or on a day without a
# release, it drops to 3.
def class_prio: {"customer-impact": 1, "tag-ci-failure": 2, "layer-upload-failure": 2,
  "lambda-storage-full": 2, "qa-ticks-missing": 2, "e2e-pr-not-merged": 2,
  "scheduler-stopped": 2, "fleet-rollout-halted": 2, "release-window": 2,
  "infra-deploy-failed": 3, "cp-deploy-failure": 3, "stuck-stg-module-op": 4,
  "iam-role-limit": 5, "info": 5, "cover-request": 2, "cover-own": 5}[.] // 5;

# A problem row.
def problem($class; $text; $at; $link; $repo; $run):
  {prio: ($class | class_prio), class: $class, text: $text, at: ($at // 0),
   link: ($link // ""), repo: ($repo // ""), run: ($run // "" | tostring)};

# The class of a failed run from the cached job details ($jobs: run id →
# {job, step, class}), else the default.
def run_class($jobs; $id; $default): ($jobs[$id | tostring].class // $default);
def run_where($jobs; $id):
  ($jobs[$id | tostring]) as $j
  | if $j and ($j.job // "") != "" then " (\($j.job)\(if ($j.step // "") != "" then " · \($j.step)" else "" end))" else "" end;

# A cover window in local time ($TZ): "Tue 14:00–18:00", or with the end
# day when it differs.
def window:
  (.start_at | ts) as $s | (.end_at | ts) as $e
  | ($s | strflocaltime("%a %H:%M")) + "–"
    + ($e | if strflocaltime("%F") == ($s | strflocaltime("%F")) then strflocaltime("%H:%M") else strflocaltime("%a %H:%M") end);

# Rows from covers.json (zse-shift-cover list) whose window has not ended: a
# pending request that asks you (cover-request, priority 2; keys y / d),
# and your own requests with their state (cover-own, grey; key x cancels a
# pending one). The run field holds the cover request ID.
def cover_rows($now; $covers):
  ($covers.items // [])[] | select((.end_at | ts) > $now)
  | if .me_as == "candidate" and .state == "created" then
      problem("cover-request"; "Cover request from \(.requester) (\(.role | ascii_upcase) \(window))"; (.start_at | ts); ""; ""; .id)
    elif .me_as == "requester" then
      problem("cover-own"; "My cover request (\(.role | ascii_upcase) \(window)): \(.state)"; (.start_at | ts); ""; ""; .id)
    else empty end;

# All problems, sorted by priority, then age (oldest first). $d: an object
# with the inputs (each may be null): cfg, ws, ts (pages data), sched, tags,
# tagci, e2e, dws, cp, infra, infra_ahead, jobs, qa.
def problems($now; $d):
  cfg($d.cfg) as $cfg
  | ($now | day0) as $d0
  | ($cfg.days | contains($now | dow | tostring)) as $rday
  | ($d0 + $cfg.cutoff * 60) as $cutoff
  | ($d0 + ($cfg.canary / 60 | floor) * 3600) as $morning
  | ($d.jobs // {}) as $jobs
  | (($d.sched // []) | sched_today($now; $cfg)) as $runs
  | stage_run($runs; "canary") as $can
  | stage_run($runs; "full") as $full
  | [
    # Tag CI of today's tag.
    ((($d.tags // []) | today_tag($now)) as $tag
    | if $tag then
        (($d.tagci // []) | sort_by(.createdAt) | last) as $r
        | if $r and ($r | runstate) == "failure" then
            problem(run_class($jobs; $r.databaseId; "tag-ci-failure");
              "tag CI failed: \($tag)\(run_where($jobs; $r.databaseId))";
              ($r.createdAt | ts); $r.url; $cfg.ws; $r.databaseId)
          else empty end
      elif $rday and $now >= $morning and $now < $cutoff then
        problem("tag-ci-failure"; "no release tag for today yet (expected about \($cfg.tag | mhm))"; $morning; ""; ""; "")
      else empty end),

    # The E2E PR: QA ticks, failing checks, not merged before the cron.
    ((($d.e2e // []) | e2e_pr($now; $cfg)) as $pr
    | if $pr == null then empty else
        (if $pr.qa == "failure" then
           problem("qa-ticks-missing";
             "QA ticks missing: \($cfg.qa_check) failed on #\($pr.number)\(if ($d.qa.count // 0) > 0 then " (\($d.qa.count) not QAd)" else "" end)";
             $pr.created; ($d.qa.notion // $pr.qa_url); $cfg.cp;
             ($pr.qa_url | capture("/runs/(?<r>[0-9]+)").r // ""))
         else empty end),
        (if ($pr.failing | length) > 0 then
           problem("e2e-pr-not-merged"; "E2E PR #\($pr.number): \($pr.failing | length) checks failing (\($pr.failing[0:2] | join(", ")))";
             $pr.created; $pr.url; ""; "")
         else empty end),
        (if $rday and $now < $cutoff and $pr.qa != "failure" and ($pr.failing | length) == 0 then
           ([$d0 + $cfg.canary * 60, $d0 + $cfg.full * 60] | map(select(. > $now)) | first) as $next
           | problem("e2e-pr-not-merged";
               "E2E PR #\($pr.number) not merged"
               + (if $next and $next - $now <= 3600 then " — the \($next | hhmm) run will fail" else "" end);
               $pr.created; $pr.url; ""; "")
         else empty end)
      end),

    # Scheduler: the last run of a stage failed today.
    ($runs | group_by(.stage)[] | last | select(.state == "failure")
     | problem(run_class($jobs; .id; "scheduler-stopped");
         "\(.stage) run failed at \(.start | hhmm)\(run_where($jobs; .id)) — dispatch by hand";
         .start; .url; $cfg.cp; .id)),

    # Release window: canary done, full not started, cut-off near or passed.
    (if $rday and $can and $can.state == "success" and ($full == null or $full.state == "failure") then
       (if $now >= $cutoff - 3600 and $now < $cutoff then
          problem("release-window"; "full release must start before \($cfg.cutoff | mhm) UTC (\($cutoff - $now | dur) left)"; $can.end; ""; ""; "")
        elif $now >= $cutoff then
          problem("release-window"; "cut-off passed: the full release did not run today"; $cutoff; ""; ""; "")
          | .prio = 3
        else empty end)
     else empty end),

    # Fleet rollout (Deploy workspaces of a release/ ref, today).
    (($d.dws // []) | map(select((.displayTitle // "") | test("release/")))
     | sort_by(.createdAt) | last
     | select(. != null and runstate == "failure")
     | problem(run_class($jobs; .databaseId; "fleet-rollout-halted");
         "fleet rollout halted: \(.displayTitle | sub("^ *Deploy workspaces *"; "") | .[0:40])\(run_where($jobs; .databaseId))";
         (.createdAt | ts); .url; $cfg.cp; .databaseId)),

    # Stragglers after the full release (pages data).
    (($d.ws // null) | select(. != null) | stragglers
     | select((.failed + .stopped) > 0 and (.live | not))
     | problem("fleet-rollout-halted"; "\(.failed + .stopped) stragglers after the rollout (\(.names | join(", ")))"; null; .url; ""; "")
     | .prio = 4),

    # The infra deploy.
    (($d.infra // []) | infra_state | select(.failing) | .latest
     | problem("infra-deploy-failed"; "infra deploy failed: \(.displayTitle // "" | .[0:40])\(run_where($jobs; .databaseId))";
         (.createdAt | ts); .url; $cfg.infra; .databaseId)),

    # Control plane (the services repo) full deployment: the newest completed
    # run failed (a newer green run supersedes older failures).
    (($d.cp // []) | [.[] | select(.status == "completed")] | sort_by(.createdAt) | last
     | select(. != null and .conclusion == "failure")
     | problem(run_class($jobs; .databaseId; "cp-deploy-failure");
         "CP deploy failed: \(.displayTitle // "" | .[0:40])\(run_where($jobs; .databaseId))";
         (.createdAt | ts); .url; $cfg.cp; .databaseId)),

    # Pages data could not refresh.
    (($d.ws // {}) | select(.refreshFailed) | problem("info"; "pipeline pages: refresh failed"; null; ""; ""; "")),

    # Cover requests (incident.io, zse-shift-cover).
    cover_rows($now; $d.covers // {})
  ]
  # A blocked release counts as priority 2 only on a release day before the cut-off.
  | map(if .prio == 2 and .class != "cover-request" and (($rday | not) or $now >= $cutoff) then .prio = 3 else . end)
  | sort_by(.prio, .at);

# Problems as TSV: prio, at, class, text, link, repo, run.
def problems_tsv($now; $d): problems($now; $d)[] | [.prio, .at, .class, .text, .link, .repo, .run] | @tsv;

# Release state for the clock line, "|"-separated (a tab IFS would merge
# empty fields): tag, tag CI, canary state and event, soak end, full state
# and event.
def release_state($now; $d):
  cfg($d.cfg) as $cfg
  | (($d.sched // []) | sched_today($now; $cfg)) as $runs
  | stage_run($runs; "canary") as $can
  | stage_run($runs; "full") as $full
  | (($d.tags // []) | today_tag($now)) as $tag
  | (($d.tagci // []) | sort_by(.createdAt) | last) as $tci
  | [($tag // "-"),
     (if $tag == null then "none" elif $tci == null then "pending" else ($tci | runstate) end),
     ($can.state // "none"), ($can.event // ""),
     (if $can and $can.state == "success" then ($can.end + $cfg.soak | tostring) else "" end),
     ($full.state // "none"), ($full.event // "")]
  | map(tostring) | join("|");
