# Zellij — Claude Code session terminal management

This is how the `nix-configs` repo organises Claude Code work in a single
Ghostty window. One Zellij session per Claude workflow, seven use-case layouts
(plus the `code-resume` variant) picked by use case.

## Use cases and layouts

Session names follow `<type>-<repo>-<id>-<hint>` (ASCII, at most 40 chars):

| Use case | Session name | Worktree | Branch |
|---|---|---|---|
| ticket | `tkt-<ID>-<hint>` | `.claude/worktrees/<ID>` | `<prefix>/<ID>` |
| review | `rev-<repo>-<n>-<hint>` | `.claude/worktrees/pr-<n>` | the PR's |
| review-doc | `doc-<title>-<id8>` (Notion) / `doc-<repo>-<n>` (PR) | PR: `pr-<n>` | — |
| project | `proj-<slug>` | — (repo root) | — |
| explore | `exp-<slug>` | `.claude/worktrees/<slug>` (repo store only) | `explore/<slug>` (repo store only) |
| shift | `shift-<ISO year>w<ISO week>` | — (`$ZSE_SHIFT_REPO`) | — |
| oncall | `oncall-<ISO year>w<ISO week>` | — (`$HOME`) | — |
| code | `<dir name>` | `.claude/worktrees/<name>` in a main checkout (#90) | none at the start (detached); Claude makes it |
| daily | `<dir name>` | — | — |

**Code sessions in a worktree (#90).** A new `code` session started in a repo's
main checkout (also the picker's weekly rows) does not work there: zse fetches
origin and creates `.claude/worktrees/<name>`, detached at `origin/<default>`,
and starts Claude in it. Claude makes the topic branch there (`git switch -c`).
So no session changes the branch or the files of the main checkout under other
sessions. A failed fetch stops the start. Started in a linked worktree or
outside git, or with `-r` (resume), the session starts where it is.
`zse kill` removes the worktree unless it has uncommitted changes or commits on
no remote branch. `ZSE_CODE_WORKTREE=off` turns this off.

`<repo>` is a short name: a map in `home/modules/zellij.nix` (`zseRepoShort`,
only `nix-configs` → `nix`) plus the work repos in the work file
(`ZSE_REPO_SHORT[repo]=…`), else a rule (drop `$ZSE_NAME_AFFIX-`, initials
for 3+ parts, else the first 8 chars). The **hint**
is up to 3 short words that remind you what the session is about. For a new
ticket, `zse` reads the Linear title (one `claude -p` call with Haiku through
the Linear connector, about 10 s); for a review, the PR title (`gh`) and asks
Haiku for the hint. In a terminal it shows the title and lets you edit the
hint (Enter accepts, empty = none); `-t HINT` skips both. Without Claude, a
rule makes the hint from the title.

The name is only a label. What a session is about lives in the registry as
**name keys** (`ticket`, `pr`, `owner`, `repo`, `slug`, `wt`, `url`, `title`,
`hint`, `conv`); the panes read them with `zse-meta KEY`. Sessions from before
the name schema (`ABC-123`, `review-<repo>-pr<n>`, `review-doc-…`, bare slugs)
keep working: `zse-meta` falls back to the old name parsing. `zse migrate`
gives them the new names.

| Use case | Layout file | Pane shape | Claude command |
|---|---|---|---|
| **code** (default) | `code.kdl` | claude · (shell · tig) · compact bar | `zse-claude --own` |
| **project** | `project.kdl` | tabs: project (claude · (shell · (git \| agents status))) + agents (full-screen) | project: `zse-claude --own`; agents: `claude agents --cwd <repo>` |
| **ticket** | `ticket.kdl` | claude · (shell · tig) · compact bar | `zse-claude --own --worktree <ID>` (`zse-meta wt`) |
| **review** | `review.kdl` | claude · (shell · CI) · compact bar (no tig) | `zse-claude --own --first-prompt "/review-plus:review <PR URL>"` (`zse-meta url`; review on first start; own conversation) |
| **review-doc** | `review-doc.kdl` | claude · shell · compact bar (no tig, no CI) | `zse-claude --own --first-prompt "/tktl-eng-delivery:review-doc <url>"` (`zse-meta url`; review on first start; own conversation) |
| **daily** | `daily.kdl` | claude · tasks (40 %) · compact bar | `zse-claude --own`; tasks pane runs `scripts/tasks-pane` |
| **explore** | `explore.kdl` | claude · (shell · exploration) · compact bar (no tig) | `zse-claude --own --first-prompt "/explore status <slug>" [--worktree <slug>]` |
| **shift** | `shift.kdl` | tabs: release (claude · (zse-release · tips · shell)), support (claude · (zse-sh · tips · shell)), incident (claude · (zse-inc · timeline · shell)), handover (claude · (zse-handover · notes shell)) | release: `zse-claude --own --first-prompt "/shift:rm-brief"`; support: the same with `ZSE_CONV_KEY=support` and `/shift:sh-brief`; incident: `ZSE_CONV_KEY=inc-<id>` and `/shift:incident-lead <id>`; handover: `ZSE_CONV_KEY=handover` |
| **oncall** | `oncall.kdl` | tabs: radar (claude 40 % · (zse-radar 70 % · shell)), incident (as in shift) | radar: `zse-claude --own --first-prompt "<read-only radar brief>"`; incident: as in shift |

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
session in a repo where a `code` session ran before picked up that
session's conversation. Old conversations stay reachable via `/resume`.

The `agents` tab in `project` runs `claude agents --cwd <repo>` — a
management view, not an interactive REPL.

Each claude pane also exports `ZSE_USE_CASE=<code|project|ticket|review|review-doc|daily|explore>`
(`code-resume` exports `code`) for zse's own scripts. The `project`, `ticket`,
`review` and `review-doc` panes also export `DELIVERY_SESSION=<use case>`, the
variable the `tktl-eng-delivery` plugin keys off (it replaces the three
earlier personal plugins `project`, `ticket` and `review`, which are off): its
`SessionStart` hook injects the project-session ground rules (a rules file and
a mode file) when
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
→ /tktl-eng-delivery:ticket-start ABC-13558 — prime ticket context (tktl-eng-delivery)
```

A sentinel at `~/.cache/zse/sessions/<name>.welcomed` suppresses the
banner on resume. `zse kill` deletes the sentinel so a reused session name
re-welcomes. `code` and `code-resume` have no banner — those shell panes
are plain zsh.

For `review`, the claude pane auto-sends `/review-plus:review <PR URL>` on
the first start (not on restore); the banner reports what's running and
that this is a local wrapper (SPEC roadmap #48). The
same holds for `explore` with `/explore status <slug>`. The tab is renamed to
`◆ <ID> <hint>`, `✓ <repo> PR #<n> <hint>`, `▲ <slug>`, `✦ <slug>`, `¶ <title>-<id8>` (the icons of
`zse pick`). For `ticket` and
`project`, the user invokes the kickoff command manually from the
banner's hint. A `project` session started with `--join LINK` sends
`/tktl-eng-delivery:project-join LINK` on its first start instead.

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

A long-running project session that dispatches ticket sub-sessions via
`claude agents`. Two explicit tabs:

- **project** (default focus): `zse-claude --own` from the repo root — the
  project's own conversation, independent of other sessions in the same
  repo and of agent sub-sessions.
  The git row on the right splits into git (left) and the **agents
  status pane (`zse-agents`)** (right): one line per Claude session under
  the repo root (state, name, `int` / `bg`, age, worktree), redrawn every
  5 s (`ZSE_AGENTS_INTERVAL`), the project session itself left out. Source is
  `claude agents --json --cwd <repo>` — Claude Code has no compact or
  embeddable agent view of its own. `q` quits; Enter restarts it.
- **agents**: full-screen `claude agents --cwd <repo>` for inspecting,
  attaching to, and dispatching sessions. `--cwd` keeps the list to
  sessions started under the repo root (including `.claude/worktrees/*`);
  other sessions in the same repo (e.g. a `code` session) also show.

The compact bar renders in both tabs via `default_tab_template` and shows
`project | agents` with the active tab highlighted. Switch tabs with
`Alt ←` / `Alt →`, or `Ctrl t` then `←` / `→` or `1`–`9`.

### ticket

A single standalone ticket (bug fix, ops task). `zse -l ticket <ID>` names
the session `tkt-<ID>-<hint>` and, before Zellij launches, creates the
worktree `.claude/worktrees/<ID>` with the `tktl-eng-delivery` plugin's
`scripts/worktree.sh`: it fetches origin, starts a new branch
`<delivery.branchPrefix>/<ID>` (e.g. `juliusblank/ABC-14446`) at
`origin/<default>` (never at the main checkout's HEAD), checks the result, and
warns about foreign commits on a reused branch. Without the plugin, `zse` does
the same itself on `$ZSE_BRANCH_USER/<ID>`. A failed fetch stops the start
(no stale base). The claude pane runs `zse-claude --own --worktree <ID>`,
which reuses the worktree and resumes the ticket's own conversation. Later,
`zse <ID>` (or `zse -l ticket <ID>`) finds the session by its ticket ID.

The session starts in the current git repo. Outside a git repo (for example
in `~`), zse takes the repo of the PRs or branches linked to the Linear
issue (from the same Claude call as the hint) and starts in
`~/github/<owner>/<repo>` (`ZSE_GITHUB_DIR`). When no linked repo is checked
out, it shows a list of the repos under `~/github` to pick one; without a
terminal it stops with an error. `-C DIR` sets the folder. A ticket session
never starts outside a git repo.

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
| new (you need to act) | you have not reviewed or commented yet, or there are new commits, or reviews / comments by others, since your last review or comment (PR comments by bots, such as the factory's status notes, CI or Linear, do not count; bot reviews do) | `☐` |
| submitted | your latest review comments or requests changes (or you only commented), nothing new since | `☑` |
| approved | your latest review approves, and since then nothing new or only comments (label `new comments`: shown, but no need to act) | `󰸞` (md-check_bold) |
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
`¶ <title>-<id8>` (Notion) or `¶ <repo>-<n>` (PR): the session name without
`doc-`. No tig and no CI pane.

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

For private explorations (`docs/SPEC.md` → *Explorations*): goal-first topics
worked in short iterations with the `/explore` user skill
(`new · iterate · status · close`; home-manager installs it from
`home/claude-skills/explore/` to `~/.claude/skills/explore/` on both hosts).
Start one with `zse -l explore <slug>`; the session is `exp-<slug>`.

**Store (row 82).** zse picks it once, when the session is new, and keeps it
in the registry (`store`):

- **repo store:** the start repo has `docs/explorations/` (this repo). zse
  pre-creates the worktree as below; the files go into that folder, with a
  roadmap row and a PR, as before.
- **local store:** any other start directory. No worktree and no branch; the
  session starts in the start directory, and the files go to
  `$ZSE_EXPLORE_DIR` (default `~/.config/zse/explorations/`: local, untracked,
  never in a repo). Set `ZSE_EXPLORE_DIR` in the work file to move it; zse
  exports it to the panes. The Claude sandbox and file permissions on
  concinnity cover only the default folder, so a moved store needs a grant in
  `hosts/concinnity/home.nix`.

The skill decides the store again on each run from its own start directory and
prints `store: <path>` first. A session registered before row 82 keeps its
worktree (repo store).

In the repo store, `zse` pre-creates the worktree
`.claude/worktrees/<slug>` on branch `explore/<slug>` from the fetched
`origin/<default>` (reused if it exists);
that branch is the exploration's PR branch. The claude pane works in the
worktree with its own conversation and sends `/explore status <slug>` on the
first start, so a new session opens with the goal, the current iteration, the
remaining budget and the next step. The right column holds the shell and the
**exploration pane** (`zse-explore`): `<slug>.md` of the session's store
(`docs/explorations/` of the worktree, or the local store), rendered by `bat`, cut to the pane height (header, brief and goal
stay in view), redrawn every `$ZSE_EXPLORE_INTERVAL` seconds (default 10);
`q` quits. For a new idea without a file yet, the pane shows a hint — run
`/explore new <idea>` in the claude pane. `zse kill <slug>` removes the
worktree but keeps the `explore/<slug>` branch; it never touches the local
store.

### shift

For the Release Manager (RM) and Support Hero (SH) week (`docs/SPEC.md` →
*zse: shift layout*, roadmap #55). `zse -l shift` starts or switches to the
session of the current ISO week, `shift-2026w49`, so the Claude conversation
lasts the whole week. It starts in `$ZSE_SHIFT_REPO` (the release repo, set
in the work file, for hotfix cherry-picks in the shell; `$HOME` when it is
not set or the checkout is missing). The picker shows it in its own
group, *shifts*, with the siren icon, and with the red bar while one of its
roles is yours.

**Roles.** One `claude -p` call with Haiku (incident.io `identity_show` and
`schedule_show` only) reads the current shifts of the support schedule
(`ZSE_REQ_SCHEDULE`) and the Release Manager schedule (`ZSE_RM_SCHEDULE`),
both incident.io schedule IDs from the work file, and writes
`~/.cache/zse/shift/roles.json`:
`{sh, rm, rm_name, sh_names, until}`. `sh` / `rm` are `null` when a schedule
has no current shift; unknown counts as yours. The lookup runs when the
session starts and from the release pane, at most once an hour. It reads
the schedules that are set (also the on-call schedule, see *oncall*);
without any ID there is no lookup (all roles count as yours). Without both
shift IDs, `zse-shift-cover request` / `list` print one line that says so.

**Tabs.**

| Tab | Left | Right |
|---|---|---|
| `release` | Claude, the session's own conversation; `/shift:rm-brief` on the first start | `zse-release` (55 %) · tips · shell |
| `support` | Claude with its own conversation (`ZSE_CONV_KEY=support`); `/shift:sh-brief` on the first start | `zse-sh` · tips · shell |
| `incident` | Claude with its own conversation per incident (`ZSE_CONV_KEY=inc-<id>`); `/shift:incident-lead <id>` on the first start | `zse-inc` (45 %) · timeline · shell |
| `handover` | Claude with its own conversation (`ZSE_CONV_KEY=handover`); `a` in `zse-handover` types `/shift:shift-handover` here | `zse-handover` (65 %) · the notes shell: creates `~/.local/state/zse/shift/<session>.md` |

When roles.json says that a role is not yours, the pane of that tab starts
with a dimmed `not your shift — <role>: <name>` line. The release dispatch
keys `c f R` (and `a` in `zse-sh`) stay bound but are locked: the key line
shows them dimmed with 🔒, and a press only shows `Not RM — RM now: <name>`
(`Not SH — SH now: <names>`).

**Handover.** `zse-handover` collects the facts of the week from the
files of the other panes, with no network call, into
`~/.local/state/zse/shift/<session>.handover-facts.md`: the incident
timelines `inc-<id>.md` with an entry in this week (and whether
`inc-<id>-postmortem.md` exists), the release scheduler runs of the week and
the open release problems (priority 1–3) from the release pane's cache,
open cover requests from `covers.json`, open SH requests and missed pages
from the support pane's cache (`~/.cache/zse/shift/sh/`, when it exists),
and the notes file. A missing source is one line in the facts. Keys:

| Key | What it does |
|---|---|
| `g` | drafts the post: one `claude -p` call (Sonnet, read-only tools) that runs `/shift:shift-handover --print <facts file>`; the text goes to `<session>.handover.md` |
| `c` | copies the draft to the clipboard (`pbcopy`) |
| `s` | after y/N, makes the draft a Slack draft in `ZSE_SHIFT_HANDOVER_CHANNEL` (`slack_send_message_draft` only; never a send). You send it yourself |
| `a` | types `/shift:shift-handover` into the tab's Claude pane (the interactive way) |
| `r`, `q` | reads the facts again; quits |

When roles.json says that you are neither RM nor SH, the pane starts with
the dimmed `not your shift` line and `g` / `s` are locked (🔒); `c` still
copies an old draft.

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

**Incident tab** (`zse-inc`, `home/modules/zse-inc.sh`). For the incident
lead; it works in any week's shift session, also outside your shift.

- **Which incident:** `zse shift incident ID` (for example `INC-123`)
  chooses it, `zse shift incident none` chooses none, `zse shift incident
  auto` goes back to the default, `zse shift incident` shows the choice. In
  the pane, `i` lists the open incidents you can see (yours as lead are
  marked) and takes a number, `a` (auto) or `n` (none). The default is the
  open incident where incident.io lists you as lead. With none, the pane
  shows a dimmed `no incident you lead` (`no incident chosen` after
  `none`). The choice is in `~/.cache/zse/shift/incident.choice`.
- **`zse-inc`** (top right): severity, status, lead / comms / ops, linked
  alerts, open actions, the read profile of an AWS account that the
  incident names (a hint), and the **update timer**: the time since the last
  status update against the interval of the severity
  (`ZSE_INC_UPDATE_MIN`), orange from 80 %, red from 100 %, with one macOS
  notification when it turns red. The tab name shows the incident, and
  `⚠ update` when the timer is red. Data: one `claude -p --model haiku`
  call with read-only incident.io tools (`incident_show`,
  `incident_update_list`, `action_list`) at most every 60 s while the
  incident is open; the open-incident list (`identity_show`,
  `incident_list`) at most every 5 min while nothing is chosen, and on `i`.
  Cache: `~/.cache/zse/shift/inc/`.
- **Keys:** `u` asks Claude to draft a status update (to the clipboard;
  nothing is posted), `t` adds a line to the timeline (you type it; it gets
  the UTC time), `o` opens the incident, `a` asks Claude (you type the
  question), `i` chooses the incident, `r` refreshes (on a resolved
  incident: drops it), `q` quits. Without a Claude pane, the prompt goes to
  the clipboard.
- **Claude** (left): its own conversation per incident, first prompt
  `/shift:incident-lead <id>` (the `shift` plugin of the personal
  marketplace). It drafts only: updates, next steps, timeline lines. It
  waits while there is no incident; when the incident changes, the old
  Claude is stopped and the new incident's conversation starts.
- **Timeline** (middle right): `~/.local/state/zse/shift/inc-<id>.md`
  (`<id>` without `INC-`). Claude and `t` append to it.
- **Shell** (bottom right): no AWS credentials; it prints the read profile
  hint. Run `assume PROFILE` by hand; for Claude, `zse aws <session>
  PROFILE` and `/mcp` reconnect.
- **Resolve:** when incident.io says resolved, `zse-inc` stops its calls
  and asks you to ask Claude for the post-mortem input: the skill writes
  `inc-<id>-postmortem.md` next to the timeline (facts, times, actions, no
  blame). `r` then drops the incident from the tab.

**`zse-release`** (`home/modules/zse-release.sh` and `.jq`), from `gh` only:
every 60 s on weekdays from the canary's hour to the cut-off, else every
5 min. The fetch runs in the background; the keys always respond. The
repos, workflows, release times and deploy windows come from the work file
(below); without the two release repos the pane shows one line that names
the missing values.

- **Clock:** UTC and the services time zone; on release days the tag time,
  the canary cron, the soak end (the canary run's end + the soak), the full
  cron and the cut-off with the time left; `manual` for a dispatched run.
  Then the deploy windows of the services repo and the infra repo, and the
  infra freeze. A dispatched scheduler run has no stage in its title: it
  counts as the canary until a canary succeeded that day, then as the full
  run.
- **Pipeline board:** the newest `github-pages` artifact of the pipeline
  repo (2 REST calls, download only when it changed, at most every 5 min;
  cache `~/.cache/zse/shift/pages/`): one line per stage of the released
  repo and the services repo with ref, age, waiting PRs and a deploy in
  progress; the prod workspace counts (`updated · deploying · failed ·
  excluded`). Then the infra repo (its deploy workflow: last green run,
  `n merges not applied`, latest failure) and the E2E PR (the E2E label,
  the last 36 h) with its QA check and check counts, and the services QA
  gate.
- **Pending QA:** when the QA check fails, the rows from its job log
  (`Commit not QAd: …`). When the log does not name the commits, the block
  says so, and `n` opens today's release page, whose URL the log has.
- **Problems,** by priority, then age; the top one also in the tab name
  (`release ⚠ …`):
  1. customer impact (red, blinking; no detector yet),
  2. today's release blocked before the cut-off (red): tag CI or layer
     upload, Lambda code storage, QA ticks, E2E PR checks or not merged
     before the next cron, a failed scheduler run, a halted fleet rollout,
     the full release not started an hour before the cut-off,
  3. an infra or control-plane deploy failed with no newer green run
     (orange); a priority-2 problem after the cut-off,
  4. stragglers after the rollout, a stuck stg module operation (yellow),
  5. information (grey).

  The failed job and step of a failed run are read once per run attempt
  (`gh run view --json jobs`), and its failed-job log sets the class by
  the signatures in `release/signatures.tsv` of the tips
  (`class<TAB>text`, a glob; the first match wins; for example "Code
  storage limit exceeded" → Lambda code storage).
- **Tips pane** (`zse-tips release`): `release/<class>.md` for the problem
  on the cursor (how it is detected, next steps, prior art, what not to
  do), from your tips in `~/.config/zse/tips` (`ZSE_TIPS_ROOT`); when that
  has no file for the class, from the repo's `home/modules/zse-tips`, which
  keeps only an example tip and an example signature list.
- **Keys:** `j`/`k` or arrows move the cursor; `c` canary and `f` full
  (`gh workflow run <scheduler workflow> -R <services repo> -f stage=…`;
  `f` refuses before the soak end and after the cut-off); `R` re-runs the
  failed jobs of the run on the cursor (`gh run rerun <id> --failed`), and
  asks a second time when that run already ran twice (no blind re-runs).
  `c f R` ask `y/N` first and work only when you are RM. `o` opens the
  problem's link (else the pipeline site), `n` today's release page (else
  the release database), `a` types a prompt about the problem into the
  release Claude pane (no pane found: the prompt goes to the clipboard),
  `r` refreshes, `q` quits. `v` requests cover; on a `Cover request from …`
  row (priority 2) `y` accepts and `d` declines; on your own request (grey,
  with its state) `x` cancels. The pane refreshes covers.json in the
  background every 5 min.
- **Status line:** the age of the gh and pages data (grey after 10 min);
  the board of a pages file older than 10 min is grey too.

**`zse-sh`** (`home/modules/zse-sh.sh` and `.jq`), the support pane: one
list, sorted by priority, then age. The data comes from read-only
`claude -p --model haiku` calls, each with only its tools, cached in
`~/.cache/zse/shift/sh/` (`<source>.json`, `<source>.error` after a failed
call; the old answer stays). incident.io every 60 s while you are SH (else
every 5 min), Slack and Linear every 5 min. Nothing is posted,
acknowledged or changed.

| Source | Tools | Rows |
|---|---|---|
| incident.io | `identity_show`, `escalation_list`, `incident_list`, `alert_list` | pages to you (`triggered`/`pending`), missed pages (`expired`, since Monday), open incidents of `ZSE_SH_INC_TEAMS`, firing Urgent alerts without an incident |
| Slack | `slack_search_public_and_private`, `slack_read_thread` | SH requests: the `ZSE_SH_SLACK_QUERIES` searches and `in:<ZSE_REQ_SH_CHANNEL>` since the day before Monday |
| Linear | `list_issues` | open tickets of `ZSE_SH_LINEAR_TEAM` (with sub-teams) and of the SLA view `ZSE_SH_LINEAR_VIEW` |
| requests view | none (its cache) | the picker's SH rows (PR review requests in the support channel during your shift) |

Rows and colours, top first:

1. pages: Urgent (`ZSE_SH_URGENT_RE`) bold red blinking; In-hours yellow
   blinking with the time left before it expires (`ZSE_SH_INHOURS_MIN`);
2. incidents (triage, active, paused): P0 bold red blinking, P1 red
   blinking, P2 red, triage without severity where you lead red, P3
   orange; a firing Urgent alert without an incident red, dim;
3. cover requests that ask you (red; `y`/`d`);
4. missed pages since Monday (yellow) until you open them with `o`;
5. open SH requests, oldest first: types `pr-review`, `access`, `aws`,
   `question`, `ops-alert` (a bot), from the text; yellow after 4 h, red
   after a day. A request is done with a `ZSE_SH_DONE_EMOJI` reaction or
   a thread reply from `ZSE_SH_TEAM_SLACK_IDS` (empty: anyone but the
   poster); done ones stay one day, grey, at the end;
6. triage: SLA breached (red), then high risk (orange); the count line
   above the list has the open tickets per `ZSE_SH_TRIAGE_LABELS` label;
7. grey: post-incident incidents, tickets in a review state, your own
   cover requests, a source whose last call failed.

The top row that is not grey is the tab name (`support ⚠ …`). A macOS
notification goes out once per item (`~/.cache/zse/shift/notified`) and
only while you are SH: pages, P0/P1 incidents, cover requests that ask
you, and SH requests younger than 2 h. The tips pane (`zse-tips
support`) shows `support/<class>.md`: `page`, `incident`, `alert`,
`missed-page`, `request`, `cover-request`, `cover-own`, `triage-<label>`
(`CI Flake` → `triage-ci-flake`); the repo keeps only
`home/modules/zse-tips/support/example.md`.

Keys: `j`/`k` or arrows move; `o` opens the row's link; `L` on an incident
row runs `zse shift incident <ID>` and switches to the `incident` tab (on
a failure: one line, no switch); `a` types a prompt about the row into the
support Claude pane (drafts only; locked when you are not SH); `v`, `y`,
`d`, `x` as in `zse-release`; `r` refreshes; `q` quits.

**Work values of the shift layout** (in the work file; neutral examples in
`home/modules/zse-work.example.zsh`):

| Variable | Default | What |
|---|---|---|
| `ZSE_REQ_SCHEDULE`, `ZSE_RM_SCHEDULE` | empty | incident.io schedule IDs: support, Release Manager |
| `ZSE_SHIFT_HANDOVER_CHANNEL` | `ZSE_REQ_SH_CHANNEL` | the Slack channel of the handover draft (`s` in `zse-handover`) |
| `ZSE_SHIFT_REPO` | empty (`$HOME`) | where the shift session starts |
| `ZSE_INC_UPDATE_MIN` | `default=60` | incident status update interval in minutes per severity (`sev1=30 sev2=60 sev3=120 default=120`; key: the severity name in lower case without spaces) |
| `ZSE_REL_WS_REPO`, `ZSE_REL_CP_REPO` | empty (required) | the released repo; the services repo (scheduler, E2E PR, fleet rollout) |
| `ZSE_REL_INFRA_REPO`, `ZSE_REL_PIPE_REPO` | empty (off) | the infra repo; the repo with the pipeline pages data |
| `ZSE_REL_PAGES_URL`, `ZSE_REL_NOTION_DB` | empty | fallback links of `o` and `n` |
| `ZSE_REL_WF_SCHEDULER`, `_TAG_CI`, `_FLEET`, `_QA_GATE`, `_CP`, `_INFRA` | empty (off) | workflow file names |
| `ZSE_REL_E2E_LABEL`, `ZSE_REL_QA_CHECK` | empty (off) | the E2E PR's label; the QA check on it |
| `ZSE_REL_DAYS` | `12345` | release days (ISO weekday digits) |
| `ZSE_REL_TAG_AT`, `_CANARY_AT`, `_FULL_AT`, `_CUTOFF` | `05:00`, `06:00`, `09:00`, `17:00` | release times (UTC) |
| `ZSE_REL_SOAK_MIN` | `60` | soak after the canary, minutes |
| `ZSE_REL_SVC_TZ`, `_SVC_HOURS`, `_SVC_FRI` | `UTC`, `09:00-17:00`, `09:00-17:00` | services deploy window: time zone, Mon–Thu, Friday (`closed`: none) |
| `ZSE_REL_INFRA_TZ`, `_INFRA_HOURS`, `_INFRA_FRI` | the same | infra deploy window |
| `ZSE_REL_FREEZE_FROM`, `ZSE_REL_FREEZE_TO` | empty (none) | infra freeze, inclusive dates |
| `ZSE_REQ_SH_CHANNEL` | empty | the support channel (also the requests view) |
| `ZSE_SH_SLACK_QUERIES` | empty | Slack searches for the SH requests, one per item: a user group as `<!subteam^<group ID>>` (sent as a keyword; the search tool has no user-group filter), else Slack search filters |
| `ZSE_SH_REQ_PAGES` | 10 | Result pages per Slack search (20 messages each), until the week start |
| `ZSE_SH_CLAUDE_TIMEOUT` | 600 | Seconds for one `claude -p` call of the support pane |
| `ZSE_SH_TEAM_SLACK_IDS`, `ZSE_SH_DONE_EMOJI` | empty, `white_check_mark` | a thread reply from these users or these reactions close a request |
| `ZSE_SH_INC_TEAMS` | empty (all) | incident.io team IDs for the incident rows |
| `ZSE_SH_ALERT_PRIORITY` | empty (off) | the alert priority ID of an Urgent alert |
| `ZSE_SH_URGENT_RE`, `ZSE_SH_INHOURS_MIN` | `urgent`, `5` | Urgent page urgency names; minutes before an In-hours page expires |
| `ZSE_SH_LINEAR_TEAM`, `ZSE_SH_LINEAR_VIEW` | empty (off), empty | the triage team; its SLA view |
| `ZSE_SH_TRIAGE_LABELS` | empty (all labels) | the labels of the triage count line |
| `ZSE_SH_POLL`, `ZSE_SH_POLL_INC` | `300`, `60` | refresh seconds: Slack and Linear; incident.io while you are SH |

Tests: `bash home/modules/zse_release_test.sh` (gh, zellij, open and
zse-shift-cover are stubs; nothing is dispatched; a test work file and
test tips), `bash
home/modules/zse_shift_cover_test.sh` (claude is a stub; time parsing with
`TZ=Europe/Paris`), `bash home/modules/zse_sh_test.sh` (claude, zellij,
open and osascript are stubs; a fake clock, a test work file and test
tips), `bash home/modules/zse_inc_test.sh` (claude, osascript,
zellij and open are stubs; a fake clock; the timer colours, the
notification, the timeline, the choice and the 60 s cache), `bash
home/modules/zse_handover_test.sh` (claude and the clipboard are stubs;
temp state, timeline files present and absent, roles none) and `zsh
home/modules/zse_test.zsh` (the roles parsing, `zse shift cover`, `zse
shift incident`).

### oncall

For the on-call week (`docs/SPEC.md` → *zse: on-call layout*, roadmap #80;
step 1: the radar with pages, incidents and firing alerts). `zse -l oncall`
starts or switches to the session of the current ISO week,
`oncall-2026w49`, in `$HOME`. The picker shows it in the *shifts* group
with the radar icon, and with the red bar while you are on call.

**On call.** The roles lookup of *shift* also reads the on-call schedule
(`ZSE_ONCALL_SCHEDULE`) and writes `oncall` (`true`, `false`, `null` =
unknown) and `oncall_until` (the end of your current on-call shift) to
`~/.cache/zse/shift/roles.json`. It runs when the session starts and from
the radar, at most once an hour. Not on call: the radar still works, it
refreshes every 5 min instead of 60 s, and the tab name says `radar (not on
call)`.

**Tabs.**

| Tab | Left | Right |
|---|---|---|
| `radar` | Claude, the session's own conversation (40 %); on the first start a read-only one-screen brief of the radar data | `zse-radar` (70 %) · shell |
| `incident` | the incident tab of *shift* (`zse-inc`, timeline, `/shift:incident-lead`); the choice (`~/.cache/zse/shift/incident.choice`) is shared with the shift session | |

**`zse-radar`** (`home/modules/zse-radar.sh`; it reuses the helpers of
`zse-inc.sh`). One list in three blocks, each sorted by urgency, then by
age (oldest first):

| Block | Content |
|---|---|
| PAGES | escalations to you of the last 12 h: not acknowledged first (bold red, blinking, with the wait time), acknowledged ones dimmed |
| INCIDENTS | open incidents (`ZSE_ONCALL_TEAMS`: only these teams) by severity (highest red, next orange, next yellow), with lead and age; an incident you are in (any role) first, bold red, with your role |
| FIRING | firing alerts grouped by source and title (`×n`), with priority and start; without an incident: `◆ … cooking` (amber); with one: grey `→ INC-…` |

- **Data:** one `claude -p --model haiku` call with only `identity_show`,
  `escalation_list`, `incident_list` and `alert_list`, every 60 s on call
  (or unknown), every 5 min otherwise, cached in
  `~/.cache/zse/oncall/radar.json`. A failed call keeps the old data, and
  the status line shows its age in red (`refresh failed`). Nothing writes
  to incident.io: acknowledge in the incident.io app.
- **Alerts** (at most once per item, `~/.cache/zse/oncall/notified`),
  through [`zse-notify`](#notifications--zse-notify): a new page gives an
  alert with a sound that stays until clicked; a new incident of the two
  highest severities a banner. A click switches to the on-call session.
  Pages and incidents always alert.
- **Tab name:** `radar ⚑ page 3m` (an open page and its wait), `radar 🔥
  INC-12` (an incident you are in, else one of the two highest
  severities), `radar ◆ 2 cooking`, or `radar`.
- **Keys:** `j`/`k` (or arrows) move, `o` opens the row, `L` makes the
  incident of the row (an incident, or a page's incident) the incident
  tab's incident and switches to that tab, `a` asks the radar's Claude
  about the row (no pane: the prompt goes to the clipboard), `r` refreshes,
  `q` quits.

Later steps: the change feed with the "changed just before" mark and the
health line (step 2); the automatic incident choice and muting of review
and request alerts while on call (step 3).

**Work values of the on-call layout:**

| Variable | Default | What |
|---|---|---|
| `ZSE_ONCALL_SCHEDULE` | empty (on call unknown) | incident.io on-call schedule ID |
| `ZSE_ONCALL_TEAMS` | empty (all teams) | incident.io team IDs (space separated) for the incidents block |

Tests: `bash home/modules/zse_radar_test.sh` (claude, zse-notify, zellij
and open are stubs; a fake clock; a test work file; block order and
colours, grouping, the cache interval on and off call, a failed call, one
alert per page, the tab name, `L`) and `zsh home/modules/zse_test.zsh`
(the on-call roles parsing).

## Notifications — `zse-notify`

All zse notifications go through one helper (roadmap #79, #80):

```
zse-notify [--sticky] [--sound] [--session NAME] --title TITLE --message MSG
```

- `--sticky`: an alert that stays until you click it. Without it: a banner
  that goes away after `ZSE_NOTIFY_BANNER_S` seconds (10).
- `--sound`: the default notification sound.
- `--session NAME`: a click on the notification runs `zse switch NAME` (in
  the Zellij session of the caller).
- The notification and the wait for the click run in the background:
  `zse-notify` returns at once.
- It uses `alerter` (concinnity only: `home/modules/alerter.nix`, the
  upstream release binary). A sticky alert closes after
  `ZSE_NOTIFY_STICKY_S` seconds (3600), because alerter 26.5 leaks memory
  while it waits.
- Without alerter, or when alerter fails: an `osascript` banner (no click
  action) and a line in the zse log (`zse log`).

**First alert (after the deploy):** alerter posts as **Terminal**. macOS
asks once whether Terminal may send notifications: click **Allow**. If you
missed the prompt: System Settings → Notifications → Terminal → turn on
*Allow notifications*. For alerts that stay on screen, set the style of
Terminal to **Persistent** (on older macOS: *Alerts*); with *Temporary*
(*Banners*) a sticky alert goes to Notification Center after a few
seconds. Test it with
`zse-notify --sticky --sound --title test --message hello`.

**Update alerter:** bump `version` and `hash` in `home/modules/alerter.nix`.
An `upstream-watch` issue reminds you every 30 days to check the releases
([upstream-watch.md](upstream-watch.md)).

Tests: `bash home/modules/zse_notify_test.sh` (alerter, osascript and zse
are stubs; a temp HOME and state dir; no real notification).

## CLI — `zse`

```
zse [-l USE_CASE] [-a AWS_PROFILE[,…]] [-t HINT] [-r ID] [-C DIR] [NAME]
                                            start NAME, or attach if it runs
zse [-l project] --join LINK [SLUG]         new project session that joins a running project
zse ls                                      list registered and running sessions
zse pick                                    pick a session with fzf (Ctrl Space)
zse color [--all | NAME]                    set Claude's colour in running sessions
zse stop [NAME | --all [--force]]           stop a session, keep it registered
zse kill [--yes-safe | --auto] [NAME]       end a session and clean up
zse done [--undo] [NAME] [REASON]           mark a session as done (Claude runs it)
zse restore [NAME...]                       start stopped sessions in the background
zse restart --all | NAME...                 stop running sessions, start them again
zse switch NAME                             switch to NAME (start it if stopped)
zse migrate NAME... | --all [--force]       give old-style sessions the new names
zse log [-f] [-n N]                         show the log (background searches, errors)
zse manual-report [--all]                   PRs reviewed by URL and why the picker missed them
zse aws [NAME [PROFILE...] | NAME none]     show or set a session's AWS profiles (AWS MCP)
zse stats [--days N] [--by use-case|session] [--json]
                                            memory and CPU per use case or session
zse agent tick                              one run of the background agent
zse help
zse-hib plan                                what automatic hibernation would do now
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
    ticket=ABC-123
    wt=ABC-123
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
  - Unknown → start a new session in `$PWD`. Inside Zellij, the new
    session starts in the background and `zse` switches to it.
  - An old EXITED session from before serialization was turned off is
    deleted first, so it does not come back with its old layout.
  - `-C DIR` (new sessions only): the start folder instead of the current
    one. A registered session keeps its own folder.
  - `-r ID` (new sessions only): the session resumes the existing Claude
    conversation ID (from `/status`, or `sessionId` in `claude agents
    --json`) instead of starting its own; zse stores it as `conv`. The
    conversation must have run in the session's start directory
    (`claude --resume` only finds conversations of the current directory;
    ticket / explore: the worktree), and no running Claude may have it
    open: quit it first. Example: `cd ~/github/acme/api
    && zse -t cache-ttl -r a669660c-… cache-ttl`.
  - `--join LINK` (new `project` sessions only; implies `-l project`): the
    session joins a running project of the delivery plugin. Its first prompt
    is `/tktl-eng-delivery:project-join LINK` (registry key `prompt`; sent on
    the first start only). LINK is a Linear project link or a slug. Without
    NAME, the slug comes from the link (`…/project/<slug>-<id>/…`, the ID
    dropped) or is LINK itself. Example: `cd ~/github/acme/api && zse --join
    https://linear.app/acme/project/cache-ttl-1a2b3c4d5e6f`.
- **`zse ls`** — every registered session, in a terminal as a box like
  the `zse restart` panel, at most 88 cells wide. Each row: a state mark
  (`●` running, `○` stopped, `✗` orphan, `?` untracked), the use-case icon,
  the name (dim when stopped or stale), the activity (running sessions) or
  the state, the status (the stale reason, else the review state), `aws`
  when the session has an AWS profile, and the place: the repo, or
  `<short repo>/<worktree>` for a worktree. The footer counts the states,
  the waiting and the busy sessions. Narrower than 79 cells, with a pipe,
  `NO_COLOR` or `ZSE_UI=plain`: the plain table with all columns (name, use
  case, state, activity, review, stale, AWS, full directory). States:
  `running`, `stopped`, `orphan` (start directory is gone; `zse kill` it),
  plus `untracked` (a live Zellij session that zse did not start) and
  `old-exited` (a serialized session from before the registry).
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
  yet), what is new since your review, most important first (`new
  commits`, `new review`, `new comments`), `re-review` (new commits
  after your approval or change request), `new comments` without bold
  and bar (approved, then only comments), `commented`,
  `chg requested`, `not posted`, `approved`, `merged`, `closed`. NEW (a
  review with something new) has three fixed slots, so the numbers line
  up: `󰜘` new commits, `󰆉` comments, `󰈈` reviews by others, since your
  last review; the header line has the legend. A row that needs you
  (`☐`) is bold as a whole. AUTHOR is the PR author's first name; a
  bot PR shows the person who asked for it in italics, with the
  robot after the name: `Alex 🤖` (from `requested by @…` in the PR
  footer; without it, `<ZSE_BOT_NAME> 🤖`). TICKET is the ticket ID (from the PR title or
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
  group, closed and merged ones last. `zse ls` shows it in its status column. Sessions are
  grouped by type, each group under a separator line (`reviews ───`):
  reviews, doc reviews, tickets, projects, explorations, code, daily, other
  (no registered use case). In a group, running sessions come first (busy,
  waiting, idle or Claude exited), then stopped ones; newest first. The list cycles: down on the last row goes to the first, up on
  the first to the last; the cursor skips the separators. Enter switches
  (`zse switch`: a stopped session starts first; Enter on a separator does
  nothing), `Ctrl-R` reloads, `Ctrl-L` opens the log (`zse log`) in
  `less` at its end, `Ctrl-X` kills the session on the row (it first
  refuses the current session and a busy one or one with running agents;
  else one confirmation line lists what goes and names a waiting or exited
  Claude, for example `kill tkt-SEC-3045-… (input needed): session,
  worktree, conversation (2.1M)? [y/N]`; then `zse kill --yes-safe`), the preview shows the session as labels on top (name, use case, PR, AWS profiles, hint), then its fields aligned (`~` for home, times as `today at 06:30`, the PR as a short link, the worktree), then the review, hibernation and stale lines below a rule.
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
    the reason and the check time. `zse ls` shows the reason in its status column.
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
    request the example-team (`team`; no drafts, no PRs by the PR bot or
    example-automation, updated in the last 7 days, 30 days for
    `ZSE_REQ_SQUAD` authors), and PR links from Slack
    (`dm`, `@` mentions, and SH requests in the support channel, `ZSE_REQ_SH_CHANNEL` (`sh`): only
    those sent during your support shifts, from incident.io, looked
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
    without a review session), `#` (GitHub asks the example-team; updated
    in the last 7 days, or 30 days (`ZSE_REQ_SQUAD_DAYS`) when the author is
    in `ZSE_REQ_SQUAD`, by default the `ZSE_REQ_BOT_OWNERS` people), the
    robot in grey (a bot PR that asks the example-team, shown only when one of
    `ZSE_REQ_BOT_OWNERS` (work file) is an assignee), the robot in the
    GitHub colour (`mine`: a bot PR assigned to you, updated in the last 7
    days, with or without a review request; a draft shows `draft ·` before
    its title; a direct request; the work file sets `ZSE_REQ_QUERY[mine]`). Rows
    sort by a score, the sum of their sources' weights (SH 32, Slack 16,
    Linear, GitHub and bot PRs for you 4, new commits 2, team 1): SH requests come first,
    then every row with Slack before every row without it, and inside each level more sources come
    first (Slack + GitHub before Slack only). Equal scores: oldest first.
    The columns, in the same order and colours as the sessions view:
    VIA (the source icons), PR (`infra#7812`, the repo part in the
    repo colour), AUTHOR (first name from GitHub; a bot PR: the
    person it is for, `Sam 🤖`), TICKET (in the repo colour), STATE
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
    line says per source whether it still searches, failed (the time and
    a short reason: `timeout`, `rate limit`, `auth`, `network`, else the
    first line of the error, for example `team ✗ failed 10:23 (rate
    limit)`), or how old its result is. The full error (stderr) is in
    the log: `Ctrl-L` or `zse log`. A source whose result is younger than
    `ZSE_REQ_MIN_AGE` seconds (20) is not searched again, so that a
    reload right after a search does not hit GitHub's search limit (30
    a minute, fewer in a burst). After a rate limit, zse plans one retry
    for when the limit resets (if within `ZSE_REQ_RETRY_MAX` seconds,
    120; the reason then says `rate limit, retry 10:24:05`) and searches
    that source not before it; `ZSE_REQ_RETRY=0` turns the retry off.
    When the Slack source has had no good run for `ZSE_REQ_SLACK_ALERT_H`
    hours (24; 0 = off) and its last run failed, the agent (`zse agent
    tick`) shows one banner per outage, `zse: Slack requests down`, with
    the reason.
    PRs that belong together stay together (both views): a stack (a PR
    based on another listed PR's branch) shows as one block, base first,
    the PRs above it indented with `├` / `└`; PRs with the same ticket ID
    (branch, title or body) form one block, with the ID in a TICKET column
    (sessions view: before the title). A block takes the place of its best
    row.
    When you type, the best match comes first (in both views).
    `Enter` starts the review session (`zse -l review <url>`); a PR that
    has a review session already is dim and `Enter` switches to it.
    **A PR that is not listed** (the search rules leave it out): paste its
    URL into the search field and press `Enter` (both views; `/files` or
    `#…` after the number is dropped). zse starts the review and records
    the PR with its GitHub data at that time (author, draft, review
    requests, assignees, labels, dates) in
    `~/.local/state/zse/manual-reviews.jsonl`. Seven days after the last
    check (`ZSE_MANUAL_DAYS`; before the first check: after the oldest
    recorded PR), the requests view shows a row `⚑ weekly: N PRs reviewed
    by URL …`; its preview is the report. `Enter` on it writes the report
    to `~/.cache/zse/requests/manual-report-<date>.md`, marks the check as
    done and opens a code session `code-nix-picker-rules-<date>` in
    nix-configs (`ZSE_MANUAL_REPO`) whose first prompt asks Claude to
    propose changes to the request rules (and wait for your go-ahead).
    **Weekly review-improver check** (#68): seven days after the last
    check of the `review-plus` improver
    (`~/.local/state/review-plus/last-check`, `ZSE_IMPROVER_DAYS`; never
    checked: at once), the requests view shows a row `⚑ weekly: review
    improver …` with the number of reviews recorded since then. `Enter`
    opens a code session `code-review-improver-<date>` in claude-skills
    (`ZSE_IMPROVER_REPO`) whose first prompt is `/review-plus:improve`
    (`--all` on the first run). It proposes changes to the review commands
    and writes `last-check` when it ends, so the row stays until a check
    has finished. `off` in `~/.config/review-plus/improver` hides the row.
    **Weekly friction triage** (#83): `zse-friction` collects failures
    and corrections from the transcripts of all Claude sessions (the zse
    agent scans once a day) and groups them. Seven days after the last
    triage (`~/.local/state/zse/friction/last-triage`,
    `ZSE_FRICTION_DAYS`; never triaged: at once), and when there are new
    or regressed groups with two events or more, the requests view shows
    a row `⚑ weekly: friction, N new / M regressed groups`. `Enter` opens
    a code session `code-friction-<date>` in nix-configs
    (`ZSE_FRICTION_REPO`) whose first prompt is `/friction`: one group at
    a time, its cause and a proposed fix (a PR only after your OK). The
    preview shows the top groups. `off` in `~/.config/zse/friction` hides
    the row. By hand: `zse-friction report`, `zse-friction show SIG`,
    `zse-friction set SIG fixed|wontfix|watch|new`.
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
  - the welcome sentinel, the review state and the
    registry entry, and the Zellij session (`zellij delete-session
    --force`, before the worktree and the transcript go).

  `--yes-safe` does not ask (the picker's `Ctrl-X` asks first), and refuses
  the current session and a busy session or one with running agents. A
  session that waits for input is killed (the picker's question names it);
  a Claude that hangs on exit (its pane shows `Resume this session with:`)
  counts as `exited`, not active. Default NAME: the current session.
- **`zse restore [NAME...]`** — start the given (default: all) registered,
  stopped sessions in the background (`zellij attach --create-background`).
  It skips orphans. Use it after a crash or a reboot.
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
- **`zse log [-f] [-n N]`** — the last N lines (default 50) of the zse
  log; `-f` follows it. The log is `ZSE_LOG` (default
  `~/.local/state/zse/zse.log`, mode 600). It has every CLI message
  (`✓ › ⚠ ✗`), and per request source a line for each search (rows and
  time, or the reason and the error output, at most 20 lines). One line
  per event: `2026-12-02T10:23:15+0100 ERROR req/team [4711] failed after
  0.1s: rate limit`, with the error output below it, indented with
  `  | `. `ZSE_LOG_LEVEL` (`debug`, `info` (default), `warn`, `error`) is
  the lowest level written; `debug` adds skipped and started searches.
  At 1 MB (`ZSE_LOG_MAX`) the log moves to `zse.log.1`.
- **`zse manual-report [--all]`** — the PRs reviewed by URL since the
  last weekly check (`--all`: every one) as Markdown: per PR its data and
  the rule that most likely left it out of the requests view (a draft, a
  bot PR whose assignees are not in `ZSE_REQ_BOT_OWNERS`, a team
  request with no update inside the window (`ZSE_REQ_DAYS`, or
  `ZSE_REQ_SQUAD_DAYS` for squad authors), a review request to another team
  only, no review request, or a failed search when a rule should have
  listed it).
- **`zse stats [--days N] [--by use-case|session] [--json]`** — memory
  and CPU of the zse sessions (roadmap #78, part 1), from the samples of
  the background agent (below). Default: the last 7 days, by use case.
  Columns: sessions, run time (samples × 5 min), average and peak RSS,
  average CPU; `--by session` adds the most MCP servers at one time. A
  use case's RSS and CPU are the sum over its sessions in each sample.
  The last rows: all sessions, and the system (share of samples with
  memory pressure `warn` / `critical`, lowest free memory, peak swap,
  average load). `--json` gives the same for scripts. Tokens and cost
  come in part 2. The Claude status line of each session shows its own
  latest values (see *Session resources in the status line*).
- **`zse agent tick`** — one run of the background agent. The launchd
  agent `zse-agent` (label `com.juliusblank.zse-agent`, concinnity) runs
  it every 5 min; you do not need to run it by hand. A run samples, for
  each running Zellij session, the process tree under its Zellij server
  (panes, Claude, Claude's MCP servers), summed as RSS (MiB) and CPU (%),
  and the system memory pressure, free memory, swap and load. It appends
  one JSON line to `~/.local/state/zse/metrics/res-<YYYY-MM>.jsonl` and
  removes files older than 6 months. Then, when a `zse-hib` command
  exists (automatic hibernation, roadmap #79), it runs the stale refresh
  and `zse-hib tick`. Every 30 min (`ZSE_CONFLICT_CHECK_S`, `0` = off)
  it also checks my open PRs for merge conflicts (roadmap #86): one
  GitHub search (`ZSE_CONFLICT_QUERY`), and one sticky alert for each PR
  that starts to conflict; a click opens the PR's zse session. One run at a time (a lock in
  `~/.local/state/zse/agent/`); a run longer than 60 s
  (`ZSE_AGENT_MAX`) is stopped; on battery below 20 %
  (`ZSE_AGENT_MIN_BATT`) a run does nothing. Problems go to `zse log`
  (area `agent`), launchd's own output to `~/Library/Logs/zse-agent.log`.
  Check that it runs: `launchctl print gui/$(id -u)/com.juliusblank.zse-agent`
  (`runs`, `last exit code`). No prompt or answer text is stored.
- **`zse-hib tick | plan`** — automatic hibernation (roadmap #79), see
  *Automatic hibernation* below. The agent runs `zse-hib tick`; `zse-hib
  plan` prints what a tick would decide now (no stop, no alert).
- **`zse migrate NAME... | --all [--force]`** — give sessions from before the
  name schema their new names: `ABC-123` → `tkt-ABC-123-<hint>`,
  `review-<repo>-pr<n>` → `rev-<repo>-<n>-<hint>`, `review-doc-…` → `doc-…`,
  project `<slug>` → `proj-<slug>`, explore `<slug>` → `exp-<slug>` (hints as
  for a new session). The worktree and branch stay, and `conv` keeps the
  conversation ID of the old name, so Claude resumes the same conversation.
  The registry file and welcome sentinel are renamed. A running
  session is stopped (it asks; `--force` does not), renamed and restored. Lost, as with `zse restart`:
  scrollback and pane state.

`stop`, `kill`, `switch` and `zse NAME` also accept a ticket ID or a project
/ explore slug for a session with the new names (`zse kill ABC-123`).

### Automatic hibernation

Sessions that do not need a running Claude stop by themselves (roadmap
#79). Stop means `zse stop`: the registry entry, the worktree and the
conversation stay, and Enter in the picker (or `zse NAME`) starts the
session again with its conversation. The agent kills a session only when
`ZSE_DONE_KILL_DAYS` is set (see *Done sessions* below; off by default). It
runs in the background agent (`zse-agent`, every 5 min) as `zse-hib tick`
(`home/modules/zse-hib.sh`), after the stale refresh.

**Rules** (the first rule that is due wins; the values are in the work
file, and `0` turns a rule off):

| Session | Condition | Stops after |
|---|---|---|
| review | my latest review approves, nothing new since | `ZSE_HIB_APPROVED_MIN` (60 min) |
| review | my latest review asks for changes, nothing new since | `ZSE_HIB_CHANGES_MIN` (240 min) |
| any | the session is done (see *Done sessions* below) | at once |
| ticket, project | the Linear issue or project is completed or canceled (a merged PR counts only when the Linear state cannot be read: a ticket can have more PRs and follow-up work) | at once |
| any | no client attached, Claude idle / exited / waiting for input / not running, no transcript write | `ZSE_HIB_IDLE_MIN` (480 min) |

The approval and change-request times come from the review pane's state
file (`base_at`, the time of my last review); a state file without it
counts from when the agent first saw the state. Idle counts from the
newest of the last start, the last transcript write and the last time the
agent saw a client attached.

**Started again:** when you start a session that the agent stopped, the
rule that stopped it does not stop it again while it runs; only another
rule (for example idle) can. The agent keeps this in its state (`woken`).

**Never stopped:** a session with a Zellij client attached (so also the
one the picker runs in), or when the clients cannot be read; a busy
Claude or running background agents; the `shift` and `oncall` sessions of
the current week; the sessions in `ZSE_HIB_KEEP` (names or globs, an
array in the work file).

**Modes** (`ZSE_HIBERNATE` in the work file):

- `dry` (the default): nothing stops. `zse log` gets one line per session
  and rule (`dry run: would stop rev-… (hib:approved): you approved 1h02m
  ago, nothing new since`), and the picker shows `⏾? approved` in STATUS
  (`⏾? chg requested`, `⏾? merged`, `⏾? done`, `⏾? canceled`). The idle
  rule gives no badge: STATE already says `idle`, and STATUS keeps what it
  would show without hibernation. The preview names every dry-run stop
  (`hibernation (dry run): would stop it: idle`).
- `on`: the agent stops the session, writes `hib_reason` and `hib_at` to
  the registry and a line to `zse log` (`stopped rev-… (hib:approved): …`).
  The picker shows `⏾ approved 1h` (the reason and the time since the
  stop). A start clears the two keys.
- `off`: no rules, no watch, no close row (the resource stats still run).

**Watching stopped sessions:** a stopped review has no review pane, so the
agent does its work: one GraphQL call per tick for all stopped reviews
(not yet merged or closed) and stopped tickets. A review gets the same
state file as the review pane (`~/.cache/zse/activity/<name>.pr`), so the
picker shows `pending`, `new commits`, `re-review` as for a running
session. News gives one macOS alert per event through `zse-notify`
(`--sticky --sound`; a click switches to the session, which starts it):

- review: new commits after my review, a new comment or review by someone
  else, a comment that mentions me, a new review request for me (shown as
  `re-review`); merged or closed gives a banner (no sound);
- ticket: a review on its PR by someone else, a failed check on its PR.

The first watch of a session only records what is there: news from before
the stop gives no alert. When the session runs again, its watch ends. The
picker's header starts with `⏾N news` (stopped sessions with news), a
stopped ticket with news shows it in STATUS (`⏾ CI failed`), and the
preview names the news. The watch also runs in `dry` mode: it stops
nothing.

**Close row:** a done session, or a review or ticket session whose PR
has been merged or closed, is listed after `ZSE_HIB_CLOSE_MIN` (120 min)
in a row at the top of the sessions view: `close: 4 sessions done (2
merged, 1 done, 1 closed) · Enter lists what goes`. Enter shows each session with what goes (the session,
the worktree when it is safe, the conversation: the rules of `zse kill`)
and asks one `y/N` for all; the current session and a busy one stay.
`Ctrl-x` on a single row works as before. The merge time comes from the
stale refresh (`gh_done_at` in `~/.cache/zse/stale/<name>`), which the
agent runs with a GitHub TTL of 5 min (`ZSE_HIB_GH_TTL`) while
hibernation is not `off`.

### Done sessions

A session is done (roadmap #93) when one of these is true; the picker
then shows it struck through with the reason, the agent stops it at once
(when no client is attached and Claude is not busy) and the close row
lists it:

- **The `done` marker.** `zse done [REASON]` in a zse session (or `zse
  done NAME [REASON]` outside one) writes `done_at` and `done_reason` (one
  line, at most 60 characters, default `finished`) to the registry; the
  picker shows `✓ done: <reason>`. Every zse session's Claude has a line
  in its system prompt that tells it to run `zse done "<reason>"` when the
  task is finished and nothing waits for you. The marker expires when the
  transcript is written more than `ZSE_DONE_GRACE_MIN` (10 min) after it,
  so a session you go on with is no longer done; the stale refresh then
  removes it. `zse done --undo [NAME]` removes it by hand.
- **A code session's merged PR.** A `code` session with its own worktree
  (#90) is done when every PR from the worktree's current branch is
  merged or closed (at least one), the worktree is safe to remove (the
  `zse kill` rules) and the transcript has had no writes for
  `ZSE_DONE_QUIET_MIN` (120 min). Shown as `✓ merged` / `⊘ closed`.
- **The rules of review, ticket and project sessions** (stale sessions,
  above). A ticket is done by its Linear state (completed or canceled).
  Its PRs are found by ticket ID: my PRs in any repo that name the ID in
  their branch, title or body; when none of them is open and at least one
  is merged, the picker shows `✓ merged`, but that counts as done only
  when the Linear state cannot be read. A ticket session whose start could
  not read the Linear title gets it at the next stale refresh.

**Automatic kill** (off): with `ZSE_DONE_KILL_DAYS` above 0 and
hibernation `on`, the agent runs `zse kill --auto` for a session that it
stopped at least that many days ago, that has not run since and that is
still done. `--auto` is `--yes-safe` that also refuses when the worktree
is not safe to remove: the session then stays, and the close row shows
it. Each kill goes to `zse log` and the hibernation metrics (`kill`).

**What the agent did:** `zse log` (area `hib`): stops, dry-run stops,
wakes, news, close offers, kills and errors; `zse-hib plan` for the decision of
each running session now (stop, keep and why, or the time until a rule is
due); `zse stats` ends with `hibernation: 4 stops (2.1 GB freed) · 1 wake
· 12 dry-run stops` (the memory is each session's RSS in the agent's last
sample before the stop; the events are in
`~/.local/state/zse/metrics/hib-<YYYY-MM>.jsonl`). The agent's own state is
`~/.local/state/zse/hib/state.json`, the picker's data `view.tsv` next to it.

**Turn it off:** `ZSE_HIBERNATE=off` in `~/.config/zse/work.zsh` (the next
tick reads it), or disable the agent (`custom.zse.agent.enable = false`)
and deploy.

Tests: `bash home/modules/zse_hib_test.sh` (a facts fixture with a fixed
clock; zse, gh and zse-notify are stubs) and the hibernation block of
`zsh home/modules/zse_test.zsh` (the facts with stubbed zellij and claude,
the picker rows, the close dialog).

Options and names:

- `-l USE_CASE` — `code`, `project`, `ticket`, `review`, `review-doc`,
  `daily`, `explore`, `code-resume`. Default: the registered use case, else `$ZSE_LAYOUT`
  (devshells can bind a per-repo default), else `code`.
- `-a AWS_PROFILE[,…]` — one or more profiles, comma-separated (#59, #63),
  stored in the registry (`aws_profile`, also `ZSE_AWS_PROFILES` in every
  pane). A `*.core-admin-read` profile goes to the AWS MCP (see
  `docs/usage/aws-mcp.md`). At most one write profile: a hint only, the MCP
  uses its read sibling. No pane gets AWS credentials at start; see
  [AWS handling](#aws-handling). `zse aws NAME PROFILE...` changes the list
  later (in the session: `/mcp` reconnect).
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

### Switching sessions quickly

1. **`Ctrl Space`** — a `shared` keybind that opens `zse pick` in a
   floating pane of 80% × 80%, centred (it closes after the pick). One
   keystroke from any mode.
   Zellij's own session manager stays on `Ctrl o` → `w`.
2. **`zse switch <name>`** — in-place switch when you know the name;
   `<TAB>` completes it.
3. **`Ctrl o d` → `zse <name>`** — detach, then attach again. Use it when
   you want the parent shell back.

### Work settings

The values of the organisation you work for are not in this repo: the
team, the PR bot, the support shift, the repo short names and colours, and
the release repos, workflows and windows of the shift layout.
zse sources them from an untracked work file, `~/.config/zse/work.zsh`
(`ZSE_WORK_CONFIG` changes the path), after its own defaults. The review
status pane (`zse-ci`) reads the bot and name values from the same file,
the shift panes (`zse-release`, `zse-shift-cover`, `zse-sh`, `zse-inc`) their
`ZSE_REL_*`, `ZSE_SH_*`, schedule and `ZSE_INC_UPDATE_MIN` values, the on-call radar
(`zse-radar`) `ZSE_ONCALL_TEAMS`. The hibernation values
(`ZSE_HIBERNATE`, `ZSE_HIB_*`) are read by zse and passed to `zse-hib`. Shift tips and log signatures are files in
`~/.config/zse/tips` (see *shift*).
[`home/modules/zse-work.example.zsh`](../../home/modules/zse-work.example.zsh)
lists every value with neutral examples; copy it and fill in yours.

**Copy in 1Password.** The file is not in the repo and not in a backup, so
a copy lives in 1Password: the Document `zse work.zsh (concinnity)` in the
private `Employee` vault. 1Password keeps its earlier versions. The copy
does not follow the file: update it after each change.

```sh
# Update the copy after a change to the file
op document edit "zse work.zsh (concinnity)" ~/.config/zse/work.zsh --vault Employee

# Check that the copy matches the file (no output: it matches)
op document get "zse work.zsh (concinnity)" --vault Employee | diff - ~/.config/zse/work.zsh

# Restore the file on a new machine
mkdir -p ~/.config/zse
op document get "zse work.zsh (concinnity)" --vault Employee --out-file ~/.config/zse/work.zsh

# Edit the file and the copy in one go
${EDITOR:-vi} ~/.config/zse/work.zsh && op document edit "zse work.zsh (concinnity)" ~/.config/zse/work.zsh --vault Employee
```

Without the file, zse works with these limits:

- the requests view has only `requested from you`, new commits, Slack DMs
  and mentions, and Linear (no `team`, `bot` or SH requests);
- bot PRs show the bot's login, not the person it is for;
- repos get a colour from the pool and the short-name rule, no fixed entry.
- the shift layout has no roles lookup and no cover requests (both roles
  count as yours), and its release pane only says which values are missing;
- the on-call radar does not know whether you are on call (unknown counts
  as on call).

## AWS handling

Roadmap #59 and #63. zse stores a session's AWS profiles; it never gives a
pane credentials:

- `zse` starts Zellij without `aws-vault` and clears the `AWS_*` credential
  variables, `AWS_VAULT` and `AWS_PROFILE` of the starting shell, so every
  session can start in the background, inside Zellij, and in `restore` /
  `restart`.
- **Claude** gets no AWS credentials (`zse-claude` clears them as well). It
  reaches AWS only through the read-only AWS MCP, which takes the profiles
  from the registry.
- **A shell pane** gets credentials only when you run `assume PROFILE` in it
  (no automatic `assume`, also not for the session's write profile).

**Status line (#75).** The line under each Claude prompt shows the
session's profile (from the registry, as the AWS MCP reads it) as a
AWS logo on AWS orange, then a badge, then the account ID, for example
`acme-dev · core-admin-read` `111122223333` for `acme-dev.core-admin-read`.
- Badge background, by account group: dev green, testing light yellow,
  preprod gold, prod red (`PROD`), platform purple (`PLATFORM`), unknown grey.
  The group comes from `ZSE_AWS_GROUPS` in the work file (`ERE=group` pairs,
  separated by `;`, for example `^(root|iam)$=platform; ^lab-=dev`), then
  `ZSE_AWS_PROD_RE`, then the account name (`-prod`, `-preprod`, `-testing`,
  `-dev`).
- Underline, by role: read none, write single, admin double.
- A shield marks accounts that are not for a default login: prod and
  platform, plus `ZSE_AWS_CAREFUL`, minus `ZSE_AWS_CAREFUL_EXCEPT`.
- With more profiles, the riskiest shows, then `+N`.
The region shows only when it differs from the home region (`AWS_REGION`,
else the `[default]` region, else the region of the profile's
`source_profile`). The values come from
`~/.aws/config`, cached per profile in `~/.cache/zse/aws-profile/`; no AWS
call. After `zse aws`, the line shows the new profiles at its next refresh;
the AWS MCP uses them only after `/mcp` reconnects. Tests:
`bash home/modules/zse_statusline_test.sh`.

**Session resources in the status line (#78, part 1b).** After the AWS
part (or alone, without a profile), the line shows what this zse session
uses now, from the newest sample of the background agent: `󰍛 1.4G · cpu 7%
· mcp 3` (RSS of the whole session, `640M` below 1 GiB; CPU; the number of
MCP servers, left out when 0). It is dim when normal; the memory turns
amber above `ZSE_MEM_WARN_MB` (1500) and red above `ZSE_MEM_HIGH_MB`
(3000); set both in the work file or the environment. The line reads only
the last line of `~/.local/state/zse/metrics/res-<YYYY-MM>.jsonl` (no `ps`).
It shows nothing outside Zellij, when the sample is older than 15 min (the
agent does not run), or when the session is not in the sample. The data
changes every 5 min.

**Proposed profiles (#65).** A new session without `-a` gets proposed
**read** profiles (never a write profile), at most `ZSE_AWS_RECOMMEND_MAX`
(3):

- from local rules in `~/.config/zse/aws-rules` (not in the repo), one per
  line, `KIND PATTERN PROFILE[,PROFILE…]`, globs, case-insensitive:

  ```
  # KIND  PATTERN             PROFILES
  repo    example-org/infra*  shared.core-admin-read
  team    PLT                 platform.core-admin-read
  path    terraform/dev/*     dev.core-admin-read
  ```

  A rule may name any profile of an account; zse uses the account's
  `*.core-admin-read` profile.
- from account names in the ticket title or the PR title, body and branch
  (whole words, 4 or more characters).

A terminal start outside Zellij asks `[Y]es / [n]o / [e]dit`; the picker and
starts inside Zellij apply the proposal and say so. The registry keeps the
reason (`aws_reason`, shown in the picker preview). A session that starts again keeps its
value; `zse aws NAME …` changes it.

`assume` on concinnity (`hosts/concinnity/home.nix`):

- `assume PROFILE` exports the profile's credentials into the current shell
  (`aws-vault export --format=export-env`, 8 h, 2 h for on-call write, YubiKey
  TOTP through `ykman`) and sets `AWS_VAULT` for the prompt. A second `assume`
  switches the profile in place; no subshell, so no nesting error.
- `unassume` clears them.
- `assume PROFILE -- CMD ARGS...` runs CMD in `aws-vault exec` (the old form).

**The credentials do not renew.** `aws-vault exec` renews them while its
subshell runs; exported variables are a fixed copy. At
`AWS_CREDENTIAL_EXPIRATION` every AWS call in that shell fails with an
expired-token error: run `assume PROFILE` again (no YubiKey touch while the
MFA session in 1Password is valid). The prompt (Starship `aws` module) shows
the profile and the time left. For long jobs use `assume PROFILE -- CMD`.
The credentials stay in the shell and its child processes until `unassume`
or the shell ends.

`~/.aws/config` on concinnity is generated by a work GitHub
workflow — do not modify it in this repo.

## Related

- `home/modules/zellij.nix` — the module (layouts, helper packages, config).
- `home/modules/zse.zsh` — the `zse` CLI.
- `docs/SPEC.md` roadmap row 26 — Zellij as the chosen pattern for
  Claude Code session terminal management.
