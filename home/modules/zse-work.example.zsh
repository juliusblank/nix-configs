# zse work settings: an example. Copy it to ~/.config/zse/work.zsh (not
# tracked; ZSE_WORK_CONFIG changes the path) and put in your own values.
# zse sources the file after its defaults, so every line here wins; the
# review status pane (zse-ci) reads the four scalars at the top, the shift
# panes (zse-release, zse-shift-cover, zse-sh, zse-inc) and the on-call radar
# (zse-radar) the values at the end.
# See "Work settings" in zse.zsh and docs/usage/zellij.md.

# Drop this prefix / suffix from repo names and logins:
# `example-infra` → `infra`, `sam-example` → `Sam`.
ZSE_NAME_AFFIX=example

# The PR bot: its PRs end with `requested by @login`, and the picker shows
# that person with a robot (`Sam 🤖`). Without the footer: `Botty 🤖`.
ZSE_BOT_LOGIN_RE=example-bot
ZSE_BOT_NAME=Botty
# Automation logins: their PR comments are not news in the review pane.
ZSE_QUIET_LOGIN_RE='^example-bot$|^example-automation$'

# Short repo names in session names (rev-<short>-<n>-…) and repo colours.
ZSE_REPO_SHORT[example-infra]=infra
ZSE_REPO_SHORT[example-services]=svc
ZSE_REPO_COLOR[example-infra]=6fb3a3
ZSE_REPO_COLOR[example-services]=7f9fcf

# Review requests: your team's PRs, the bot's PRs for some owners, and
# the bot's PRs assigned to you (`mine`, drafts too).
ZSE_REQ_SOURCES=(github mine team bot rereview slack)
ZSE_REQ_LABEL[team]=example-team
ZSE_REQ_LABEL[bot]=Botty
ZSE_REQ_LABEL[mine]='Botty for you'
ZSE_REQ_QUERY[team]='team-review-requested:example-org/example-team draft:false -author:app/example-bot -author:app/example-automation'
ZSE_REQ_QUERY[bot]='team-review-requested:example-org/example-team draft:false author:app/example-bot'
ZSE_REQ_QUERY[mine]='author:app/example-bot assignee:@me'
ZSE_REQ_BOT_OWNERS=(sam-example alex-example)
# Team PRs from these authors (your squad) stay listed for 30 days without
# activity (ZSE_REQ_SQUAD_DAYS), not 7. Empty: the ZSE_REQ_BOT_OWNERS people.
#ZSE_REQ_SQUAD=(sam-example alex-example)
ZSE_REQ_LINEAR_SEARCH='is:pr org:example-org archived:false'

# SH requests: PR links in the support channel, only in your shifts
# (an incident.io schedule ID).
ZSE_REQ_SH_CHANNEL='#support'
ZSE_REQ_SCHEDULE=01EXAMPLESCHEDULEID0000000

# Claude status line: AWS account groups (the part of the profile before the
# first dot). Rules first, `ERE=group` separated by `;`; groups: dev, testing,
# preprod, prod, platform. Then ZSE_AWS_PROD_RE (prod), then the name
# (`-prod`, `-preprod`, `-testing`, `-dev`). No match: unknown (grey).
ZSE_AWS_GROUPS='^(root|iam|security-logs)$=platform; ^lab-=dev; ^stats$=prod'
ZSE_AWS_PROD_RE=''
# A shield for accounts that are not for a default login: prod and platform,
# plus this ERE, minus the exception (an account where login is intended).
ZSE_AWS_CAREFUL=''
ZSE_AWS_CAREFUL_EXCEPT='^monitoring-'

# Shift layout (roadmap #55). The Release Manager schedule (incident.io;
# the support schedule is ZSE_REQ_SCHEDULE above). The roles lookup reads
# the schedules that are set; a role whose schedule is not set counts as
# yours. Cover requests need both IDs.
ZSE_RM_SCHEDULE=01EXAMPLERMSCHEDULE0000000
# The shift session starts in the release repo (default: $HOME).
ZSE_SHIFT_REPO=$HOME/github/example-org/example-services

# The release pane (zse-release). Required: the repo that is tagged and
# released (WS) and the services repo with the release scheduler, the E2E
# PR and the fleet rollout (CP). Optional: the infra repo and the repo whose
# `github-pages` artifact has the pipeline data (data/<repo name>.json).
ZSE_REL_WS_REPO=example-org/example-services
ZSE_REL_CP_REPO=example-org/example-platform
ZSE_REL_INFRA_REPO=example-org/example-infra
ZSE_REL_PIPE_REPO=example-org/example-pipeline
# `o` without a link opens the pipeline site; `n` without today's release
# page opens the release database.
ZSE_REL_PAGES_URL=https://example.invalid/pipeline/
ZSE_REL_NOTION_DB=https://example.invalid/releases
# Workflow file names (an empty one turns that source off): the release
# scheduler (dispatched by `c` / `f` with stage=canary|full), the CI on the
# release tag (WS), the fleet rollout, the services QA gate, the control
# plane deploy (CP) and the infra deploy (INFRA).
ZSE_REL_WF_SCHEDULER=release-scheduler.yaml
ZSE_REL_WF_TAG_CI=tag-ci.yaml
ZSE_REL_WF_FLEET=fleet-deploy.yaml
ZSE_REL_WF_QA_GATE=qa-gate.yaml
ZSE_REL_WF_CP=cp-deploy.yaml
ZSE_REL_WF_INFRA=infra-deploy.yaml
# The E2E PR's label (CP) and the QA check on it.
ZSE_REL_E2E_LABEL=release-e2e
ZSE_REL_QA_CHECK='QA Check'
# Release days (ISO weekday digits; default 12345) and times in UTC
# (defaults: tag 05:00, canary cron 06:00, full cron 09:00, cut-off 17:00,
# soak 60 min after the canary).
ZSE_REL_DAYS=1234
ZSE_REL_TAG_AT=05:00 ZSE_REL_CANARY_AT=06:00 ZSE_REL_FULL_AT=09:00
ZSE_REL_CUTOFF=17:00 ZSE_REL_SOAK_MIN=60
# Deploy windows: a time zone, the hours Mon–Thu and on Friday (`closed`:
# none); never at the weekend. Defaults: UTC, 09:00-17:00 every weekday.
# The freeze (inclusive dates; default none) closes the infra window.
ZSE_REL_SVC_TZ=Europe/Paris ZSE_REL_SVC_HOURS=08:00-18:00 ZSE_REL_SVC_FRI=08:00-14:00
ZSE_REL_INFRA_TZ=UTC ZSE_REL_INFRA_HOURS=07:00-16:00 ZSE_REL_INFRA_FRI=07:00-11:00
ZSE_REL_FREEZE_FROM=2026-12-20 ZSE_REL_FREEZE_TO=2027-01-05
# The handover pane (zse-handover): the channel of the Slack draft
# (default: ZSE_REQ_SH_CHANNEL).
ZSE_SHIFT_HANDOVER_CHANNEL='#example-team'
# Tips and log signatures are files, not values: ~/.config/zse/tips/release/
# (<class>.md, signatures.tsv; ZSE_TIPS_ROOT changes the path). The repo's
# home/modules/zse-tips/release/ has an example of each.

# The support pane (zse-sh). All optional: without them it shows your
# pages and all open incidents. Slack searches for the requests to the
# support-hero and release-manager user groups, one per item: a user group
# as `<!subteam^<group ID>>` (the ID is in a message that mentions the
# group; an `@group` filter finds every message), or Slack search filters.
# The support channel (ZSE_REQ_SH_CHANNEL above) is searched too.
ZSE_SH_SLACK_QUERIES=('<!subteam^S0EXAMPLE1>' '<!subteam^S0EXAMPLE2>')
# Result pages per search (20 messages each; default 10) and the time limit
# of one claude -p call in seconds (default 600).
#ZSE_SH_REQ_PAGES=10
#ZSE_SH_CLAUDE_TIMEOUT=600
# A thread reply from one of these Slack user IDs closes a request (empty:
# a reply from anyone but the poster), and so do these reactions.
ZSE_SH_TEAM_SLACK_IDS=(U0EXAMPLE1 U0EXAMPLE2)
ZSE_SH_DONE_EMOJI=(white_check_mark example-done)
# incident.io: the teams whose incidents count (IDs, with sub-teams; empty:
# all), the alert priority ID of an Urgent alert (empty: no alert rows),
# the urgency names that count as Urgent (ERE; default `urgent`) and the
# minutes before an In-hours page expires (default 5).
ZSE_SH_INC_TEAMS=(EXAMPLE-TEAM-ID)
ZSE_SH_ALERT_PRIORITY=EXAMPLE-PRIORITY-ID
ZSE_SH_URGENT_RE=urgent ZSE_SH_INHOURS_MIN=5
# Linear: the triage team (with sub-teams; empty: no triage rows), its SLA
# view (optional) and the labels that the count line shows.
ZSE_SH_LINEAR_TEAM=Example ZSE_SH_LINEAR_VIEW='Example SLA'
ZSE_SH_TRIAGE_LABELS=('CI Flake' 'AWS Cost' 'Automated Alert' 'Limit Checker' 'Type: Request' 'Security Triage')
# Refresh, seconds: Slack and Linear (default 300); incident.io while you
# are SH (default 60; else 300).
ZSE_SH_POLL=300 ZSE_SH_POLL_INC=60
# Support tips: ~/.config/zse/tips/support/<class>.md; the repo's
# home/modules/zse-tips/support/example.md lists the classes.

# The incident tab (zse-inc): the status update interval in minutes per
# severity. The key is the severity name in lower case without spaces;
# `default` for the others (default: default=60). The update timer turns
# orange at 80 % and red at 100 % (with one macOS notification).
ZSE_INC_UPDATE_MIN='sev1=30 sev2=60 sev3=120 default=120'

# On-call layout (roadmap #80, `zse -l oncall`). The on-call schedule
# (incident.io): the roles lookup writes `oncall` and `oncall_until` to
# roles.json. Empty: on call counts as unknown, and the radar refreshes
# every 60 s.
ZSE_ONCALL_SCHEDULE=01EXAMPLEONCALLSCHEDULE000
# The radar's incidents block: only these incident.io team IDs (space
# separated). Empty: the open incidents of all teams.
ZSE_ONCALL_TEAMS=''

# Automatic hibernation (roadmap #79; the zse agent runs it every 5 min).
# dry (the default): the agent logs what it would stop (`zse log`) and the
# picker shows `⏾? <reason>`; on: it stops sessions (`zse stop`, the
# conversation stays); off: no rules, no watch of stopped sessions, no
# close row. Minutes per rule; 0 turns a rule off.
ZSE_HIBERNATE=dry
ZSE_HIB_APPROVED_MIN=60   # a review I approved, nothing new since
ZSE_HIB_CHANGES_MIN=240   # a review where I asked for changes, nothing new
ZSE_HIB_IDLE_MIN=480      # no client, Claude idle / exited / waiting, no transcript write
ZSE_HIB_CLOSE_MIN=120     # merged / closed PR: the close row in the picker

# Done sessions (roadmap #93). A `zse done` marker expires when the
# transcript is written this long after it; a code session with its own
# worktree is done when its PRs are merged or closed, the worktree is safe
# and the transcript is quiet this long; the agent kills a session it
# stopped this many days ago and that is still done (0: never).
ZSE_DONE_GRACE_MIN=10
ZSE_DONE_QUIET_MIN=120
ZSE_DONE_KILL_DAYS=0
# Sessions that are never stopped (names or globs).
ZSE_HIB_KEEP=(daily-tasks 'proj-*')

# --- Explorations (SPEC row 82) ---
# The local store of /explore: explorations started outside a repo with
# docs/explorations/. Default ~/.config/zse/explorations; another folder also
# needs a sandbox grant in hosts/concinnity/home.nix.
# ZSE_EXPLORE_DIR=~/.config/zse/explorations
