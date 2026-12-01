# Zellij — Claude Code session terminal management

This is how the `nix-configs` repo organises Claude Code work in a single
Ghostty window. One Zellij session per Claude workflow, five use-case layouts
picked by use case.

## Use cases and layouts

Session names follow `<type>-<repo>-<id>-<hint>` (ASCII, at most 40 chars):

| Use case | Session name | Worktree | Branch |
|---|---|---|---|
| ticket | `tkt-<ID>-<hint>` | `.claude/worktrees/<ID>` | `<prefix>/<ID>` |
| review | `rev-<repo>-<n>-<hint>` | `.claude/worktrees/pr-<n>` | the PR's |
| review-doc | `doc-<title>-<id8>` (Notion) / `doc-<repo>-<n>` (PR) | PR: `pr-<n>` | — |
| project | `proj-<slug>` | — (repo root) | — |
| explore | `exp-<slug>` | `.claude/worktrees/<slug>` | `explore/<slug>` |
| shift | `shift-<ISO year>w<ISO week>` | — (`$ZSE_SHIFT_REPO`) | — |
| code, daily | `<dir name>` | — | — |

`<repo>` is a short name: a map in `home/modules/zellij.nix` (`zseRepoShort`:
`workspace-services` → `ws`, `taktile-infra` → `infra`, …), else a rule
(drop `taktile-`, initials for 3+ parts, else the first 8 chars). The **hint**
is up to 3 short words that remind you what the session is about. For a new
ticket, `zse` reads the Linear title (one `claude -p` call with Haiku through
the Linear connector, about 10 s); for a review, the PR title (`gh`) and asks
Haiku for the hint. In a terminal it shows the title and lets you edit the
hint (Enter accepts, empty = none); `-t HINT` skips both. Without Claude, a
rule makes the hint from the title.

The name is only a label. What a session is about lives in the registry as
**name keys** (`ticket`, `pr`, `owner`, `repo`, `slug`, `wt`, `url`, `title`,
`hint`, `conv`); the panes read them with `zse-meta KEY`. Sessions from before
the name schema (`PCS-123`, `review-<repo>-pr<n>`, `review-doc-…`, bare slugs)
keep working: `zse-meta` falls back to the old name parsing. `zse migrate`
gives them the new names.

| Use case | Layout file | Pane shape | Claude command |
|---|---|---|---|
| **code** (default) | `code.kdl` | claude · (shell · tig) · compact bar | `zse-claude --own` |
| **project** | `project.kdl` | tabs: master (claude · (shell · (git \| agents status))) + agents (full-screen) | master: `zse-claude --own`; agents: `claude agents --cwd <repo>` |
| **ticket** | `ticket.kdl` | claude · (shell · tig) · compact bar | `zse-claude --own --worktree <ID>` (`zse-meta wt`) |
| **review** | `review.kdl` | claude · (shell · CI) · compact bar (no tig) | `zse-claude --own --first-prompt "/review-plus:review <PR URL>"` (`zse-meta url`; review on first start; own conversation) |
| **review-doc** | `review-doc.kdl` | claude · shell · compact bar (no tig, no CI) | `zse-claude --own --first-prompt "/tktl-eng-delivery:review-doc <url>"` (`zse-meta url`; review on first start; own conversation) |
| **daily** | `daily.kdl` | claude · tasks (40 %) · compact bar | `zse-claude --own`; tasks pane runs `scripts/tasks-pane` |
| **explore** | `explore.kdl` | claude · (shell · exploration) · compact bar (no tig) | `zse-claude --own --first-prompt "/explore status <slug>" --worktree <slug>` |
| **shift** | `shift.kdl` | tabs: release (claude · (zse-release · tips · shell)), support (claude · (zse-sh · tips · shell)), handover (claude · notes shell) | release: `zse-claude --own --first-prompt "/shift:rm-brief"`; support: the same with `ZSE_CONV_KEY=support` and `/shift:sh-brief`; handover: `ZSE_CONV_KEY=handover` |

Every interactive claude pane runs `zse-claude` (installed by the
module), which adds `--remote-control "$ZELLIJ_SESSION_NAME"` (the session
is addressable from the account's other Remote-Control-enrolled devices
under the same name the Zellij session has locally) and `--name
"$ZELLIJ_SESSION_NAME"` (prompt box, `/resume` picker, terminal title).

`zse-claude --own` gives each Zellij session **its own conversation**: the
conversation ID is the registry's `conv` (set by `zse migrate`), else a UUID
derived from the session name and the pane's start directory. If a transcript with that ID exists, the pane resumes it
(`--resume <id>`); otherwise it starts a fresh conversation under that ID
(`--session-id <id>`). This replaces `claude --continue`, which resumes
the most recent conversation **in the directory** — so a new `project`
master in a repo where a `code` session ran before picked up that
session's conversation. Old conversations stay reachable via `/resume`.

The `agents` tab in `project` runs `claude agents --cwd <repo>` — a
management view, not an interactive REPL.

Each claude pane also exports `ZSE_USE_CASE=<code|project|ticket|review|daily|explore>`
(`code-resume` exports `code`) for zse's own scripts. The `project`, `ticket`,
`review` and `review-doc` panes also export `DELIVERY_SESSION=<use case>`, the
variable the delivery plugins (`project`, `ticket`, `review`) key off: the
`project` plugin has a `SessionStart` hook that injects the master-session
ground rules (`project/rules.md` and a mode file) when
`DELIVERY_SESSION=project` and the cwd is not a `.claude/worktrees/*`
sub-session. The hook fires on startup,
resume, clear and compact, so the rules survive compaction. The rules
live in the plugin repo, so changing them needs no nix deploy.

Plus a `code-resume.kdl` variant that uses `claude --resume` (opens the
picker) instead of `--own` — start it with `zse -l code-resume`.

The source of truth is a Nix generator in `home/modules/zellij.nix`:
shared pane fragments (`barPane`, `shellTigColumn`, `threePaneBody`)
compose into the per-layout `.kdl` files on activation.

Every command pane (claude, git, CI, tasks, `claude agents`) starts through
`zse-env`, which loads the devshell of the pane's directory (`direnv export`,
nix-direnv) and then runs the command. Command panes do not run the zsh
direnv hook, and the Zellij server env does not decide which devshell a pane
gets. Shell panes run the hook as usual.

The layouts are shared by all sessions of a use case: each pane reads its
session's keys at start (`zse-meta`, from `$ZELLIJ_SESSION_NAME`, which Zellij
sets per pane), so no layout file is rendered per session.

**Shell pane (`zse-shell`).** In `ticket`, `explore` and `review` sessions the
shell pane moves into the session's worktree (it waits up to 30 s, for review
180 s while `/tktl-eng-delivery:review` checks the PR out; Enter skips) and
checks it: a red warning names the directory and branch when it is not in the
worktree.

## Welcome banners

The `ticket`, `project`, `review` and `explore` layouts show a one-time banner in
the shell pane on fresh session creation, printed by the `zse-welcome`
helper (installed via home-manager):

```
┏━━━━━━━━━━━┓
┃  TICKET   ┃
┗━━━━━━━━━━━┛
→ /tktl-eng-delivery:ticket-start PCS-13558 — prime ticket context (tktl-eng-delivery)
```

A sentinel at `~/.cache/zse/sessions/<name>.welcomed` suppresses the
banner on resume. `zse kill` deletes the sentinel so a reused session name
re-welcomes. `code` and `code-resume` have no banner — those shell panes
are plain zsh.

For `review`, the claude pane auto-sends `/review-plus:review <PR URL>` on
the first start (not on restore); the banner reports what's running and
that this is a local wrapper (SPEC roadmap #48). The
same holds for `explore` with `/explore status <slug>`. The tab is renamed to
`◆ <ID> <hint>`, `✓ <repo> PR #<n> <hint>`, `▲ <slug>`, `✦ <slug>`, `¶ <title>` (the icons of
`zse pick`). For `ticket` and
`project`, the user invokes the kickoff command manually from the
banner's hint.

## Use-case specifics

### code

The default `zse` shape: claude resumes the session's own conversation, a
shell to run commands, and the git pane.

**Git pane (`zse-git`).** `tig status` at the repo root; in `ticket`
sessions it waits for `.claude/worktrees/<id>` and shows only the
ticket's commits (`tig origin/<default>..HEAD`). In tig: `Enter` opens a
commit's diff, `s` the status, `t` the file tree at that commit, `q` goes
back. tig refreshes every 5 s (`~/.config/tig/config`, `refresh-mode
periodic`) — local `git status` only, never a fetch, so no 1Password
SSH-agent prompts.

### project

A long-running "master" plan that dispatches ticket sub-sessions via
`claude agents`. Two explicit tabs:

- **master** (default focus): `zse-claude --own` from the repo root — the
  project's own conversation, independent of other sessions in the same
  repo and of agent sub-sessions.
  The git row on the right splits into git (left) and the **agents
  status pane (`zse-agents`)** (right): one line per Claude session under
  the repo root (state, name, `int` / `bg`, age, worktree), redrawn every
  5 s (`ZSE_AGENTS_INTERVAL`), master itself left out. Source is
  `claude agents --json --cwd <repo>` — Claude Code has no compact or
  embeddable agent view of its own. `q` quits; Enter restarts it.
- **agents**: full-screen `claude agents --cwd <repo>` for inspecting,
  attaching to, and dispatching sessions. `--cwd` keeps the list to
  sessions started under the repo root (including `.claude/worktrees/*`);
  other sessions in the same repo (e.g. a `code` session) also show.

The compact bar renders in both tabs via `default_tab_template` and shows
`master | agents` with the active tab highlighted. Switch tabs with
`Alt ←` / `Alt →`, or `Ctrl t` then `←` / `→` or `1`–`9`.

### ticket

A single standalone ticket (bug fix, ops task). `zse -l ticket <ID>` names
the session `tkt-<ID>-<hint>` and, before Zellij launches, creates the
worktree `.claude/worktrees/<ID>` with the `tktl-eng-delivery` plugin's
`scripts/worktree.sh`: it fetches origin, starts a new branch
`<delivery.branchPrefix>/<ID>` (e.g. `juliusblank/PCS-14446`) at
`origin/<default>` (never at the main checkout's HEAD), checks the result, and
warns about foreign commits on a reused branch. Without the plugin, `zse` does
the same itself on `$ZSE_BRANCH_USER/<ID>`. A failed fetch stops the start
(no stale base). The claude pane runs `zse-claude --own --worktree <ID>`,
which reuses the worktree and resumes the ticket's own conversation. Later,
`zse <ID>` (or `zse -l ticket <ID>`) finds the session by its ticket ID.

### review

A short-lived PR review with its own conversation (`--own`). On the first
start the pane opens with `/review-plus:review <PR URL>` as its first
user message (`--first-prompt`). `review-plus` (marketplace `jbl-personal`)
is a local wrapper under test: it runs `/tktl-eng-delivery:review`, shows
the draft comments, draws a high-level diagram when the PR changes
infrastructure or the structure (opens the PNG, prints a `file://` link;
files in `~/.cache/review-plus/<repo>-pr<n>/`), interviews you one finding
at a time (keep / edit / discard), and ends with a summary, a suggested
review state and a question whether to post; after `zse stop` / `zse restore` it resumes
the conversation and does not run the review again. The session is
`rev-<repo>-<n>-<hint>` (from `zse -l review <PR URL>`); the same URL later
finds it again (by owner, repo and PR number). To review new pushes, run
`/review-plus:review <PR URL>` again in the session (it interviews only the
new findings). The
`review` command (plugin `tktl-eng-delivery` from the `taktile-skills`
marketplace) reviews in `.claude/worktrees/pr-<n>`. A new session makes this
worktree before claude starts, detached at the PR head (`git fetch origin
pull/<n>/head`, in your terminal): inside the Claude Code sandbox the SSH
fetch fails and the checkout cannot write files such as `.mcp.json`. If the
fetch fails, zse warns and the review command makes the worktree itself. An old-style `review-<repo>-pr<n>` session has no
owner in its name: if it belongs to another checkout (same repo name, other
owner), `zse` stops with an error instead of resuming that review. No tig pane — review is read-first, not commit-first. Instead, the **review status pane (`zse-ci`)** under the shell answers "what is the status of the PR?" without asking Claude. Every 30 s (`ZSE_CI_INTERVAL`), from `gh` only (HTTPS, no SSH): the PR state, review decision, mergeable state, a CI summary (failing and running checks by name), and what is **new since your last review or comment**: commits after the commit you reviewed, and reviews and comments by others, with their first line. Something new is highlighted. On every poll the pane writes the **review state** to `~/.cache/zse/activity/<session>.pr` (for `zse pick` and `zse ls`) and puts its marker at the end of the tab name:

| State | When | Marker |
|---|---|---|
| new (you need to act) | you have not reviewed or commented yet, or there are new commits, or reviews / comments by others, since your last review or comment | `☐` |
| submitted | your latest review comments or requests changes (or you only commented), nothing new since | `☑` |
| approved | your latest review approves, nothing new since | `󰸞` (md-check_bold) |
| closed / merged | the PR is closed or merged | `✗` / `` (oct-git_merge) |

**Local reviews:** `/review-plus:review` writes a marker when you answer "Post the comments?": `~/.cache/zse/reviews/<owner>/<repo>/<n>.json` with `head` (the reviewed commit), `at`, `outcome` (`posted` or `local`) and `event` (`APPROVE`, `COMMENT`, `REQUEST_CHANGES` or empty). The pane counts it as a review of `head` at `at`, as a GitHub review: only newer commits and newer comments by others are new. If you stop the interview, no marker is written. A `git pull` or checkout does not change it. A local review that posted nothing shows `not posted` (state submitted) when it set no approval, because the author does not see it.

New commits after an approval make the state `new` again. The pane only runs in a running session: a stopped session keeps its last state, and the picker shows its last state. `zse kill` removes the state file; `zse migrate` moves it. Keys: `r` refreshes at once; `t` shows the status of the Linear ticket named in the PR title or branch (one `claude -p` call with Haiku through the Linear connector, about 10 s; on demand only); `q` quits (Enter restarts the pane). To have Claude look at new commits, run `/tktl-eng-delivery:review <PR URL>` again. `zse kill` in a review
session offers to remove `.claude/worktrees/pr-<n>`.

### review-doc

A design doc review (ADR or PEP) with its own conversation. `zse -l review-doc
<URL>` takes a Notion page URL or a GitHub PR URL. A Notion URL names the
session `doc-<title>-<id8>` (the page title from the URL, lower case, at
most 34 chars, so the Zellij socket path stays within the macOS limit, plus the
first 8 chars of the page ID, so pages with the same
title do not share a session; only the ID part when the URL has no title) and
starts it in the current directory. If a registered session with that name
belongs to another page, or (for a PR URL) to another checkout, `zse` stops with
an error instead of resuming the other review. `review` and `review-doc`
sessions for the same PR share the `pr-<n>` worktree; `zse kill` keeps it while
the other session is still registered. A PR URL names it `doc-<repo>-<n>` and starts it in
`~/github/<owner>/<repo>`, as for `review`. `zse` keeps the URL in the session
registry (`url=`); on the first start the claude pane sends `/tktl-eng-delivery:review-doc <url>`
(`zse-meta url` reads it back), and a restored session resumes without a new
review. `/tktl-eng-delivery:review-doc` (`tktl-eng-delivery`) ranks the findings by severity and
then interviews you for each one: you write the comment, or start from a
generated draft, or skip. Nothing is posted without your OK. The tab reads
`[review-doc] <slug>`. No tig and no CI pane.

### daily

For the `~/github/jbl-taktile/daily-tasks` repo. Start it with `zse -l
daily` from the repo root. The right pane runs the repo's own
`scripts/tasks-pane`: an fzf picker over the open tasks from all
`vault/Daily/*.md` notes (Obsidian's Tasks query does not render in a
terminal, so the script aggregates them). Keys tick / drop a task in
place in the note it lives in; the list reloads when the vault changes.
The layout only places the pane — all vault logic lives in daily-tasks.
In a repo without `scripts/tasks-pane`, the pane prints a hint and
drops to zsh.

### explore

For private explorations in `nix-configs` (`docs/SPEC.md` → *Explorations*):
goal-first topics worked in short iterations with the `/explore` repo skill
(`new · iterate · status · close`). Start one with `zse -l explore <slug>`
from the `nix-configs` checkout; the session is `exp-<slug>`. `zse` pre-creates the worktree
`.claude/worktrees/<slug>` on branch `explore/<slug>` from the fetched
`origin/<default>` (reused if it exists);
that branch is the exploration's PR branch. The claude pane works in the
worktree with its own conversation and sends `/explore status <slug>` on the
first start, so a new session opens with the goal, the current iteration, the
remaining budget and the next step. The right column holds the shell and the
**exploration pane** (`zse-explore`): `docs/explorations/<slug>.md` of the
worktree, rendered by `bat`, cut to the pane height (header, brief and goal
stay in view), redrawn every `$ZSE_EXPLORE_INTERVAL` seconds (default 10);
`q` quits. For a new idea without a file yet, the pane shows a hint — run
`/explore new <idea>` in the claude pane. `zse kill <slug>` removes the
worktree but keeps the `explore/<slug>` branch. The skill lives only in this
repo, so the layout does nothing elsewhere (work repos are not affected).

### shift

For the Release Manager (RM) and Support Hero (SH) week (`docs/SPEC.md` →
*zse: shift layout*, roadmap #55). `zse -l shift` starts or switches to the
session of the current ISO week, `shift-2026w49`, so the Claude conversation
lasts the whole week. It starts in `$ZSE_SHIFT_REPO` (default
`~/github/taktile-org/workspace-services`, for hotfix cherry-picks in the
shell; `$HOME` when the checkout is missing). The picker shows it in its own
group, *shifts*, with the siren icon, and with the red bar while one of its
roles is yours.

**Roles.** One `claude -p` call with Haiku (incident.io `identity_show` and
`schedule_show` only) reads the current shifts of Platform Support
(`ZSE_REQ_SCHEDULE`) and Release Manager (`ZSE_RM_SCHEDULE`,
`01M3KR6N98MEC21SWY1PP7HB72`) and writes `~/.cache/zse/shift/roles.json`:
`{sh, rm, rm_name, sh_names, until}`. `sh` / `rm` are `null` when a schedule
has no current shift; unknown counts as yours. The lookup runs when the
session starts and from the release pane, at most once an hour.

**Tabs.**

| Tab | Left | Right |
|---|---|---|
| `release` | Claude, the session's own conversation; `/shift:rm-brief` on the first start | `zse-release` (55 %) · tips · shell |
| `support` | Claude with its own conversation (`ZSE_CONV_KEY=support`); `/shift:sh-brief` on the first start | `zse-sh` · tips · shell |
| `handover` | Claude with its own conversation (`ZSE_CONV_KEY=handover`); type `/shift:shift-handover` at the end of the shift | the notes shell: creates `~/.local/state/zse/shift/<session>.md` |

`zse-sh` is a placeholder in this version (it prints `zse-sh: coming in PR
2`); roadmap #55 PR 2 replaces it. When roles.json says that a role is not
yours, the pane of that tab starts with a dimmed `not your shift — <role>:
<name>` line. The release dispatch keys `c f R` stay bound but are locked:
the key line shows them dimmed with 🔒, and a press only shows `Not RM — RM
now: <name>`.

**Cover requests.** zse keeps no cover state of its own: covers are
incident.io cover requests, and an accepted one creates a schedule override
that the roles lookup then sees. `zse-shift-cover` does the calls (`claude
-p`, Haiku, only the cover-request tools); every action prints what it will
send and asks y/N first:

| Command | What it does |
|---|---|
| `zse shift cover` / `zse-shift-cover request` | asks for the role (only yours now), start and end (no defaults; `14:00`, `tomorrow 09:00`, `2026-12-02 09:00`, ISO; local time, sent as UTC `…Z`), an optional person (resolved with `user_list`) and an optional message, then creates the request |
| `zse-shift-cover list` | writes `~/.cache/zse/shift/covers.json` (`{at, items: [{id, schedule_id, role, start_at, end_at, requester, state, me_as, message}]}`, `state` as incident.io has it: `created`, `accepted`, `declined`, `cancelled`) |
| `zse-shift-cover accept ID` / `decline ID` | responds to a request that asks you; an accept also looks up your roles again |
| `zse-shift-cover cancel ID` | cancels your own pending request |

**`zse-release`** (`home/modules/zse-release.sh` and `.jq`), from `gh` only:
every 60 s within 06:00–17:00 UTC Mon–Fri, else every 5 min. The fetch runs
in the background; the keys always respond.

- **Clock:** UTC and Berlin time; on Mon–Thu the tag (~05:20), canary cron
  06:23, the soak end (the canary run's end + 1 h), the full cron 09:23 and
  the cut-off 17:00 UTC with the time left; `manual` for a dispatched run.
  Then the deploy windows: taktile-services 07:00–18:00 Berlin (Fri to
  15:00), taktile-infra Mon–Thu 06–17 UTC, Fri 06–12 UTC, holiday freeze
  2026-12-23 → 2027-01-03. A dispatched scheduler run has no stage in its
  title: it counts as the canary until a canary succeeded that day, then as
  the full run.
- **Pipeline board:** the newest `github-pages` artifact of
  `taktile-org/deployment-pipeline` (2 REST calls, download only when it
  changed, at most every 5 min; cache `~/.cache/zse/shift/pages/`): one line
  per stage of workspace-services and taktile-services with ref, age, waiting
  PRs and a deploy in progress; the prod workspace counts (`updated ·
  deploying · failed · excluded`). Then taktile-infra (`deploy-to-prod.yaml`:
  last green run, `n merges not applied`, latest failure) and the E2E PR
  (label `release-process`, the last 36 h) with its Release QA Check and
  check counts, and the services QA gate (`notion-qa-prod-trigger.yaml`).
- **Pending QA:** when the Release QA Check fails, the rows from its job
  log (`Commit not QAd: …`). Since November 2026 the log no longer names the
  commits (they go to Slack): the block then says so, and `n` opens today's
  release page, whose URL the log still has.
- **Problems,** by priority, then age; the top one also in the tab name
  (`release ⚠ …`):
  1. customer impact (red, blinking; no detector yet),
  2. today's release blocked before the cut-off (red): tag CI or layer
     upload, Lambda code storage, QA ticks, E2E PR checks or not merged
     before the next cron, a failed scheduler run, a halted fleet rollout,
     the full release not started an hour before the cut-off,
  3. taktile-infra or taktile-services (CP) deploy failed with no newer green
     run (orange); a priority-2 problem after the cut-off,
  4. stragglers after the rollout, a stuck stg module operation (yellow),
  5. information (grey).

  The failed job and step of a failed run are read once per run attempt
  (`gh run view --json jobs`), and its failed-job log sets the class
  (for example "Code storage limit exceeded" → Lambda code storage).
- **Tips pane** (`zse-tips release`): `home/modules/zse-tips/release/<class>.md`
  for the problem on the cursor: how it is detected, next steps, prior art,
  what not to do.
- **Keys:** `j`/`k` or arrows move the cursor; `c` canary and `f` full
  (`gh workflow run ws-release-scheduler.yaml -R taktile-org/taktile-services
  -f stage=…`; `f` refuses before the soak end and after 17:00 UTC); `R`
  re-runs the failed jobs of the run on the cursor (`gh run rerun <id>
  --failed`), and asks a second time when that run already ran twice
  (PM-180). `c f R` ask `y/N` first and work only when you are RM. `o` opens
  the problem's link (else the pages site), `n` today's Notion release page
  (else the release database), `a` types a prompt about the problem into
  the release Claude pane (no pane found: the prompt goes to the
  clipboard), `r` refreshes, `q` quits. `v` requests cover; on a
  `Cover request from …` row (priority 2) `y` accepts and `d` declines; on
  your own request (grey, with its state) `x` cancels. The pane refreshes
  covers.json in the background every 5 min.
- **Status line:** the age of the gh and pages data (grey after 10 min);
  the board of a pages file older than 10 min is grey too.

Tests: `bash home/modules/zse_release_test.sh` (gh, zellij, open and
zse-shift-cover are stubs; nothing is dispatched), `bash
home/modules/zse_shift_cover_test.sh` (claude is a stub; time parsing with
`TZ=Europe/Berlin`) and `zsh home/modules/zse_test.zsh` (the roles parsing,
`zse shift cover`).

## CLI — `zse`

```
zse [-l USE_CASE] [-a AWS_PROFILE] [-t HINT] [-r ID] [NAME]
                                            start NAME, or attach if it runs
zse ls                                      list registered and running sessions
zse pick                                    pick a session with fzf (Ctrl Space)
zse color [--all | NAME]                    set Claude's colour in running sessions
zse stop [NAME | --all [--force]]           stop a session, keep it registered
zse kill [--yes-safe] [NAME]                end a session and clean up
zse restore [NAME...]                       start stopped sessions in the background
zse restart --all | NAME...                 stop running sessions, start them again
zse switch NAME                             switch to NAME (start it if stopped)
zse migrate NAME... | --all [--force]       give old-style sessions the new names
zse help
```

The CLI is plain zsh in `home/modules/zse.zsh`, sourced from `~/.zshrc`.

### Session registry

Zellij session serialization is **off** (`session_serialization false` in
`config.kdl`). Zellij resurrection restored the *leaf* process of each
pane, the old saved layout, and command panes suspended until Enter (see
SPEC row 31). Instead, `zse` keeps a registry, one file per session:

```
~/.local/state/zse/sessions/<name>     ($XDG_STATE_HOME)
    use_case=ticket
    dir=/Users/.../github/org/repo
    aws_profile=
    created=2026-10-16T09:00:00Z
    last_started=2026-10-16T11:00:00Z
    names=2                      # name keys, for sessions with the new names:
    ticket=PCS-123
    wt=PCS-123
    title=Fix cache TTL for entity reads
    hint=cache-ttl
```

`zse` writes it on every start; `zse kill` removes it. A session always
starts from the **current** layout file, and `zse-claude --own` resumes
the session's own conversation, so a stop / restore cycle (or a crash or
reboot) loses nothing.

`zse` removes Claude Code's session markers (`CLAUDECODE`, `CLAUDE_CODE_CHILD_SESSION`,
`CLAUDE_CODE_SESSION_ID`, the messaging socket and token, …) before it starts a
Zellij server. So a Claude session may run `zse restart` / `zse restore` for you:
without this, every pane of the new session would inherit the markers, and its
claude would not save its conversation ("Transcript saving is off — inherited
CLAUDE_CODE_CHILD_SESSION marker").

Zellij's own sockets live in `~/.cache/zj` (`ZELLIJ_SOCKET_DIR`, set in
`home/modules/zellij.nix`). The default `$TMPDIR` path is so long on macOS
that Zellij 0.45 limits session names to 24 characters, too short for
`rev-<repo>-<n>-<hint>` (the short dir allows about 55; zse keeps names at
40). A client with a different `ZELLIJ_SOCKET_DIR` (or
an old shell that has not picked up the variable) does not see the
sessions: stop them with `zse stop --all` before you change it, and run
`zse restore` from a new terminal after.

### Commands

- **`zse [-l USE_CASE] [-a AWS_PROFILE] [NAME]`** — start or attach.
  - Running → attach (inside Zellij: switch in place). `-a` is ignored
    with a notice that shows the profile the session uses; AWS-expiry
    warning if it applies.
  - Registered but stopped → start it again with its registered use case,
    start directory and AWS profile (`-l` / `-a` override them). It works
    from any directory.
  - Unknown → start a new session in `$PWD`, through `assume` if `-a` is
    given. Inside Zellij, the new session starts in the background and
    `zse` switches to it (not with `-a`: start those outside Zellij).
  - An old EXITED session from before serialization was turned off is
    deleted first, so it does not come back with its old layout.
  - `-r ID` (new sessions only): the session resumes the existing Claude
    conversation ID (from `/status`, or `sessionId` in `claude agents
    --json`) instead of starting its own; zse stores it as `conv`. The
    conversation must have run in the session's start directory
    (`claude --resume` only finds conversations of the current directory;
    ticket / explore: the worktree), and no running Claude may have it
    open: quit it first. Example: `cd ~/github/taktile-org/taktile-infra
    && zse -t platform-shifts -r a669660c-… platform-shifts`.
- **`zse ls`** — every registered session with use case, state, activity
  (running sessions), AWS flag and start directory. States: `running`, `stopped`, `orphan` (start
  directory is gone; `zse kill` it), plus `untracked` (a live Zellij
  session that zse did not start) and `old-exited` (a serialized session
  from before the registry).
- **`zse stop [NAME]`** — stop the session (`zellij kill-session`).
  Registry entry, worktree and Claude conversation stay. Default NAME: the
  current session. `--all` stops every running session except the current
  one (use it before a deploy that changes the Zellij version or socket
  dir; `zse restore` brings them back). It skips a session whose Claude is
  busy or waits for you, or that has background agents running, and says
  why (`zse: skipped 'x': busy, 2 agents.`); `--force` stops them too.
- **`zse pick`** — fzf over all registered and running sessions (a fixed
  first line names the columns in both views), one line each, every
  column in the same cell on every row:
  `[SH bar][status icon] STATUS  NEW  SESSION  AUTHOR  TICKET  [activity] STATE  AGE  TITLE`.
  The SH bar (`▊`, red) marks a review requested from Support Hero in
  your shift. The status icon of a review says whether you need to act:
  `☐` white (not reviewed, or something new), `☑` grey (you commented or
  requested changes), `󰸞` green (approved), `` violet (merged), `✗` grey
  (closed); tickets and projects show their Linear status, other use
  cases their use-case colour. STATUS is the review state word from the
  `zse-ci` pane, 13 cells wide (`ZSE_STATUS_W`): `pending` (not reviewed
  yet), `new` (something new since your review), `re-review` (new
  commits after your approval or change request), `commented`,
  `chg requested`, `not posted`, `approved`, `merged`, `closed`. NEW (a
  review with something new) has three fixed slots, so the numbers line
  up: `󰜘` new commits, `󰆉` comments, `󰈈` reviews by others, since your
  last review; the header line has the legend. A row that needs you
  (`☐`) is bold as a whole. AUTHOR is the PR author's first name; a
  Claudius PR shows the person who asked for it in italics, with the
  robot after the name: `Matei 🤖`. TICKET is the ticket ID (from the PR title or
  branch, or a ticket session's name); it is not repeated in the title.
  The repo part of a review's name (`infra-7812`) and the ticket ID have a
  colour per repo (`ZSE_REPO_COLOR`, muted; any other repo gets a stable
  colour from `ZSE_REPO_COLOR_POOL` by a hash of its name). A bar in the first cell and bold text
  show attention: amber when the row needs you (something new, input
  needed, a ticket or project in progress), red for an SH review that needs
  you, none otherwise (rows have no background colour). AGE of a review
  is how long the author waits for you: since the PR was opened (before
  your first review), else since the first push, comment or review after
  your last review; your next review or comment resets it, and it shows
  `—` while nothing is new (a local `/review-plus:review` counts too).
  Other rows: since the last start. The AGE of a row that needs you turns
  yellow after 1 day and red after 3 days. TITLE takes at most
  `ZSE_TITLE_PCT` % (40) of the width and ends in `…`. Done
  rows (approved, merged, closed, stale) are grey. The current row is
  bold on a light slate background with an amber `▌`. Then background
  agents and the title. Reviews that need attention come first in their
  group, closed and merged ones last. `zse ls` has a REVIEW column. Sessions are
  grouped by type, each group under a separator line (`reviews ───`):
  reviews, doc reviews, tickets, projects, explorations, code, daily, other
  (no registered use case). In a group, running sessions come first (busy,
  waiting, idle), then stopped ones; newest first. The list cycles: down on the last row goes to the first, up on
  the first to the last; the cursor skips the separators. Enter switches
  (`zse switch`: a stopped session starts first; Enter on a separator does
  nothing), `Ctrl-R` reloads, `Ctrl-X` kills the session on the row (one
  confirmation line lists what goes, for example `kill tkt-SEC-3045-…:
  session, worktree, conversation (2.1M)? [y/N]`; then `zse kill
  --yes-safe`), the preview shows the registry keys and the worktree.
  - Stale: a session whose work is done has its name struck through and
    dimmed, a reason in the STATUS column (`✓ merged`, `⊘ closed`,
    `✓ approved`, `✓ done`, `⊘ canceled`; a review's own badge already
    says it) and sorts to the bottom of its group. Reviews: the PR is
    merged or closed, or your latest review approves and nothing is new
    since. Tickets: the PR from the worktree's branch is merged, or the
    Linear issue is completed or canceled. Projects: the Linear project is
    completed or canceled. A session without activity (last start or the
    conversation's last write) for `ZSE_IDLE_DAYS` (14) days shows
    `idle <n>d` only: it is not stale. The picker reads
    `~/.cache/zse/stale/<name>` and refreshes it in the background (one
    GraphQL call after `ZSE_STALE_TTL_GH` = 1 h, one `claude -p` Linear
    call after `ZSE_STALE_TTL_LIN` = 6 h), then reloads. The preview says
    the reason and the check time. `zse ls` has a STALE column.
  - Activity, left of STATE: `󰒓 running` (md-cog, yellow), `󰂞 input
    needed` (md-bell_ring, red, bold: a permission prompt or a question),
    `󰒲 idle` (md-sleep, grey), `󰏃 stopped` (md-octagon, red; the row is
    dimmed), `· running` (no data yet). It comes from
    `claude agents --json` (about 0.2 s), which lists every running Claude
    session with its `--name` (zse sets it to the session name) and
    state; background sessions below a `project` session's directory
    count as its agents. No Claude Code hooks: a crashed session cannot
    stay "busy".
  - Icons (display only, never in the name): ticket `◆`, project `▲`,
    review `✓`, review-doc `¶`, explore `✦`, code `›`, daily `☀`, in the
    section headings. Review, ticket and project rows show a status icon
    instead: the PR state (open green, draft grey, merged violet, closed
    red), the Linear issue state (triage orange, backlog grey, todo white,
    in progress yellow, done violet, canceled grey) or the Linear project
    status (planned grey, in progress yellow, paused orange, completed
    violet, canceled grey); `·` when unknown, grey on a stale row. A
    review session for an SH request in your shift has a red `▌` bar,
    comes first in *reviews*, and shows the SH age (yellow after 4 hours,
    red after 1 day). A stopped session has a stop icon and is dimmed.
  - **Speed:** the picker opens from cached data (the registry, the last
    `claude agents` result, the stale and request caches) and reloads when
    the background refresh is done; the activity column can lag by a
    moment.
  - **Review requests (`Tab`):** a second view with your open review
    requests: PRs that request your review on GitHub (`gh`) and PRs that
    request the platform-team (`team`; no drafts, no PRs by Claudius or
    eng-automations, updated in the last 7 days), and PR links from Slack
    (`dm`, `@` mentions, and SH requests in `#team-platform` (`sh`): only
    those sent during your Platform Support shifts, from incident.io, looked
    up at most once an hour; Claude runs fixed Slack searches over the last 7 days
    and reads your Linear inbox, about 30 s to 2 min, and zse finds every
    PR link in the raw results itself; your own messages, bot messages,
    other channels without a mention of you, and your own and closed PRs
    are left out; Linear review requests are found on GitHub by the exact
    PR title; a PR you reviewed after the
    request says `☑ reviewed 2d ago` in STATE). Each source searches
    again every time you open the view, and its rows appear when it is
    done; the first line says which source still searches. One row per
    PR. The first column shows where the request came from: the siren
    (an SH request during your shift), the Slack icon (a DM or a
    mention), Ⓛ (a review
    request in your Linear inbox), the GitHub icon (GitHub asks you), the
    clock icon (new commits since your review, no new request; only
    without a review session), `#` (GitHub asks the platform-team), the
    robot (a Claudius PR that asks the platform-team, shown only when one of
    `ZSE_REQ_BOT_OWNERS` is an assignee: the infra squad, Matei, Robin). Rows
    sort by a score, the sum of their sources' weights (SH 32, Slack 16,
    Linear and GitHub 4, new commits 2, team 1): SH requests come first,
    then every row with Slack before every row without it, and inside each level more sources come
    first (Slack + GitHub before Slack only). Equal scores: oldest first.
    The columns, in the same order and colours as the sessions view:
    VIA (the source icons), PR (`infra#7812`, the repo part in the
    repo colour), AUTHOR (first name from GitHub; a Claudius PR: the
    person it is for, `Robin 🤖`), TICKET (in the repo colour), STATE
    (`↪ session · re-review` when a review session exists, `☑ reviewed
    4d ago` when you reviewed after the request), WAIT (how long the
    author waits for you: since the request, or since the first push
    after your last review; `—` when you reviewed and nothing is new;
    yellow after 1 day, red after 3 days, for requests to you), AGE (the
    PR's age, dim) and TITLE (at most 40 % of the width). Rows are grouped
    by tier under separator lines with the number of rows that need you
    (`SH requests · 1`, `Slack and DMs · 5`, `direct requests · 4`,
    `other · 73`); a stack or ticket group stays in the group of its
    first PR.
    Colors (rows that are not dimmed): each icon has a color (siren red,
    Slack amber, Linear violet, clock cyan, `#` grey); the first cell is a
    `▌` in the color of the row's tier (SH red, DM/`@` amber, GitHub or
    Linear pale yellow; no bar for the others); in an SH row WAIT (since
    the oldest SH request) is yellow after 4 hours and red after 1 day;
    SH and DM/`@` rows have a bold title. A dimmed row keeps its bar in
    grey. The current row is underlined, in a muted color of its tier
    (grey for sessions and dimmed rows); the pointer is grey. The status
    line says per source whether it still searches, failed, or how old
    its result is.
    PRs that belong together stay together (both views): a stack (a PR
    based on another listed PR's branch) shows as one block, base first,
    the PRs above it indented with `├` / `└`; PRs with the same ticket ID
    (branch, title or body) form one block, with the ID in a TICKET column
    (sessions view: before the title). A block takes the place of its best
    row.
    When you type, the best match comes first (in both views).
    `Enter` starts the review session (`zse -l review <url>`); a PR that
    has a review session already is dim and `Enter` switches to it.
    The preview shows the Slack message and `gh pr view`. `Ctrl-R`
    searches again, `Tab` goes back to the sessions. The results are
    in `~/.cache/zse/requests/` (`last-slack-search`: the time of the last
    Slack search).
- **Terminal tint** — in Ghostty, the terminal background follows the
  session you look at: `ZSE_TERM_TINT_PCT` % (default 5, `0` turns it
  off) of the session's shade, mixed into `ZSE_TERM_BG`. zse sets it when
  it attaches or switches (`zse <name>`, `zse switch`, Enter in
  `zse pick`) and resets it when the client ends. A switch with Zellij's
  own session manager (`Ctrl o` → `w`) keeps the old tint.
- **`zse color [--all | NAME]`** — set Claude's prompt-bar colour
  (`/color`) in running sessions whose conversation is older than the
  colours. It types `/color <c>` into the claude pane only when that
  Claude is idle, and says why it skips the others. Needs the pane ID that
  `zse-claude` records at start: run it after `zse restart`. Once is
  enough: the transcript keeps the colour.

### Colours

Each type has a colour, in four shades: ticket yellow, project orange,
review green, review-doc teal, explore purple, code (and code-resume)
blue, daily grey. A session gets the lowest shade that no other registered
session of its type has (registry key `shade`), so two ticket sessions
look different. The shade shows in:

- **Zellij:** the selected tab and the session name in the compact bar
  (theme `zse-<type>-<n>`). Zellij 0.45 ignores `options --theme` at
  creation, so `zse` starts each session with a generated config,
  `~/.config/zellij/zse/<type>-<n>.kdl` (the normal config with that theme).
  A running session gets it at the next `zse restart`.
- **`zse pick` and `zse ls`:** the icon and the name, in 24-bit colour.
- **Claude's prompt bar:** `/color` has eight colours and no shades:
  ticket `yellow`, project `orange`, review `green`, review-doc `cyan`,
  explore `purple`, code `blue`; daily keeps the default. `zse-claude`
  sends `/color <c>` as the first prompt of a new conversation; a layout's
  own first prompt (review, review-doc, explore) follows once the pane
  shows "Session color set to". `--resume` keeps the colour.
- **`zse kill [--yes-safe] [NAME]`** — end the session. It asks first,
  then removes:
  - the `.claude/worktrees/<name>` worktree of the start directory's repo
    (review sessions: `pr-<n>`), only when removing it loses no work: no
    uncommitted changes, and no commits that are on no remote branch (a
    squash-merged PR whose branch is gone counts as safe when its merged
    head is the worktree's HEAD; review worktrees: only the uncommitted
    check). Otherwise it keeps the worktree, says why and goes on. On
    removal it unlocks, removes, prunes, and deletes Claude's default
    `worktree-<name>` branch (a `$ZSE_BRANCH_USER/<name>` branch stays). A
    worktree that another registered session uses stays.
  - the session's own Claude conversation
    (`~/.claude/projects/*/<conversation id>.jsonl`, its sub-agent folder,
    and the project folder when it is then empty). Other conversations
    stay; Claude Code removes them after `cleanupPeriodDays` (30).
  - the AWS side-car, the welcome sentinel, the review state and the
    registry entry, and the Zellij session (`zellij delete-session
    --force`, before the worktree and the transcript go).

  `--yes-safe` does not ask (the picker's `Ctrl-X` asks first), and refuses
  the current session and a busy or waiting session or one with running
  agents. Default NAME: the current session.
- **`zse restore [NAME...]`** — start the given (default: all) registered,
  stopped sessions in the background (`zellij attach --create-background`).
  It skips orphans, and sessions with an AWS profile (`assume` needs the
  YubiKey): for those it prints the command to start them. Use it after a
  crash or a reboot.
- **`zse restart --all | NAME...`** — stop the running sessions, then
  `zse restore` them, so they pick up a new layout after `just deploy`.
  Conversations, worktrees and registry entries stay. It skips the current
  session (stopping it would end the command too; run it from another
  session or outside Zellij). `--all` takes every running registered
  session except those with an AWS profile, which keep running; a named
  AWS session is stopped and restore prints its start command.
- **Start timeout:** a background start that does not finish in
  `ZSE_START_TIMEOUT` seconds (default 15) is stopped and tried once more. A
  zellij server that crashes at start leaves its client waiting for ever;
  now `restore` / `restart` mark the session `did not start`, go on, and
  print `zse restore NAME` and the path of `zellij.log` at the end.
- **Output:** in a terminal, messages get a coloured mark (`✓` ok, `›` info,
  `⚠` warning, `✗` error) and session names in bold. A single background
  start or stop shows a spinner. `restore` / `restart` of two or more
  sessions draw a panel that updates in place: one row per session (type
  icon and colour, step, time), the elapsed time and a progress bar.
  Messages printed while the panel runs follow below it. When the output
  is not a terminal, or with `NO_COLOR` or `ZSE_UI=plain`, the output is
  plain `zse: <text>` lines, as before.
- **`zse switch NAME`** — switch to NAME; restore it first if it is
  stopped. Inside Zellij it switches in place (`zellij action
  switch-session`), outside it attaches.
- **`zse migrate NAME... | --all [--force]`** — give sessions from before the
  name schema their new names: `PCS-123` → `tkt-PCS-123-<hint>`,
  `review-<repo>-pr<n>` → `rev-<repo>-<n>-<hint>`, `review-doc-…` → `doc-…`,
  project `<slug>` → `proj-<slug>`, explore `<slug>` → `exp-<slug>` (hints as
  for a new session). The worktree and branch stay, and `conv` keeps the
  conversation ID of the old name, so Claude resumes the same conversation.
  The registry file, AWS side-car and welcome sentinel are renamed. A running
  session is stopped (it asks; `--force` does not), renamed and restored;
  sessions with an AWS profile are not restored. Lost, as with `zse restart`:
  scrollback and pane state.

`stop`, `kill`, `switch` and `zse NAME` also accept a ticket ID or a project
/ explore slug for a session with the new names (`zse kill PCS-123`).

Options and names:

- `-l USE_CASE` — `code`, `project`, `ticket`, `review`, `review-doc`,
  `daily`, `explore`, `code-resume`. Default: the registered use case, else `$ZSE_LAYOUT`
  (devshells can bind a per-repo default), else `code`.
- `-a AWS_PROFILE` — start Zellij through the host's `assume` fn
  (`aws-vault exec <profile> -d 8h`, 2h for on-call write, with YubiKey
  TOTP on concinnity). Every pane inherits the credentials. If the session
  outlives them, panes silently use stale creds: on attach, `zse` reads a
  side-car at `~/.cache/zse/sessions/<name>.env` and warns when
  `AWS_SESSION_EXPIRATION` is within 15 min or past.
- `-t HINT` — the hint in a new session's name; skips Claude and the
  prompt. `-t ''` means no hint.
- `NAME` — default: `basename $PWD` (`zellij-<pid>` in a devshell that
  exports `name=nix-shell-env`). For `ticket`, the ticket ID; for `project`
  and `explore`, the slug; for
  `review`, a GitHub PR URL (`https://github.com/<owner>/<repo>/pull/<n>`):
  `zse` names the session `rev-<repo>-<n>-<hint>` and starts it in the
  local checkout at `~/github/<owner>/<repo>`, so the worktree lands in
  the right repo. The URL form is for drive-by reviews without a ticket.
  For `review-doc`, a Notion page URL or a GitHub PR URL (see
  [review-doc](#review-doc)).

zsh completion: verbs, `-l` use cases, and session names (running and
registered) for the positional NAME and for `stop` / `kill` / `restore` /
`switch`.

Deprecated aliases (they print a hint; removal in a later release):
`zsek` → `zse kill`, `zsek -k` → `zse stop`, `zss NAME` → `zse switch
NAME`, `zsep [NAME]` → `zse -l code-resume [NAME]`.

### Switching sessions quickly

1. **`Ctrl Space`** — a `shared` keybind that opens `zse pick` in a
   floating pane (it closes after the pick). One keystroke from any mode.
   Zellij's own session manager stays on `Ctrl o` → `w`.
2. **`zse switch <name>`** — in-place switch when you know the name;
   `<TAB>` completes it.
3. **`Ctrl o d` → `zse <name>`** — detach, then attach again. Use it when
   you want the parent shell back.

## AWS handling

`zse -a <profile>` is the single surface for binding an AWS profile to a
Zellij session. It calls through to the host's own `assume` fn (defined
on concinnity in `hosts/concinnity/home.nix`); `zse` never speaks AWS
protocols or edits `~/.aws/config` directly. `~/.aws/config` on
concinnity is generated by the `taktile-infra generate-aws-config`
workflow — do not modify it in this repo.

`assume` on concinnity accepts `assume <profile> [-- CMD ARGS...]`. With
`--`, it `aws-vault exec`s the command and exits (no interactive subshell);
without, it drops into the usual interactive subshell. `zse -a` uses the
first form, writes the per-session AWS side-car from inside the subshell,
then `exec`s `zellij`.

Side-car layout:

```
~/.cache/zse/sessions/<name>.env
    AWS_PROFILE=<profile>
    AWS_SESSION_EXPIRATION=<RFC3339>
```

`zse` reads this on every attach to a running session and warns if the
expiration is within 15 min or past. `zse kill` deletes the side-car; `zse` deletes a stale side-car on first
check if the session no longer exists.

## Related

- `home/modules/zellij.nix` — the module (layouts, helper packages, config).
- `home/modules/zse.zsh` — the `zse` CLI.
- `docs/SPEC.md` roadmap row 26 — Zellij as the chosen pattern for
  Claude Code session terminal management.
