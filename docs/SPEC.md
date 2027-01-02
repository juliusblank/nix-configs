# Nix Config — Specification

> This is a living document. It serves as the single source of truth for what this
> repo manages, and as prompt context for AI-assisted development.

## Goals

- **Consistent tooling** across all personal machines (macOS + Linux)
- **Reproducible** — any machine can be (re)built from this repo
- **Simple** — minimal nix knowledge needed for day-to-day use
- **Secure** — secrets encrypted at rest (1Password, never in the repo); no long-lived cloud keys in CI (AWS through OIDC). CI holds exactly one long-lived secret, a scoped 1Password service-account token (`OP_SERVICE_ACCOUNT_TOKEN`), and reads the other CI secrets (GitHub PAT, cache signing key) through it at run time

## Repo Scope & Philosophy

This is a **monorepo for all personal system configuration and tooling**. When in doubt about whether something belongs here, the rule is: if it configures how you work, it belongs here.

**Lives in this repo:**
- System config (nix-darwin, NixOS, home-manager)
- Dotfiles and shell setup
- Infrastructure (AWS, GitHub, CI)
- Personal automation scripts and tooling (e.g. DJ toolchain, backup)
- Shared development conventions and AI assistant configuration

**Gets its own repo:**
- Project-specific code with its own lifecycle (apps, services, libraries)
- Things published as standalone open-source tools

**Exceptions** are fine when a tool's config is so tightly coupled to a specific project that it has no meaning outside of it. Default to keeping things here.

## Roadmap

The roadmap is the single backlog for this repo. It is reviewed periodically to stay aligned with inline planned notes throughout this spec and to adapt at a higher planning level. Inline notes provide the *why* and *how*; this list provides the *what* and *when*.

> **Review cadence:** revisit priorities whenever the list grows significantly, a major topic is completed, or the direction shifts.

### Active priorities

**Project conventions & structure** is a cross-cutting concern — improved continuously alongside all other work rather than as a discrete item.

Status: ✅ Done · 🚧 In progress · 📋 Planned · ⏳ Waiting (on others or a watched upstream) · 🔍 Exploring · 💡 Idea. Rows are sorted newest first; the number is a stable ID that other sections refer to.

| # | Status | Item | Notes |
|---|---|---|---|
| 97 | 🚧 In progress | luminosity: Home Assistant on a Raspberry Pi 4 | Exploration [`home-lighting`](explorations/home-lighting.md), pilot with one Hue lamp in the living room: scenes and daylight colour, local, without internet. New NixOS host `luminosity` (Pi 4, Ethernet): system from `nixos-26.05`, Home Assistant from `nixos-unstable` (26.05 is below the security release 2026.12.2). Spec in *luminosity: Home Assistant on a Raspberry Pi (roadmap #97)*. |
| 96 | 🚧 In progress | wohnzimmer: NixOS Spotify player on the living-room Pi | Exploration [`spotipy`](explorations/spotipy.md): Spotify Soloist (`services.soloist`, NixOS 26.11) with PipeWire on a Raspberry Pi 4 with Allo DigiOne Signature, instead of Volumio 3. Result: go (2026-12-30), plus a second player `kueche` (Zero 2 W). Open: automatic Soloist update (the build stops around 2027-03-29), firewall, volume jump to 100 %, deploy recipe. Spec in *wohnzimmer: NixOS Spotify player (roadmap #96)*. |
| 95 | 🚧 In progress | zse on placidity: personal sessions keep running while serenity is off (serenity, placidity) | Personal sessions are bare `claude` processes on serenity (seven, 23–26 days old, four in the `nix-configs` main checkout) and stop when it sleeps. New: zse runs on placidity for the user `claude` (home-manager for that user only), with repos under `/srv/claude/github`; `zsp` on serenity opens it over SSH; each session is in the Claude app by name (Remote Control). Sessions move by handoff (state in the PR, spec or exploration file), not by copying transcripts. zse's tests pass on Linux (checked 2026-12-28); fixes: `shasum` fallback, `ZSE_GITHUB_DIR` everywhere, macOS-only parts behind `isDarwin`, CI runs the tests on Linux. Phase 1 built (home-manager for `claude`, repo root, Linux fixes, CI job, signing key); next: deploy, the one-time steps in the placidity runbook, then phase 2 (`zsp`). Spec in *zse on placidity: sessions that keep running (roadmap #95)*. |
| 94 | 📋 Planned | zse: fix a PR conflict with one click (concinnity) | The #86 alert only says that a PR conflicts; a session for the PR or a new request to Claude must then do the rebase, and a PR without a zse session (for example one made on another machine) needs a session first. New: `zse fix-conflict <PR URL>` and a click on the alert start the fix. A PR with a zse session gets the fix prompt in its Claude pane; a PR without one gets a small `code` session `fix-<repo>-pr<n>` with a worktree on the PR's branch and the fix prompt as its first prompt. The prompt: backup branch, rebase, keep both sides where they do not overlap, push with a lease, ask on a design conflict, then `zse done` (#93). One alert per conflicting PR. Nothing runs without the click. Spec in *zse: fix a PR conflict with one click (roadmap #94)*. |
| 93 | 🚧 In progress | zse: done sessions stop and close by themselves (concinnity) | `code` sessions (also the picker's weekly rows), `daily` and `explore` sessions have no done rule, and the ticket rule finds no PR when the session starts in another worktree or repo. New: Claude marks a finished session with `zse done "<reason>"` (a line in every zse session's system prompt; a later transcript write removes the marker); a `code` session with its own worktree is also done when the worktree is safe, its branch's PRs are merged or closed and it is quiet for 2 h; the ticket PR lookup searches my PRs by ticket ID across repos. A done session stops at once (#79) and joins the close row (one y/N). Automatic kill after `ZSE_DONE_KILL_DAYS` exists but is off (`0`). Built; next: deploy. Spec and *As built* in *zse: done sessions stop and close by themselves (roadmap #93)*. |
| 92 | ✅ Done | Tailscale on serenity; tailnet settings in OpenTofu | placidity is in the tailnet (row 91), serenity is not, so `ssh jbl@placidity` works only at home. serenity gets nix-darwin `services.tailscale` (daemon from nixpkgs, CLI only, no menu bar app, no system extension); the tailnet's access rules, MagicDNS and placidity's tag and key expiry move into OpenTofu (`tailscale/tailscale` provider, OAuth client from 1Password). Device logins stay one-time steps. Spec in *Tailscale: serenity and the tailnet in OpenTofu (roadmap #92)*. Done (#372, 2026-12-20): all five *Done when* checks passed, including SSH from outside the home network (phone hotspot) and placidity blocked from serenity and the phone. Follow-up: #374 (DNS health warning). |
| 91 | 🚧 In progress | placidity: Mac mini (2014) as an always-on NixOS host for Claude Code | The Claude Code sessions run on serenity and stop when it sleeps or is off. New host `placidity` (Mac mini 2014, SSD, Ethernet only, headless) runs `claude remote-control` as a systemd service, so sessions can be started and driven from the phone at any time; zellij for interactive SSH work. Installed once with nixos-anywhere + disko from serenity, then deployed with `nixos-rebuild --target-host`. Minimal: no desktop, no docs, no home-manager. No secrets in the repo: the few runtime secrets are files under `/var/lib/secrets`, written from 1Password at install time. Installed and running (2026-12-20). *Done when* (1) SSH over the LAN and the tailnet and (2) a phone session that keeps running while serenity sleeps passed; open: (3) push message and restart after `systemctl kill claude-remote` (needs the `placidity ntfy` item), (4) start after a power cut. Spec in *placidity: NixOS homeserver (roadmap #91)*. |
| 90 | 🚧 In progress | zse: every session that works on code starts in its own worktree (concinnity) | A `code` session starts in the repo's main checkout. A Claude session there switched the main checkout to a new branch while I and other sessions used it (`git pull` failed with unstaged changes). Only `ticket`, `explore` and `review` sessions get a worktree today. New: a new `code` session (also the ones the picker's weekly rows start) gets a detached worktree `.claude/worktrees/<name>` at the fetched default branch, and Claude makes the topic branch there with `git switch -c`; `zse kill` removes the worktree when it is safe (#49 rules). Built; next: deploy. The global Claude rule "never switch or commit in the main checkout" (in `~/.claude/CLAUDE.md`, added 2026-12-18) stays for sessions zse did not start. Spec in *zse: code sessions in a worktree (roadmap #90)*. |
| 89 | 📋 Planned | zse: a ticket session started in the wrong repo moves to the ticket's repo (concinnity) | #85 covers only a start outside a git repo. A ticket session started inside a repo stays there, even when the ticket's work is in another repo, and Claude cannot change it from inside the session. New: zse always reads the ticket's repo (linked PRs; else a guess by the same Claude call, chosen from the local checkouts) and compares it with the current repo. A linked repo wins at once; a guess is offered first in a short list. `-C DIR` still wins over all. Spec in *zse: ticket session in the ticket's repo (roadmap #89)*. |
| 88 | 🚧 In progress | CI: macOS host builds only on `main`, input updates and on demand | GitHub has too few macOS arm64 runners: since November, jobs wait 5–10 min for a runner, and GitHub cancels a job that gets no runner in 15 min ("not acquired … even after multiple attempts"; [actions/runner-images#15291](https://github.com/actions/runner-images/issues/15291), no ETA). This hits `macos-15` and `macos-26` alike; 51 of our build jobs in Dec 8–18 were cancelled this way. A PR build mostly repeats the local `just build <host>` that every deploy needs. New: PRs build on macOS only when `flake.lock` or `flake.nix` changed, or with the label `ci:build`; every run with Nix changes gets a Linux job that evaluates both hosts. `main` always builds and fills the S3 cache. Built; next: `tofu apply` for the label, then the *Done when* checks. Spec in *CI: macOS builds on demand (roadmap #88)*. |
| 87 | 🚧 In progress | AWS: one MFA session cache item, and aws-mcp fails visibly (concinnity) | Built; next: deploy. `aws-mcp` timed out (`CONNECT_TIMEOUT`, 30 s) in every session with an AWS profile. Cause: `op-credential-process` read its 1Password cache with `op item get TITLE`; with two items of that title the lookup failed, read as "no cache", and created one more copy (44 in the vault). So every lookup called GetSessionToken. The proxy gets new credentials for each request, two at once at start, with the same TOTP code; AWS refused the second (AccessDenied), and the proxy hung. Fix: the script lists the cache items, uses the newest by ID, archives older copies, refreshes under a lock (one GetSessionToken for parallel callers), and stops with an error when `op` fails, never creates then. `aws-mcp` gets the credentials once before the proxy starts and exits with the error when that fails. The 43 copies are archived (done). Tests: `hosts/concinnity/op-credential-process_test.sh` (stubs only). |
| 86 | 🚧 In progress | zse: PR conflict check in the background agent (concinnity) | Built; next: deploy. A Claude cron job checked my open PRs for merge conflicts, but it ran only while its session was open, and it was deleted. The zse agent now does it: every 30 min one GitHub search for my open PRs, and one sticky alert (`zse-notify`) for each PR that starts to conflict; a click opens the PR's zse session. See *zse: PR conflict check (roadmap #86)*. |
| 85 | 🚧 In progress | zse: a ticket session starts in the ticket's repo (concinnity) | Built; next: deploy. A ticket session started outside a git repo (for example from `~`) started in that folder, and `claude --worktree` failed. Now zse finds the repo from the PRs linked to the Linear issue (the same Claude call as the hint) and starts in `~/github/<owner>/<repo>`; else it offers a list of the repos under `~/github` (fzf); without a terminal it stops with an error. New option `-C DIR` sets the start folder of a new session. A ticket session never starts outside a git repo. |
| 84 | 🚧 In progress | zse: picker preview with labels, aligned fields and readable times (concinnity) | Built; next: deploy. The preview of a session in `zse pick` is a plain `key: value` dump (full paths, ISO times, empty fields). New: a top line of coloured labels (name, use case, PR, AWS profile, hint), the other fields aligned behind dim dot leaders, `~` for the home folder, times as `today at 06:30`, a short clickable PR link, and the status lines (review, hibernation, stale) below a rule. Spec in *zse: picker preview* below. |
| 83 | 🚧 In progress | zse: friction collector and weekly triage (all Claude sessions) | Built; next: deploy, one day of scans, the first weekly triage. Collect what goes wrong in every Claude session (tool errors, sandbox denials, timeouts, retries, my corrections, Claude's own failure reports), group it by a signature, and triage the groups once a week: root cause, then one fix proposal at a time, as a PR to the repo that owns the cause. Collector: `zse-friction scan`, once a day from the #78 agent, no LLM, local only. Triage: a weekly picker row opens a session with the user skill `/friction`. Reuses the #68 weekly-row pattern and the proposal style of the shared `improve` command; does not replace them. Spec in *zse: friction collector and triage* below. |
| 82 | 🚧 In progress | Explorations: `/explore` as a user skill, work explorations outside the repo | `/explore` was a project skill, so a session started in another repo (for example `zse -l explore <slug>` in a work repo) had no `/explore` and dropped its arguments. The skill moves to a home-manager file (`~/.claude/skills/explore/`, both hosts), so every session has it. Where the files go: the start repo's `docs/explorations/` when that folder exists (this repo, private DJ topics: unchanged), else `ZSE_EXPLORE_DIR` (default `~/.config/zse/explorations/`, local, untracked). A work topic never lands in this public repo. `zse -l explore` outside such a repo makes no worktree. Built; next: deploy on both hosts and the *Done when* checks. Spec in *Explorations → User skill (roadmap #82)*. |
| 80 | 🚧 In progress | zse: `oncall` layout, a radar for the on-call engineer (concinnity) | Step 1: `zse -l oncall`, the on-call roles lookup (`ZSE_ONCALL_SCHEDULE`) and the radar tab (`zse-radar`: pages, incidents, firing alerts); next: change feed and health line, then automatic incident choice and muting. One `oncall` session per week, quiet by default: a radar tab with pages and escalations to you, firing alerts, open incidents of all teams and what changed in the last 2 h; the incident tab of #55 with the incident chosen automatically when you are paged into one or lead it; review and request alerts muted while you are on call. Spec in *zse: on-call layout* below. |
| 79 | 🚧 In progress | zse: automatic hibernation of sessions (concinnity) | Built (one PR): `zse-hib tick` (`home/modules/zse-hib.sh`, run by the #78 agent every 5 min) stops sessions that do not need a running Claude with `zse stop`: an approved review after 1 h, a review that waits for the author (changes requested, nothing new) after 4 h, a done ticket or project at once, an idle session (no client, no transcript write) after 8 h; never a session with a client, a busy Claude or agents, this week's shift / on-call session, or `ZSE_HIB_KEEP`. Stopped reviews and tickets are watched with one GraphQL call per tick (review state file as `zse-ci` writes it; one `zse-notify` alert per news event); a merged or closed PR gives a close row in the picker after 2 h (one y/N for all, the rules of `zse kill`; the agent never kills). `ZSE_HIBERNATE` = `dry` (default) / `on` / `off`; `zse-hib plan`; stops, wakes and dry-run stops in `zse stats`. `on` since 2026-12-21 (work file); the dry week was shortened after a check of `zse-hib plan`. Open: on-call muting (#80 step 3), the before / after dashboard (#78 part 2). Spec and *As built* in *zse: automatic hibernation* below. |
| 78 | 🚧 In progress | zse: `zse stats`, resource and token usage per session and use case (concinnity) | Part 1 (done): the launchd agent `zse-agent` runs `zse agent tick` every 5 min (lock, 60 s limit, nothing on battery below 20 %); each tick writes memory and CPU per zse session (whole process tree) and the system values to `~/.local/state/zse/metrics/res-<YYYY-MM>.jsonl` (6 months), then calls the #79 hook (`zse-hib tick` when it exists, after the stale refresh); `zse stats [--days N] [--by use-case|session] [--json]` shows them. Part 1b (done): the Claude Code status line of each zse session (row 75) ends with that session's own resources from the newest sample, `󰍛 1.4G · cpu 7% · mcp 3`; amber above `ZSE_MEM_WARN_MB` (1500), red above `ZSE_MEM_HIGH_MB` (3000); empty when the sample is older than 15 min, outside Zellij, or the session is not in the sample (one `tail -n 1` and one `jq`, no `ps`). Next: tokens and estimated cost per session and use case from the Claude transcripts; review and ticket times, cache hit rate; the HTML dashboard and the weekly line in the picker. Local only. Spec in *zse: usage and resource stats* below. |
| 77 | 💡 Idea | Rex instead of Zellij (concinnity) | Rex (superlogical.com/rex) is a terminal app on libghostty with its own multiplexer server: sessions survive client and server restarts, Claude Code resumes in place, programs report idle / working / blocked / done (OSC 7501) to tabs and the session picker, a `rex` CLI (sessions by label, split, send, capture, wait, JSON events), an iOS app, no telemetry, no account. **Against it today (2026-12-14):** 1.0.x preview since 2026-10 (public 2026-12-03), closed source, not in nixpkgs (vendor flake; Mac app in it not verified; Homebrew cask `rex-app`); it replaces Ghostty, not only Zellij; layouts are Lua (`init.lua`), not declarative; no per-session env vars; attach / switch, floating panes and restore after a reboot not verified; a daily update check that cannot be turned off on Mac; resume snapshots in plain text. **Effort:** zse is mostly multiplexer-agnostic (about 4,300 of 4,669 lines); about 1,000 lines are Zellij-specific: session calls (about 26 call sites), 8 layouts, config and 28 theme files, the `dump-screen` / `write-chars` first-prompt handoff, tab badges and names, `ZELLIJ_SESSION_NAME` (zse, aws-mcp, status line, plugin hooks), the `zellij` stubs in `zse_test.zsh`; plus Ghostty → rex config, Nix packaging, sandbox grants, justfile (`gc`, `deploy` restore) and docs. About 3–5 focused days plus a trial period. **Path:** (1) try the cask on concinnity next to Zellij for a week and check the open points; (2) a multiplexer layer in zse with Zellij behind it, and a zse-owned `ZSE_SESSION` instead of `ZELLIJ_SESSION_NAME`; (3) rex as a second backend behind a setting; `rex skill setup` writes a skill and a SessionStart hook into `~/.claude/settings.json`, so declare them in the Nix settings merge. Decide again about 2027-03. |
| 76 | 📋 Planned | CI roles: main and pull requests | The one OIDC role trusts every ref of the repo (`repo:<owner>/<repo>:*`) and can write IAM, so a workflow on any branch can change IAM. Split it in two: a main role for the apply and the cache push on `main`, and a PR role for `tofu plan` and the cache push on PRs, with no IAM write. Spec in *CI roles (roadmap #76)* below. |
| 75 | ✅ Done | Claude Code status line with the AWS profile of the session (concinnity) | The status line under each Claude prompt shows the AWS profile of the zse session: from the registry (`aws_profile`), as the AWS MCP reads it, else `ZSE_AWS_PROFILES` (set in every pane at start; the status-line command gets the environment of the Claude process). Fields, for `acme-dev.core-admin-read`: name `acme-dev` and role `core-admin-read` (split at the first dot), the account ID (from the profile's `role_arn` in `~/.aws/config`), the region (the profile's `region`; shown only when it differs from the home region: `AWS_REGION`, else the `[default]` region, else the region of the profile's `source_profile`). The line starts with the AWS logo (Nerd Font `nf-dev-aws`) on AWS orange `#ff9900` (text in squid ink `#232f3e`), then a badge with name and role. **Badge background = account group:** dev sage green `#7fa98a`, testing light yellow `#e9dc8c`, preprod gold `#d4a017`, prod red `#c83232` (label `PROD`), platform purple `#8a4fd0` (label `PLATFORM`: accounts such as root, IAM, security logging and the engineering platform), unknown grey. The groups follow the environment values of the company's AWS tagging standard (prod, preprod, testing, dev) plus a platform group; the group comes from rules in the work file first (`ZSE_AWS_GROUPS`: `ERE=group` pairs separated by `;`), then `ZSE_AWS_PROD_RE`, then general name rules in the code (`-prod[-N]`, `-preprod`/`-stg`/`-staging`, `-testing[-N]`/`-test`/`-int`, `-dev`/`-devcluster`/`-sandbox`); the public repo names no company account. **Underline = role:** read (`*-read`, `*reader`, `*.$ZSE_AWS_READ_SUFFIX`) none, write single, `admin` double (SGR `4:2`). **Careful mark:** a shield (`nf-md-shield_lock`, not a warning triangle) for accounts that are not for a default login: prod and platform, plus `ZSE_AWS_CAREFUL`, minus `ZSE_AWS_CAREFUL_EXCEPT` (for example a monitoring account where login is intended). The account ID and the region follow, dimmed. Several profiles: the one with the highest risk (group first, then role), then `+N`. `NO_COLOR` gives plain text. No profile: no AWS part. Read-only: no AWS call, no credentials; the values come from `~/.aws/config`, cached per profile in `~/.cache/zse/aws-profile/` and read again when the config file changes. Script `home/modules/zse-statusline.sh`, set as `statusLine` in the settings that `hosts/concinnity/home.nix` merges into `~/.claude/settings.json`; tests in `home/modules/zse_statusline_test.sh` with a fake `~/.aws/config` (no real account IDs in the public repo). See `docs/usage/zellij.md` (AWS handling). After `zse aws`, the line shows the new profile at its next refresh; the AWS MCP uses it only after `/mcp` reconnects. (2026-12-14: the time-left field is gone; it read the side-car that #63 removed, so it never showed.) |
| 74 | 🚧 In progress | Claude Desktop with the Archidekt MCP server (serenity) | For Magic deck building in Claude Desktop: the `claude` cask, the community server `command-tower-mcp` (Archidekt decks: create, list, read, update; Scryfall card search) packaged with Nix from a pinned commit, Archidekt credentials from 1Password at start, and the entry merged into `claude_desktop_config.json` at activation. Implemented (`home/modules/archidekt-mcp.nix`, `docs/usage/archidekt-mcp.md`); open: 1Password item, deploy, `list_decks` test. Spec in *Archidekt MCP for Claude Desktop* below. |
| 73 | ✅ Done | zse: requests view from the weekly picker-rule check (concinnity) | From the first weekly report (#61, 4 PRs reviewed by URL). (1) **Squad window:** a platform-team request (`team`) from an author in `ZSE_REQ_SQUAD` (default: the `ZSE_REQ_BOT_OWNERS` people) counts when it was updated in the last 30 days (`ZSE_REQ_SQUAD_DAYS`), not only 7; one infra PR waited 20 days with no activity. The team search reaches back 30 days (limit 200) and jq keeps older rows only for squad authors: 78 → 81 rows on 2026-12-11. (2) **`mine`:** a new source for the PR bot's PRs assigned to me (the work file sets `ZSE_REQ_QUERY[mine]`, for example `author:app/example-bot assignee:@me`, and adds `mine` to `ZSE_REQ_SOURCES`; updated in 7 days, drafts too, `draft ·` before the title), the robot icon in the GitHub colour, weight 4 (direct tier, like GitHub): 7 rows on 2026-12-11. (3) **Report:** `zse manual-report` names the window when a team request had no update inside it (`not updated for N days: older than the W-day window`), and a bot PR assigned to me as a `mine` miss. `ZSE_REQ_SQUAD` empty: the `ZSE_REQ_BOT_OWNERS` people, read when used (after the work file). No change for two PR-bot PRs for two people outside the squad: one-offs. |
| 72 | ✅ Done | zse: `zse ls` as a panel like `zse restart` | In a terminal, `zse ls` draws a box in the style of the restart panel, at most 88 cells wide, with fixed columns: state mark, use-case icon, name, activity or state, one status column (stale reason, else review state), `aws`, and a short place (repo, or `<short repo>/<worktree>`). A footer counts the states and the waiting and busy sessions. A pipe, `NO_COLOR`, `ZSE_UI=plain` or a terminal under 79 cells gets the old plain table. See `docs/usage/zellij.md`. |
| 71 | ✅ Done | zse: `--join LINK` for a project session that joins a running project | `zse [-l project] --join LINK [SLUG]` starts a new `project` session whose first prompt is `/tktl-eng-delivery:project-join LINK` (registry key `prompt`, sent on the first start only; the project pane reads it like the code pane). The slug comes from NAME, else from a Linear project URL without its ID, else LINK. `--join` on an existing session or with another layout is an error. The project banner names `project-join` as the alternative to `project-start`. Tests in `zse_test.zsh` (join …). |
| 70 | ✅ Done | zse: a Claude that hangs on exit is `exited`, not `input needed`; picker kill checks first (concinnity) | A Claude that quits but hangs on shutdown (seen with `--remote-control` and MCP children) keeps its last state in `claude agents`, so the picker showed `input needed` and `Ctrl-X` asked, then refused. A full activity load now checks the Claude pane of each busy / waiting session: when it ends with `Resume this session with:`, the state is `exited` (also in the cache), which is not active. `Ctrl-X` checks before it asks: the current session and a busy one (or one with running agents) are refused at once; a waiting or exited session is named in the question (`kill X (input needed): …? [y/N]`) and killed on `y`. |
| 69 | ✅ Done | zse: work values in an untracked work file (concinnity) | (review findings 1, 2, 19) — the repo stays public; the organisation values move out of the code into `~/.config/zse/work.zsh` (`ZSE_WORK_CONFIG`), which `zse.zsh` sources at its end and `zse-ci.sh` reads for the bot and name values: name affix, PR bot login and name, quiet automation logins, repo short names and colours, the `team` / `bot` request queries and labels, bot owners, the Linear search org, the SH channel and the incident.io schedule. Defaults are empty: without the file the `team`, `bot` and SH sources are off. `home/modules/zse-work.example.zsh` shows every value with neutral examples; tests use their own work file. Docs use neutral examples. Not in scope: the git history (a rewrite of main needs a force-push; the owner decides), plugin and marketplace names (Nix installs them), clone paths and the work email (git identity), The shift layout (row 55) reads its schedules, repos, workflows, release times and deploy windows from the same file, and its tips from `~/.config/zse/tips`. See `docs/usage/zellij.md` (Work settings). |
| 68 | ✅ Done | zse: weekly review-improver check (concinnity) | `review-plus` 0.3.0 (jbl-taktile/claude-skills#34) learns from the reviews: `/review-plus:review` records each review in `~/.local/state/review-plus/reviews.jsonl`, and `/review-plus:improve` scans the review transcripts, groups what I had to ask for or correct (for example "check the other PR yourself") into patterns, writes a local dashboard and proposes changes to the review commands. zse starts that check once a week, the same way as #61: the requests view shows a `weekly: review improver …` row when `~/.local/state/review-plus/last-check` is 7 days old (`ZSE_IMPROVER_DAYS`), or missing (first run: `--all`). The row counts the reviews recorded since then. Enter on it opens a code session in `ZSE_IMPROVER_REPO` (default `~/github/jbl-taktile/claude-skills`) with the first prompt `/review-plus:improve`; the same day, Enter switches to that session again. `/review-plus:improve` writes `last-check` when it ends, so the row stays until a check has finished. No row while `~/.config/review-plus/improver` says `off`. The preview shows the last report and the dashboard path. No launchd job: the picker works out when the check is due. Tests in `zse_test.zsh` (due / not due / off / first run). |
| 67 | 🔍 Exploring | Track prep standard (serenity) | Exploration [`track-prep`](explorations/track-prep.md) — my prep standard (beat grid, named cues for 64-bar loops) applied consistently and faster; test Mixed In Key cue import. |
| 66 | 🔍 Exploring | rekordbox tag scheme (serenity) | Exploration [`rekordbox-tagging`](explorations/rekordbox-tagging.md) — own tag scheme v1 for set building and at the decks, a simpler playlist structure, prep and smart playlists. |
| 65 | ✅ Done | zse: recommend AWS read profiles for a new session (concinnity) | Today zse never looks up profiles: they come only from `-a`, the registry or `zse aws`. For a new session without `-a`, zse proposes **read** profiles from local rules (repo, ticket team, PR paths) and from account names in the ticket or PR text; never a write profile. Foreground: a one-key question; background and picker: the proposal is applied and shown, `zse aws NAME none` clears it. Spec in *zse: AWS profile recommendation* below. |
| 64 | ✅ Done | AWS MCP: a proxy only in sessions with AWS profiles (concinnity) | Each Claude session starts its own `aws-mcp`, and each proxy runs `op-credential-process`, so one restart of all sessions asked 1Password once per session (each proxy is a new process tree without a terminal). Now `aws-mcp` starts the proxy only when the session has profiles (the zse registry's `aws_profile`, `ZSE_AWS_PROFILES`, or `AWS_PROFILE`); otherwise it runs `aws-mcp-idle`, a stdio MCP server with no tools whose instructions tell the model to ask for `zse aws NAME PROFILE` and a reconnect in `/mcp`. Considered and rejected: one shared proxy for all sessions (`mcp-proxy-for-aws` speaks only stdio; a bridge to a local HTTP port would give any local process AWS read access without a prompt and lose the session's default profile); caching the MFA session in the Keychain (those credentials can also assume write roles). See `docs/usage/aws-mcp.md`. |
| 63 | ✅ Done | AWS credentials only in shell panes; `assume` switches the profile in place (concinnity) | `zse -a` no longer runs Zellij inside `aws-vault exec`: zse only records the profiles in the registry, and `zse` clears the starting shell's `AWS_*` credentials, `AWS_VAULT` and `AWS_PROFILE` for every pane, and `zse-claude` clears them again (Claude reaches AWS only through the read-only AWS MCP, row 59). `assume <profile>` exports the credentials into the current shell (`aws-vault export --format=export-env`, no subshell), so a second `assume` switches the profile and the nesting error (`running in an existing aws-vault subshell`) goes away; `unassume` clears them. **Caveat:** exported credentials do not renew (unlike `aws-vault exec`); they stop working at expiry (8 h, 2 h for on-call write), the prompt shows the expiry, and you run `assume` again. Decided: no automatic `assume` of a write profile; a shell pane gets credentials only when the person runs `assume`. Spec in *AWS credentials only in shell panes* below. |
| 62 | ✅ Done | Diagrams in Claude Code: headless Chrome and node | `google-chrome` and `nodejs_22` in the concinnity `home.packages`, `CHROME_PATH` (zsh session variable) set to the Nix store Chrome binary. Reason: the `tktl-eng-render-diagram` skill (SVG / HTML → PNG for PRs, Slack, Notion) needs a Chromium and node 22+; neither was on the machine, so a review session could not render a diagram. nixpkgs `chromium` is Linux-only; `google-chrome` builds for aarch64-darwin (unfree is allowed). Tested: the skill's `render-diagram.sh` renders a PNG inside the Claude Code sandbox, so no sandbox exclusion is needed (unlike draw.io, row 33). Side effect on GC: a started Chrome bundle gets the `com.apple.macl` mark, and macOS App Management then blocks its delete for the Nix daemon and for a zellij pane; `just gc` therefore runs only outside zellij and collects the store as root (`docs/usage/nix-system.md`). Side effect: `node` is on the global PATH, so the `tktl-eng-frontend` hooks would work again; the plugin stays `false` (row 43) until it is turned on. |
| 61 | ✅ Done | zse: review a PR by URL; weekly check of the picker rules | In the picker, a pasted PR URL + Enter starts its review even when the requests view does not list it. zse records the PR and its GitHub data at that time (author, draft, review requests, assignees, labels, dates; which sources listed it) in `~/.local/state/zse/manual-reviews.jsonl`. `zse manual-report [--all]` gives per PR the rule that most likely left it out. Once a week (7 days after the last check) the requests view shows a `weekly: N PRs …` row; Enter writes the report, marks the check as done and opens a code session in nix-configs whose first prompt (registry key `prompt`, sent by `zse-claude --first-prompt`) asks Claude to propose rule changes and wait for a go-ahead. No launchd job: the picker computes the due check itself, so a laptop that sleeps on the day misses nothing |
| 60 | ✅ Done | zse: request errors you can read; a log | A failed request source keeps the reason (`timeout`, `rate limit`, `auth`, `network`, else the first line of stderr) in `<source>.error` and shows it in the status line (`team ✗ failed 10:23 (rate limit)`); stderr goes to a log instead of `/dev/null`. One log for zse and its background jobs, `~/.local/state/zse/zse.log` (`ZSE_LOG`, mode 600, levels by `ZSE_LOG_LEVEL`, one old file at 1 MB): every CLI message, each search with rows and time or the reason and stderr, failed PR-detail and shift lookups. `zse log [-f] [-n N]` and `Ctrl-L` in the picker show it. No search while a source's result is younger than 20 s (`ZSE_REQ_MIN_AGE`); after a rate limit one retry when the limit resets (within 120 s) |
| 59 | ✅ Done | AWS MCP: read-only profiles from the context; AWS links in Firefox (concinnity) | (PR 1: `aws-mcp` proxy wrapper and config, done; setup in Nix: the activation registers the server with Claude Code, the base profile's line is built from a local one-line item file `~/.config/aws-mcp/credential-item` (`op://<vault>/<item>`, not in the repo) plus the `mfa_serial` from `~/.aws/config`, the old credential-process file stays as an override; PR 2: zse profiles — `zse -a` takes a comma-separated list, read profiles need no `assume`, `zse aws NAME PROFILE...`, the wrapper reads the registry, zse-claude adds the `aws_profile` hint; PR 3: Finicky — cask, `home/modules/finicky.nix`, `finicky-config` writes `~/.finicky.js` with a role → profile map from `~/.aws/config` (at activation; by hand after it changes)) — the AWS MCP Server runs through `mcp-proxy-for-aws` (SigV4) instead of OAuth; only `*.core-admin-read` profiles; since 2026-12-14 the proxy runs without `--read-only` (the flag hid `run_script`), so the read roles alone keep it read-only; the session's profiles first, the model names `aws_profile` per call and asks when the account is unclear; Finicky sends all AWS links to Firefox (a container per profile), everything else to Dia. **Follow-up:** outside this repo, `/ticket-start` (taktile-skills) proposes profiles; manual step: make Finicky the default browser. Spec in *AWS MCP: read-only profiles from the context* below. |
| 58 | ✅ Done | zse: requests view like the sessions view; NEW column; review wait | Sessions view: STATUS holds only the state word (13 cells); a NEW column with three fixed slots (Nerd Material `󰜘` commits, `󰆉` comments, `󰈈` reviews by others since my last review; `zse-ci` writes `commits`, `comments`, `reviews`); AGE of a review is the author's wait (`wait_since` from `zse-ci`: PR creation before my first review, else the first push / comment / review after it; reset by my next review or comment, `—` while nothing is new); TITLE at most `ZSE_TITLE_PCT` % (40); a bot PR shows `Sam 🤖` (robot after the name); header legend for NEW and AGE. Requests view, same order and colours: VIA, PR (repo part in the repo colour), AUTHOR (first name from GitHub; bot PR: the person it is for + 🤖), TICKET (repo colour), STATE (`↪ session · <state>`, `☑ reviewed 4d ago`; replaces the `→ … (Enter switches)` note), WAIT (since the request or the first push after my review; a local review marker resets it), AGE (PR age, dim), TITLE; rows grouped by tier under separators with counts (a stack or ticket group stays with its first PR); `_z_req_prinfo` reads author name, assignee, creation time, my reviews and commits in the same GraphQL call. Repo colours muted (`ZSE_REPO_COLOR`, others from `ZSE_REPO_COLOR_POOL` by hash). A test checks that every row's TITLE starts at the header's TITLE column in both views (emoji author, NEW glyphs). See `docs/usage/zellij.md`. |
| 57 | ✅ Done | zse: CLI output and a start timeout | Coloured messages (`_z_ok`, `_z_info`, `_z_warn`, `_z_err`: `✓ › ⚠ ✗`, names in bold), a spinner for one background start or stop, and a panel for `restore` / `restart` of two or more sessions (one row per session with type icon, step and time; elapsed time; progress bar; redrawn in place every 0.1 s; messages follow below it). Plain `zse: <text>` when the output is not a terminal, or with `NO_COLOR` / `ZSE_UI=plain`. A background start that does not finish in `ZSE_START_TIMEOUT` s (15) is stopped and tried once more; then `did not start`, the next session goes on, and the end names `zse restore NAME` and `zellij.log` (a zellij server that panicked at start left `zse restart --all` hanging). See `docs/usage/zellij.md`. |
| 56 | ✅ Done | zse: sessions view columns, short status, attention shading | A short fixed-width STATUS (`pending`, `+2  | +1 `, `re-review`, `chg requested`); AUTHOR and TICKET get their own columns; a bar and bold text show rows that need you (amber, SH red), not a background; repo colours as text; done rows grey and readable; a brighter current row instead of the underline; the age turns red over time. Spec in *zse: sessions view columns, short status and attention shading* below. |
| 55 | 🚧 In progress | zse: shift layout for Release Manager and Support Hero | PR 1 (#269): layout, roles, release tab. Step 2: the `incident` tab (`zse-inc`, update timer, timeline file, `zse shift incident`, the `/shift:incident-lead` skill); Step 4 (handover): `zse-handover` pane (week facts from the panes' files, draft by `claude -p`, copy, Slack draft). Step 3: the `support` tab's `zse-sh` pane (pages, incidents, SH requests, triage with SLA, notifications, `L` to the incident tab). Briefs: the `shift` plugin of the personal skills repo. One `shift` session per week. `release` tab: release clock, a live pipeline board (the pipeline repo's pages data, the infra repo), a prioritised problem list, tips with prior art, dispatch keys after a confirmation. `support` tab: pages, incidents by priority, SH requests from all channels, triage with SLA, tips, macOS notifications. `incident` tab: lead an incident (status, update timer, drafts, timeline). `handover` tab: a Slack draft. A tab for a role you do not have this week is dimmed. Spec in *zse: shift layout for Release Manager and Support Hero* below. |
| 54 | ✅ Done | zse: sessions view layout: action icons, clear wording, activity icons | The first column says whether you need to act; STATUS moves left of SESSION; clear words for what is new; activity as icons next to STATE (`input needed`); bot PRs show the requester; a red stop sign for stopped sessions. Spec in *zse: sessions view layout* below. |
| 53 | ✅ Done | zse: fast pickers, list first, then complete; bot PRs of my team | The sessions view shows in under 0.3 s from cached data and completes itself in the background; fewer subshells in both views; bot PRs that ask example-team for review show when a chosen person is the assignee. Spec in *zse: picker speed and bot PRs* below. |
| 52 | ✅ Done | zse: status icons, SH and stopped sessions in the sessions view | A status icon per row (PR, Linear issue, Linear project), the use-case icon in the section heading, SH review sessions with a red bar and first in *reviews*, the SH age colors, a stop icon and dim rows for stopped sessions, grey status icons for stale rows; muted icon colors for dimmed rows in the requests view. Spec in *zse: status icons and SH in the sessions view* below. |
| 51 | ✅ Done | zse: colors in the requests view | Icon colors per source, a color bar per priority tier, age colors for SH, counts per tier in the status line, bold titles for SH and DM/`@`. Spec in *zse: review requests in the picker* (*Colors*) below. |
| 50 | ✅ Done | zse: SH requests as a source of their own | SH requests (the support channel `ZSE_REQ_SH_CHANNEL`, in your shift) get their own group `sh`, icon (siren) and the highest weight (32), so that they are easy to see in the requests view; the shifts are read at most once an hour, not once a day. Spec in *zse: review requests in the picker* below. |
| 49 | ✅ Done | zse: stale sessions, kill from the picker, conversation cleanup | PR 1 (`zse kill` worktree guard and conversation cleanup, `--yes-safe`, `Ctrl-x`) in #248; PR 2 (stale rules, display) in #249. Spec in *zse: stale sessions and kill from the picker* below. `zse pick` marks sessions whose work is done (PR merged / closed or approved with nothing new, ticket or project done) with strikethrough and a reason, and `Ctrl-x` kills the selected session; `zse kill` also removes the session's own Claude conversation and only removes a worktree that is safe to remove. `Alt-x` (kill all stale sessions) is dropped: one `Ctrl-x` per session is enough for now. |
| 48 | 🚧 In progress | Review flow: diagram, interview, summary | (local test) — `review-plus` in `jbl-personal` (jbl-taktile/claude-skills#24): `/review-plus:review` runs `/tktl-eng-delivery:review`, shows a very short PR summary with context (what and why, author, base, ticket, size, CI, other reviews; jbl-taktile/claude-skills#26, 0.1.2), offers a high-level diagram when it helps and draws it only on request (`deploy-on-aws:aws-architecture-diagram` for infrastructure, `tktl-eng:tktl-eng-render-diagram` for structure / flow; PNG opened in Preview, `file://` link, files in `~/.cache/review-plus/`), interviews one finding at a time (keep / edit / discard / stop), and ends with a summary, a suggested review state and an OK before one GitHub review is posted. Re-review: new findings only; redraw only when the structure changed. The zse review layout sends it (`reviewCommand` in `home/modules/zellij.nix`); the review banner says that a local wrapper runs. **Open decision:** move it into `tktl-eng-delivery:review` (taktile-skills) or drop it, after some weeks of use (a todo in daily-tasks). |
| 47 | ✅ Done | zse: review requests in the picker | view, GitHub and Slack sources and the SH shift filter in #232; `Tab` (not `Ctrl-T`, which Zellij keeps for tab mode) switches the view. a second view in `zse pick` (`Tab`) lists open review requests from GitHub (you, example-team) and Slack (DMs, mentions, the support channel, last 7 days, via `claude -p` and the Slack MCP); `Enter` starts or switches to the review session. Spec in *zse: review requests in the picker* below. |
| 46 | 🚧 In progress | Zellij `blog` use case for Engineering blog posts | On branch `feat/zellij-blog-layout` (PR #156, not merged); spec there. |
| 45 | 📋 Planned | zse: system resources per session | See how much CPU and memory the machine has left and how much of it each zse session uses (claude, MCP servers, node, devshell processes, git, …). **Attribution:** each session has one Zellij server process (`zellij --server ~/.cache/zj/contract_version_1/<session>`); a session's usage is the sum over that server's process tree (`ps -axo pid,ppid,rss,%cpu,etime,command`, no extra tool). Background Claude sessions outside Zellij (`claude --bg`, a project master's ticket sub-sessions) count for the session whose repo they run in (`claude agents --json` gives cwd and pid). Processes left over after `zse stop` / `kill` (an MCP server or node whose parent is gone, reparented to launchd) are listed as **orphans**, with their command and age. **System:** memory pressure (`memory_pressure`), memory used / compressed / swap (`vm_stat`, `sysctl vm.swapusage`), load average, CPU count. **Views:** `zse top` — one line per session (CPU %, RSS, process count, top process), sorted by RSS, plus the system line and orphans; refreshes every few seconds, `k` on a line runs `zse stop` for it (with the #42 activity guard). `zse ls` gets an RSS column; the #42 phase 2 picker shows it per session and marks a session above a threshold (for example 4 GB RSS or 100 % CPU for 5 min). **Open:** sampling cost (one `ps` per refresh; cache for the picker), whether `top -l 1` / `powermetrics` give better CPU numbers than `ps %cpu`, and whether a launchd agent should warn (notification) on high memory pressure. Depends on #42 phase 1 (registry); the picker column on phase 2. |
| 44 | ✅ Done | Review sessions: PR status without asking Claude | (local) — `zse-ci` (`home/modules/zse-ci.sh`, `zse-ci.jq`); the picker badge is in `zse pick` (#42 phase 2, #223). A local review by `/review-plus:review` (marker `~/.cache/zse/reviews/<owner>/<repo>/<n>.json`: `head`, `at`, `outcome`, `event`) counts as a review too; nothing posted and no approval → label `not posted`. Original plan: after submitting feedback in a `review` session, the user often asks Claude "what's the status of the PR / ticket?" (a prompt, tokens, waiting). Plan: `zse-ci` becomes the review status pane, still `gh` only, every 30 s (`ZSE_CI_INTERVAL`): PR state, review decision, mergeable state, CI summary, and **since my last review** — commits after the `commit_id` of my latest review (or comment, if I never reviewed) and comments / reviews by others after it, with the newest one or two lines. Something new → highlighted in the pane, `✱` appended to the tab name (`✓ <repo> PR #<n> <hint> ✱`), and a state file `~/.cache/zse/activity/<session>.pr` that the #42 picker shows as a badge for every session; cleared by my next review or comment. Keys: `r` refresh now, `t` ticket status (the Linear issue named in the PR title or branch, through `claude -p` with Haiku and the Linear connector, cached; on demand only, not every 30 s), `q` quit. `/tktl-eng-delivery:review <URL>` stays the way to have Claude look at the new commits. Depends on #42 phase 1 (PR keys in the registry: `zse-meta pr`, `url`); the picker badge on #42 phase 2. Later, maybe: the same pane for the own PR of a `ticket` session. |
| 43 | ✅ Done | Plugin hooks that need `node` fail outside a Node devshell | (local only) — `tktl-eng-frontend@taktile-skills = false` and `tktl-eng-frontend@synced = false` (the same plugin from claude.ai's org plugin sync, `~/.claude/plugins/synced`, which a `@taktile-skills` key does not cover; found when the error came back, #225) in `hosts/concinnity/home.nix`; the next deploy uninstalls it (`claude-plugin-sync`). No upstream change: the devshell-only toolchain is specific to this setup (taktile-org/taktile-skills#347 closed). Finding: every turn ended with "Ran 2 stop hooks … Stop hook error: … exit 127"; the second Stop hook is `tktl-eng-frontend` 0.19.0 (`node "${CLAUDE_PLUGIN_ROOT}/hooks/decide-ui.mjs" stop`, also on SessionStart, PreToolUse, PostToolUse; 0.2.0 had no hooks), and `node` is not on the global PATH, so the shell returns 127 before the script can exit 0 outside decide-ui. For decide-ui work: set it to `true` and work in a shell with `node`. (Later: row 62 puts `nodejs_22` in the concinnity `home.packages`, so `node` is on the global PATH; the plugin stays `false`.) |
| 42 | ✅ Done | zse: session names, activity, picker, colours | All three phases merged; later rows (#52–#58) replaced the phase 2 icons and marks. Phase 1 (names, `zse-meta`, `zse migrate`; with C1: ticket worktrees via the delivery plugin's `worktree.sh`, shell pane in the worktree) in #215. Spec in *zse sessions: names, activity, picker, colours* below. Phase 1: name schema `<type>-<repo>-<id>-<hint>` with AI hints, `zse migrate`; phase 2 (activity from `claude agents --json`, `zse pick` on `Ctrl Space`, `zse stop --all` skips active sessions unless `--force`, icon tab labels) in #223; phase 3 (theme per type and shade via a generated config per shade, 24-bit colours in `zse pick` / `zse ls`, `/color` in Claude's prompt bar, `zse color`) in #224; picker groups, cycling and row tints in #226; terminal tint per session (Ghostty, OSC 11) in #228. |
| 41 | ✅ Done | Delivery plugins (`project`, `ticket`, `review`) in taktile-skills | (#212, #214; jbl-taktile/claude-skills#23) — moved from `jbl-personal` to `tktl-eng-delivery@taktile-skills` (taktile-org/taktile-skills#344): one plugin, commands `/tktl-eng-delivery:project-start`, `:ticket-start`, `:review`, `:review-doc`; hooks key off `DELIVERY_SESSION` (zse sets it, #208). `hosts/concinnity/home.nix` enables it and disables the three `jbl-personal` plugins; the zse layouts send the new commands. Each deploy installs and updates the plugins (`claude-plugin-sync`, see the Claude Code plugins row). |
| 40 | 🚧 In progress | Clear-writing skill for prose (deslop) | `deslop` (a work PR by a colleague, based on zonderlabs.com/slop; preferred over cursor's `unslop`, whose em-dash / colon bans and manual-only invocation do not fit). **Interim:** a copy of that PR @ `aeba86e` in `~/.claude/skills/deslop` (personal skill, not managed by Nix); the author is asked to move it to the `tktl-eng` plugin; an upstream-watch issue checks weekly. When it ships: change every `deslop` reference to `tktl-eng:deslop` and delete the copy. **Precedence:** genre rules first — `tktl-eng:tktl-eng-blog-voice` for blog posts, `/review:doc` doc-rules for design docs — then deslop for every sentence they do not cover. Resolved conflicts: blog kicker and dry asides (blog-voice rules 6, 10) stay; the house CTA is exempt; blog-voice rule 9 is the only banned-word list for blogs (the Vale `TaktileBlog` style in #156 follows it); contractions are fine in blogs, STE without them stays for chat / PR / commit prose; design docs keep method and alternatives. **References:** `design-docs` drafts, `linear-pm` tickets, `/review:doc` generated comment text and an optional clarity check (nit), global `CLAUDE.md` (Slack, Notion, PR prose); later the zse `blog` first prompt (#156) and the personal `blog-writer` skill (overlaps with blog-voice; keep, merge or retire). (Later: `/review:doc` is now `/tktl-eng-delivery:review-doc`, row 41.) |
| 39 | ✅ Done | Design doc review — `/review:doc` and zse `review-doc` | (jbl-taktile/claude-skills#11, #12, #177, #180) — a second command in `jbl-personal/review` (`review/commands/doc.md`, rules in `review/doc-rules.md`) reviews an ADR or PEP from a Notion URL or a PR with the doc as `.md`. Rules come from (1) six exemplary docs that an AI bot picks (three ADRs, three PEPs; ranked by quality and by how often humans reference them as good examples), (2) the common traits I analyse, and (3) an interview with the user, merged with the base checks (problem, alternatives, decision, consequences, risks, rollout, open questions). Findings come in order of severity / priority; for each one the command interviews the user and asks them to write the comment prose, with a generated, editable text as the alternative, or skip. Nothing is posted without the user's OK: Notion comments or suggested edits (never direct edits on other people's pages), GitHub review comments for `.md` docs. nix-configs: zse use case `review-doc` (`zse -l review-doc <URL>` → session `review-doc-<slug>`, first prompt `/review:doc <URL>`, claude + shell, no tig, no CI pane); no plugin change, `review` is already enabled (row 28). See `docs/usage/zellij.md`. (Later: the command is `/tktl-eng-delivery:review-doc`, and the `jbl-personal` `review` plugin is declared `false`, row 41.) |
| 38 | 🔍 Exploring | Music collection quality (all sources) | [`music-collection-quality`](explorations/music-collection-quality.md). One clean collection from serenity `~/Music`, external drives and Dropbox (`Musik`, `rekordbox`): rekordbox tracks point to existing files, no duplicates, one folder structure, Beatport purchases as rekordbox playlists per purchase date — "done" at ≈ 95 % per criterion. Read-only scripts on rekordbox's XML export; moves only after the `dj` backup `baseline` (#10); storage-migration rules (ledger, no direct deletes). This is storage-migration's music pass. **serenity done (2026-11-17, I2):** `~/Music/Library/{Purchased,Friends,Collection}`, `Recordings`, `Productions`; 5,627 rekordbox entries, 1 missing (unwanted); date playlists per shop. Open: rest of the Data drive, Dropbox `Musik`, then narrow the `dj` backup group (*Backup tailoring*). |
| 37 | 📋 Planned | AWS IAM Identity Center as code (personal account) | Console and CLI access to the personal AWS account through IAM Identity Center, managed by OpenTofu in the dedicated `infra` repo (#20, which lists Identity Center as account-level infrastructure; depends on #20), instead of the root user or long-lived IAM user keys. Today the `personal-nix-configs-infra` profile on serenity uses permanent keys of `nix-configs-infra` via `credential_process`, so `assume -c` fails with HTTP 400 (the console federation endpoint needs temporary credentials). Scope: (1) AWS Organizations with this account as management account (`aws_organizations_organization`): an account instance of Identity Center cannot grant access to AWS accounts; (2) enable the Identity Center organization instance in `eu-central-1` — check whether OpenTofu can do this or it stays a documented one-time manual step (like the MFA settings); (3) users and groups (`aws_identitystore_user` / `_group` / `_group_membership`), permission sets (`aws_ssoadmin_permission_set` + policy attachments, e.g. `AdministratorAccess` with a short session and `ReadOnlyAccess`) and account assignments (`aws_ssoadmin_account_assignment`); (4) bootstrap: credentials for the infra repo's OpenTofu with the `organizations`, `sso`, `sso-admin` and `identitystore` actions (local and CI, like #6); (5) SSO profiles (`sso_session`, `sso_start_url`, `sso_region`, `sso_account_id`, `sso_role_name`) in `home/modules/aws.nix` on serenity, so `assume <profile>` and `assume -c` use SSO and open the console in a Granted container. Follow-up: run local OpenTofu through an SSO role and delete the `nix-configs-infra` access keys (no long-lived keys left; CI stays on OIDC, #6). Replaces the "configure SSO profiles" step of #12. |
| 36 | ✅ Done | Upstream watch — scheduled reminders for upstream fixes | (#145, #151) — one open issue per watched upstream issue / PR (label `upstream-watch`, data in a `yaml` block in the body: `url`, `interval_days`, `last_checked`, `next_check`). `.github/workflows/upstream-watch.yml` runs daily: comments on upstream state changes (open / closed / merged) and once when `next_check` is due; a `/checked` comment by the owner moves `next_check` forward. Logic in `scripts/upstream-watch.sh`; docs in `docs/usage/upstream-watch.md`. Label in `terraform/github-labels.tf`. Private repos (e.g. taktile-org) get the date check only. Watch issues: #146, #147 (roadmap #35), #148, #149 (AeroSpace ghost windows, see `home/modules/aerospace.nix`), #150 (roadmap #27); current list: `gh issue list --label upstream-watch`. |
| 35 | ⏳ Waiting | Firefox LaunchServices workaround (macOS 27) | **Watched (roadmap #36): #146 (NixOS/nixpkgs#571894) and #147 (nikitabobko/AeroSpace#2316, detects apps with pid -1). Remove the workaround when either is fixed (for #2316: after the AeroSpace update, check that `aerospace list-apps` shows Firefox started from the wrapped bundle), then close both watch issues.** On macOS 27, wrapped Nix app bundles (bundle executable = shell wrapper that `exec`s the real binary) lose their pid in LaunchServices, so AeroSpace never manages Firefox. `home/darwin.nix` overrides `programs.firefox.package`: real binary as bundle executable, `MOZ_*` variables in `Info.plist` `LSEnvironment`, shell wrapper at `bin/firefox` (Granted `CustomBrowserPath`). Details: `docs/usage/nix-system.md` (Known issues). |
| 34 | ✅ Done | Explorations — lightweight tracking of private, exploration-heavy topics | Skill `/explore` (new / iterate / status / close), files under `docs/explorations/`, zse use case `explore` with a per-slug worktree. Goal-first, short iterations with a budget and an end-of-budget review, consequences applied after each answered question. First exploration: `dj-prep-workflow` (absorbs the Harmonic DJ evaluation, #32). See *Explorations*. |
| 33 | 🚧 In progress | Claude Code sandbox: strict mode and grants | Strict mode: `sandbox.allowUnsandboxedCommands = false`, so Claude cannot retry a blocked command outside the sandbox (`dangerouslyDisableSandbox`); a blocked command fails and the fix is a grant in the `claudePlugins` activation (`hosts/concinnity/home.nix`), never `/sandbox` by hand. Background: a scan of the transcripts (2026-12) found 786 unsandboxed retries in 63 sessions; the main causes were the 1Password SSH agent socket, `~/.cache/prek` (pre-commit hook on `git commit`), the 1Password desktop socket (`aws-vault`, `op-desktop` backend), `~/.cache/zse`, `~/.cache/gh` and the GitHub Actions log hosts, the Nix daemon socket, and compound commands (`cd x && gh …`) that an exclusion does not match. Settings: `excludedCommands` = `gh`, `git fetch` / `pull` / `push` / `worktree *` (SSH remotes; `git worktree add` writes the repo's `.mcp.json`, #225), `open *` (LaunchServices), `dig *` (raw DNS; the sandbox lets only its HTTP proxy out); `drawio-export *` (a wrapper around the Homebrew draw.io CLI: draw.io is Electron and cannot run in the sandbox; the wrapper exports only sources in the current repo or the Claude temp dir, next to the source, never to a symlink); `aws` is no longer excluded (AWS work goes through the read-only AWS MCP server). `filesystem.allowWrite` = `~/.cache/{prek,zse,gh,review-plus}`, `~/.local/state/{zse,review-plus}` (review-plus: `reviews.jsonl`, the log the weekly improver reads), `/private/tmp/claude-502`. `network.allowUnixSockets` = the 1Password `agent.sock` and `s.sock` (1Password asks to approve), `/nix/var/nix/daemon-socket/socket`. `network.allowedDomains` = `results-receiver.actions.githubusercontent.com`, `productionresultssa1.blob.core.windows.net` (`gh run view --log`), `registry.opentofu.org`. Not granted on purpose: git writes to other repos, `claude --bg` (starts agents without a sandbox), `drawio` itself (`-o` writes anywhere), `qlmanage`, `~/Downloads`, `~/.claude` memory, `op`. Open: check after deploy that `aws-vault exec` works in the sandbox (Go TLS through trustd, and the YubiKey prompt `ykman` for a new session, may still fail; the fallback is `!` or a terminal); test HTTPS remotes (could replace the git exclusions). Rule for Claude (global CLAUDE.md): start a command with the excluded tool, no `cd … &&` before it. |
| 32 | 🔍 Exploring | Harmonic DJ evaluation (serenity) | Exploration [`dj-prep-workflow`](explorations/dj-prep-workflow.md) — APU Software Harmonic DJ as harmonic analyzer and setlist planner next to rekordbox. Custom nix derivation (app only) on serenity, Community edition, evaluation folder only. Intended use: set planning from a pre-selected base list; rekordbox stays the analyzer. Status: T1, T2 passed (known limitations), T5 and T6 open (T6 next); Pro needed for real set sizes. See *DJ Toolchain → Harmonic DJ* and [docs/harmonic-dj.md](harmonic-dj.md). Depends on #10 for the DB backup (done: the Harmonic DJ data is in the `dj` backup group). |
| 31 | ✅ Done | zse session registry; no Zellij resurrection | Zellij resurrection saved the *leaf* process of each pane, so a restored session reran `claude … --session-id <id>` (fails: "already in use"), lost `ZSE_USE_CASE` (no plugin rules), used the old saved layout, and started every command pane suspended until Enter (hint hidden by `pane_frames false`). `post_command_discovery_hook` did not rewrite reliably in tests. Now: `session_serialization false`; a registry at `~/.local/state/zse/sessions/<name>` (use case, start dir, AWS profile, timestamps), written by `zse`, removed by `zse kill`; sessions are always (re)created from the current layout, and `zse-claude --own` resumes each session's own conversation. CLI (`home/modules/zse.zsh`): `zse [-l] [-a] [-r ID] NAME` (start/attach; a stopped registered session starts again with its use case and dir; inside Zellij: background start + switch; `-r ID`: a new session resumes an existing Claude conversation that ran in its start directory and is not open elsewhere, stored as `conv`), `zse ls` (running / stopped / orphan / untracked / old-exited), `zse stop [NAME | --all [--force]]` (stop, keep entry/worktree/conversation; `--all` stops every running session except the current one and, without `--force`, active ones (row 42)), `zse kill [NAME]` (worktree prompt, cleanup, remove entry, `delete-session --force`), `zse restore [NAME…]` (background start of stopped sessions; `-a` sessions are listed with their command, since `assume` needs the YubiKey), `zse restart --all | NAME…` (stop, then restore — picks up a new layout after a deploy; skips the current session, `--all` skips `-a` sessions), `zse switch NAME` (restore if stopped, then switch); `zsek` / `zss` / `zsep` are deprecated aliases. Zellij sockets live in `~/.cache/zj` (`ZELLIJ_SOCKET_DIR`): the default `$TMPDIR` path limits session names to 24 chars on macOS with Zellij 0.45, too short for `review-<repo>-pr<n>`. |
| 30 | ✅ Done | Proper git pane in Zellij layouts | `zse-git` git pane: `tig status`, or in `ticket` sessions `tig origin/<default>..HEAD` inside `.claude/worktrees/<id>` (waits up to 30 s for the worktree). tig refreshes every 5 s via `~/.config/tig/config` (`refresh-mode periodic`; local `git status`, never a fetch, so no 1Password prompts). `review` layout gets a CI pane (`zse-ci`: `gh pr checks <n>` redrawn every 30 s, HTTPS; only the newest run of each check, as on GitHub; cancelled checks in grey, not as failures). `zsek` maps `review-<repo>-pr<n>` to the `.claude/worktrees/pr-<n>` worktree. Panes that wait for Enter after resurrection, and wrong resurrected commands, move to row 31. See `docs/usage/zellij.md`. |
| 29 | ⏳ Waiting | Remote-friendly SSH auth + commit signing on concinnity | **TODO: sync with IT and the team leads.** The 1Password SSH agent locks with the screen, so git auth + signing fail during remote work (Claude Code Remote Control from the phone) with `failed to fill whole buffer`. Options (1Password kept unlocked, Secretive / Secure Enclave, YubiKey FIDO, split signing key + fine-grained PAT) and trade-offs are in `docs/remote-ssh-auth.md`. Decide after the sync; then implement in `hosts/concinnity/home.nix`. |
| 28 | ✅ Done | Configure `jbl-personal` marketplace from Nix | The `claudePlugins` activation in `hosts/concinnity/home.nix` also declares the `jbl-personal` directory marketplace (`~/github/jbl-taktile/claude-skills`, must be cloned) and enables `ticket`, `review`, `project` from it, plus `aws-serverless@claude-plugins-official`. A reset of `~/.claude/settings.json` no longer loses them (the 2026-10-13 `/review:review` problem). The deep merge re-enables declared plugins on every activation, so disable them in Nix. `diagram-builder@jbl-personal` stays undeclared for now. (Later: `ticket`, `review` and `project` are declared `false`, because they moved to `tktl-eng-delivery`, row 41; `review-plus` is declared `true`, row 48.) |
| 27 | ⏳ Waiting | Enable `tktl-adr-explainer` plugin on concinnity | Pending taktile-org/taktile-skills PR #229 (watched in #150, see roadmap #36), which packages the former `adr-explainer-video` skill as `tktl-adr-explainer` (decks for sprint demo / chapter meetup, optional short / long video, Notion `Status` = Accepted gate). After it merges, add `tktl-adr-explainer@taktile-skills` to `enabledPlugins` in `hosts/concinnity/home.nix` via the existing `jq -s '.[0] * .[1]'` deep-merge. |
| 26 | ✅ Done | Claude Code session terminal management | Zellij (`home/modules/zellij.nix`). Use-case layouts: `code` (default: claude · shell · tig · compact bar (session, tabs, mode); `code-resume` = `--resume` picker variant, `zse -l code-resume`), `project` (tabs: project = code shape with the git row split into git + `zse-agents` status pane (`claude agents --json --cwd <repo>`, redrawn every 5 s), agents = full-screen `claude agents --cwd <repo>`; compact bar via `default_tab_template`), `ticket` (`claude --worktree $ZELLIJ_SESSION_NAME` + shell + tig), `review` (`zse-claude --own --first-prompt "/review:review $ZELLIJ_SESSION_NAME"`: the review runs on the first start only, a restored session resumes; + shell + CI pane, no tig; `zse -l review <PR URL>` names the session `review-<repo>-pr<n>` and starts in `~/github/<owner>/<repo>`), `daily` (claude + the daily-tasks repo's `scripts/tasks-pane` fzf task picker), `explore` (claude in an `explore/<slug>` worktree + shell + exploration pane, no tig; row 34). Every interactive claude pane runs `zse-claude`: `--remote-control` + `--name "$ZELLIJ_SESSION_NAME"`, and with `--own` (code, project, ticket, daily, review) a conversation of its own, keyed by a UUID from session name + start directory (resume if the transcript exists, else `--session-id`); `claude --continue` is not used because it shares the most recent conversation of the directory between sessions. Each pane exports `ZSE_USE_CASE=<use case>` (#110); the `jbl-personal` `project` plugin keys a SessionStart hook off it to inject the project-session ground rules. Env-var substitution lets ticket/review share one layout file across concurrent sessions; no per-session rendering. Fresh `ticket` sessions pre-create the worktree on branch `$ZSE_BRANCH_USER/<id>` (`home/common.nix`). CLI: `zse [-l USE_CASE] [-a AWS_PROFILE] [NAME]` dispatches to the layout, honours `$ZSE_LAYOUT` as a per-repo default, side-cars the AWS profile + expiry at `~/.cache/zse/sessions/<name>.env` and warns on attach when creds are within 15 min of expiry or past; `-a` routes through concinnity's `assume` (`aws-vault exec` 8h with YubiKey TOTP, extended to accept `-- CMD`). Session lifecycle (`zse ls` / `stop` / `kill` / `restore` / `switch`, registry, no resurrection): row 31. Fresh ticket / project / review sessions show a one-time 3-line ASCII banner + hint in the shell pane (sentinel at `~/.cache/zse/sessions/<name>.welcomed` suppresses on resume). zsh completion covers verbs, `-l` and session names. `Ctrl Space` opens `zse pick` (row 42). The ticket / project / review skills live in `jbl-personal` (a local Claude Code marketplace in `~/github/jbl-taktile/claude-skills`); `gh` is excluded from Claude Code's sandbox (`sandbox.excludedCommands`) so `/ticket:start` and friends can reach the GitHub API (row 33). See `docs/usage/zellij.md`. (Later: the review layout sends `/review-plus:review <PR URL>`, row 48; row 63 removed the `-a` routing through `aws-vault exec` and the side-car with its expiry warning; the ticket / project / review commands moved to `tktl-eng-delivery`, row 41.) |
| 25 | ✅ Done | Upgrade nix-homebrew past `postflight_steps` / `--cleanup` regressions | (2026-12-14) — nix-homebrew follows `main` again (`52bc87d`, Homebrew 7.0.11); `homebrew-cask` and `homebrew-aerospace` are unpinned (locked by `flake.lock` like every input; AeroSpace 0.20.3 → 0.21.3); the local tap `homebrew/local-tap` (`mixed-in-key`) is deleted. The `--cleanup` blocker was our own workaround: nix-homebrew never passes it, and nix-darwin 26.05 passes `--force-cleanup` for `cleanup = "uninstall"`, which Homebrew 7 supports — serenity is back on `cleanup = "uninstall"`. Homebrew 6+ refuses casks from untrusted non-official taps; nix-darwin adds `trusted: true` to every Brewfile entry, but `brew bundle` applies it only to fully qualified names, so both hosts list `nikitabobko/tap/aerospace`. Tested before the first deploy (read-only, Homebrew 7.0.11 in a scratch prefix and `HOME`): all serenity casks and both brews parse from the new taps (incl. `postflight_steps` in `aerospace`, `orbstack`), `--force-cleanup` is accepted, and the trust step loads `aerospace`. `vial` is disabled upstream (2026-09-01, fails the Gatekeeper check); the installed 0.7.5 stays, but a reinstall fails — replace or drop it. The first deploy upgrades all casks (`upgrade = true`, `greedyCasks`), rekordbox included. After it: Team ID check of the security-relevant casks (*Security-relevant casks* below) before the first launch. Rollback = `just deploy serenity release`. |
| 24 | ⏳ Waiting | Bump OIDC role `max_session_duration` 1h → 4h | `push-cache` CI job timed out for large closures (~2h build): the OIDC credentials were fetched before the build and expired before the push. CI now fetches them right before the push (the build needs none — the cache bucket is public-read), which should make this unnecessary. Close after a long build pushes successfully; else set `max_session_duration = 14400` on `aws_iam_role.github_actions` in `terraform/oidc.tf`. |
| 23 | ✅ Done | Deploy a release or any ref | `just deploy <host> [ref]`: `release` deploys the newest `v*` tag; a tag, branch (freshly fetched `origin/<branch>`) or SHA also works. The recipe checks the ref out detached, deploys, and switches back, also on failure; it refuses to start with uncommitted tracked changes. Every deploy writes `.deploy-status` and records a GitHub Deployment (environment = host, best effort). `just status` shows the host's `configurationRevision` and the latest GitHub deployment per host. See `docs/usage/nix-system.md`. |
| 22 | ✅ Done | concinnity AWS auth restoration | (a) `~/.aws/config` manually managed on concinnity (generated by work GitHub workflow); `custom.aws` not enabled. (b) `assumeShellAlias = false` in `granted.nix`; the `assumego` flow now lives in `grassume` (parses output, exports env vars). `assume` / `login` later moved to aws-vault (see row 13). (c) MFA handled inside `op-credential-process`: fetches IAM keys from 1Password, generates TOTP via `ykman`, calls `GetSessionToken`, caches session in 1Password. One YubiKey touch per session; zero credentials on disk. See *AWS auth (concinnity)* below. |
| 21 | ✅ Done | ghostty setup from work laptop | `home/ghostty.nix` declares full Ghostty config (font, theme, opacity, keybinds, shell integration) applied to both hosts via `home/darwin.nix`. Package set to `null` on macOS (app installed via Homebrew cask on both hosts). |
| 20 | 🚧 In progress | Separate infra repo | Step 1 done (2026-11-15, infra #1; `tofu plan` clean): private `juliusblank/infra` repo (self-managed via import) that creates the private repo for the shared DJ handbook with a friend; GitHub provider only, state in the existing bucket under `infra/` (`nix-configs-infra` user may access it), local `tofu apply` with its own fine-grained PAT (all repositories, Administration write; 1Password), no CI yet — CI via OIDC follows with the next real resource. Note: GitHub Free has no rulesets / branch protection on private repos. Later: Move IAM Identity Center, DNSimple, Ionos, and other account-level infrastructure out of this repo into a dedicated `infra` repo. Keep in `nix-configs/terraform/`: nix cache bucket, state backend, GitHub repo settings, OIDC role for this repo's CI, and `personal-nix-configs-infra` IAM user. The infra repo becomes the prerequisite for completing #12 (IAM IC migration). |
| 19 | ✅ Done | Terraform state bucket + DynamoDB under tofu management | `terraform/state-backend.tf` defines both resources; `just tf-import-backend` imports them after initial bootstrap; `setup-terraform-backend` now prompts to run the import step |
| 18 | ✅ Done | nixpkgs upgrade to 26.05 | (#134) — `nixpkgs-26.05-darwin`, `nix-darwin-26.05`, `home-manager` `release-26.05`. Changes needed: `neofetch` (removed) → `fastfetch` on serenity; neovim `withRuby`/`withPython3` = false, `extraLuaConfig` → `initLua`, and nvim-treesitter's new API (no `configs.setup`; highlighting via `vim.treesitter.start` on `FileType`); `programs.ssh.matchBlocks` → `settings`; devshell `nixfmt-rfc-style` → `nixfmt`; `op-completions` builds with a private `$TMPDIR` (flaky with `/tmp`). Removed: the `aws-vault` overlay (26.05 ships ByteNess 7.10.7) and the `direnv` `doCheck = false` overlay (checks pass). Firefox: `programs.firefox.configPath = "Library/Application Support/org.nixos.firefox"` (`home/darwin.nix`) — macOS 27 lets only Mozilla-signed apps write to `…/Firefox`, which broke the nixpkgs build (NixOS/nixpkgs#535123); the wrapper's `appDataDir` sets `MOZ_APP_DATA`; one-time data move in `docs/usage/nix-system.md`. Deployed on both hosts; Firefox data move done on serenity. serenity: nix-darwin 26.05 passes `--force-cleanup` for `homebrew.onActivation.cleanup = "uninstall"`, which Homebrew 5.1.10 (then-pinned nix-homebrew `7d0038b`) rejected; the `cleanup = "none"` + `extraFlags = [ "--cleanup" ]` workaround was removed with the nix-homebrew upgrade (row 25). Rollback = `just deploy <host> release`. Next upgrade: 26.11; retry `git-hooks.nix` / `pre-commit-hooks.nix`. Previous: 25.11 (Firefox extensions on macOS via HM #6913; nix-homebrew 5.1.10). |
| 17 | 📋 Planned | `pi-moodpi` host config | Lower urgency |
| 16 | 💡 Idea | Rekordbox MCP server | Scope and project home TBD |
| 15 | 📋 Planned | DJ toolchain — rekordbox automation | Process improvements, scripts |
| 14 | 📋 Planned | Tool setup & dotfiles consolidation | Review old repos step by step |
| 13 | ✅ Done | AWS CLI credential management | `awscli2` system-wide via `home/darwin.nix`. `~/.aws/config`: `home/modules/aws.nix` (`custom.aws.enable`) on serenity; managed by hand on concinnity (generated outside this repo). On serenity only (not on concinnity, not in CI), the devShell sets `AWS_CONFIG_FILE=$HOME/.aws/config`, `AWS_PROFILE=personal-nix-configs-infra` (`credential_process` backed by 1Password) and `AWS_DEFAULT_REGION`; CI uses OIDC (env vars). Shell commands (`assume`, `login`, `grassume`) and the credential flow: *AWS auth (concinnity)* below. |
| 12 | 🚧 In progress | AWS IAM Identity Center migration | Granted adopted for local AWS access (`home/modules/granted.nix`, `custom.granted.enable`); Firefox containers for the console (*IAM Identity Center & multi-account setup* below). Today: IAM keys in 1Password, YubiKey MFA, sessions cached in 1Password (*AWS auth (concinnity)* below). Next: SSO profiles, as code in #37. |
| 11 | 🚧 In progress | `concinnity` host config | Work MacBook (Apple Silicon). Shared layers (`common.nix`, `darwin.nix`) reused; host-specific config isolates work identity, SSH keys, and secrets. Work clones under `~/github/taktile-org/`; `nix-configs` under `~/github/juliusblank/nix-configs` on all macOS hosts. GUI apps managed by company software distribution; nix-homebrew additive-only. Dev shells for work repos live in a separate work GitHub repo, activated via nix-direnv. Bootstrap + isolation: `README.md`, *Serenity and concinnity isolation* below. |
| 10 | 🚧 In progress | Backup — serenity user data to S3 | (#126, infra #161) — restic, manual `just backup [group…]` in groups `dj` (rekordbox + Harmonic DJ + `~/Music/Library`; before each rekordbox import), `music` (the same apps + all of `~/Music`; complete restore point) and `documents` (one snapshot series per group; `dj` / `music` split 2026-12-04); first `dj` upload done 2026-11-09 and pinned as `baseline` (`0f01c312`, before the Music cleanup, exploration [`music-collection-quality`](explorations/music-collection-quality.md)); level 1 restore test passed 2026-11-09 (*Backup → rekordbox restore test*). Next: levels 2–3 of the restore test; tailoring (*Backup → Backup tailoring*); then scheduled runs via dedicated `restic-backup` IAM user + 1Password service account (*Backup → Scheduled backups while locked*). |
| 9 | ✅ Done | Changelog via `git-cliff` | `cliff.toml` at repo root; `release.yml` workflow_dispatch creates a CalVer tag (`v<year>.<month>.<n>`), publishes a GitHub release with the notes for that tag (`git-cliff --latest`), regenerates `CHANGELOG.md` under the new tag via `orhun/git-cliff-action`, and opens a release PR; an older release PR that is still open is closed as superseded (the new `CHANGELOG.md` holds its section too). The per-commit pre-commit regen was removed (caused merge conflicts on every PR without adding information); run `just changelog` for a manual preview. |
| 8 | ✅ Done | Nix cache activation | S3 bucket configured public-read; each CI `check-flake` leg pushes its host closure on same-repo PRs and on merge to main; signing key generated and stored in 1Password; public key and substituters in **`hosts/serenity/configuration.nix`** via **`nix.settings`**; serenity deployed with cache config active; cache seeded continuously by PR CI. |
| 7 | 📋 Planned | Infrastructure tests | Validate OpenTofu modules with automated tests (candidate: Terratest or `tofu test`). Cover at minimum: S3 bucket exists and is private, IAM role trust policy is correctly scoped, OIDC provider URL is correct. Depends on #6. |
| 6 | ✅ Done | Automated CI/CD for infrastructure | `.github/workflows/infra.yml` triggers on `terraform/**` changes. On PR: fresh `tofu plan`, output posted as a PR comment (collapsed, truncated at 60 KB). On merge to `main`: fresh plan + apply in one job. AWS via OIDC; GitHub provider token fetched live from 1Password via `1password/load-secrets-action` on every run (SA: `github-actions-nix-configs`, vault: `infrastructure`). OIDC role extended with scoped policies: tofu state access, state backend management, IAM resource management, and nix cache bucket management (`terraform/iam-ci.tf`), plus nix cache read/write (`terraform/oidc.tf`). `OP_SERVICE_ACCOUNT_TOKEN` secret managed by terraform; SA token stored at `op://infrastructure/github-actions-nix-configs/token`. |
| 5 | ✅ Done | `tf-plan` / `tf-apply` plan-to-file workflow | `tf-plan` saves `tofu plan -out=tfplan`; `tf-apply` requires the plan file, runs `tofu apply tfplan`, then deletes it. Apply is deterministic (no re-evaluation). `tf-apply` exits with an error if no plan file exists. |
| 4 | ✅ Done | `tf-apply` guardrails | Hard block if not on `main` and working tree is dirty; soft warn (warn + require Enter) if not on `main` but tree is clean; on `main`, runs without interruption. `tf-plan` prints a warning when not on `main`. CI bypasses naturally (always clean, always on main). |
| 3 | ✅ Done | GitHub Actions CI workflow (`nix flake check`) | path-aware jobs via `dorny/paths-filter`; `check-flake` (macos-26) only runs when nix files change, builds serenity and concinnity in parallel matrix jobs; `validate-release` runs on `chore/release-*` branches; `ci-passed` fan-in is the single required status check; on same-repo PRs and on merge to main each `check-flake` leg also signs and pushes its closure to S3 (no second build); `concurrency` cancels superseded PR runs; Dependabot keeps the pinned actions current |
| 2 | ✅ Done | Branch + PR workflow with squash merges | squash-only, PRs required, admins enforced |
| 1 | ✅ Done | Pre-commit hooks (`nixfmt`, formerly `nixfmt-rfc-style`) | nixfmt (staged .nix), statix (staged .nix, after nixfmt), tofu fmt (staged .tf), flake.lock consistency check |

## Hosts

| Host              | OS         | Manager             | Purpose           | Status                   |
|-------------------|------------|----------------------|-------------------|--------------------------|
| serenity          | macOS      | nix-darwin + home-manager | Personal dev     | active                   |
| concinnity        | macOS      | nix-darwin + home-manager | Work dev          | active |
| placidity         | NixOS      | NixOS (no home-manager)   | Claude Code host, homeserver | active (checks open, roadmap #91) |
| luminosity        | NixOS      | NixOS (no home-manager)   | Home Assistant, lights | in progress (roadmap #97) |
| wohnzimmer        | NixOS      | NixOS (no home-manager)   | Spotify player   | evaluation (roadmap #96) |
| kueche            | NixOS      | NixOS (no home-manager)   | Spotify player   | evaluation (roadmap #96) |
| pi-moodpi         | NixOS      | NixOS + home-manager      | Moodpi service   | planned (config pending) |

More hosts will be added over time.

## Shared Config (home/common.nix)

Tools and config that EVERY host gets:

- Shell: zsh with common aliases (`..`, `l`, `la`, `d1`–`d3`, `wat`, `df`, `rz`, `v`, git shortcuts), `mcd` function, `jj` vi-mode keybinding, cached compinit, build-time completions (just; op completions are darwin-only, `home/darwin.nix`)
- Git: personal identity (Julius Blank / dev@juliusblank.de), aliases (`co`, `cob`, `st`, `dc`, `ds`, `ba`, `lg`, `bdm`); each activation fetches GitHub's signing key from `https://github.com/web-flow.gpg` and imports it into GPG, so git can verify the commits GitHub signs (squash merges in the web UI); a failed fetch only warns
- Neovim: treesitter (all grammars), monokai-pro colorscheme, `vim`/`vi` aliased to neovim
- CLI tools: ripgrep, fd, jq, yq, bat, eza, fzf, htop, curl, wget, tree, lazygit
- Terminal multiplexer: Zellij (`home/modules/zellij.nix`) — see roadmap row 26 and `docs/usage/zellij.md`

## Host-Specific Config

- **serenity**: macOS Tahoe 26.7.2 (upgraded from 15.7.3 on 2026-11-09, with the full installer: `softwareupdate --fetch-full-installer --full-installer-version <v>`), Homebrew casks (GUI apps), personal SSH keys, personal AWS credentials, Firefox (multi-account-containers, open-url-in-container, onepassword-password-manager, granted), Google Chrome (Homebrew cask; Claude in Chrome extension via `programs.google-chrome.extensions`, enabled by hand once on first start), AusweisApp (Homebrew cask; the nixpkgs package is Linux-only; needs Rosetta 2; see *Security-relevant casks*), macOS updates installed by hand only (`system.defaults.SoftwareUpdate.AutomaticallyInstallMacOSUpdates = false`; security responses stay automatic) — upgrade after a backup and a rekordbox / driver compatibility check
- **concinnity**: Work CLI tools, work SSH keys, work git identity override for repos under `~/github/taktile-org/`, `~/github/jbl-taktile/` (and legacy `~/work/`), company-managed GUI apps (IRU), plus a few additive Homebrew casks (`aerospace`, `finicky`, `ghostty`) and Google Chrome from Nix (`home.packages`, row 62). See host isolation section below.
- **placidity**: NixOS on a Mac mini 2014 (x86_64), headless; Claude Code server, see *placidity: NixOS homeserver (roadmap #91)*
- **pi-moodpi**: NixOS system config, moodpi service definition

### Security-relevant casks (serenity)

Casks that hold identity or secrets get a manual signer check. Other casks rely on what is already
in place: Homebrew checks each download against the cask's SHA-256 (fixed by the `homebrew-cask`
revision in `flake.lock`), Gatekeeper checks signature and notarization on the first launch (casks get the
quarantine flag), and self-updating apps check their updates in their own updater. Gatekeeper
accepts **any** notarized Developer ID, so only the Team ID check confirms the vendor.

| App | Path | Team ID | Signer (Authority) |
|---|---|---|---|
| AusweisApp | `/Applications/AusweisApp.app` | `G7EQCJU4BR` | Developer ID Application: Governikus GmbH & Co. KG |
| 1Password | `/Applications/1Password.app` | `2BUA8C4S2C` | Developer ID Application: AgileBits Inc. |

**When:** after `homebrew-cask` moves in `flake.lock` (`nix flake update`), before the app is opened, and when a
new security-relevant cask is added (record its Team ID here after checking the signer).

```bash
codesign --verify --deep -R='anchor apple generic and certificate leaf[subject.OU] = "G7EQCJU4BR"' \
  /Applications/AusweisApp.app && spctl -a -vv -t exec /Applications/AusweisApp.app
# expect: no codesign output, "accepted", "source=Notarized Developer ID"
```

No `--strict`: it rejects Finder xattrs that app updaters leave behind. A changed Team ID means
a new signer — do not open the app until the vendor change is confirmed. AusweisApp 2.5.1
(2026-11-20): the cask hash matches Governikus' published `.dmg.sha256`, signed and notarized as
above (Intel build, needs Rosetta 2).

## Local state outside the repo (reproducibility gaps)

The goal is that a machine can be rebuilt from this repo. These parts are not
in it, on purpose (internal values, secrets) or because no tool manages them
yet. Rebuilding a host needs them restored by hand.

| Host | State | Why not in the repo | Restore |
|---|---|---|---|
| concinnity | `~/.aws/config` | generated outside this repo (work accounts) | run the generator again |
| concinnity | `~/.config/aws-mcp/credential-item` (row 59) | names a 1Password item (internal) | one line, `docs/usage/aws-mcp.md` |
| concinnity | `~/.config/zse/aws-rules` (row 65) | internal account and repo names | rewrite the rules, `docs/usage/zellij.md` |
| concinnity | `~/.config/zse/work.zsh` (row 69) | team, bot, shift and repo values (internal) | `op document get` of the 1Password Document `zse work.zsh (concinnity)` (`Employee` vault; update it after each change); without it, copy `home/modules/zse-work.example.zsh` and fill in. Commands in `docs/usage/zellij.md` (*Work settings*) |
| concinnity | the `deslop` skill in `~/.claude/skills/` (row 40) | not packaged as a plugin yet | copy it again |
| concinnity | Finicky as the default browser (row 59) | macOS asks the person to confirm | open Finicky once, accept |
| concinnity | `~/.config/aws-mcp/credential-process` (optional, row 59) | a full `credential_process` line; it wins over `credential-item` | one line, `docs/usage/aws-mcp.md` |
| concinnity | two repo clones: the `jbl-personal` marketplace (rows 28, 48) and the `todo` / `daily` repo | their own repos; paths in `hosts/concinnity/home.nix` | `git clone` them again |
| placidity | `/var/lib/secrets/*` (row 91) | secrets | `scripts/placidity-install.sh` writes them from 1Password; later changes by hand (`docs/usage/placidity.md`) |
| placidity | Claude login, Tailscale node key, `gh` login of `claude` (row 91) | account sign-ins | one-time steps in `docs/usage/placidity.md` |
| placidity | repo clones in `/srv/claude` (row 91) | work in progress of Claude sessions | backup (when on), else clone again |
| serenity | `~/.config/nix-cache-keys/cache-priv-key.pem` (row 8) | the private cache signing key (secret) | copy it from 1Password (`Nix Cache Signing Key`) |
| both | AltTab: Accessibility and Screen Recording permissions (the `⌘ Tab` shortcut and the login agent `com.juliusblank.alttab` are set in `home/darwin.nix`; `⌥ Tab` stays with AeroSpace) | app preference and macOS privacy settings (manual approval) | AltTab preferences → General: start at login; allow both permissions when macOS asks |
| both | 1Password items and the SSH / signing keys | secrets | 1Password sync |
| both | app sign-ins and app state (Firefox containers, rekordbox, …) | per-app data | the app's own sync, or the backup (serenity) |

## zse (concinnity)

The zse session manager (`home/modules/zse.zsh`, `home/modules/zellij.nix`; usage in `docs/usage/zellij.md`). One section per roadmap row, in row order. A later row can replace parts of an earlier one: the row says what it replaces. Every interactive zse Claude pane starts through `zse-claude` with `--remote-control "<session name>"` (`home/modules/zellij.nix`), so the session can be driven from the account's other devices.

### zse sessions: names, activity, picker, colours (roadmap #42)

**Goal:** see at a glance what each Zellij session is, what it is about and whether it is working, and do not stop a working session by accident.

**Constraint:** the session name is fixed for the life of a session (`$ZELLIJ_SESSION_NAME` is set per pane at start) and must stay under ~55 bytes (socket path, `ZELLIJ_SOCKET_DIR`). Today it is also the key for the worktree, the branch, the conversation UUID and the ticket ID that `/tktl-eng-delivery:ticket-start` reads from the worktree name.

**Phase 1 — names.**

- Schema `<type>-<repo>-<id>-<hint>`, ASCII only, at most ~40 chars:

  | Use case | Today | New |
  |---|---|---|
  | ticket | `ABC-15554` | `tkt-ABC-15554-cache-ttl` |
  | review | `review-acme-services-pr20650` | `rev-ws-20650-retry-backoff` |
  | review-doc | `review-doc-<title>-<id8>` / `review-doc-<repo>-pr<n>` | `doc-<title>-<id8>` / `doc-<repo>-<n>` |
  | project | `<slug>` | `proj-<slug>` |
  | explore | `<slug>` | `exp-<slug>` |
  | code, daily | `<repo>` | unchanged |

- **Repo short names:** a map in Nix (`zseRepoShort`, only `nix-configs` → `nix`) plus the work repos in the untracked work file (`ZSE_REPO_SHORT[repo]=…`, roadmap #69); without an entry: drop a `$ZSE_NAME_AFFIX-` prefix, initials for 3+ parts, else the first 8 chars.
- **Hint:** at most 3 words of at most 8 chars, lower case, `-` joined.
  - review: PR title (`gh pr view`), hint from `claude -p --model haiku`;
  - ticket: one `claude -p --model haiku` call reads the Linear title through the Linear connector (only `get_issue` allowed) and returns the hint; 30 s timeout;
  - review-doc: rule-based from the Notion URL title, no AI;
  - project, explore: none (the slug is the user's).
  - In a terminal, zse asks before it creates the session: `Hint for <id> "<title>": [<suggestion>]`, editable (`vared`); Enter accepts, empty means no hint. `-t <hint>` skips AI and prompt. Without a terminal (background start, called from Claude, `zse restore`) the suggestion is used.
  - Fallback when `claude` fails or times out: drop stop words and `feat:` / `[XYZ]` prefixes, keep the first 3 words.
- **Decouple name and keys:** the registry also stores `ticket_id` / `pr`, `worktree` and `conversation_id`. Worktree and branch stay `<ticket-id>` / `$ZSE_BRANCH_USER/<ticket-id>` (review: `pr-<n>`); `claude --worktree`, `zse kill`, the welcome banner, the CI pane and the review first prompt read the registry instead of parsing the name. Existing sessions keep their names until migrated; the old parsing stays as a fallback for them.
- **`zse migrate NAME | --all`** (opt-in, never automatic): for each old-style session, build the new name and ask for the hint (same flow as a start); write the keys to the registry, including `conversation_id` computed from the old name and directory as today, so Claude resumes the same conversation; rename the registry file and the welcome sentinel. A running session is stopped first, with the phase 2 activity guard once it exists (`--force` overrides), and restored under the new name; sessions with an AWS profile are migrated but not restored (start them with `zse <name>`, as in `zse restart --all`). Worktree and branch do not change. Lost, as with `zse restart`: scrollback and pane state.

**Phase 2 — activity, picker, stop guard.**

- **State:** one `claude agents --json` call (about 0.2 s) per `zse ls`, `zse pick` and `zse stop --all`. It lists every running Claude session with its `name` (`zse-claude` sets `--name` to the session name), `kind` and `status` (`busy` / `idle`, `waitingFor` when it needs the user → `waiting`). Background sessions whose directory is below a `project` session's start directory count as that session's agents (as `zse-agents`). Changed from the first plan (Claude Code hooks writing `~/.cache/zse/activity/<session>`): Claude reports its own state, so there are no hooks to install, no state files, and no `stale` rule — a crashed session cannot stay `busy`. Sub-agents inside one session are not counted.
- **`zse pick`:** fzf in a floating pane on `Ctrl Space` (`zse-pick`, a Zellij `Run` with `close_on_exit`; the built-in session manager stays on `Ctrl o` → `w`). One line per registered or live session: activity (`●` busy, `◐` waiting, `○` idle), type icon in the type colour (shades: phase 3), name, state (running / stopped), age, `✱` PR badge (#44), agent count, title. Enter switches (`zse switch`, restores a stopped session); `Ctrl-R` reloads; preview: registry keys and worktree. `zse ls` gets an activity column. **Later (picker groups, PR A of the picker / review-state / Ghostty-tint follow-ups):** groups by type in the order reviews, doc reviews, tickets, projects, explorations, code, daily, other, each under a separator line with the group name (key `zse:sep:<group>`, not empty: see the requests view; the cursor skips it with `down+transform` / `up+transform`, Enter on it does nothing); inside a group the activity order above, then newest first; `--cycle`; a row background of `ZSE_TINT_PCT` % (14) of the session's shade (shade 1 if none is stored) mixed into `ZSE_TERM_BG` (Ghostty 0x96f `#262427`), padded to the fzf width (`FZF_COLUMNS` in a reload). **Later (review states, PR B):** `zse-ci.jq` computes `review_state`: `merged` / `closed` from the PR state; `new` when I have not reviewed or commented, or when there is something new since (commits, reviews and comments by others); else `approved` when my latest review approves, `submitted` otherwise. `zse-ci` writes it on every poll (`state`, `label`, `summary`, `at`) and sets the tab-name marker (`✱ ↩ ✔ ✗ ⇥`, replacing the old ` ✱`). The picker shows it as a styled badge (new: inverse in the session colour) with the age for a stopped session, sorts `new` first and closed / merged last in a group; the preview shows state, label and the check time; `zse ls` gets a REVIEW column; `zse kill` removes the file, `zse migrate` moves it.
- **Terminal tint (Ghostty):** the terminal background of a Zellij client follows its session: `ZSE_TERM_TINT_PCT` % (5; 0 = off) of the session's shade mixed into `ZSE_TERM_BG`, the same mix as the picker rows. Zellij does not pass OSC 11 from a pane on to the terminal, so zse writes OSC 11 to the client's tty: `zse <name>` / a foreground start tint `$(tty)` and reset it with OSC 111 when the client ends; `zse switch` inside Zellij tints the clients of the current session (from `~/.cache/zse/clients/<tty>`, which holds the session zse last put on each client tty) or, without a map entry, the only Zellij client (`ps -axo tty=,comm=`). A switch with Zellij's own session manager (`Ctrl o` → `w`) does not change the tint.
- **Icons (display only, never in the name):** ticket `◆`, project `▲`, review `✓`, review-doc `¶`, explore `✦`, code `›`, daily `☀`. Also used as the tab-name prefix instead of `[ticket]` etc.
- **`zse stop --all`:** skips every session that is `busy` or `waiting` or has running agents, with one warning line each (`zse: skipped 'tkt-ABC-123-…': busy, 2 agents.`) and a summary line; `--force` stops them too. `zse migrate` skips an active running session the same way. `zse kill` is unchanged.

**Phase 3 — colours.**

- Type colours: ticket yellow, project orange, review green, review-doc teal, explore purple, code (and code-resume) blue, daily grey. Four shades per type (base, lighter, darker, lightest), defined once in Nix (`zseShades`).
- Per session a Zellij theme `zse-<type>-<n>`, generated in Nix from `ghostty-0x96f`; only the accents change (selected tab in the compact bar, table titles, focused pane frame). Shade `n` (1–4, then cycling) is the lowest free index of the type among registered sessions, stored in the registry as `shade`. Zellij 0.45.1 ignores `options --theme` at creation (tested: server and client side), so each theme gets its own generated config (`~/.config/zellij/zse/<type>-<n>.kdl`: the normal config, the theme inline) and `_z_launch` starts the session with `zellij --config <it>`; a plain `zellij attach` keeps the session's theme (tested). A running session gets its colours at the next `zse restart`.
- `zse pick` and `zse ls` show the session's shade as 24-bit colour.
- The built-in session manager draws every session in the current session's theme.
- **Claude prompt bar (`/color`, from #207):** `/color` has eight colours and no shades: ticket `yellow`, project `orange`, review `green`, review-doc `cyan`, explore `purple`, code `blue`, daily default. No CLI flag, setting, env var or hook field sets it (Claude Code 2.1.319; requests open or closed as not planned). Tested: `claude "/color yellow"` as the first prompt sets it, the transcript stores it (`agent-color` entry), and `--resume` restores it. So `zse-claude` sends `/color <c>` as the first prompt of a new conversation; when the layout has its own first prompt (review, review-doc, explore), `zse-claude` waits for "Session color set to" in its pane (`zellij action dump-screen`) and then types that prompt (`write-chars` + Enter). Existing conversations: `zse color [--all | NAME]` sends `/color <c>` to the claude pane of running sessions whose Claude is idle (pane ID recorded by `zse-claude`).

**Tests (each phase):** `just check`, `just build concinnity`; zsh unit-style checks (`zsh home/modules/zse_test.zsh`) for name building, repo map, hint fallback and length limit (fixture titles); manual: start one session per use case, resume, `zse kill` (worktree prompt), `zse restore`, old-name sessions still work, `zse migrate` of a stopped and a running session resumes the same conversation; phase 2: busy / waiting / idle transitions, `zse stop --all` with and without `--force`; phase 3: colours on light and dark backgrounds.

**Docs:** `docs/usage/zellij.md` per phase.

### zse: review requests in the picker (roadmap #47)

**Goal:** start a review from the picker, without copying a PR URL from Slack or GitHub into a new shell.

**Sources:**

| Source | Query | Group |
|---|---|---|
| GitHub, you | `gh search prs --state=open -- user-review-requested:@me` (only you, not your teams) | `github` |
| GitHub, example-team | `gh search prs --state=open -- team-review-requested:example-org/example-team draft:false -author:app/example-bot -author:app/example-automation updated:>=<30 days ago>`; rows not updated in the last 7 days are kept only when the author is in `ZSE_REQ_SQUAD` (default: the `ZSE_REQ_BOT_OWNERS` people; roadmap #73) (about 50 PRs; without the filters more than 300) | `example-team` |
| GitHub, the PR bot for you | `author:app/example-bot assignee:@me updated:>=<7 days ago>` (`ZSE_REQ_QUERY[mine]`, set in the work file), drafts too (`draft ·` before the title); the robot icon in the GitHub colour (roadmap #73) | `mine` (weight 4, direct tier) |
| GitHub, the PR bot for my team | the same team query with `author:app/example-bot` instead of excluding it; kept only when an assignee is in `ZSE_REQ_BOT_OWNERS` (set in the work file, for example `sam-example alex-example`); the row has a robot icon (`U+F06A9`) | `bot` (weight 1, the same as `team`) |
| Slack | `claude -p` (Haiku) runs fixed Slack searches (DMs, `to:me`, `@me`, the support channel `ZSE_REQ_SH_CHANNEL`, every result page; since 2026-12-18 in the search tool's `filters` / `keywords` form: keywords `github` and `pull`, because a link with its own label has no `github.com/` in its text, and `@me` as the keyword `<@<my user ID>>`, because the tool has no `@me` filter; `include_context` off, so that no result page is too large for the stream); zse reads the raw results from the stream-json output and takes every GitHub PR link in a message's text: `dm` in a DM, `@` when the message mentions you (`<@your ID>`), your own messages, bot messages and other channels without a mention drop | `slack` |
| SH | the same Slack search: a GitHub PR link in the support channel, kept only when sent during one of your support shifts (each message counts on its own: zse checks the shifts before it keeps the oldest message per PR, so an earlier post outside the shift does not hide a ping in it) | `sh` (own icon: the siren `md-alarm_light`, `\U000f078f`) |
| Linear | the same `claude -p` call reads the Linear inbox (`get_notifications`): review requests that are not archived; Linear names the PR only by title, so zse finds it with one GitHub GraphQL search (`ZSE_REQ_LINEAR_SEARCH`, exact title) | `linear` (a direct request, like GitHub) |
| New commits | `gh api graphql` search `reviewed-by:@me -author:@me`, updated in the last 7 days: open PRs with a commit after your latest review; shown only without a review session | `rereview` |

The Slack search covers the last 7 days on every run (one search costs about the same for one day or seven). The model only runs the calls and makes no choices: zse checks that every query ran (its filter, or for `@me` the mention keyword, is a word of the call, in any order; the old `query` form still counts), that every result page with a cursor was fetched and that no page was saved to a file instead of the stream, and parses the tool results with jq (`_z_req_slack_parse`). `~/.cache/zse/requests/last-slack-search` stores the time of the last successful search. A run that fails, misses a call or a page, or times out (300 s) changes nothing; the reason goes to `slack.why` and the view says so. Results merge with the earlier ones by PR URL and source.

The agent (`zse agent tick`) shows one banner per outage (`zse: Slack requests down`, with the reason) when the Slack source has had no good run for `ZSE_REQ_SLACK_ALERT_H` hours (24; 0 = off) and its last run failed. From the weekly check of 2026-12-18: the search tool changed its input (`keywords`, `filters`), every run failed for two days, and nobody saw it.

**Shifts:** `claude -p` (Haiku) with only the incident.io `identity_show` and `schedule_show` tools reads the support schedule (`ZSE_REQ_SCHEDULE`) from 7 days ago to tomorrow, at most once an hour, so that a swap or an override made during the day shows up without a manual `rm`. Claude copies the raw shifts (`current_shifts`, `shifts` and `next_shifts`: incident.io gives the shift that runs now in `current_shifts` and can split it, with a short piece in `shifts`); zse keeps yours with jq and joins shifts that touch or overlap (`~/.cache/zse/requests/shifts.json`). Without shift data, SH requests stay in the list.

**Cache:** `~/.cache/zse/requests/<source>.json`, one file per source, so that a slow source does not block a fast one. Slack entries are merged with the earlier ones (by PR URL) and dropped after 7 days. Entries of PRs that are closed or merged are dropped (one `gh api graphql` call for the PRs that only Slack knows).

**View:** `Tab` in `zse pick` switches between sessions and requests (prompt `requests>`). Opening the view:

1. shows the cache at once (with its age in the header);
2. starts each source in `ZSE_REQ_SOURCES` in the background (default `github rereview slack`; the work file adds `team`, `bot`, `mine`; the `slack` run also gives `sh` and `linear`), every time (a lock file per source stops a second run of the same source while one runs);
3. each source, when it is done, writes its cache and sends `reload` to the picker through `fzf --listen` (`$FZF_PORT`), only while the requests view is open (`transform` checks `$FZF_PROMPT`). New entries thus appear while the view is open. `--track` with `--id-nth` (the PR URL) keeps the cursor on its row. Every row has a key: the status line and the separators get `zse:sep:…` keys, and a view without rows prints no empty line. fzf 0.72 blocks all input (keys and `--listen` actions, only Esc frees it) after a reload that starts on a row with an empty key, so `Ctrl-R`, `Ctrl-L`, `Tab` and typing did nothing after the first source reload.

One row per PR (merged by URL): sources (`sh`, `gh`, `team`, `dm`, `@`), age of the oldest request, repo and number, title, author. Order: a score per row, the sum of the weights of its sources (`ZSE_REQ_WEIGHT`: SH 32, Slack 16, Linear 4, GitHub 4, bot PRs for you 4, new commits 2, team 1, bot 1), highest first, then oldest request first. Each level's weight is equal to or larger than the sum of all lower weights (a tie only when a row has every lower source), so an SH request in your shift comes first (answering SH requests is the shift's duty), then a row with a DM or a mention, and inside a level more sources come first (Slack + GitHub before Slack only; Linear + GitHub + team before GitHub only).

A PR that already has a review session, or that you reviewed after the latest request, stays in the list, dimmed, with a note (`session rev-… — Enter switches`, `reviewed 2d ago`).

**Colors** (truecolor SGR, for a dark terminal background; a dimmed row keeps its dim style and gets none of these, except a grey tier bar and underline):

- **Icons:** each source icon has its color: SH siren red (`#ff5f5f`), Slack amber (`#ffaf00`), Linear violet (`#5e6ad2`), GitHub the default color, new commits cyan (`#5fd7d7`), team `#` grey (`#808080`).
- **Tier bar:** the source with the highest weight in a row sets its tier: SH, DM/`@` (Slack), direct (GitHub or Linear), or other (new commits, team). The first cell of a row is a `▌` in the tier color: SH red, DM/`@` amber, direct pale yellow (`#d7d787`); other tiers have a blank cell. Only a bar, not a background tint: a background color in the line would hide fzf's cursor line.
- **Age:** in an SH row, the age is yellow when the oldest request in your shift is older than 4 hours, and red when it is older than 1 day.
- **Title:** bold in an SH or DM/`@` row.
- **Current row:** fzf underlines it (`--color=fg+:underline,bg+:-1`, no background band); each row sets its underline color with SGR 58, muted by tier (SH `#d75f5f`, DM/`@` `#d7af5f`, direct `#afaf87`, other and session rows `#8a8a8a`, dimmed rows `#6c6c6c`). The fzf pointer is grey (`#8a8a8a`), so that it does not look like an SH bar.
- **Counts:** the status line starts with the number of rows per tier that are not dimmed, for example `2 SH · 5 DM/@ · 3 direct · 12 other`; tiers without rows are left out.

**Enter:** `zse -l review <url>` (a new session starts in the background, then the picker switches to it), or `zse switch <name>` when a session exists. Preview: `gh pr view` (title, author, size, CI, review decision) and the Slack message text.

**Stacks and ticket groups (both views; done).** PRs that belong together stay together; the score order between groups does not change.

- **Stacks:** a PR whose base branch (`baseRefName`) is the head branch (`headRefName`) of another open PR is stacked on it. The requests view gets both fields in the GraphQL call that already reads the PR data (no extra call); the sessions view reads them from the `zse-ci` state of each review session (`zse-ci` also reads `baseRefName`). A stack is one block, placed at the score of its best member; inside the block the base PR comes first, and each PR above it is indented in the title column (`├` / `└`). PRs in the stack that are not in the list (no request, no session) do not show.
- **Ticket groups:** PRs with the same ticket ID (`[A-Z]+-[0-9]+`, first match in the branch, then the title, then the body; regex only, no model call) stay together as one block at the score of the best member, with the usual order of the view inside; the requests view shows the ID in a TICKET column (only when a group exists), the sessions view before the title (`ABC-100 · <title>`). Branches and ticket IDs come from one GraphQL call per source fetch (`_z_req_prinfo`) and, for sessions, from the `zse-ci` state (`head`, `base`, `ticket`). The ticket regex (`ZSE_TICKET_RE`: 2–6 letters, a dash, 3+ digits; not SHA / ISO / RFC / CVE / UTC) is the same in `zse-ci.jq`. A stack wins over a ticket group (a stack is never split).
- **Not planned:** grouping by Linear project (one Linear lookup per ticket).

**Not in scope:** Slack threads without a PR link; requests in other tools; notifications or polling while the picker is closed.

**Tests:** zsh checks with stubbed `gh` and `claude` (merge by URL, 7-day cut, closed PRs dropped, dimmed rows, last-search window); `just check`, `just build concinnity`; manual: open the view, see GitHub rows first and Slack rows later, Enter on a new and on an existing review.

**Docs:** `docs/usage/zellij.md` (`zse pick`). Two PRs: (1) view, GitHub sources, dynamic reload; (2) Slack source.

### zse: stale sessions and kill from the picker (roadmap #49)

**Goal:** see which sessions are done and remove them from the picker, with their worktree and their Claude conversation, without losing work.

**Stale rules** (strongest first; the first rule that matches gives the reason):

| Type | Stale when | Reason shown | Source |
|---|---|---|---|
| review, review-doc | the PR is merged or closed | `✓ merged` / `⊘ closed` | `zse-ci` state file (`review_state`); for a stopped session whose state is older than 1 h, one batched GraphQL call for all such PRs |
| review | my latest review approves and nothing is new since (`review_state` = `approved`) | `✓ approved` | `zse-ci` state file |
| ticket | the ticket's PR (head = the session's branch) is merged, or the Linear issue is completed or canceled | `✓ merged` / `✓ done` / `⊘ canceled` | GraphQL (same batched call); Linear through `claude -p` with Haiku, as the `zse-ci` `t` key does |
| project | the Linear project is completed or canceled | `✓ done` / `⊘ canceled` | `claude -p` with Haiku |
| any | no activity for `ZSE_IDLE_DAYS` (14) days: the newest of `last_started` and the conversation transcript's mtime | `idle 14d` | registry, `~/.claude/projects/*/<conversation_id>.jsonl` |

`idle` is a weak signal: it shows the marker but does not count as stale (no strikethrough).

**Cache and refresh:** results go to `~/.cache/zse/stale/<name>` (`reason`, `at`). The picker reads the cache only and never waits: it starts one background refresh (at most one at a time) for entries older than `ZSE_STALE_TTL` (GitHub 1 h, Linear 6 h) and reloads through `fzf --listen` when it is done, as the requests view does. `zse kill` and `zse migrate` remove / move the file.

**Display (`zse pick`, sessions view):** a stale row has its name in strikethrough (SGR 9) and dimmed (SGR 2), and the reason in the STATUS column (formerly REVIEW; a review's own badge already says merged / closed / approved). Stale rows sort to the bottom of their group, after `merged` / `closed`. The preview shows the reason and the check time. `zse ls` gets a STALE column.

**Kill from the picker:**
- `Ctrl-x` kills the selected session (`zse kill --yes-safe <name>` in `execute`, then `reload`). One confirmation line lists what goes, for example: `kill tkt-SEC-3045-…: session, worktree (clean, merged), conversation (2.1 MB)? [y/N]`.
- No `Alt-x` (kill all stale sessions at once): dropped, one `Ctrl-x` per session is enough for now.
- Never the current session. `Ctrl-x` checks before it asks (row 70): the current session and a `busy` session, or one with running agents, are refused at once with a message; the picker has no `--force`. A `waiting` or `exited` session is not refused: the question names its state (`kill X (input needed): …? [y/N]`), and `y` kills it.

**`zse kill` changes:**
- **Worktree:** removed only when it is clean (`git status --porcelain` empty) and its branch is merged into the default branch or pushed with no local-only commits. Otherwise zse keeps it and says why. A worktree that another registered session uses stays (as now).
- **Conversation:** removes the session's own transcript `~/.claude/projects/*/<conversation_id>.jsonl` and its `<conversation_id>/` folder (sub-agents), and the project folder when it is empty. Only the session's own conversation: other conversations in the same folder stay.
- The CLI keeps one prompt per item (`[y/N]`); `--yes-safe` answers yes to the safe removals only (the picker uses it after its own confirmation).
- `cleanupPeriodDays` stays at Claude Code's default (30 days) for all other transcripts.

**Not in scope:** stale rules for `code`, `daily` and `explore` sessions other than `idle`; killing from the requests view; notifications.

**Tests:** zsh checks with stubbed `gh` and `claude` (each rule and reason, cache TTL, `idle` not stale, sort order, the worktree guard: dirty, unmerged, local-only commits, shared); `just check`, `just build concinnity`; manual: `rev-infra-7869` (closed) and `tkt-SEC-3045` (done) show as stale; `Ctrl-x` on them; `claude --resume` no longer lists the killed conversations.

**Docs:** `docs/usage/zellij.md` (`zse pick`, `zse kill`). Two PRs: (1) `zse kill` worktree guard and conversation cleanup, `Ctrl-x`; (2) stale rules and display.

### zse: status icons and SH in the sessions view (roadmap #52)

**Goal:** the sessions view (`zse pick`) shows the state of each session's PR, ticket or project at a glance, and SH review sessions stand out as in the requests view.

**Row layout:** `[activity or stop] [bar] [status icon] name … STATE AGE STATUS title`.

- **Section heading:** the use-case icon moves from the rows to the heading, for example `✓ reviews ────`, `◆ tickets ────`.
- **Status icon** (in place of the use-case icon; Nerd Font, colored):

| Use case | Source | Icon and color |
|---|---|---|
| review | the PR state (`gh`, the stale cache) | open `U+F407` green · draft `U+F4DD` grey · merged `U+F419` violet · closed `U+F4DC` red |
| ticket | the Linear issue state type (the stale cache, `lin`) | triage `U+F41B` orange · backlog `U+F4AA` grey · unstarted (Todo) `U+F4AA` white · started `U+F1396` yellow · completed `U+F05E0` violet · canceled `U+F015A` grey |
| project | the Linear project status (the stale cache, `lin`) | planned / backlog `U+F4AA` grey · started `U+F1396` yellow · paused `U+F03E6` orange · completed `U+F05E0` violet · canceled `U+F015A` grey |
| review-doc, explore, code, daily | — | the use-case icon stays (no status) |

  An unknown state shows `·` in grey. The approval state of a review stays in the STATUS column (the badge).
- **Linear projects:** the lookup by slug finds no project today (`lin=unknown` for every project session). The stale refresh resolves a project once with `list_projects` (query: the slug with spaces for `-`) and stores its ID in the registry (`lproj`) when exactly one project matches; later lookups use the ID. No match or more than one: the icon stays `·`.
- **SH review sessions:** a review session whose PR is an SH request in your shift (in `~/.cache/zse/requests/slack.json`, group `sh`) gets the red `▌` bar (as in the requests view), sorts first in *reviews*, and its AGE is the age of the oldest SH request, yellow after 4 hours and red after 1 day. Other rows have no bar, and their AGE has no color (no background bar: it would hide fzf's cursor row).
- **Stale rows** (strikethrough): the status icon is grey.
- **Stopped sessions:** the activity column shows a stop icon (`U+F0667`, grey), and the whole row is dimmed.

**Requests view:** dimmed rows show the source icons in muted colors (the same hue, darker) instead of no color; the GitHub icon gets a soft color (`#a8b8d8`) in all rows.

### zse: picker speed and bot PRs (roadmap #53)

**Measured (2026-11-30, 29 sessions):** the sessions view took 5.0 s before fzf showed a row: 3.3 s in about 400 subshells and jq calls (about 14 per session: registry reads, colours, badge, status icon, one jq per review session), 1.2 s in `_z_stale` (a glob for each conversation file), 0.8 s in `claude agents --json`. The requests view took 0.9 s with `--fetch` (a fixed `sleep 0.1`, subshells per row).

**Goal:** the picker shows its rows in under 0.3 s, and slow data fills in afterwards.

- **List first, then complete:** `_z_pick_lines --cached` draws the view from cached data only: the registry, the last `claude agents` result (`~/.cache/zse/activity/agents.json`), the stale cache, the request cache. The picker opens with it. A background job then runs `claude agents --json` (and writes the cache), the stale refresh and the zse-ci state, and sends `reload` through the fzf `--listen` socket when its data changed (the same path as the requests view). Rows keep their place (`--track`).
- **Fewer subshells:** the registry is read once per call into associative arrays (no `$(_z_reg_get …)` per key); helpers that now print (`_z_sgr`, `_z_tint`, `_z_hex_*`, `_z_status_icon`, `_z_review_badge`, `_z_age`, `_z_repo_short`) set `REPLY` instead; one jq call for all review sessions (stack and ticket groups); the conversation file of each session is found with one glob per call, not one per session.
- **Requests view:** no `sleep 0.1` (the status line reads the lock files after the jobs start; a source that has not made its lock yet shows its cache age); the same `REPLY` helpers per row.
- **Check:** `zse_test.zsh` times both views on a fixed registry of 30 sessions; the sessions view with `--cached` must stay under 0.3 s.

### zse: sessions view layout (roadmap #54)

**Goal:** one look at a row says whether you must act; no symbols to remember.

**Columns:** `[SH bar][status icon] STATUS  SESSION (author)  [activity icon] STATE  AGE  TITLE`

```
▊☐ 2 new commits · 1 new comment  rev-infra-7812-… (🤖 Alex)  🔔 input needed   3h  XYZ-5772 feat(…)
 ☐ not reviewed                    rev-infra-7859-… (Kim)     💤 idle          57m  ABC-16571 · [DO …
 ☑ commented · 2h                  rev-infra-7907-… (Kim)     🛑 stopped        3h  [DO NOT MERGE] …
 ✓ approved                        rev-infra-7862-… (Kim)     ⚙ running        57m  ABC-15636 · …
```

Every column starts in the same cell on every row: a row without the SH bar has a blank cell there, and STATUS is padded to the width of the widest status, so all SESSION names start in the same column (left-aligned, never centred).

- **Status icon** (second cell, after the SH bar):

| Row | Icon |
|---|---|
| review, you need to act (`new`: not reviewed, or new commits / comments since your review) | `☐` (U+2610), white |
| review, nothing to do (`submitted`: you commented or asked for changes, nothing new) | `☑` (U+2611), grey |
| review, approved by you | `✓` (`md-check_bold`, U+F0E1E), green |
| review, merged | `` (`oct-git_merge`, U+F419), violet |
| review, closed | `✗`, grey |
| ticket, project | the Linear state icon of #52 |
| other use cases | the use-case icon |

- **SH bar:** the first cell (far left), wider: `▊` (U+258A, the left three quarters of the cell) instead of `▌`. The free quarter of the cell is the gap to the status icon. Only for SH review sessions in your shift, as before.
- **STATUS** moves left of SESSION. Its text, without the old marks (`✱ ↩ ✔ ✗ ⇥`):
  - `not reviewed`
  - `N new commit(s) · N new comment(s) · N new review(s)`: since your last review or comment; comments and reviews count only when someone else wrote them (the old `N by others`)
  - `commented`, `changes requested`, `approved`, `merged`, `closed`, with `· <age>` for a stopped session as before
- **Highlight:** a row where you need to act (`☐`) is bold as a whole; no reverse video any more. Other rows keep their normal weight; stale rows stay struck through and dim.
- **Author:** the first name, capitalised (`Kim`). A bot PR shows the person who asked for it, from the footer's `requested by @login` (not the assignees: GitHub returns them in no fixed order, and people assign themselves): `Alex 🤖`, in italics. No footer (a software-factory build): `<ZSE_BOT_NAME> 🤖`.
- **Activity** (left of STATE, one cell, coloured), and the STATE word:

| Activity | Icon | STATE |
|---|---|---|
| busy | cog (`md-cog`, U+F0493), yellow | `running` |
| waiting for you | bell (`md-bell_ring`, U+F009E), red | `input needed` (bold) |
| idle | sleep (`md-sleep`, U+F04B2), grey | `idle` |
| stopped | stop sign (`md-octagon`, U+F03C3), red | `stopped` (the row dimmed, as before) |
| Claude exited (hangs on exit; the pane shows `Resume this session with:`) | power plug off (`md-power_plug_off`, U+F0425), dark grey | `Claude exited` |
| unknown | `·`, grey | `running` |

- **Tab names and `zse ls`:** the review marks in tab names change to the same icons (`☐ ☑ ✓ ✗` and the merge icon).

### zse: shift layout for Release Manager and Support Hero (roadmap #55)

**Goal:** one session per shift week that shows what is wrong now, in priority order, with tips for the next step, so that you do not ask the AI bot for "release status" again and again.

**Shifts (team rules):** all shifts hand over on Monday morning. Each week has one SH from each of the two squads. The Release Manager (RM) is also the SH of their squad, so a person has SH only, or RM and SH. Overrides can break this; zse checks each role on its own.

**Use case `shift`:** `zse -l shift` starts or switches to `shift-<ISO year>w<ISO week>` (for example `shift-2026w49`), so the Claude conversation lasts the whole week. One `claude -p` call with Haiku (incident.io `identity_show` and `schedule_show` only, as for the SH shifts of #50) reads both schedules: support (`ZSE_REQ_SCHEDULE`) and Release Manager (`ZSE_RM_SCHEDULE`), both set in the work file. The result goes to `~/.cache/zse/shift/roles.json` (`{sh, rm, rm_name, sh_names, until}`), refreshed at most once an hour. Without data, both roles count as yours. A tab for a role that is not yours this week stays, dimmed, with `not your shift — <role>: <name>` in its header. Its dispatch keys stay bound but are **locked**: the key hints show them dimmed with 🔒, and a press shows one status line, `Not RM — RM now: <rm_name>`, and does nothing else (no prompt).

**Cover requests (incident.io):** zse keeps no local cover or override state. A cover goes through incident.io cover requests; an accepted request creates an incident.io schedule override, which the roles lookup then sees. `zse-shift-cover` (`home/modules/zse-shift-cover.sh`, the `zseShiftCover` wrapper; used by `zse-release`, by `zse shift cover` and, from step 3, by `zse-sh`) has these subcommands, each one `claude -p --model haiku` with only the tools it needs:
- `request` (tools `cover_request_create`, plus `user_list` when a person is named): asks for the role (only roles that are yours now per roles.json; unknown counts as yours), the start and the end (no defaults; `14:00`, `tomorrow 09:00`, `2026-12-02 09:00`, ISO; local time, sent as UTC RFC 3339 ending in `Z`), an optional person (Claude resolves the name with `user_list`; no or several matches: nothing is created) and an optional message. It prints the exact request and asks y/N before the call.
- `list` (tools `identity_show`, `cover_request_list` with user `me`: pending, accepted, declined) writes `~/.cache/zse/shift/covers.json`: `{at, items: [{id, schedule_id, role: "rm"|"sh", start_at, end_at, requester, state, me_as: "candidate"|"requester", message}]}`. `state` is the raw incident.io value (`created` = pending, `accepted`, `declined`, `cancelled`). The release pane refreshes it in the background every 5 min.
- `accept ID`, `decline ID` (`cover_request_respond`) and `cancel ID` (`cover_request_manage`, action `cancel`): each prints the exact action and asks y/N first. After an accept, zse deletes roles.json and looks the roles up again.

**Shared rules for both tabs:**
- **One problem list per tab**, sorted by priority (below), then by age. Each row: colour, icon, one-line text, age, link. The top row is also the tab's **next action**, shown in the Zellij tab name (`release ⚠ E2E PR not merged`).
- **Tips pane** under each list: for the problem on the cursor (default: the top row), the matching tip `<tab>/<class>.md` (one file per problem class: how it is detected, next steps, prior art links, what not to do) from `~/.config/zse/tips` (untracked, `ZSE_TIPS_ROOT`); when that has no file for the class, from the repo's `home/modules/zse-tips`, which keeps only examples. Plain text, no language model call; `a` asks Claude in the left pane to analyse that problem with the tip as context.
- **Work values:** the organisation's values are in the work file (row 69), never in the repo: the two incident.io schedules (`ZSE_REQ_SCHEDULE`, `ZSE_RM_SCHEDULE`), the start directory (`ZSE_SHIFT_REPO`), and the release values `ZSE_REL_*`: repos (released repo, services repo, infra repo, pipeline repo), workflow file names, the E2E label and QA check, the pages and release-database links, release days and times (tag, canary, full, cut-off, soak), and the deploy windows (time zone, hours Mon–Thu and Friday) with the infra freeze. Defaults are empty or neutral (UTC, 09:00–17:00); without the two release repos the release pane shows one line that names the missing values, and without the schedules there is no roles lookup. The log signatures that set a problem class are a tips file (`release/signatures.tsv`). `home/modules/zse-work.example.zsh` lists every value; `docs/usage/zellij.md` has the table.
- **Live:** GitHub every 60 s on weekdays from the canary's hour to the cut-off, every 5 min outside; incident.io, Linear and Slack every 5 min through cached Haiku calls (as in the requests view). Conditional requests (`If-None-Match`) where `gh api` allows it. The status line shows the data age; data older than 10 min is grey.
- **Notifications** (`osascript`, at most once per item, `~/.cache/zse/shift/notified`): only during your shift, only for priority 1–2.

**Tab 1 · `release`**

| Pane | Content |
|---|---|
| Claude (left, 45 %) | Release brief (first prompt, skill `rm-brief`) |
| `zse-release` (top right) | Clock, pipeline board, problem list |
| Tips (middle right) | Tip for the selected problem |
| Shell (bottom right) | A checkout of the release repo (`ZSE_SHIFT_REPO`) for hotfix cherry-picks |

`zse-release`:
- **Clock** (one line, UTC and the services time zone; on release days): `tag 05:00 ✓ · canary 06:00 ✗ manual · soak until 11:40 · full 09:00 · cut-off 17:00 (5h12m left)` (the times from the work file). The soak end is the canary run's end + the soak. Also the services deploy window and the infra deploy window with the infra freeze, from the work file.
- **Pipeline board**, one line per stage, from the pipeline repo's data (a private GitHub Pages site; it builds every 5 min). zse downloads the newest `github-pages` artifact (2 REST calls) and reads `data/<repo>.json` of the services and the workspace repo (`stages[]` with ref, sha and `deploying`; `workspaces.prod.rows[]` status counts):
  - workspace repo: `main · dev · stg · canary · prod` with ref, and prod counts `updated 420 · deploying 34 · failed 1 · excluded 1`.
  - services repo: `main · dev · stg · prod` with ref.
  - infra repo: the last runs of its deploy workflow (`gh run list`), main vs. the last green run in the window (`n merges not applied`). When the pipeline site gets an infra page, zse reads its JSON instead.
  - The parts that the pages data does not have, by `gh`: today's tag and its CI run, the open E2E PR with its QA and E2E checks, the release scheduler runs, the QA trigger runs. The workflow file names and the PR label are set in the work file.
  - `o` opens the pages site for the stage on the cursor.
- **Pending QA ticks**, its own block under the board while the release waits for QA (hidden when all are ticked): one row per unticked commit on today's Notion release page, with author, team, PR number and title, age, and `away` when the author's Slack status says out of office. Source, in this order: the failed QA check job log of the E2E PR (`gh run view --log-failed`, no language model call) when it names the commits; otherwise one cached Haiku call (`notion-fetch` of today's release page, read only) every 5 min. The same block for the services repo's QA doc when it blocks stg → prod. The header shows `QA 3 of 41 open · 2 sign-offs open`. `n` opens the page; `p` asks Claude to draft the pings (Slack drafts only, never sent).
- **Problem classes and priority** (from the runbook and 9 weeks of daily release reports):
  1. Customer impact from the release (an alarm that starts with a deploy). Red, blinking.
  2. Today's base release blocked before the cut-off: tag CI or layer upload failed, account quota (Lambda code storage, DynamoDB tables), E2E PR checks failing, QA ticks missing (with the unticked authors), default version ≠ today when a cron is due (`the 09:00 run will fail`), fleet rollout halted (`failed n`). Red.
  3. infra deploy failed (`Deploy IAM · Terragrunt validate & apply`; failed jobs only on a state change, about 5 calls), or services prod deploy failed and no newer prod deploy succeeded. Orange.
  4. Stragglers after the full release; stuck stg module operations. Yellow.
  5. Modules (owners handle them), information (IAM role count as a trend). Grey.
- **Keys** (dispatch keys only when you are RM; each asks `y/N` on one line first):
  - `c` canary: `gh workflow run <release scheduler> -R <org>/<services repo> -f stage=canary`
  - `f` full: the same with `stage=full`; refuses before the end of the soak or after the cut-off
  - `R` re-runs the failed jobs of the run on the cursor line (`gh run rerun <id> --failed`); asks twice when the same run failed twice already (a post-mortem asks for no blind re-runs)
  - `v` requests cover (`zse-shift-cover request`). A pending request that names you as a candidate is a priority-2 row `Cover request from <requester> (<role> <window>)`; `y` accepts it, `d` declines it. Your own requests are grey rows with their state; `x` cancels a pending one.
  - `o` opens, `n` opens today's Notion release page, `a` asks Claude, `r` refreshes, `q` quits
- **Friday:** the weekly release status page in Notion; the pane shows whether it is Done.

**Tab 2 · `support`**

| Pane | Content |
|---|---|
| Claude (left, 45 %) | SH brief (first prompt, skill `sh-brief`): new since yesterday, still open, done |
| `zse-sh` (top right) | Pages, incidents, SH requests, triage, in one sorted list |
| Tips (middle right) | Tip for the selected item |
| Shell (bottom right) | Helpers: account ID → AWS profile, Lambda storage and quota checks |

`zse-sh` sections and colours (top wins):
1. **Pages to you** (incident.io `escalation_list`, `triggered`/`pending`): Urgent → bold red, blinking; In-hours → yellow, blinking, with the time left (In-hours pages on the team's path expire after 5 min and do not escalate). A macOS notification for each.
2. **Incidents** (Team = the two platform teams, status triage/active/paused): P0 bold red blinking, P1 red blinking, P2 red, triage without severity where you are lead red, P3 orange. A firing Urgent alert without an incident: red, dim.
3. **Missed pages** since the start of the shift (`expired`): yellow, until you open them.
4. **SH requests:** Slack messages that tag the support-hero or release-manager user groups, from people and from bots, in any channel, plus the support channel; types: PR review, access grant, AWS action, question, ops alert. Open (no ✅ or `:my-job-here-is-done:` and no thread reply from the team) first, oldest first. PR review requests keep their place in the requests view of `zse pick` too. Search (2026-12-18): a user group is the keyword `<!subteam^<group ID>>` (the Slack search tool has no user-group filter; `@group` finds every message), the channel a filter; each search fetches pages until the week start, at most `ZSE_SH_REQ_PAGES` (10; 3 pages reached only back to Tuesday in a busy week).
5. **Triage** (the team's Linear team and its subteams, and the team's SLA view): counts per label (CI Flake, AWS Cost, Automated Alert, Limit Checker, Type: Request, Security Triage), then the tickets with breached SLA, then high risk, oldest first. SLA breached red, high risk orange.
6. **Post-incident and Reviewing:** grey.

As built (step 3), where it differs from the above: incident.io refreshes every 60 s while you are SH (pages expire in 5 min), else every 5 min; missed pages count from Monday 00:00 UTC; the request type comes from the text (a GitHub PR link, access words, AWS words, a bot), and the picker's SH rows are read from the requests view's cache, not searched again; cover requests that ask you sit after the incidents; notifications also go out for SH requests younger than 2 h; `a` (ask Claude) is the key that is locked when you are not SH; the shell pane has no helpers yet. The work values are `ZSE_SH_*` (`docs/usage/zellij.md`).

The tips files for support cover: page ack and incident creation, the incident first steps, CI flake (routing, newest first, Done only with a root cause), AWS cost (raise the limit or escalate), limit checker, automated alert (30-minute limit, Lambda logs first), Security Triage (fix under 30 min, else document), request (under 2 h: do it, else route), a dev stack in `UPDATE_ROLLBACK_FAILED`, misrouted tickets. Each tip links the role page, runbooks and past tickets.

**Tab 3 · `incident`** (lead an incident; a few times a quarter, so a tab here and no use case of its own)

| Pane | Content |
|---|---|
| Claude (left, 45 %) | Its own conversation per incident (`inc-<id>`), not the week's conversation; first prompt: skill `incident-lead` with the incident ID |
| `zse-inc` (top right) | Status, roles, update timer, open actions |
| Timeline (middle right) | `~/.local/state/zse/shift/inc-<id>.md`: what was tried, when, by whom, the result |
| Shell (bottom right) | The AWS read profile of the affected account as a hint (#59, #65); `assume` only by hand |

- **Which incident:** a choice in `~/.cache/zse/shift/incident.choice`, set by `zse shift incident ID` (`none`: no incident; `auto` or no file: the default; no argument shows the choice) or by `i` in `zse-inc` (a numbered list of the open incidents you can see, `(you lead)` marked; `a` auto, `n` none). Without a choice: the open incident where incident.io lists you as lead (newest first). None: the tab shows `no incident you lead` (`no incident chosen` after `none`), dimmed. From step 3, `L` on an incident row in the `support` tab sets the same choice and switches to the tab. The tab is not tied to the SH or RM role: it works in any week's `shift` session, also outside your shift. The status pane writes the incident it follows to `~/.cache/zse/shift/inc/current`; the other panes of the tab read it.
- **`zse-inc`** (`home/modules/zse-inc.sh`; read only, `claude -p --model haiku` with only incident.io read tools): the incident (`incident_show`, `incident_update_list`, `action_list`) at most every 60 s while it is open, cached in `~/.cache/zse/shift/inc/<id>.json`; the open incidents (`identity_show`, `incident_list`; Claude copies, zse picks your lead incident with jq) at most every 5 min while no incident is chosen, and on `i`. It shows severity, status, lead / comms / ops, linked alerts, open actions, the read profile of an AWS account that the incident names (a hint), and the **update timer**: the time since the last status update (else since the report), orange at 80 % and red at 100 % of the interval for the severity (`ZSE_INC_UPDATE_MIN`). One macOS notification (`osascript display notification`) when the timer turns red; the next status update resets it. The tab name shows the incident (`incident INC-123`, `incident INC-123 ⚠ update` when red).
- **Claude pane:** its own conversation per incident (`ZSE_CONV_KEY=inc-<id>`, first prompt `/shift:incident-lead <id>` on the first start). Without an incident it waits. When the tab's incident changes, `zse-inc` stops the old Claude (SIGTERM; the transcript stays) and the pane starts the new incident's conversation; `zse shift incident` back to an earlier incident resumes its conversation.
- **Claude** drafts only, never posts and never changes the incident: status updates (to the clipboard with `pbcopy`, or as text), next steps from the tips files, and the timeline entries when you tell it what happened. Keys in `zse-inc`: `u` asks Claude for an update draft, `t` adds a timeline line (you type it; `- YYYY-MM-DD HH:MM UTC — text`), `o` opens the incident, `a` asks Claude (you type the question), `i` chooses the incident, `r` refreshes, `q` quits. No Claude pane: the prompt goes to the clipboard.
- **Timeline** (middle right): `~/.local/state/zse/shift/inc-<id>.md` (`<id>`: the reference without `INC-`, lower case), created when the tab first follows the incident, shown every 2 s.
- **Close:** when the incident is resolved (status category post-incident, closed, declined, canceled or merged), `zse-inc` stops its calls and says so: ask Claude for the post-mortem input; the skill writes it from the timeline and the conversation (facts, times, actions; no blame) to `inc-<id>-postmortem.md` next to the timeline. `r` drops the resolved incident (and a choice of it), and the tab goes back to `no incident you lead`. Later (step 4): the `handover` draft lists the incident.
- **Work values** stay in the work file (#69): `ZSE_INC_UPDATE_MIN` (`sev1=30 sev2=60 sev3=120 default=120`; the key is the severity name in lower case without spaces; default `default=60`). The read profile suffix is `ZSE_AWS_READ_SUFFIX` (row 65).

**Tab 4 · `handover`**
- `~/.local/state/zse/shift/<session>.md`: notes for the week; Claude adds to it when you ask.
- At the end of the shift, Claude drafts a post for the support channel (`slack_send_message_draft`, never a send): the release days and their results, open SH requests, open tickets with owner, incidents, missed pages, notes. It ends with `_(Co-)written by @Claude_`. You send it yourself. (The team has no documented handover standard.)
- `zse-handover` (right, over the notes shell) collects the week's facts from the files of the other panes, with no network call: the incident timelines (`inc-<id>.md` with an entry in the week, and whether the post-mortem input exists), the release scheduler runs and open problems (the release pane writes `release.problems.tsv`), open cover requests (`covers.json`), open SH requests and missed pages (the support pane's cache, when it exists), and the notes file. `g` drafts the post with one `claude -p` call (Sonnet, read-only tools) of `/shift:shift-handover --print <facts file>`; `c` copies it (`pbcopy`); `s` makes it a Slack draft in `ZSE_SHIFT_HANDOVER_CHANNEL` (default `ZSE_REQ_SH_CHANNEL`) after y/N; `a` types `/shift:shift-handover` into the tab's Claude pane. With neither role, the pane is dimmed and `g` / `s` are locked.

**Picker:** the `shift` session gets its own group and icon (the siren) and the red SH bar while you are on shift.

**Steps (PRs):**
1. Use case, layout, roles lookup, `zse-release` with the pipeline board, clock, problem list and keys, tips files for release.
2. `incident` tab: `zse-inc`, the update timer, the timeline file, `zse shift incident [ID|none|auto]` and `i` in `zse-inc` to choose the incident, the `incident-lead` skill (claude-skills, `shift` plugin).
3. `support` tab: `zse-sh` with pages, incidents, triage, SH requests, notifications, tips files for support, and `L` on an incident row, which sets the incident tab's choice.
4. `rm-brief` and `sh-brief` skills (claude-skills), handover tab.

**Out of scope:** module releases (module teams own them), Admin Panel data (no API), fixes of the runbooks (out of date: cron times, workspace counts) and of the escalation path (In-hours pages expire without a second level) — these go to the team as separate proposals.

### zse: sessions view columns, short status and attention shading (roadmap #56)

**Goal:** a row is easy to read, the STATUS column is short and has a fixed width, and the background tells apart the rows that need you. Changes #54.

**Columns:** `[SH bar][status icon] STATUS  SESSION  AUTHOR  TICKET  [activity] STATE  AGE  TITLE`
```
▊☐ +2  | +1           rev-infra-7812-…  Alex 🤖  XYZ-5772  🔔 input needed   3h  feat(service-quotas-monitoring): …
 ☐ pending              rev-infra-7859-…  Kim     ABC-16571  💤 idle          57m  [DO NOT MERGE] cloudtrail: …
 ☐ re-review | +1     rev-ws-24365-…    Chiara               ⚙ running         2d  Pre-commit: lint only the changed …
 ☑ chg requested        rev-infra-7907-…  Kim     ABC-15634  🛑 stopped         3h  [DO NOT MERGE] cloudtrail: …
 ✓ approved             rev-infra-7862-…  Kim     ABC-15636  ⚙ running        57m  …
```
- **STATUS:** a fixed width of 13 cells (`ZSE_STATUS_W`; 18 before row 58); longer text is cut with `…`. Since row 58 STATUS holds only the state word; the `+N` counts below moved to the NEW column. Texts:
  - `pending`: you have not reviewed or commented yet.
  - `+N ` (oct-git_commit U+F417) new commits, `+N ` (oct-comment U+F41F) new comments, `+N ` (oct-code_review U+F4AF) new reviews by others, joined with ` | `. A new review is a review that someone else submitted after your last review or comment (an approval, a change request or a review comment).
  - `re-review`: your last review approved or requested changes, and new commits came after it (your review is superseded). It takes the place of the commit count; comments and reviews follow with ` | `.
  - `commented`, `chg requested`, `approved`, `merged`, `closed`. A stopped session no longer adds `· <age>`.
- **AUTHOR:** its own column, without `( )`, the first name capitalised; a bot PR `Alex 🤖` in italics (robot after the name since row 58).
- **TICKET:** its own column with the ticket ID (from the PR title, branch or the ticket group of #49), removed from TITLE. Empty when there is none. Tickets and projects show their own ID.
- **AGE:** the age, as now; it turns yellow after `ZSE_AGE_WARN` (1 day) and red after `ZSE_AGE_LATE` (3 days) for rows that need you (SH rows keep 4 h / 1 day).

**Shading (attention first):** what the row needs from you sets a bar in the first cell and the text weight. Rows have no background colour: fzf 0.72 keeps a row's own ANSI background on the current row, so a tinted row hid the cursor line (and the amber tint looked brown).

| Row | Marker |
|---|---|
| needs you: `pending`, new items, `re-review`; a ticket or project in progress; waiting for input | amber bar `▊` (`ZSE_ATT_COLOR`, ffaf00), bold |
| SH row that needs you | the red SH bar, bold |
| waiting on others: `commented`, `chg requested`; running without input | no bar |
| done: `approved`, `merged`, `closed`, stale | no bar, text grey (8a8a8a), name struck through |

**Repo colour:** the repo part of the session name (`rev-infra-7812`) and the TICKET column keep a colour per repo, as text colour only (`ZSE_REPO_COLOR`; muted since roadmap #58): nix-configs grey 9e9e9e, the work repos from the work file, any other repo a stable colour from `ZSE_REPO_COLOR_POOL` by a hash of its name.

**Done rows readable:** a merged, closed or stale row is grey text on the plain background (no dim).

**Current row:** no underline. The current row is bold, on a light slate background (`bg+` 3d4a66), with an amber pointer `▌`. This works on every row because no row has its own background.

**Column widths:** a Nerd Font glyph (Private Use Area) is one cell. zsh counts it as zero or one cell, depending on its wcwidth data; `_z_width_r` adds one cell only for the glyphs that zsh counts as zero. (It added one for every glyph, so a STATUS with `` or `` moved its row one cell left per glyph.)

**Header:** `   STATUS             SESSION  AUTHOR  TICKET     STATE  AGE  TITLE`, aligned with the rows.

### zse: AWS profile recommendation (roadmap #65)

Concinnity only. Builds on rows 59, 63 and 64. Today a session gets AWS
profiles only from `-a`, the registry (a session that starts again) or
`zse aws NAME PROFILE...`; no scenario looks them up. With row 64 a session
without profiles has no AWS tools, so a good default matters more.

**When.** Once, when zse creates a session that has no registry entry and no
`-a`: `zse NAME`, `zse -l ticket|review|code …`, the picker and the review
picker. Not when a session starts again (`restore`, `restart`, resume): the
registry value stays, also an empty one (`zse aws NAME none`). A session
removed with `zse kill` and started again is new.

**What.** Only `*.core-admin-read` profiles that exist in `~/.aws/config`. A
rule that names a write profile maps to its read sibling. Write profiles are
never proposed (row 63: write access only by `assume`, by hand).

**Sources, in this order; the result is their union, at most
`ZSE_AWS_RECOMMEND_MAX` (3) profiles:**

1. **Local rules** in `~/.config/zse/aws-rules` (not in the repo: account
   names are internal). One rule per line, `KIND PATTERN PROFILE[,PROFILE…]`:
   - `repo OWNER/REPO` — the session's repo;
   - `team KEY` — the ticket's team key (`KEY-123`);
   - `path GLOB` — a changed file of the PR (review sessions).

   Patterns are globs, case-insensitive; `#` starts a comment.
2. **Account names in the text:** the ticket title, the PR title, body and
   branch name. A word that equals the account part of a read
   profile (`<account>.core-admin-read`) counts; matching is whole-word and
   case-insensitive, and words shorter than 4 characters do not count.

No source matches: no proposal; the session starts without profiles (row 64).

**How it is applied.**

- **Foreground start in a terminal** (`zse …` from outside Zellij): one line
  before the start, `zse: AWS for 'NAME': a.core-admin-read, b.core-admin-read
  (repo rule, ticket/PR text) — [Y]es / [n]o / [e]dit:`. The reasons are
  `repo rule`, `team rule`, `path rule` and `ticket/PR text`. Enter accepts. `n` starts without
  profiles (the registry keeps the empty value). `e` opens the list in the
  line editor.
- **Background start, picker, review picker:** no question. The proposal is
  applied, the start message shows it with the reason, and
  `zse aws NAME none` or `zse aws NAME PROFILE…` changes it. Read profiles only
  give read access through the MCP, so a wrong proposal costs one 1Password
  prompt, not a risk.
- The registry stores the reason (`aws_reason=repo rule, ticket/PR text`), and
  the picker preview shows it.
- Rules run locally and fast, with no extra API call: a review session's
  `gh pr view` (for the title and hint) also returns the body, branch and
  changed files in the same call; a ticket session uses the title that zse
  reads for the hint (not with `-t`). For other sessions (a plain `zse NAME`)
  only the `repo` rules apply, from the start directory's `origin` remote.

**Outside this repo.** `/ticket-start` (taktile-skills) can call
`zse aws "$ZELLIJ_SESSION_NAME" PROFILE…` when the ticket names an account
that zse did not find. It never sets a write profile.

**Tests.** With a fake `~/.aws/config`, a fake rules file and fake ticket and
PR data: each source alone, the union and its limit, a write profile in a rule
maps to its read sibling, short and partial words do not match, the restart
path keeps the registry value, `n` records the decision, background start
applies without a question.

### zse: usage and resource stats (roadmap #78)

**Goal:** know what the zse sessions cost in memory, CPU and tokens, per session and per use case, before #79 stops sessions automatically, and see the effect afterwards.

**Collector:** `zse-agent`, a launchd agent (`launchd.agents.zse-agent` in home-manager, concinnity only, `StartInterval` 300 s). Each run is `zse agent tick`: it samples resources, reads new transcript lines, and (from #79) runs the hibernation rules. One run at a time (a lock in `~/.local/state/zse/agent/`); a run that takes longer than 60 s stops with a log line. It does nothing on battery below 20 %.

**Resources (every run):**
- For each running zse session: the process tree under the session's Zellij server (`ps -axo pid,ppid,rss,%cpu,etime,comm`, matched by the server's socket name), summed as RSS (MiB) and CPU (%), and split into Claude, MCP servers (children of Claude that are not shells), panes and Zellij.
- System: memory pressure (`memory_pressure -Q`), swap used (`sysctl vm.swapusage`), load average, and the number of running sessions and Claude processes.
- One JSON line per run to `~/.local/state/zse/metrics/res-<YYYY-MM>.jsonl`: `{at, sys: {pressure, swap_mb, load1}, sessions: [{name, use_case, rss_mb, cpu, claude_mb, mcp_mb, mcp_n}]}`.

**Tokens:**
- Source: the Claude transcripts `~/.claude/projects/*/*.jsonl`. Each assistant line has the model and `usage` (input, output, cache read, cache write). zse maps a transcript to its session through the registry (`conversation_id`), and so to the use case. A transcript with no session counts as `other`. zse's own `claude -p` calls (roles lookup, Linear status, cover requests) run in their own working directory `~/.cache/zse/claude-p/<caller>/` (now `$HOME`), so their transcripts land in their own project folder and count as `zse:<caller>`.
- Incremental: the agent keeps the byte offset per transcript (`~/.local/state/zse/metrics/offsets.json`) and reads only new lines. Totals per day, session and model go to `tok-<YYYY-MM>.jsonl`.
- Cost: an estimate from a price table per model (`home/modules/zse-prices.json`, USD per million tokens for input, output, cache read, cache write; updated by hand). Shown as "≈", never as a bill.
- Not used: Claude Code's OpenTelemetry export (it needs a collector and does not know the zse session).

**Derived values:**
- Per use case and day: sessions, active Claude time (activity `busy`, from the `claude agents` data the picker already reads), tokens, cost.
- Reviews: time from the review request to my first review; tokens per review.
- Tickets: tokens and days from start to the merged PR.
- Prompt-cache hit rate (cache read ÷ all input).
- Session start time (`zse` start to the first Claude prompt), stops and restores (from #79: hibernations and wakes).

**Output:**
- `zse stats [--days N] [--by use-case|session|model]`: a table in the terminal (default 7 days, by use case): sessions, active time, tokens in / out / cache, ≈ cost, average and peak RSS. `--json` for scripts.
- `zse stats --html`: a local dashboard `~/.local/state/zse/metrics/dashboard.html` (style of the review improver's), opened with `open`: tokens and cost per day and use case, memory per session over time, system memory pressure, the 10 most expensive sessions.
- The picker shows one line once a week (Monday): `last week: 412k tokens ≈ $38 · peak 9.1 GB in 14 sessions`.

**Privacy and size:** local files only, no upload. No prompt or answer text is stored, only counts. Files older than 6 months are removed by the agent.

**Tests:** fake `ps`, `memory_pressure` and `sysctl` output; fake transcripts in a temp dir (several models, cache lines, a transcript with no session, a `claude -p` call); offsets (a second run reads only new lines); the price table; `zse stats` table and JSON; no real state. `just check`, `just build concinnity`.

**Docs:** `docs/usage/zellij.md` (`zse stats`, the agent).

**Steps (PRs):** 1. the agent, the resource samples and `zse stats` for them (done); 2. tokens and cost, the derived values, `--by model`, the HTML dashboard and the weekly picker line.

**Part 1 as built (deviations and details):**
- **Agent:** `zse-agent` (a zsh script; `launchd.agents.zse-agent`, label `com.juliusblank.zse-agent`, behind the option `custom.zse.agent.enable`, on in concinnity), `RunAtLoad`, `ProcessType` `Background`, output to `~/Library/Logs/zse-agent.log`. The 60 s limit: the run is a new zsh under `timeout`, so a stuck `gh` or `claude -p` stops too. A lock older than 10 min counts as left over. A good run writes a `debug` line to `zse log`; a skipped run (lock), a stopped run and errors write `info` / `error` lines.
- **Line format:** `{at, sys: {pressure, free_pct, swap_mb, load1, sessions_n, claude_n}, sessions: [{name, use_case, rss_mb, cpu, claude_mb, mcp_mb, mcp_n, procs}]}`. `at` is epoch seconds; the file month is UTC. `pressure` is the kernel level (`kern.memorystatus_vm_pressure_level`: `normal`, `warn`, `critical`); `free_pct` is the free memory of `memory_pressure -Q` (added). `procs` counts the processes of a session (added). The process tree is the session's Zellij server and everything under it; `mcp_mb` / `mcp_n` are the children of Claude that are not shells and their trees (a Bash tool's shell counts with the panes). Not counted: the Zellij clients (they are not under the server). A running Zellij session that is not in the registry counts as use case `other`. No split column for the panes (it is `rss_mb` minus Claude and MCP).
- **#79 hook:** the stale refresh of #49 runs only before `zse-hib tick`, that is only when a `zse-hib` command exists; without it the tick makes no network or Claude call. `zse-hib tick` gets no arguments; its exit status and output go to `zse log`, never stop the tick.
- **`zse stats`:** `--by use-case` (default) or `session`, `--days N` (7), `--json`. Columns: sessions, run time (samples × 5 min), average and peak RSS, average CPU, for a session also the most MCP servers. A use case's RSS and CPU are the sum over its sessions in each sample. A last row for all sessions and a system line: share of samples with pressure `warn` / `critical`, lowest free memory, peak swap, average load. Not yet: active Claude time, tokens, cost (step 2).
- **Size:** about 120 bytes per session per sample, so about 0.35 MB per day with 10 sessions.

**Part 1b: the session's resources in the Claude status line:**
- **Goal:** while I work in a session, I see what this session costs now, without opening the picker or `zse stats`. Not in the picker (the sessions view stays as it is) and not in the Zellij bar: the bar is Zellij's built-in `compact-bar`, which cannot run a command; a bar that can (zjstatus) is not in nixpkgs and would change every layout.
- **Where:** the Claude Code status line of row 75 (`home/modules/zse-statusline.sh`), under the prompt of every Claude in a zse session. The resources come after the AWS part (two spaces between them); without an AWS profile the line has only the resources. The AWS part does not change.
- **Look:** `󰍛 1.4G · cpu 7% · mcp 3`: the memory icon (Nerd Font `nf-md-memory`), the session's RSS (`rss_mb`: the whole process tree; `640M` below 1 GiB, else GiB with one decimal), CPU in % (rounded), the number of MCP servers (`mcp_n`; left out when 0). Dim when normal; the memory part amber (`#ffaf00`) above `ZSE_MEM_WARN_MB` (default 1500) and red (`#ff5f5f`) above `ZSE_MEM_HIGH_MB` (default 3000), the rest stays dim. `NO_COLOR` gives plain text. The two values come from the environment, else the work file.
- **Data:** only the last line of this month's `res-<YYYY-MM>.jsonl` (UTC month; `tail -n 1`, one `jq` call), the entry whose `name` is `$ZELLIJ_SESSION_NAME`. No `ps`, no network. Empty when: not in Zellij, no file (also for the first minutes of a month until the agent writes the first line), the line is older than 15 min (`at`), or the session is not in the line. The status line refreshes when Claude redraws it; the data changes every 5 min (agent tick).
- **Safe:** the icon is written as byte escapes (as the AWS icon), so the script works under the C locale; size numbers use integer arithmetic (no locale decimal sign).
- **Tests:** `zse_statusline_test.sh` with a fake metrics file in a temp `XDG_STATE_HOME` and a fixed clock (`ZSE_NOW`): normal, amber and red values, MiB and GiB, no MCP, stale line, no session in the line, outside Zellij, no file, `NO_COLOR`, together with an AWS profile.

### zse: automatic hibernation (roadmap #79)

**Goal:** sessions that do not need a running Claude stop by themselves, and come back with their conversation when I need them. Hibernation is `zse stop` with a reason: the registry and the conversation stay, a restart continues the conversation (`--continue`).

**Runs in:** `zse agent tick` (#78), every 5 min. It first runs the stale refresh of #49 (one GraphQL call for all PR states; Linear through `claude -p` keeps its 6 h TTL), with a shorter GitHub TTL (5 min) for reviews that a rule below waits on. When the Claude sign-in has expired (`Failed to authenticate`), zse's `claude -p` calls (`_z_claude_p`) stop for `ZSE_CLAUDE_AUTH_PAUSE` (3600) s, write a `warn` line to `zse log` and show `⚠ Claude sign-in expired` in the picker header until a call works again (friction 12613bde: before, a failed Linear lookup ran again on every tick, about 150 failed calls in a day, with stderr hidden).

**Rules** (each value in the work file; `0` turns a rule off):

| Session | Condition | Action | Default |
|---|---|---|---|
| review | my latest review approves the current head, and nothing is new since | stop | `ZSE_HIB_APPROVED_MIN` 60 |
| review | my latest review requests changes, and no new commit since | stop | `ZSE_HIB_CHANGES_MIN` 240 |
| ticket, project | the Linear issue or project is completed or canceled, or the ticket's PR is merged | stop | at once |
| any | no client attached, Claude `idle` or `exited`, no transcript write | stop | `ZSE_HIB_IDLE_MIN` 480 |
| review, ticket | the PR is merged or closed | close offer in the picker | `ZSE_HIB_CLOSE_MIN` 120 |

A session that waits for input (`input needed`) counts as idle after `ZSE_HIB_IDLE_MIN`: the question is still there after `--continue`.

**Never stopped:** a session with a client attached; a session whose Claude is `busy` or has running agents; the shift session of the current week; a session in `ZSE_HIB_KEEP` (names or globs); the session in which the picker runs.

**Modes:** `ZSE_HIBERNATE=dry` (default for the first week): the agent writes what it would do to `zse log` and the picker shows `⏾? <reason>`, but stops nothing. `on`: it stops. `off`: no rules (the stats still run).

**Stopping:** `zse stop <name>` with reason `hib:<rule>` and time in the registry (`hib_reason`, `hib_at`). The picker shows a stopped session with `⏾ approved 1h` in STATUS. Enter restarts it as now. `zse log` gets one line per stop.

**Watching stopped sessions:** a stopped review has no `zse-ci` pane, so the agent does its work for stopped reviews: new commits after my review, a new review request for me, a new comment that mentions me, merged or closed. It writes the same state file that `zse-ci` writes, so the picker shows `new` as for a running session. A stopped ticket session gets: its PR got a review or a failed check.

**Notification** (no automatic restart):
- A macOS alert that stays until clicked, with a sound: `alerter` (MIT; not in nixpkgs). Our own derivation `home/modules/alerter.nix` (`custom.alerter.enable`, concinnity) installs the upstream release zip (`fetchzip`, pinned version and hash, aarch64-darwin only: upstream has no Intel build); no Homebrew tap, no build from source (it would need the Apple SDK and Swift). The zip holds one bare, signed and notarized binary with an embedded Info.plist; it posts as Terminal (`--sender` default `com.apple.Terminal`), so no app bundle is needed, and the notification permission and the alert style are Terminal's (they stay after an update). Fixup is off, so the signature stays valid. An `upstream-watch` issue reminds of new releases every 30 days (the watch checks only issue and PR states, so a release gets the date reminder). A plain banner disappears too fast. All zse notifications go through `zse-notify [--sticky] [--sound] [--session NAME] --title T --message M` (`home/modules/zse-notify.sh`, done): alerter in the background (the caller never blocks); `--sticky` waits for a click, at most `ZSE_NOTIFY_STICKY_S` (3600 s: alerter 26.5 leaks memory while it waits, upstream issue 77), else a banner of `ZSE_NOTIFY_BANNER_S` (10 s); a click runs `zse switch NAME` in the caller's Zellij session. Without `alerter`, or when it fails: `osascript` `display notification` (a banner) and a line in the zse log. No quiet switch yet (the on-call muting of #80 step 3 comes later). Text: `<type icon> <session>: <what happened>`; a click switches to the session (`zse switch`).
- A count in the picker's Zellij tab name (`pick ⏾3`): stopped sessions with news.
- At most one alert per session per event; news that arrives while the session runs gives no alert.

**Close offer:** a session whose PR has been merged or closed for `ZSE_HIB_CLOSE_MIN` gets a row at the top of the sessions view: `close: 3 sessions done (merged / closed)`. Enter on it shows the list with what goes (session, worktree when it is safe, conversation; the rules of `zse kill` in #49) and one `y/N` for all; `Ctrl-x` on a single row works as now. The agent never kills a session.

**Measure:** the #78 stats count hibernations, wakes (a restart after a stop) and the memory freed; the dashboard compares the week before `on` with the week after.

**Not in scope:** automatic restart; webhooks (polling is enough at 5 min); rules for `explore` and `daily` other than idle.

**Tests:** zsh checks with stubbed `gh`, `claude agents`, `zellij` and the clock: each rule and its threshold, `0` turns a rule off, the never-stopped list, dry and on modes, the stopped-review watch (new commits, new request, merged), one alert per event, the close row and its confirmation; no real sessions. `just check`, `just build concinnity`; manual: one week dry, compare with `zse log`, then `on`.

**Docs:** `docs/usage/zellij.md` (hibernation, the work-file values, the close row). Two PRs: (1) the rules, stop and dry mode; (2) the watch, the alerts and the close row.

**As built (deviations and details):**
- **One PR** instead of two. `zse-hib` is a bash script (`home/modules/zse-hib.sh`, tests `zse_hib_test.sh`), installed only with `custom.zse.agent.enable`. It decides on facts that zse gives it (`_z_hib_facts` in `zse.zsh`: registry, `claude agents`, `zellij action list-clients` per running session, review state files, stale cache, the work-file values) and stops with `zse stop`. The launchd agent now sets `ZELLIJ_SOCKET_DIR`, so that it sees the sessions.
- **Rules:** the approval and change-request times are the review pane's new `base_at` (my last review; `zse-ci.jq` and `zse-ci.sh` write it); without it (state files of panes started before the deploy) the time the agent first saw the state counts. `changes` needs the state `submitted` / `chg requested` (no new comment either). The idle rule also counts a session where no Claude runs (`?`), and from the last time the agent saw a client attached. Clients that cannot be read count as attached. A merged review is not stopped by a rule (only the close row and the idle rule apply to it), as in the table.
- **Stale refresh:** while hibernation is not `off`, the agent's refresh uses a GitHub TTL of 5 min (`ZSE_HIB_GH_TTL`) for all sessions (still one GraphQL call); it now also stores when a PR was merged or closed (`gh_done_at`), which the close row needs.
- **Registry:** `hib_reason` is the short reason (`approved`, `chg requested`, `merged`, `done`, `canceled`, `idle`); the log says `hib:<rule>`. A start (`_z_reg_write`) removes `hib_reason` and `hib_at`. A wake is detected by the agent (a session it stopped runs again).
- **Watch:** stopped reviews that are not yet merged or closed, and stopped tickets with a worktree branch; it also runs in `dry` mode (it stops nothing). The first watch of a session records what is there, so news from before the stop gives no alert. Events: new commits, a new comment or review by someone else, a mention, a new review request for me (shown as `re-review`), merged / closed; for a ticket's PR a review by someone else or a failed check. Merged / closed gives a banner without sound, everything else `--sticky --sound`. A click switches the Zellij client that is attached at the time of the alert (the agent runs outside Zellij); without one the alert has no click action.
- **Picker:** the count `⏾N news` is at the start of the sessions view's header line, not in a Zellij tab name (the picker is a floating pane). A stopped session with news shows it in STATUS (`⏾ CI failed`; a review shows its own `new` badge); a merged or closed review keeps its own badge. The dry-run badge `⏾? <reason>` is only for the rules that add information (`approved`, `chg requested`, `merged`, `done`, `canceled`); the idle rule gives no badge, because STATE already says `idle` (in dry mode almost every row had `⏾? idle`). STATUS then keeps what it shows without hibernation, and the preview names the dry-run stop. A stopped session keeps `⏾ <reason> <age>`, also `⏾ idle 8h` (STATE says `stopped`). The close row says `close: N sessions done (2 merged, 1 closed) · Enter lists what goes`.
- **Measure:** the events go to `~/.local/state/zse/metrics/hib-<YYYY-MM>.jsonl` (`stop`, `wake`, `would`, with the session's RSS in the last sample); `zse stats` (and `--json`) ends with `hibernation: N stops (X freed) · M wakes · K dry-run stops`. The before / after comparison waits for the dashboard of #78 part 2.
- **Not built:** the on-call muting of the alerts (#80 step 3).

### zse: done sessions stop and close by themselves (roadmap #93)

**Goal:** every session has a clear "done" signal. A done session stops by itself (#79), and closing it takes one y/N in the picker.

**Problem (2026-12-21):**
- `code` sessions (also the ones the picker's weekly rows start), `daily` and `explore` sessions have no done rule (#49 left them out). The only signal is `idle 14d`, which does not count as stale. Finished sessions stay in the picker for weeks.
- The ticket rule looks for a merged PR from the branch of the worktree `<repo>/.claude/worktrees/<ticket-id>`, where `<repo>` is the repo of the session's start directory. That repo is often wrong: a ticket session that starts in another ticket's worktree, in a main checkout or in the wrong repo (#89) finds no PR. On 2026-12-21 no ticket session had a merged PR in the stale cache; only the Linear state marked tickets as done.

**Done signals** (the first that matches gives the reason; all of them count as stale in #49 and as `done` in #79):

| Session | Done when | Reason shown | Source |
|---|---|---|---|
| any | the session has a `done` marker (below) | `✓ done: <reason>` | registry `done_at`, `done_reason` |
| review, ticket, project | the rules of #49, unchanged, except the ticket PR lookup (below) | as now | as now |
| code with its own worktree (`wt` in the registry) | no marker, and all of: the worktree is safe to remove (the `zse kill` rules of #49), at least one PR has the worktree's current branch as head, every such PR is merged or closed, and no transcript write for `ZSE_DONE_QUIET_MIN` (120) min | `✓ merged` | the batched GraphQL call of #49 (the worktree's repo and branch) |

**Ticket PR lookup:** the batched GraphQL call searches by ticket ID, not by branch: `search(query: "is:pr author:@me <ID>", type: ISSUE)` across all repos, matching the ID in the head branch, the title or the body (as `zse-ci` already does for reviews). The ticket counts as merged when at least one PR matches, every matching PR is merged or closed, and at least one is merged. The Linear rule stays.

**The `done` marker:**
- `zse done [REASON]` in a zse session (the session from `ZELLIJ_SESSION_NAME`), or `zse done NAME [REASON]` outside one: writes `done_at` (epoch s) and `done_reason` (one line, at most 60 characters; default `finished`) to the registry and refreshes the picker. `zse done --undo [NAME]` removes them.
- Claude sets it. `zse-claude` adds one line to `--append-system-prompt` in every zse session: "When this session's task is finished and nothing waits for the user (PRs merged or handed over, questions answered, no open question to the user), run `zse done \"<one-line reason>\"`. Do not run it while work or a question is open." The weekly picker rows need nothing more: their skills end, and Claude sets the marker.
- The marker expires when the session goes on: a transcript write more than `ZSE_DONE_GRACE_MIN` (10) min after `done_at` removes it (Claude's last reply after `zse done` falls into the grace time). A start of a stopped session (`_z_reg_write`) keeps it; only a new transcript write removes it.

**Stop (#79):** a new rule `any | done (marker or rule above) | stop | at once`, with the same never-stopped list as now (a client attached, Claude busy or running agents, this week's shift / on-call session, `ZSE_HIB_KEEP`). `hib_reason` = `done`.

**Close:**
- The close row of #79 counts every done session, not only merged or closed PRs: `close: N sessions done (2 merged, 3 done, 1 closed) · Enter lists what goes`, after `ZSE_HIB_CLOSE_MIN` (120) min. One y/N for all; the rules of `zse kill --yes-safe` (worktree only when safe, own conversation).
- **Automatic kill (off):** `ZSE_DONE_KILL_DAYS` (default `0`: off). When it is above 0, the agent kills a session that has been stopped and done for that many days with `zse kill --yes-safe`; a worktree that is not safe stays, and the session then stays too (the close row shows it). Each kill goes to `zse log` and the #78 metrics. This changes the #79 rule "the agent never kills" only when the value is set.

**Not in scope:** done rules for `daily` and `explore` sessions other than the marker; a done signal from Linear for `code` sessions; changes to the weekly skills.

**Tests:** zsh checks with stubbed `gh`, `claude agents`, `zellij` and the clock (no real sessions or network): `zse done` and `--undo` (inside and outside a session, reason length); the marker expires after a later transcript write and stays inside the grace time; the code rule (safe worktree plus merged PR plus quiet: done; dirty, local-only commits, open PR, no PR, recent write: not done); the ticket search (ID in branch, title, body; one open PR keeps it open; only closed PRs: not merged); the hibernation stop for `done`; the close row counts; `ZSE_DONE_KILL_DAYS` `0` kills nothing, `>0` kills only after the time and only with a safe worktree. `just check`, `just build concinnity`.

**Docs:** `docs/usage/zellij.md` (`zse done`, the done reasons, the close row, `ZSE_DONE_KILL_DAYS`); `zse-work.example.zsh` (the new values). One PR.

**As built (deviations and details):**
- `_z_done` (in `zse.zsh`) decides for the picker, the stale reason and the facts of `zse-hib`, which get `done: {reason, why, at}`. It reads the transcript only when a marker or a done PR is there, so the picker stays fast. A code session without a transcript counts as quiet.
- The stale refresh removes an expired marker. It stores the PR state of a code session (`gh`: `open`, `merged`, `closed` or `none`) and `wt_safe` (`_z_worktree_safe`, run only when the PRs are merged or closed). A ticket's state is `none` when no PR names the ID (it was `open`). The ID must stand alone (`PCS-1` does not match `PCS-10`).
- `zse kill --auto`: `--yes-safe` that also refuses when the worktree is not safe. The automatic kill counts from the agent's stop (`hib_at`), so only a session that the agent stopped and that has not run since can go; a session stopped by hand stays. "Still done" also covers the ticket, project and review rules (`gh` merged / closed, Linear completed / canceled). No kill in `dry` mode.
- The close row counts from `done.at` (the marker's time, or the newer of the merge time and the last transcript write).
- The system-prompt line is only for the session's main Claude pane (not for the extra panes with `ZSE_CONV_KEY`); it shares one `--append-system-prompt` with the AWS line.
- Fixed on the way: the close row's "what goes" line now finds the worktree of a code session that starts in its worktree (#90), as `zse kill` does.
- Fix after the first day (2026-12-21): a ticket with one merged PR and more work (Linear `started`) was stopped as done, and stopped again 2 min after I started it. Now Linear decides for tickets and projects (a merged PR counts only when the Linear state is unknown, also for the close row and the automatic kill); a session that I start again after a stop by the agent is not stopped again by the same rule while it runs (`woken` in the agent's state; the idle rule still applies); a ticket session whose start could not read the Linear title gets it at the next stale refresh (`issue-title` lines in the Linear call), and the failed start lookup goes to `zse log`.

### zse: on-call layout (roadmap #80)

**Goal:** while I am on call, one place that shows what is hot (pages, firing alerts, incidents) and what is cooking (alerts without an incident, recent changes), with nothing else in the way. During an incident, the incident gets the focus. The release and support views of #55 are not part of it.

**Use case `oncall`:** `zse -l oncall` starts or switches to `oncall-<ISO year>w<ISO week>`, in the *shifts* group with its own icon. It starts in `$HOME`. The roles lookup of #55 also reads the on-call schedule (`ZSE_ONCALL_SCHEDULE`, an incident.io schedule ID in the work file) and writes `oncall` and `oncall_until` to `roles.json`. Not on call: the radar still works, but no alerts are muted and the tab name says `radar (not on call)`.

**Tab 1 · `radar`:** Claude (left, 40 %; its own conversation; first prompt: a one-screen brief of the radar data, read only) · `zse-radar` (right, 70 %) · shell (right, 30 %). `zse-radar` shows one list in four blocks, each sorted by urgency, then by age:

| Block | Content | Source |
|---|---|---|
| Pages | escalations to me: not acknowledged first, with the wait time; acknowledged ones dimmed | incident.io `escalation_list` |
| Incidents | open incidents of all teams by severity, with lead and age; an incident I am in (any role) first and red | `incident_list`, `incident_show` |
| Firing | firing alerts grouped by source and title, with priority and start time; an alert without an incident is "cooking" (amber) | `alert_list` |
| Changes | changes of the last `ZSE_ONCALL_CHANGES_H` hours (2): deploys, infra applies, feature flags | incident.io `change_event_list`; GitHub runs of the workflows in `ZSE_ONCALL_DEPLOY_WORKFLOWS` (`owner/repo:workflow` pairs, work file) |

- A change that started within 30 min before a firing alert of the same service gets a `◆` mark on both rows ("changed just before").
- Optional health line at the top: the metrics in `ZSE_ONCALL_METRICS` (names and thresholds, work file) through incident.io `metric_query`; a value over its threshold is red. Empty: no line.
- Refresh: one `claude -p --model haiku` call with the read-only incident.io tools, every 60 s while on call (5 min otherwise), cached in `~/.cache/zse/oncall/`; the GitHub runs with one `gh` call. A failed call keeps the old data and shows its age in red.
- Keys: `o` opens the row, `L` makes an incident the incident tab's incident and switches to it, `a` asks Claude about the row, `r` refresh, `q` quit. No key writes to incident.io: acknowledging stays in the incident.io app.
- Alerts: a new page gives a persistent macOS alert with a sound (`zse-notify --sticky --sound`, the `alerter` of #79), at most one per page; a new incident of sev1 or sev2 a normal one (`zse-notify`, a banner). A click on either switches to the on-call session.
- The tab name shows the most urgent thing: `radar ⚑ page 3m`, `radar 🔥 INC-12`, `radar ◆ 2 cooking`, or `radar` when calm.

**Tab 2 · `incident`:** the incident tab of #55 (`zse-inc`, timeline, `/shift:incident-lead`). The choice is shared with the shift session (`~/.cache/zse/shift/incident.choice`). In the on-call session the choice is automatic: when I am paged into an incident, or I am its lead, comms or ops, that incident becomes the tab's incident (unless I chose one by hand), and the radar tab name shows it.

**Less noise while on call:** while `roles.json` says `oncall`, the picker's review and request alerts are muted (they still show in the picker), and the #79 hibernation alerts wait until the shift ends. Pages and incidents always alert.

**Prod access:** the shell pane prints the read profile of the affected account as a hint (from the incident's accounts, as `zse-inc` does) and never assumes it; the AWS badge of #75 marks it.

**Work values:** `ZSE_ONCALL_SCHEDULE`, `ZSE_ONCALL_CHANGES_H`, `ZSE_ONCALL_DEPLOY_WORKFLOWS`, `ZSE_ONCALL_METRICS`, `ZSE_ONCALL_TEAMS` (filter for incidents; empty: all). Neutral examples in `zse-work.example.zsh`.

**Not in scope:** acknowledging or escalating pages, posting to incident.io or Slack, dashboards other than the health line.

**Tests:** `zse_radar_test.sh` with a stubbed `claude` and `gh`, temp dirs, a fake clock and a temp work file: block order and colours, the "changed just before" mark, one alert per page, the tab name, `L`, the automatic incident choice, muting on and off. `just check`, `just build concinnity`.

**Steps (PRs):** 1. use case, roles lookup, radar with pages, incidents and firing alerts (done; the layout already has the incident tab of #55 with the manual choice; page alerts go through `zse-notify` and `alerter`, see #79); 2. change feed and the "changed just before" mark, health line; 3. automatic incident choice and muting.

### zse: code sessions in a worktree (roadmap #90)

**Problem.** Many Claude sessions work in the same repos at the same time. A `code`
session starts in the main checkout (`~/github/<owner>/<repo>`), so a branch switch or a
commit there changes the files under every other session and under my own shell. This
happened on 2026-12-18: a weekly picker session switched `nix-configs` to a new branch,
and my `git pull` failed. Today only `ticket`, `explore` and `review` sessions get a
worktree (`.claude/worktrees/<name>`).

**Which sessions.** Every new session whose use case works on code in a git repo:
`code`, and the code sessions that the picker's weekly rows register directly (the
manual-request report, the friction triage, the review improver). Not: `review` (already
a detached worktree at the PR head), `ticket` and `explore` (already a branch worktree),
`shift` and `oncall` (no repo), and any session whose start folder is not in a git repo
(it starts there, as today).

**Worktree.** zse calls a new helper `_z_code_worktree ROOT NAME` before `claude`
starts: `git fetch origin`, then `git worktree add --detach
ROOT/.claude/worktrees/<name> origin/<default>` (the existing helpers `_z_default_branch`
and the fetch check of `_z_branch_worktree`; a failed fetch stops the start, so no
worktree comes from a stale base). The session's registry `dir` is the worktree, and
`wt` holds its name. A worktree that exists already is reused as-is (a restart).
A start folder that is already a linked worktree (for example a ticket worktree), a
folder outside git, and a start with `-r` (resume: Claude finds the conversation by
its folder) start where they are. `ZSE_CODE_WORKTREE=off` turns the worktree off
(the test suite does, except in the #90 block, so no test fetches a real remote).

**Branch.** Detached at the start, because a `code` session does not know its topic
yet. Claude makes the topic branch inside the worktree with `git switch -c
<type>/<topic>` (the global Claude rule says so). A second topic in the same session
gets its own new worktree from the main checkout, by the same rule. zse never makes a
`wip/` branch, so no branch is left that nobody named.

**Clean-up.** `zse kill NAME` and the stale-session clean-up (#49) remove the worktree
with `_z_cleanup_worktree`, which keeps it when it has uncommitted changes or commits on
no remote branch. A detached worktree with no own commits is removed.

**First prompt.** Unchanged. The worktree path is the session's working directory, so
Claude sees it in its environment.

**Not in this row:** moving existing `code` sessions (they keep their folder until they
are killed); a check that warns when the main checkout is not on its default branch
(could be a later status line).

**Done when:** a new `code` session in a git repo starts in
`.claude/worktrees/<name>`, detached at the fetched default branch; the main checkout's
branch and files do not change; a picker weekly row starts in a worktree; `zse kill`
removes a clean worktree and keeps one with unpushed commits; a session outside a git
repo starts as today; `zse_test.zsh` covers each case with a stub `git fetch`.

### zse: ticket session in the ticket's repo (roadmap #89)

**Problem.** Roadmap #85 finds the ticket's repo only when `zse … <TICKET-ID>` starts
outside a git repo. Started inside a repo (for example from the last session's
checkout), the session starts there even when the ticket's work is in another repo.
Claude then reports that it cannot make the change from this worktree, and the session
must be started again with `-C DIR`.

**Repo of the ticket.** `_z_ticket_info` runs for every new ticket session without
`-C` (today it is skipped when `-H HINT` is given inside a repo; about 10 s). Line 3 of
its reply changes to one of:
- `LINKED owner/name`: the repo of the PRs or branches linked to the issue;
- `GUESS owner/name`: no linked PR; the repo that the issue text, team or project
  points to. The prompt lists the local checkouts (`owner/name` under
  `ZSE_GITHUB_DIR`, default `~/github`) and allows only one of them;
- `NONE`.

**Current repo.** `owner/name` of the start folder's git repo: from the path under
`ZSE_GITHUB_DIR`, else from the `origin` URL. A worktree counts as its main repo.

**Start folder:**

| Case | Start folder |
|---|---|
| `-C DIR` given | `DIR`, no check. |
| Ticket repo = current repo, or `NONE` inside a repo | The current folder (as today). |
| `LINKED`, another repo, checked out | The linked repo; an info line says so (`starting in ~/github/o/r (the repo of its linked PRs), not in o2/r2`). |
| `LINKED`, not checked out | In a terminal: the #85 list, with the current repo first. Without a terminal: the current repo, with a warning. |
| `GUESS`, another repo | In a terminal: a short list (fzf): the guess, the current repo, then the other checkouts; Enter takes the guess. Without a terminal: the current repo, with a warning that names the guess. |
| Outside a git repo | As #85; a `GUESS` is the first entry of the list. |

**Decisions:**
- A linked PR is strong evidence, so zse does not ask. A guess is weak, so zse asks,
  with the guess as the default.
- No change for an existing session: `zse NAME` attaches as today; the check runs only
  when a new session is made.
- The guess comes from the same Claude call; no second call.

**Done when:** a ticket with a linked PR in repo A, started from a checkout of repo B,
starts in A; a ticket without a linked PR, started from B, offers the guessed repo first;
`-C DIR` still wins; started from A it starts in A with no question; `zse_test.zsh`
covers each row of the table with a stub Claude reply.

### zse: PR conflict check (roadmap #86)

> **Built (2026-12-18), not deployed yet.**

**Problem:** a PR of mine gets merge conflicts when another PR merges first (for example roadmap rows on lines next to
each other). I see it only when I open the PR. A Claude cron job checked for conflicts, but it ran only while its
session was open.

**Design:** `_z_agent_conflicts` in `zse.zsh`, called at the end of each agent tick (`zse agent tick`, every 5 min):

- At most every `ZSE_CONFLICT_CHECK_S` seconds (default 1800; `0` turns it off). The time of the last check is in
  `~/.local/state/zse/agent/conflicts-at`.
- One GraphQL search (`gh api graphql`, 20 s limit) for `ZSE_CONFLICT_QUERY` (default
  `is:pr is:open author:@me archived:false`, all repos), with `url` and `mergeable` of each PR.
- `~/.local/state/zse/agent/conflicts` holds the URLs known to conflict. A PR that is `CONFLICTING` and not in the
  file gives an alert. A PR alerts again only after it was `MERGEABLE` in between. `UNKNOWN` (GitHub has not computed
  it yet) changes nothing.
- One sticky `zse-notify` alert per tick. With one new PR, a click runs `zse switch` to the zse session of that PR
  (registry keys `owner`, `repo`, `pr`), when there is one. With more, the alert lists them.
- A failed search goes to `zse log` (area `agent`, warn) and runs again at the next tick. It never fails the tick.

**Not in scope:** fixing the conflict. The alert only tells me; a rebase stays a manual step (or a request to Claude).

**Tests:** a block in `zse_test.zsh` with a stubbed `gh` and `zse-notify` and temp state: the query, the alert with
the session, the interval, no second alert, `UNKNOWN`, the alert again after `MERGEABLE`, two PRs in one alert, a
failed search, off. `just check`, `just build concinnity`.

### zse: fix a PR conflict with one click (roadmap #94)

**Problem:** the #86 alert tells me that a PR conflicts, and then I still have to find or start a session and ask for
the rebase. A PR without a zse session, for example one made on another machine, gets nothing from the click. The
check also searched only the PRs of the `gh` login of this machine (fixed with a work-file value: two `author:`
filters in `ZSE_CONFLICT_QUERY`).

**Goal:** one click on the alert starts the fix. The rebase and the push stay in a Claude session that I can watch and
answer; the agent itself never rebases or pushes.

**`zse fix-conflict <PR URL>`:**
- **A zse session has the PR** (registry `owner`, `repo`, `pr`; or a `ticket` / `code` session whose worktree branch
  is the PR's head branch): `zse switch` to it (it starts a stopped session), then type the fix prompt into its Claude
  pane (`~/.cache/zse/sessions/<name>.claude-pane`, `zellij action write-chars` and Enter, as `zse color` does). When
  its Claude is `busy` or waits for input, zse types nothing and says so in the alert's follow-up line; I send the
  prompt myself.
- **No session has it:** start a `code` session `fix-<repo short>-pr<n>` in the local clone of the PR's repo (the same
  clone lookup that review sessions use). Its worktree `.claude/worktrees/fix-<repo short>-pr<n>` is on the PR's head
  branch, fetched from `origin` (not detached, as #90 does for new code sessions). The fix prompt is its first prompt.
  Without a local clone: the alert says so and opens the PR in the browser.
- **The fix prompt** (fixed text in `zse.zsh`, with the URL, the branches and the head SHA filled in): "PR <URL> has
  merge conflicts with `<base>`. In this worktree: make the backup branch `backup/<branch>-<short sha>`, rebase on
  `origin/<base>`, resolve each conflict and keep both sides where they do not overlap, run the repo's checks when
  they are cheap, then push with `--force-with-lease=<branch>:<head sha>`. When a conflict needs a design decision,
  stop and ask me. At the end, say what you kept from each side, then run `zse done`."
- The session is done after the push (#93), so hibernation stops it and the close row offers to remove it.

**Alert (#86 changed):** one sticky alert per PR that starts to conflict (no more one alert per tick that lists
several PRs), at most `ZSE_CONFLICT_ALERTS_MAX` (3) per tick; more give one alert that names the count and opens the
picker. The alert's text names the PR and the action (`click: fix in <session>` or `click: new session
fix-<repo>-pr<n>`). The click runs `zse fix-conflict <URL>` in the Zellij client that is attached at the time of the
alert (as the #79 alerts do).

**Not in scope:** a rebase without a click; PRs of other authors; conflicts in a PR from a fork; a picker row for
conflicting PRs (later, if the alert is not enough).

**Tests:** zsh checks with stubbed `gh`, `git`, `zellij`, `claude agents` and `zse-notify` (no real session, no
network): the session lookup (registry keys, worktree branch), the prompt typed into an idle pane and not into a busy
or waiting one, a new session's name, worktree branch and first prompt, no local clone, the fix prompt's filled-in
values, one alert per PR and the cap, the click command. `just check`, `just build concinnity`.

**Docs:** `docs/usage/zellij.md` (`zse fix-conflict`, the alert); `zse-work.example.zsh` (`ZSE_CONFLICT_QUERY` with
two accounts, `ZSE_CONFLICT_ALERTS_MAX`). One PR.

### zse: friction collector and triage (roadmap #83)

> **Built (2026-12-17), not deployed yet.** Trigger: a `gh pr create` failed with no output, because Claude had sent
> its error output to `/dev/null`; the real cause (the base branch of a stacked PR was
> gone after a merge) showed only on the next try. Such errors repeat across sessions
> and nobody collects them.

**Goal:** every failure and correction in any Claude session on this machine is
recorded, grouped and triaged weekly; each group ends as fixed (with a PR), won't fix,
or watch, and a fixed group that comes back is shown again.

**Prior art, reused:** the `improve` / `improve-bulk` commands of a shared work marketplace
find friction in one project with an LLM over whole transcripts and propose numbered
changes; `review-plus:improve` (#68) has the weekly picker row and proposes one change at
a time. New here: a cheap collector over **all** projects, stable groups with a state,
and fix targets beyond `AGENTS.md` (sandbox grants, `CLAUDE.md`, skills, zse).

**1. Collector (`home/modules/zse-friction.sh` and `.jq`, bash + gawk + jq, no LLM, no
network).**

- `zse-friction scan` reads only the new complete lines of every `*.jsonl` under
  `~/.claude/projects` (subagent transcripts included): one gawk over all files (it
  leaves out big successful tool results, which carry no event) into one jq. Bytes,
  lines and a skip flag per file in `offsets.json`; a file that got shorter is read
  again from the start; a partial last line waits for the next scan. A transcript that
  has not changed in 90 days is not read on first sight. The #78 agent runs
  `zse-friction tick`, which scans when `last-scan` is `ZSE_FRICTION_SCAN_H` (24) hours
  old. A scan stops after `ZSE_FRICTION_MAX` (30) s, inside the agent's 60 s, and the
  next tick continues from the saved offsets; only a full scan writes `last-scan`.
  Measured: the first scan of 4.6 GB (3,950 files) took 19 s; a scan with nothing new,
  under 1 s.
- Events, one JSON line each:

  | Kind | Rule |
  |---|---|
  | `tool_error` | a `tool_result` with `is_error: true` |
  | `sandbox` | error text matches `Operation not permitted`, `sandbox`, `denied` |
  | `timeout` | `did not complete within`, `moved to the background`, a timed-out MCP call |
  | `silent` | a write command (`gh pr create`, `git push`, `git commit`, …; `-R` and `-C` flags ignored) that failed with no output beyond the exit code, or printed nothing and was run again within 5 tool calls |
  | `retry` | the same tool and the same first three words of the command (normalised) again within 5 tool calls after a failure |
  | `correction` | a user prompt under 400 characters (not a tool result, hook, cron or system message) with `no`, `don't`, `stop`, `wrong` or `again` in its first 120 characters, or `[Request interrupted by user` |
  | `self_report` | assistant text with `failed`, `did not work`, `again with`, `I skipped` (low weight) |

- Fields: time, project (the encoded directory name), session ID, kind, signature, tool,
  command (80 characters), error text (300 characters), and a reference (`<file>:<line>`)
  to read the full context.
- **Signature:** kind, tool, the first two words of the command (`gh pr`; `-R` and `-C`
  flags left out), and the first 160 characters of the error text with numbers, paths,
  SHAs, UUIDs and URLs (host kept) replaced by placeholders; a short hash of that. For
  `correction` and `self_report` the signature is the kind and the last tool call before
  it (tool, first two words); their text is not in it.
- **Privacy:** files under `~/.local/state/zse/friction/` (mode 600): `events-<YYYY-MM>.jsonl`
  (kept 90 days), `groups.json`, `offsets.json`. Lines that match a credential format are
  dropped. Nothing leaves the machine; this public repo gets no snippet.
- Sessions whose first prompt is `/friction` are skipped, so the triage does not feed
  itself.

**2. Groups (`groups.json`).** Per signature: count, sessions, projects, first and last
seen, three sample references, state `new` / `watch` / `fixed` / `wontfix`, PR link, note,
closed date. A `fixed` group with new events after its closed date becomes `regressed`;
a `wontfix` group stays hidden (it is noise by decision). A group whose events aged out
keeps its state unless it is `new`. `zse-friction report [--json] [--days N] [--all]`
lists the open groups (not `fixed` or `wontfix`) with `ZSE_FRICTION_MIN` (2) events or
more, `regressed` first, then `new`, then by sessions × count (`self_report` × 0.25);
`--all` lists every group. `zse-friction show SIG [N]` prints up to N (3) samples with
the lines before each; `zse-friction set SIG STATE [--pr URL] [--note TEXT]` changes
one (a unique prefix of SIG is enough); `zse-friction triaged` writes `last-triage`.

**3. Weekly row.** As #68: the requests view shows `weekly: friction, N new / M regressed
groups` when `last-triage` is 7 days old or missing (`ZSE_FRICTION_DAYS`) and N + M > 0
(groups with 2 events or more). Enter opens
a code session in `ZSE_FRICTION_REPO` (default this repo) with the first prompt
`/friction`; the same day, Enter switches to it again. `~/.config/zse/friction` = `off`
turns the row off. The preview shows the top five groups.

**4. Skill `/friction`** (user skill, `home/claude-skills/friction/`, installed like
`explore`, row 82):

1. Read `zse-friction report --json`; take the new and regressed groups, top ten.
2. Per group, read up to three samples through their references (a few lines around).
3. Root cause, one of: sandbox grant · `CLAUDE.md` or memory rule · bug in a skill of
   mine · bug in zse · shared plugin or Claude Code (upstream) · environment (network,
   1Password, sleep) · noise.
4. First an overview table of all groups (plain title, counts, cause, recommendation).
   Then propose **one group at a time**, in plain words: what happened (counts, a short
   sample), why, the proposed fix (what changes, then file and repo) and a
   recommendation; the group hash and internal kind only in a last line. The user
   answers in a question dialog: Fix it / Fix it differently / Skip for now / Won't fix /
   Watch, each with what happens next (at most four options; the recommended one
   first).
5. A kept fix goes on its own branch with a PR in the target repo, by that repo's rules
   (this repo: SPEC first for a non-trivial change). Upstream: a draft issue text only,
   posted only after the user's OK. Never merge.
6. `zse-friction set` for each group; `zse-friction triaged` at the end.

**Tests** (`home/modules/zse_friction_test.sh`, 40 checks, fake transcripts in a temp
`HOME`, a fixed clock): each event kind found once; a second scan reads only new lines;
a partial last line waits; a shorter file is read again; an old transcript is not
parsed; the signature is the same for two errors that differ only in numbers, paths or
SHAs; `fixed` → `regressed` on a new event, `wontfix` hidden; report order and the
2-event minimum; `show`; retention drops old months; a credential-like line is dropped;
a `/friction` session is skipped; `tick` scans only when due; the time limit keeps
`last-scan`. In `zse_test.zsh`: the agent hook (called, failure logged) and the weekly
row (off, not due, due, nothing open, preview, session and prompt).

**Not in scope (v1):** PRs without a session (a headless `claude -p` triage that opens
PRs on its own: decide after a month of v1, when the precision of the grouping is
known); a dashboard; data from other machines.

**Done when:** tests, `just lint`, `just check` and `just build concinnity` pass; after a
deploy and one day, `zse-friction report` lists groups from at least two projects; the
first weekly triage ends with every new group in a state.
### zse: picker preview (roadmap #84)

> **Built (2026-12-17), not deployed yet.** The preview pane of `zse pick` (`_z_pick_preview`) shows a session as
> `key: value` lines from the registry: full paths, ISO times, empty fields, and `wt`
> next to the same `worktree`.

**Layout** (width `FZF_PREVIEW_COLUMNS`):

1. **Labels**, one line: the session name, then `use_case`, `pr` (`#8267`),
   `aws_profile` (one label per profile) and `hint`, spread evenly over the width (one
   space apart when they do not fit). A label is ` text ` on a dark background with a
   light text colour of the same hue: the name and `use_case` take the session's shade
   (`ZSE_SHADE_RGB`); `pr`, `aws_profile` and `hint` each have one fixed, quieter hue.
   Empty fields get no label.
2. **Fields**, one per line, the value in one column for all: `key:` then dim grey dots
   up to that column (`dir:..........~/github/o/r`). Order: `title`, `ticket`, `url`,
   `dir`, `worktree`, `created`, `aws_reason`. `$HOME` is `~` in every path. `url` of a
   GitHub PR is an OSC 8 link with the text `<repo>#<n>`. `worktree` is shown relative to
   `dir` (`.claude/worktrees/pr-8267`); `wt` is shown only when there is no worktree
   line. `created` has `· started <time>` when `last_started` is another time. A long
   value wraps under its own column.
3. **Status**, below a dim rule, in the same aligned form: `hibernated`, `news`,
   `would stop`, `review`, `stale` / `no activity`, the review icon in the colour of the
   list.

**Times:** `today at 06:30`, `yesterday at 14:10`, `Mon at 09:00` (the last 6 days),
`12 Dec at 09:00` (this year), `12 Dec 2025` (older); local time. One helper,
`_z_when_r`, for every time in the preview.

**Plain mode:** with `NO_COLOR` or `ZSE_UI=plain`: no colours and no link, labels as
`[text]`, the dots stay.

**Tests** (`zse_test.zsh`, `NO_COLOR`): the label line (order, empty fields left out,
spread to the width, one space when too wide), the aligned fields and `~`, the PR link
text, `worktree` relative and `wt` hidden, `created` with and without `started`, the
times of `_z_when_r` (today, yesterday, this week, this year, older), wrap of a long
title, and the status lines.

## placidity: NixOS homeserver (roadmap #91)

**Why.** Many Claude Code sessions run on serenity. When it sleeps or is off, they are gone from the phone. A small machine that is always on keeps them reachable. Cloud sessions do not fit everything: they cannot reach the home network or local files.

**Host.** Mac mini (Late 2014, `Macmini7,1`, x86_64), 500 GB SATA SSD in the 2.5" bay, Ethernet only (Wi-Fi and Bluetooth off), headless. Hostname `placidity`. NixOS from `nixpkgs-nixos` (`nixos-26.05`), a separate input from the darwin `nixpkgs`. No home-manager for `jbl`: the host has no interactive user setup worth sharing. #95 adds home-manager for the user `claude` only (zse).

**Principles.** Minimal (no desktop, no docs, no default packages); everything from the flake, no manual changes on the host except one-time logins; one module per job; state only under `/var/lib` and `/srv`; no port forwarded at the router.

**Files.**

| File | Content |
|---|---|
| `hosts/placidity/configuration.nix` | host: users, Mac quirks, which modules are on |
| `hosts/placidity/disko.nix` | disk layout: GPT, 1 GiB ESP (`/boot`), ext4 root |
| `hosts/placidity/hardware-configuration.nix` | placeholder; nixos-anywhere overwrites it at install (`--generate-hardware-config`) |
| `nixos/modules/server-base.nix` | minimal headless base: SSH (keys only), firewall, nix settings and gc, journald limit, no sleep, Tailscale, fstrim |
| `nixos/modules/claude-remote.nix` | `services.claude-remote`: user `claude`, `/srv/claude`, `claude remote-control` as a systemd service |
| `nixos/modules/notify.nix` | `notify-failure@` unit: a push message through ntfy when a unit fails |
| `scripts/placidity-install.sh` | first install from serenity (secrets from 1Password → `--extra-files`, then nixos-anywhere) |
| `docs/usage/placidity.md` | runbook: first install, one-time steps, deploy, recovery |

**Users.** `jbl` (same name as on the Macs): admin, SSH key from the 1Password agent (serenity), `wheel`, sudo without password (no password at all: `users.mutableUsers = false`, key-only login). `claude`: system user for the Claude server and sessions, no sudo, no SSH login (`sudo -iu claude`), writes only `/srv/claude` and its home `/var/lib/claude`. `root`: no SSH login. Console recovery: boot an older generation from the systemd-boot menu.

**Claude server.** `claude remote-control --spawn same-dir --permission-mode default` in `/srv/claude` (the repos Claude works on are cloned as subfolders; `worktree` mode would need the start folder to be one git repo), as the systemd service `claude-remote` (restart always: the server exits after about 10 minutes without network). Claude Code from the `claude-code` input overlay (as on the Macs), auto-updater off. The first start asks two questions (workspace trust, enable Remote Control) and needs a terminal, so it is done once by hand after `claude auth login` (runbook). The login must be a full claude.ai login, not `claude setup-token`. Hardening: `NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`, write access only to `/srv/claude` and `/var/lib/claude`. Interactive work: `ssh jbl@placidity`, `sudo -iu claude`, zse (#95).

**Network.** Open ports: 22/tcp (LAN and tailnet; no forward at the router), Tailscale's UDP port. DNS filter (53) and Minecraft (25565) come later as their own modules. Outbound 443: Anthropic, GitHub, Nix caches, S3, ntfy.

**Secrets.** None in the repo (public). Runtime secrets are files in `/var/lib/secrets` (root, 0400), copied in at install time by `scripts/placidity-install.sh` from 1Password (`--extra-files`); missing files only switch the feature off:

| File | Source | Used by |
|---|---|---|
| `/var/lib/secrets/restic-password` | `op://github_nix-configs/Restic Backup Password/password` | backup (off until the IAM user exists) |
| `/var/lib/secrets/restic-aws.env` | access key of a backup IAM user limited to `juliusblank-backups/placidity/*` (planned) | backup |
| `/var/lib/secrets/ntfy-topic` | `op://infrastructure/placidity ntfy/topic` (create by hand) | failure notifications |

Not files from 1Password, one-time logins on the host: the Claude login (`/var/lib/claude/.claude`), the Tailscale node key (`tailscale up`), and an optional `gh auth login` for `claude` with a fine-grained token for the repos Claude may work on.

**Backup.** restic to `s3:…/juliusblank-backups/placidity`, nightly (`03:30`, randomized 30 min, persistent), paths `/srv/claude` and `/var/lib/claude` without `.claude/.credentials.json`; keep 7 daily, 4 weekly, 6 monthly. Off (`custom.placidity.backup.enable = false`) until a backup IAM user for the `placidity/` prefix exists (same pattern as *Scheduled backups while locked*, option C); the server must not hold the `nix-configs-infra` keys.

**Monitoring.** `OnFailure=notify-failure@%n.service` on `claude-remote` and the backup: one ntfy push per failure. No Prometheus, no Grafana.

**Deploy.** serenity cannot build x86_64-linux, so placidity builds itself: `just deploy placidity` runs `nixos-rebuild switch --flake .#placidity --target-host jbl@placidity --build-host jbl@placidity --sudo` (nixos-rebuild-ng from the flake's pinned `nixpkgs`, `nix run --inputs-from .`; `PLACIDITY_SSH` overrides the target). `just build placidity` only evaluates the system (a Mac cannot build it). Updates: through the normal `flake.lock` updates; no `system.autoUpgrade`.

**Done when.** (1) `ssh jbl@placidity` works over the LAN and the tailnet; (2) a session started at claude.ai/code on the phone runs on `placidity` and survives serenity being off; (3) `systemctl kill claude-remote` brings a push message and the service back; (4) a reboot after a power cut starts placidity by itself (`setpci` register, see the host file) and the service comes back.

**Later.** DNS filter (Blocky or AdGuard Home), Minecraft, backup IAM user, maybe audio over the optical out, maybe a GitHub Actions runner.

## wohnzimmer: NixOS Spotify player (roadmap #96)

> **Go (2026-12-30), not finished.** Result and follow-ups: exploration [`spotipy`](explorations/spotipy.md).

**Why.** Volumio 3 on the living-room Pi drops out over AirPlay, and its app does not start playback. [Spotify Soloist](https://developer.spotify.com/documentation/soloist) is Spotify's own headless Connect client; NixOS 26.11 has a package and the module `services.soloist`.

**Goal.** A Pi that shows up as "Wohnzimmer" in the Spotify app and plays through the DigiOne: Spotify app → Soloist → system-wide PipeWire → DigiOne (S/PDIF). No Volumio, Music Assistant or Snapcast.

**Non-goals.** AirPlay, Bluetooth, web radio, a web UI, synchronous multiroom. No change to serenity, concinnity or placidity.

**Host.** `wohnzimmer`: Raspberry Pi 4 B (4 GB, aarch64), Allo DigiOne Signature, headless. It runs from its own SD card; the Volumio card stays unchanged as the way back.

**Second host (test, 2026-12-30).** `kueche`: Raspberry Pi Zero 2 W (512 MB, aarch64) with a RaspiAudio ULTRA++ (WM8960) and the Waveshare ETH/USB HUB HAT (B). Question: does Soloist run with 512 MB and on 2.4 GHz Wi-Fi? Memory: zram swap, 32 MB for the GPU, no camera and Bluetooth monitors in WirePlumber.

**Flake inputs (new).**

| Input | Use |
|---|---|
| `nixos-raspberrypi` (`github:nvmd/nixos-raspberrypi`, pinned to a commit of `develop`) | vendor kernel, firmware and `config.txt`; it brings its own nixpkgs (`nixos-26.11`; `main` and the newest tag still have 26.05). No `follows`, so that its binary cache has the kernel |
| `nixpkgs-unstable` | only the package `soloist` (2.1.1 on 2026-12-30); 26.11 has the module, but 1.3.10, which expires by 2027-01-28. The archive comes from Spotify, not from the Wayback Machine as in nixpkgs (it refused downloads) |

**Files.** `hosts/{wohnzimmer,kueche}/configuration.nix` (board, name, sound card), `nixos/modules/soloist-host.nix` (SD image, SSH, network, size limits) and `nixos/modules/soloist-player.nix` (sound card, PipeWire, Soloist).

**Configuration.**

- **DigiOne:** device tree overlay `allo-digione` (`hardware.raspberry-pi.config.all.dt-overlays`). On-board audio and HDMI audio off, so that the DigiOne is the only output.
- **ULTRA++:** overlay `wm8960-soundcard` (named by the vendor). A oneshot service opens the output mixers, sets the headphone jack (also for active speakers) to −17 dB and switches the speaker amplifier off (own overlay `wm8960-soundcard-pins`; at volume 0 it hisses); WirePlumber runs without card profiles (ACP), which would mute the headphones; volume is in software only.
- **PipeWire:** `services.pipewire.systemWide = true`; the module needs it, although PipeWire does not recommend it in general.
- **Soloist:** `deviceName = "Wohnzimmer"`, `initialVolume = 30`, `cacheSize = 500` (MB), key from `/var/lib/secrets/soloist-api-key`.
- **Network:** Ethernet and SSH (keys only, user `jbl`) for the first tests. Wi-Fi: name and password only on the Pi (`/etc/wpa_supplicant/imperative.conf`), power save off; the cable wins. No self-assigned IPv4 address; `soloist-network.service` holds Soloist back until there is an IPv4 default route and Spotify's name resolves, because Soloist logs in and starts its discovery only at its start.
- **Firewall:** Soloist needs mDNS (5353/udp) and a TCP port that its docs do not name and no option sets. For the evaluation the LAN interface is trusted, so every port of the players is open in the home network: no port forwarding and no IPv6 release to them in the router. Narrow it once the port is known.
- **Unfree:** allowed for `soloist` only.

**8 GB card.** About 7.4 GB usable. Builds never run on the Pi. At most 2 generations, journal 100 MB, Soloist cache 500 MB, no docs and no default packages. Measure the closure before the first flash: over 3 GB, reduce it or use a larger card.

**Build and deploy.** serenity cannot build Linux systems by itself. A NixOS machine in OrbStack (installed, aarch64) builds the SD image and later updates. The user writes the card; later changes go over SSH. The third-party cache `nixos-raspberrypi.cachix.org` is trusted only in that build machine, else the kernel has to compile.

**Secrets and licence.** The user puts the API key on the Pi; it is never in the repo, the Nix store or the logs. The module passes it on the command line, so a local user on the Pi can read it; only `jbl` has a login there. Spotify does not allow redistribution of the binary: the closure must never go to the public S3 cache. CI pushes only the two Macs.

**Expiry.** A Soloist build stops 90 days after its build date (exit code 10), and the module does not update it. For the evaluation: update by hand. A "go" needs an automatic update or a reminder first. The reminder exists: the upstream watch (#390) comments on 2027-03-01; the current build stops around 2027-03-29.

**Risks.** No report found of the DigiOne Signature on NixOS. The first playback can start at 100 % ([soloist#23](https://github.com/spotify/soloist/issues/23)): turn the amplifier down first. Open playback issues: #46, #51, #58.

**Done when.** (1) `nix flake check` passes and the image builds; (2) `aplay -l` on the Pi lists the DigiOne and a test tone is audible; (3) iPhone and Android see "Wohnzimmer" and play; (4) the exploration has its go / no-go. On "no-go", the host, the module and both inputs are removed.

## zse on placidity: sessions that keep running (roadmap #95)

**Why.** Personal Claude sessions run on serenity as bare `claude` processes in Ghostty tabs. On 2026-12-24 there were seven of them, 23 to 26 days old, four in the main checkout of `nix-configs` at the same time: the problem #90 fixes on concinnity. They stop when serenity sleeps. placidity (#91) runs one Remote Control server, but its sessions all start in `/srv/claude`: no repo, no worktree, no name. zse already gives sessions names, worktrees, a registry, done and kill, and a picker, but only on the Macs.

**Goal.** Personal sessions that work on repos run in zse on placidity and keep running while serenity is off. They are reachable from serenity (SSH) and from the phone (Claude app). A session that has to move is handed off, not copied.

**Setup.** zse needs no window manager, only a terminal: it runs inside Zellij, a terminal multiplexer like tmux. On placidity the Zellij server runs headless and keeps the sessions. Ghostty on serenity (or an SSH app on the phone) only shows them.

```mermaid
flowchart TB
  subgraph clients[" "]
    direction LR
    subgraph serenity["serenity · macOS"]
      zsp["Ghostty → <b>zsp</b><br/>ssh + sudo -iu claude + zse"]
      localwork["stays on serenity:<br/>deploys · disks · rekordbox<br/>tofu with 1Password"]
    end
    subgraph phone["iPhone"]
      app["Claude app<br/>sessions by name"]
    end
  end

  subgraph placidity["placidity · NixOS, headless"]
    direction TB
    zellij["<b>Zellij server</b> · user claude<br/>keeps running without SSH"]
    zellij --> s1["session nix-…<br/>claude · shell · tig"]
    zellij --> s2["session infra-…"]
    zellij --> s3["… up to ~8"]
    agent["zse agent<br/>systemd timer · hibernation"] -.-> zellij
    rc["claude-remote.service<br/>quick sessions"]
  end

  subgraph cloud["outside"]
    direction LR
    relay["claude.ai<br/>Remote Control"]
    github["GitHub<br/>signed commits"]
  end

  zsp == "SSH · LAN / Tailscale" ==> zellij
  placidity -- "HTTPS out: every claude pane" --> relay
  app <-.-> relay
  s1 -- "git push" --> github

  classDef ext fill:#ddf4ff,stroke:#0969da,color:#0a3069
  classDef keep fill:#fff8c5,stroke:#9a6700,color:#3b2300
  classDef main fill:#dafbe1,stroke:#1a7f37,color:#0f3d1c
  class relay,github ext
  class localwork keep
  class zellij main
  style clients fill:none,stroke:none
```

- **At serenity:** `zsp` (`ssh -t jbl@placidity sudo -iu claude zse`) in Ghostty shows the zse picker of placidity. Closing the window or letting serenity sleep ends only the SSH connection: Zellij and Claude keep running, and the next `zsp` attaches again.
- **On the phone:** the Claude app lists every zse session by name (`zse-claude --remote-control "<session name>"`) and writes to the same Claude, without SSH. No open port: each Claude process connects out to claude.ai.
- **Clipboard:** a copy in Zellij goes through the terminal (OSC 52) into serenity's clipboard.
- **Notifications:** ntfy instead of macOS banners (phase 2).
- **Colours:** session colours and the Ghostty tint work over SSH.
- **Worktrees:** each code session works in `/srv/claude/github/<owner>/<repo>/.claude/worktrees/<name>`.

**Non-goals.** Copying Claude transcripts between machines: the history points to `/Users/jbl/…` paths, and a fresh session with a handoff note works better than a 3-week-old context. Work (concinnity) sessions, repos or tokens on placidity. One picker over both hosts (idea, later). mosh: Zellij keeps sessions when SSH drops.

**Checked on 2026-12-28.** zse's tests run on placidity (NixOS, zsh and tools from nixpkgs): all 543 checks of `zse_test.zsh` and all 695 checks of the 11 helper suites pass. Two findings:

1. `_z_conv_id` hashes with `shasum` (Perl). Without Perl it returns a broken ID, so a session would not find its own conversation again. Fix: use `sha256sum` when `shasum` is missing (same SHA-256, same IDs on all hosts).
2. The tests replace macOS tools with stubs. On Linux these parts do nothing: the agent's battery and memory facts (`pmset`, `sysctl`, `memory_pressure`), notifications (`alerter`, `osascript`) and the clipboard (`pbcopy`).

Also, zse assumes `$HOME/github/<owner>/<repo>` in places (`review_cwd`, the repo check at the start); `ZSE_GITHUB_DIR` covers only #85.

**Where a session runs.**

| Work | Host | Why |
|---|---|---|
| Code and docs in personal repos (`nix-configs`, `infra`, `spannungsbogen`, …) | placidity | keeps running; Git and `gh` are enough |
| Deploys, checks on serenity (`just deploy serenity`, Tailscale, Claude Desktop, Archidekt) | serenity | needs the Mac and sudo |
| Local disks and apps (storage-migration, rekordbox, Mixed In Key, photos) | serenity | the data is there |
| `tofu` runs with local secrets | serenity | 1Password is not on placidity; CI applies on merge anyway |
| Work | concinnity | never placidity |

**Phase 1: zse on placidity.**

- **home-manager for the user `claude` only.** #91 said "no home-manager"; this replaces that for one user. zse is a home-manager module (`home/modules/zellij.nix`, about 1,700 lines, plus the zsh setup), and a second NixOS copy of it would drift. `jbl` stays without home-manager.
- **New file `hosts/placidity/home.nix`.** It imports `home/modules/zellij.nix` and a minimal zsh config. It does not import `home/common.nix`: that file signs commits through 1Password, sets the Mac paths and loads the work config.
- **Login shell.** `claude` gets zsh as its login shell (`programs.zsh.enable`, `users.users.claude.shell`). There is still no SSH login as `claude`: the way in is `ssh jbl@placidity`, then `sudo -iu claude`.
- **Packages for `claude`.** zsh, zellij, fzf, jq, gh, git, tig, perl, procps, and Claude Code from the overlay. Also the Ghostty terminfo, so that `TERM=xterm-ghostty` works over SSH.
- **macOS-only parts in `zellij.nix`.** They go behind `pkgs.stdenv.isDarwin`:
  - the launchd agent;
  - `copy_command "pbcopy"`: without it, Zellij copies through OSC 52, so the text lands in the clipboard of the terminal you are using (serenity or the phone);
  - the macOS notifications.
- **Repos.** They live under `/srv/claude/github/<owner>/<repo>`, so zse's `<owner>/<repo>` paths work. zse gets one setting for the repo root, `ZSE_GITHUB_DIR`, used everywhere `$HOME/github` is hard-coded today (default unchanged). On placidity it is `/srv/claude/github`. The Remote Control server keeps starting in `/srv/claude`.
- **Remote Control.** `zse-claude` already adds `--remote-control "<session name>"`, so every zse session on placidity shows up in the Claude app under its own name. The `claude-remote` server stays, for quick sessions started from the phone.
- **Fixes for all hosts:** the `_z_conv_id` fallback, `ZSE_GITHUB_DIR`, and a check of `ps -axww -o …` with procps (`_z_ps`, used by `zse stats` and hibernation).

**Phase 2: one step from serenity and the phone.**

- **`zsp` on serenity.** A wrapper: `ssh -t jbl@placidity sudo -iu claude zse "$@"`. `zsp` opens the picker on placidity; `zsp -l code -C …` starts a session there. Tailscale makes it work away from home too. The SSH key comes from the 1Password agent, as for every SSH login from serenity.
- **Phone.**
  - The Claude app, through Remote Control, for working with Claude.
  - Optionally an SSH app over Tailscale (`ssh jbl@placidity` with the phone's own key in `authorizedKeys`) for the picker and kill. Only once a key exists; the key itself is never in the repo.
- **zse agent on Linux.** A systemd user timer for `claude` (with lingering) instead of launchd. Battery check off; memory facts from `/proc/meminfo` and `/proc/loadavg`. Hibernation (#79) runs as on the Mac.
- **Notifications on Linux.** Through ntfy, using the topic in `/var/lib/secrets/ntfy-topic` (#91). Without the file, only the zse log.

**Phase 3: handoff instead of moving.**

- **Steps.** In the old session, ask Claude to write the state, the decisions made and the next step to where the project already keeps its state. Push the topic branch, then end the session (`zse kill`, or `/exit`). Start a new session on placidity with `zsp -l code` on the branch; its first prompt reads the note.
- **Where the state lives:**

  | Kind of work | State |
  |---|---|
  | open PR | the PR description (draft PR when needed) |
  | roadmap item | its spec section |
  | exploration | its exploration file |
  | storage-migration | `docs/progress.md` |

  No new file type.
- **The seven old serenity sessions** are handed off once, by hand. The ones that belong on serenity get a fresh zse session there, which gets its own worktree since #90.

**Identity and secrets on placidity.**

- **Pushes.** `gh auth login` for `claude` with a fine-grained token, limited to the personal repos Claude may change (runbook #91), and `gh auth setup-git`, so pushes go over HTTPS.
- **Commit signing.** `claude` gets its own SSH signing key, made on placidity (`ssh-keygen`; the private key never leaves the host and is excluded from the backup). You add the public key to GitHub as a signing key. It also goes into `personalAllowedSigners` in `home/common.nix` (`dev@juliusblank.de`, like the other three), so `git log --show-signature` checks it.
- **No 1Password and no AWS keys on placidity.**

**Resources.** 7.6 GiB RAM and 4 cores. A Claude session takes about 300 to 500 MB, so about 8 at the same time. Hibernation stops idle sessions.

**CI.** A job in `ci.yml` runs all zse tests on `ubuntu-latest` (zsh and tools from nixpkgs), so a macOS-only change shows up before the deploy. Today no zse test runs in CI.

**Done when.**

1. The zse tests pass in CI on Linux.
2. From serenity, `zsp` opens the picker on placidity. A new code session there gets its worktree under `/srv/claude/github/<owner>/<repo>/.claude/worktrees/`.
3. That session shows up in the Claude app under its name and keeps running with serenity off.
4. A commit pushed from placidity shows **Verified** on GitHub.
5. The old serenity sessions are handed off or ended.

## luminosity: Home Assistant on a Raspberry Pi (roadmap #97)

> **Approved and installed (2027-01-02); the Hue Bridge is paired and daylight colour runs; the checks are open.** Pilot of the exploration [`home-lighting`](explorations/home-lighting.md).

**Goal.** Home Assistant controls the living-room Hue lamp through the existing square Hue Bridge: scenes and a colour temperature that follows the day, all local. The Hue app and the wall switch keep working when the Pi is off.

**Non-goals.** Other rooms, the LED strip (step 2), music light, presence, Zigbee without the bridge, access from outside, Home Assistant Cloud.

**Host.** `luminosity` (in line with serenity, concinnity and placidity): a spare Raspberry Pi 4, aarch64, headless, Ethernet, in the home network. It stands in the small room, not in the living room, so it has no audio job: no microphone, no line-in. Not on placidity: an agent with broad rights runs there.

**Versions.** The system and the module `services.home-assistant` come from `nixpkgs-nixos` (`nixos-26.05`), as for placidity. Only the packages `home-assistant` and `adaptive_lighting` come from the input `nixpkgs-unstable` (`nixos-unstable`): 26.05 has 2026.5.4, and Home Assistant asks for 2026.12.2 or later (critical). The input is shared with #96 (Soloist). Checked on 2027-01-01: the combination evaluates (2026.12.4; `flake.lock` has 2026.12.3), and both packages are in cache.nixos.org for aarch64.

**Files.**

| File | Content |
|---|---|
| `hosts/luminosity/configuration.nix` | host: generic aarch64 SD image, user `jbl` with the SSH key, which modules are on |
| `nixos/modules/home-assistant.nix` | `services.home-assistant`: packages, components, configuration, firewall |
| `nixos/modules/server-base.nix` | shared with placidity, unchanged |
| `docs/usage/luminosity.md` | runbook: image, one-time steps, deploy, update, way back |

**Configuration.**

- **In Nix:** the components `default_config` and `hue`, `adaptive_lighting` for the pilot lamp, later automations.
- **By hand, once:** the Home Assistant account, the location (private, and the repo is public; needed for sunrise and sunset) and the pairing with the bridge (link button). Both are stored in `/var/lib/hass` on the Pi, never in the repo. The lamp's entity name is known only after the pairing, so `adaptive_lighting` comes with the second deploy.
- **Firewall:** 8123/tcp (web UI and app) and 5353/udp (mDNS: finds the bridge, and the app finds Home Assistant) in the home network. No port forwarding. Tailscale comes with `server-base.nix` but stays logged out in the pilot.
- **SD card:** keep the history short (7 days) to limit writes.
- **Backup:** none in the pilot. `/var/lib/hass` can be made again in some minutes; decide with the other rooms.

**Names of lights and devices.** Home Assistant builds the entity ID itself: `<type>.<room>_<name>`. We set only the room and a short German name for the place or the thing.

| Device | Room | Name | Entity ID |
|---|---|---|---|
| pilot lamp | Wohnzimmer | Stock | `light.wohnzimmer_stock` |
| LED strip on top of the wardrobe | Wohnzimmer | Schrank | `light.wohnzimmer_schrank` |
| floor lamp | Wohnzimmer | Stehlampe | `light.wohnzimmer_stehlampe` |
| coffee machine on a smart plug | Küche | Kaffeemaschine | `switch.kuche_kaffeemaschine` |

- **The room is not part of the name**, else it shows up twice. How the light is controlled (Hue, ESP32) is not in the name either: Home Assistant shows it on the device, and the name stays when the control changes.
- **Separator:** Home Assistant allows only `a-z`, `0-9` and `_` in an entity ID and converts the rest: capitals to small letters, spaces and `-` to `_`, `ü` to `u` (so `kuche`, although the host is `kueche`).
- **Two at the same place:** add a word, `Schrank oben` → `light.wohnzimmer_schrank_oben`.
- **Set both at the source, before the pairing:** in the Hue app, name the lamp and put it in the room. Home Assistant takes the room over as its area. The entity ID is made once, when the device is added: a lamp without a room becomes `light.stock`, and a later change of name or room does not change the ID by itself.
- **Hostnames of own controllers** (ESP32) need the room, because they stand alone in the network, and allow no `_`: `wohnzimmer-stehlampe`, at most 24 characters. Home Assistant gets the short name and the room as separate values, so the entity ID stays `light.wohnzimmer_stehlampe`.

Checked on 2027-01-02 in the source of 2026.12.4 and with its slug library, not yet on a running system.

**Build and deploy.** The Pi never builds. The OrbStack machine on serenity (#96) builds the SD image, the user writes the card, later changes go over SSH. The `just` recipe for the Pis is an open follow-up of #96 and covers `luminosity` too. `just check` and the CI evaluation cover the host.

**Updates.** `nix flake update nixpkgs-unstable`, build, deploy. Home Assistant is a network service with a recent critical hole, so a security release must not wait for the next routine update.

**Done when.** (1) `nix flake check` passes and the image builds; (2) a scene can be switched from the phone; (3) the colour temperature follows the day, and a change by hand is not overwritten at once; (4) 2 and 3 work with the internet blocked for the Pi and the bridge; (5) the lamp works from the Hue app and the wall switch with the Pi off. If the pilot fails, the host and the module are removed.

## Tailscale: serenity and the tailnet in OpenTofu (roadmap #92)

**Why.** placidity joined the tailnet at install (row 91); serenity has no Tailscale, so it reaches placidity only on the home LAN. The tailnet itself (access rules, DNS, device settings) is set by hand in the admin console and is in no file.

**serenity.** `services.tailscale.enable = true` in `hosts/serenity/configuration.nix` (nix-darwin): `tailscaled` from nixpkgs as a launchd daemon, the same package line as placidity, updated with `flake.lock`. No menu bar app (`tailscale up` / `down` / `status` in the terminal) and no macOS system extension to approve; do not install the Tailscale app as well. `overrideLocalDns` stays off: tailscaled writes `/etc/resolver/` itself (`ts.net`, `<tailnet>.ts.net`, the `100.64/10` reverse zones), so only `*.ts.net` names go to MagicDNS (`100.100.100.100`), all other DNS stays with the router. The module's own static `resolver/ts.net` is off (`environment.etc."resolver/ts.net".enable = false`): it is a symlink into the store, tailscaled refuses to write through it, and `tailscale status` showed a DNS health warning. One-time step: `sudo tailscale up` and confirm in the browser.

**Tailnet in OpenTofu** (`terraform/tailscale.tf`, provider `tailscale/tailscale` `= 0.30.0`):

| Resource | Setting |
|---|---|
| `tailscale_acl` | the whole policy file (`overwrite_existing_content = true`), see the rules below |
| `tailscale_dns_preferences` | MagicDNS on |
| `data.tailscale_device` + `tailscale_device_tags` | placidity gets `tag:server` |
| `tailscale_device_key` | key expiry off for placidity (an always-on server must not drop out after 180 days) |

Policy rules:

- `tagOwners`: `tag:server` is owned by `autogroup:admin`.
- My devices (`autogroup:member`) reach each other on every port (`autogroup:self`).
- My devices reach `tag:server` on `tcp:22` only. New services on placidity (DNS filter, Minecraft) add their port here.
- Nothing from `tag:server`: placidity runs an agent with broad rights, so it gets no path to serenity or the phone.
- No Tailscale SSH: OpenSSH with keys stays the only way in.

A tagged device is no longer owned by a user. A later re-login of placidity therefore needs `sudo tailscale up --advertise-tags=tag:server` (runbook `docs/usage/placidity.md`). Day-to-day use and the one-time steps: `docs/usage/tailscale.md`.

**Auth.** An OAuth client (secrets do not expire; API keys expire after at most 90 days) with the scopes `policy_file`, `dns` and `devices:core` (tag `tag:server`), created by hand in the admin console. Stored in 1Password `github_nix-configs` / `Tailscale OAuth nix-configs` (`client_id`, `client_secret`), the vault the CI service account reads. Passed as `TF_VAR_tailscale_oauth_client_id` / `TF_VAR_tailscale_oauth_client_secret` by the `tf-*` recipes and by `.github/workflows/infra.yml`. `tailnet = "-"`: the tailnet of the client, so neither the tailnet name nor the account email is in the repo.

**Apply.** As for all infra: the PR shows `tofu plan` as a comment, the merge to `main` runs `tofu apply` in CI. The first apply replaces the default policy ("allow all"). If a rule locks a device out, the admin console's policy editor still works; fix the rule in a PR, and the next apply writes it again.

**Done when.** (1) `tailscale status` on serenity lists placidity; (2) `ssh jbl@placidity.<tailnet>.ts.net` works from serenity outside the home network (phone hotspot); (3) placidity shows `tag:server` and "expiry disabled" in the admin console; (4) from placidity, a port on serenity is not reachable (`nc -l 8000` on serenity, `nc -z -w3 serenity 8000` on placidity fails); (5) `just tf-plan` shows no changes after the apply.

## Infrastructure

- **OpenTofu** manages: GitHub repo settings, ruleset `main` (PR + CI required; Copilot code review on demand only, via Reviewers → Copilot), PR scope labels, OIDC federation, S3 cache bucket, S3 backup bucket (restic, `terraform/s3-backup.tf`), S3 state bucket, DynamoDB lock table, CI OIDC role + policies, `nix-configs-infra` IAM user + managed policies (including `nix-configs-infra-backup-access` for the backup bucket), the Tailscale tailnet settings (policy, MagicDNS, placidity's tag and key expiry; row 92) (switched from Terraform due to BSL 1.1 license)
- **S3 backend** for OpenTofu state (versioned, locked via DynamoDB) — bucket and table are themselves managed by tofu; bootstrap with `just setup-terraform-backend` then `just tf-import-backend`
- **GitHub Actions** for CI: path-aware jobs (`dorny/paths-filter`) — `check-flake` (macos-26; from roadmap #88 on PRs only for input updates or the `ci:build` label, `nix flake check` + parallel matrix build of serenity and concinnity) only runs when nix files change; `validate-release` runs on release branches; `ci-passed` fan-in is the single required status check; each `check-flake` leg pushes its closure to S3 on same-repo PRs and on merge to main (see [docs/ci.md](ci.md))
- **PR labels** are declared in `terraform/github-labels.tf` and applied by `.github/workflows/pr-labeler.yml` from the rules in `.github/labeler.yml`: **scope** by file path (`infra` = `terraform/**`, `ci` = `.github/**`, `host:serenity`, `host:concinnity`, `home`, `flake`, `deps` (also Dependabot branches), `docs`, `devshell`), **type** by branch prefix (`type:feat` / `fix` / `docs` / `chore` / `ci`), and **status** by hand (`status:evaluation`, `status:blocked`; not in the labeler config, so `sync-labels` keeps them). GitHub's default labels are not managed.
- **S3 binary cache** for nix store paths (signed, used by serenity + CI; concinnity sets no substituters) — active; serenity configured with **`nix.settings`** substituters and trusted public key; CI pushes closures on every PR CI run (same-repo) and on every merge to main, so paths introduced by a PR are warm before the merge build


### CI: macOS builds on demand (roadmap #88)

**Problem.** GitHub-hosted macOS arm64 runners are short (a notice on every macOS job:
"Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer
queue times"). About a quarter of our build jobs wait 5–10 min for a runner, and GitHub
cancels a job that gets no runner in about 15 min, with zero steps run. A rerun often
fails again. `macos-15` and `macos-26` share the shortage, so a change of image does not
help; `timeout-minutes` counts only after a runner starts the job.

**When the macOS build (`check-flake`) runs:**

| Case | macOS build |
|---|---|
| Push to `main` | Always; it also pushes the closure to the S3 cache. |
| PR that changes `flake.lock` or `flake.nix` (input updates, Dependabot) | Always. |
| PR with the label `ci:build` | Always; adding the label reruns the PR's CI. |
| Any other PR that changes Nix files | No; only the Linux evaluation (below). |
| PR without Nix changes | No change: no build, no evaluation. |

**Linux evaluation job** (`eval-hosts`, `ubuntu-latest`), on every run with Nix
changes: `nix flake check --no-build --all-systems` (moved from the serenity leg) and the
`drvPath` of
`darwinConfigurations.<host>.config.system.build.toplevel` for both hosts. It catches
evaluation errors (syntax, a wrong option, a missing attribute) in about a minute. It
does not catch build errors (a failing derivation, a package not in the cache that fails
to build, a wrong hash). Both hosts evaluate with `allow-import-from-derivation = false`
(checked), so nothing darwin-only must build during evaluation.

**The label.** CI does not trigger on `labeled`: every label that the PR labeler adds
would start a run, cancel the real one (`concurrency`), and a run with all jobs skipped
would still report the required `CI passed` for the same commit. Instead
`.github/workflows/ci-build-label.yml` runs on `labeled`; for `ci:build` it waits for the
PR head's latest CI run and reruns it (`actions: write`). The `changes` job reads the
labels live from the API (`pull-requests: read`), not from the event, so the rerun sees
the new label. A fork PR's token is read-only, so there the label has no effect until
the next push.

**Decisions:**
- The automatic case uses the paths filter of the `changes` job (`inputs`), not the
  `deps` label: the labeler can run after CI started.
- One label, `ci:build`, for both hosts: most changes are in the shared `home/`, and the
  slow part is getting a runner, not the build. The label is declared in
  `terraform/github-labels.tf` (`tofu apply` by the user) and is not in
  `.github/labeler.yml`, so `sync-labels` never removes it.
- `ci-passed` stays the only required check; it now also needs `eval-hosts`, and it
  passes when the macOS build is skipped.
- A PR without a macOS build pushes nothing to the S3 cache, so the first `main` build
  after the merge builds more. Accepted.
- The local `just check` and `just build <host>` before every deploy stay required
  (`CLAUDE.md`). A build error that the evaluation misses shows on `main` at the latest.

**Not in this row:** automatic rerun of jobs cancelled with zero steps (a `workflow_run`
workflow with a retry cap; it needs `actions: write`): a follow-up if `main` builds still
need manual reruns often.

**Done when:** a PR that changes only `home/` passes CI without a macOS job; a PR that
changes `flake.lock`, and a PR with `ci:build`, run both macOS builds; adding the label
to an open PR starts them; a push to `main` builds and pushes the cache; `docs/ci.md`
shows the new job graph.

### CI roles (roadmap #76)

**Today.** One OIDC role, `nix-configs-github-actions`, with the trust condition
`repo:<owner>/<repo>:*`. Any workflow run of this repo can assume it: `main`, every branch,
every same-repo PR. Fork PRs cannot (GitHub gives them no OIDC token). The role has the state
policies, bucket management for the cache, backup and state buckets, object access to the
cache bucket, and IAM write on `*` (`CreateRole`, `PutRolePolicy`, `CreateUser`,
`AttachUserPolicy`, … in `terraform/iam-ci.tf`). Three jobs use it:

| Workflow | Event | Use |
|---|---|---|
| `infra.yml` `plan` | PR that changes `terraform/**` | `tofu plan`, posted as a PR comment |
| `infra.yml` `apply` | push to `main` | `tofu apply` (automatic, no manual gate) |
| `ci.yml` `check-flake` | same-repo PR, push to `main` | cache push (`nix copy` to S3) |

So a workflow file edited on a branch can assume a role that writes IAM, before any review.

**Target.** Two roles, each with the least access for its events:

| Role | Trust (`token.actions.githubusercontent.com:sub`) | Policies |
|---|---|---|
| `nix-configs-github-actions` (main) | `repo:<owner>/<repo>:ref:refs/heads/main` | all policies of today (unchanged) |
| `nix-configs-github-actions-pr` (new) | `repo:<owner>/<repo>:pull_request` | read only for `tofu plan`; object read/write on the cache bucket |

- **PR role policies:**
  - state: `s3:GetObject` on the state key, `s3:ListBucket` on the state bucket. No lock:
    the PR plan runs with `-lock=false`, so it needs no DynamoDB write.
  - refresh: `iam:Get*` and `iam:List*`; `s3:Get*` and `s3:List*` on the three buckets
    (bucket level only, no objects of the backup or state bucket);
    `dynamodb:Describe*` and `dynamodb:ListTagsOfResource` on the lock table.
  - cache: `s3:GetObject`, `s3:PutObject`, `s3:ListBucket` on the cache bucket (as the
    `nix-cache-access` policy today).
- **Secrets:** `AWS_ROLE_ARN` stays the main role. A new Actions secret `AWS_PR_ROLE_ARN`
  (from `terraform/oidc.tf`, as the first one) holds the PR role.
- **Workflows:** `infra.yml` `plan` uses `AWS_PR_ROLE_ARN` and `tofu plan -lock=false`;
  `apply` keeps `AWS_ROLE_ARN`. `ci.yml` picks the role by event:
  `AWS_PR_ROLE_ARN` on `pull_request`, `AWS_ROLE_ARN` on push to `main`.
- **Order of the rollout (one PR):** the PR's own plan runs with the old role and its wide
  trust, so it still works. On merge, the apply runs on `main`, which the old and the new
  trust both accept; it creates the PR role and its secret and narrows the main role. The
  workflow change lands in the same merge, so the next PR already uses the PR role. Check
  after the merge: one PR run (plan and cache push) and one `main` run (apply and cache push).
- **If the apply fails half-way:** the main role keeps working on `main` in every state
  (its trust only gets narrower), so a re-run of the apply on `main` finishes it.

**Limits (stay after #76):**
- A same-repo branch can still write to the cache bucket through the PR role. A bad path
  in the cache needs a valid signature, and the signing key is not in AWS, so this risk is low.
- Repository secrets (`OP_SERVICE_ACCOUNT_TOKEN`, and through it the GitHub PAT and the cache
  signing key) are open to every same-repo workflow run, also on a branch. #76 does not change
  that. Only the owner pushes branches to this repo, so both limits are accepted. A later
  option: move the apply secrets into a GitHub environment that only `main` can use.
- The apply on `main` stays automatic (roadmap #6).

### Nix cache activation

Complete. The S3 cache bucket is public-read. The signing key pair was generated via
`just setup-nix-cache-keys`; the private key is in 1Password (`op://github_nix-configs/Nix Cache
Signing Key/private_key`) and the public key is committed in `hosts/serenity/configuration.nix`.
The recipe also leaves the private key on disk on serenity, at
`~/.config/nix-cache-keys/cache-priv-key.pem`; `just push-cache <host>` signs with that file
for a manual push.
Each leg of the `check-flake` CI matrix (`macos-26` runner, serenity and concinnity) signs and
pushes the closure it just built to S3, so the closure is built only once. It uses the signing key
read from 1Password at runtime via the `github-actions-nix-configs` service account, and gets the
OIDC credentials only right before the push (the build itself reads the public-read cache without
credentials). A failed push does not fail the build (`continue-on-error`). It runs on every same-repo PR CI run **and**
on every merge to main, so a derivation introduced by a PR (e.g. a nixpkgs bump that invalidates
a hash) lands in the cache during the PR build itself — the next CI run on that PR, and the final
merge-to-main run, both skip the rebuild. Concinnity is pushed too, so its host-specific
paths (the `ykman` touch-notify wrapper, granted, the op-credential-process wrapper) are warm for the next
PR build instead of cold-built every time. Fork PRs are excluded (no OIDC / secrets access), and
so are Dependabot PRs.

**Retention / cost control.** `terraform/s3-cache.tf` sets a lifecycle policy on the bucket:
current objects expire after 90 days, non-current versions (from the versioning config) after 30.
`nix copy` skips paths that are already in the cache, so a push does not upload them again
and does not reset their age. Every object therefore expires 90 days after its upload, also
when a current host closure still uses it; the next CI push whose closure has it uploads it
again. Paths orphaned by an abandoned PR or a flake input bump
age out the same way. Tune the `expiration.days` value if cost grows faster than
expected after cache pushes started running on PR builds.

## Secrets Management

- **1Password** is the single password manager across all machines — no secrets stored in the repo
- **1Password CLI (`op`)** injects secrets via `op read "op://..."`: the GitHub PAT at shell entry in `shell.nix` shellHook (serenity only; for AWS the shellHook only sets the profile defaults, and the profile's `credential_process` reads 1Password when a command needs it); tofu-specific tokens (`TF_VAR_*`) per-recipe in the justfile
- **1Password SSH agent** serves SSH keys to all SSH connections via `IdentityAgent` in `~/.ssh/config`
- `op` (1Password CLI) installed via nix (`_1password-cli` in `home/darwin.nix`); the 1Password app via Homebrew cask on serenity and company distribution (IRU) on concinnity
- `~/.ssh/config` managed by home-manager; configures `IdentityAgent` to the 1Password socket

### Vault & item conventions

Infrastructure secrets are split across two vaults:

| Secret | Vault | Item name | Field(s) |
|---|---|---|---|
| AWS IAM access keys | `infrastructure` | `personal-nix-configs-infra` | `access_key_id`, `secret_access_key` |
| 1Password SA token (CI) | `infrastructure` | `github-actions-nix-configs` | `token` |
| GitHub PAT | `github_nix-configs` | `GitHub PAT nix-configs` | `token` |
| Nix cache signing key | `github_nix-configs` | `Nix Cache Signing Key` | `private_key`, `public_key` |
| Restic backup password | `github_nix-configs` | `Restic Backup Password` | `password` |
| Tailscale OAuth client (OpenTofu, row 92) | `github_nix-configs` | `Tailscale OAuth nix-configs` | `client_id`, `client_secret` |

Secret reference format: `op://<vault>/<item name>/<field name>`

### Injecting secrets in scripts

`shell.nix` shellHook reads the GitHub PAT via `op read` and sets the default AWS profile
**only when `hostname -s` is `serenity`** (and not in CI). That keeps personal-infra
tokens off concinnity and other machines where those vault items are absent or must
not be used.

Tofu-specific tokens (`TF_VAR_*`) are injected per-recipe in the justfile:

```bash
TF_VAR_github_token=$(op read "op://github_nix-configs/GitHub PAT nix-configs/token")
TF_VAR_op_service_account_token=$(op read "op://infrastructure/github-actions-nix-configs/token")
export TF_VAR_github_token TF_VAR_op_service_account_token
```

The `.op-env` file at the repo root documents all required secrets as `op://` references.

## AWS Isolation

- `~/.aws/config` managed declaratively by `home/modules/aws.nix` on serenity; manually managed on concinnity (generated by a work GitHub workflow); never contains secrets
- Credentials sourced via `credential_process` (1Password locally, OIDC env vars in CI)
- On **serenity** only, `shell.nix` sets `AWS_CONFIG_FILE`, `AWS_PROFILE=personal-nix-configs-infra`,
  and `AWS_DEFAULT_REGION` for working in this repo; **concinnity** uses its manually
  managed `~/.aws/config` without those devShell defaults (`custom.aws` is not enabled there)
- OIDC role for GitHub Actions (`nix-configs-github-actions`): its trust accepts every ref of
  this repo (`repo:<owner>/<repo>:*`), not only `main`; roadmap #76 splits it in two (see
  *CI roles (roadmap #76)*)

### IAM Identity Center & multi-account setup (in progress)

> Current setup uses IAM access keys alongside Granted for role switching.

Goal: migrate to **AWS IAM Identity Center (SSO)** for a multi-account-ready credential setup.

- **Granted** installed via Homebrew on serenity and nix `home.packages` on concinnity; reusable module at `home/modules/granted.nix`
- Firefox managed by home-manager via NUR on both hosts: **Multi-Account Containers** + **open-url-in-container** + **Granted addon** for isolated AWS console sessions; serenity additionally has **1Password** extension
- Next: SSO profiles, as code in the `infra` repo (roadmap #37).

### AWS auth (concinnity)

The one description of the AWS shell commands and the credential flow; rows 12 and 13 point here.

**Shell command** (declared in `hosts/concinnity/home.nix`):

`assume <profile> [-- CMD]` — aws-vault (8h; 2h for `*on-call-engineer-write*`),
1Password desktop backend (`op-desktop`), `ykman` as MFA prompt; how it behaves in a shell
and in zse sessions: row 63 and `docs/usage/zellij.md` (*AWS handling*). `login <profile>`
— console in a Firefox container via `aws-vault login`. `grassume <profile>` — calls `assumego` directly (not the
granted shell wrapper), parses output and exports env vars; used for profiles that use
`op-credential-process` (below). All three tab-complete profile names.

**Credential flow** (all handled by `op-credential-process`, a nix-managed wrapper script):

1. Fetches IAM access keys from 1Password via `op read`
2. Generates TOTP from YubiKey via `ykman oath accounts code`
3. Calls `aws sts get-session-token` with MFA
4. Caches the session credentials as a 1Password item (`session-<item-name>` in the same vault).
   The item is found by title and then read and edited by ID; older copies are archived. A refresh
   holds a lock, so parallel callers make one GetSessionToken call: AWS refuses a TOTP code that was
   used already (roadmap #87). When `op` fails, the script stops with an error and creates nothing.
5. Returns `credential_process` JSON to the AWS SDK

One YubiKey touch per session (typically 12h); subsequent role assumptions use the cached session.
Zero credentials on disk — IAM keys and session cache both live in 1Password.

**`~/.aws/config` setup:**

Base profiles use `op-credential-process` with the 1Password item path and MFA ARN.
Role profiles use `source_profile` only — no `mfa_serial` needed (the base session already
carries the MFA assertion from `GetSessionToken`).

```ini
[profile work-iam]
region             = eu-central-1
credential_process = op-credential-process op://<vault>/<item> arn:aws:iam::<account-id>:mfa/<mfa-device>

[profile some-account.core-engineer]
source_profile = work-iam
region         = eu-central-1
role_arn       = arn:aws:iam::<account-id>:role/<role>
```

**1Password item requirements:** The base item (`<item>` in `<vault>`)
must have fields `access_key_id` and `secret_access_key`. The session cache item
(`session-<item>`) is created/updated automatically by `op-credential-process`.

### AWS MCP: read-only profiles from the context (roadmap #59)

Concinnity only. Before this row, `aws-mcp` was a remote HTTP server with OAuth: it
acted as whoever signed in in the browser, had no AWS profile, and its auth link
opened in the default browser (Dia), where no AWS session lives.

**Server.** A user-scope stdio entry `aws-mcp` replaces the HTTP entry:
`mcp-proxy-for-aws` (1.6 or later; `uvx --from mcp-proxy-for-aws==<version>`, the
version pinned in `home/modules/aws-mcp.nix`; its transitive dependencies are not
pinned, `uvx` resolves them at start) against `https://aws-mcp.eu-central-1.api.aws/mcp`, without
`--read-only` (see below). The proxy signs each request with SigV4 from local credentials, so
AWS sees the role, and a read role cannot write. No OAuth, no browser link.

**Read-only, writes by humans only.** Two layers:

1. The proxy gets only `*.core-admin-read` profiles. No `admin`,
   `core-engineer`, `on-call-engineer-*` or other profile can reach the MCP.
2. The proxy accepts only the profiles in its list (`AWS_MCP_PROXY_PROFILES`):
   a call that names another profile, also the base profile `aws-mcp-base`,
   is refused; without a name, the first (read) profile is used. A session
   without a profile gets no proxy at all (row 64): the wrapper runs
   `aws-mcp-idle`, an MCP server with no tools.

The proxy's `--read-only` flag is not used (2026-12-14): it shows only tools
that the AWS MCP Server marks `readOnlyHint=true`, and the server does not
mark `run_script` that way (seen 2026-12-14: a session had only the
documentation tools, `list_regions` and `get_tasks`), so the MCP could not
read AWS at all. The read roles keep every call read-only.

Any write stays with a human (`assume`, `login`, the console).

**Credentials.** The `core-admin-read` profiles chain from an IAM user base
profile with `mfa_serial`; botocore in a stdio server cannot ask for an MFA code. A generated
config file `~/.config/aws-mcp/config` (the proxy's `AWS_CONFIG_FILE`) holds:

- a base profile `aws-mcp-base` whose `credential_process` is the one line of
  the local file `~/.config/aws-mcp/credential-process` (not in the repo), or else
  built from the local file `~/.config/aws-mcp/credential-item` (one
  `op://<vault>/<item>` line, not in the repo) and the read profiles'
  `mfa_serial`, for
  example `op-credential-process op://<vault>/<item> <mfa ARN>` (one YubiKey
  touch per session, the session cached in 1Password; see *AWS auth
  (concinnity)* above);
- one profile per `*.core-admin-read` profile of `~/.aws/config`: the same name,
  `role_arn` and `region`, `source_profile = aws-mcp-base`, no `mfa_serial`.

A script `aws-mcp-config` generates it from `~/.aws/config` (generated outside
this repo); the MCP wrapper runs it
when `~/.aws/config` is newer. When the base session has expired, the first call
asks for a YubiKey touch (ykman notification).

**Which profile.** The proxy reads its list from `AWS_MCP_PROXY_PROFILES`
(space-separated; the first is the default). A wrapper `aws-mcp` builds it:

1. the session's profiles first: the zse registry's `aws_profile` (comma-separated;
   `zse -a`, `zse aws`), else `ZSE_AWS_PROFILES`, then `AWS_PROFILE`; each maps to its
   `core-admin-read` sibling;
2. then all other `*.core-admin-read` profiles of the generated config, but only
   when step 1 found at least one profile. With no session profile, the wrapper
   starts `aws-mcp-idle` instead of the proxy (no tools, no 1Password lookup; row 64).

The model then passes `aws_profile` on `run_script`, `get_presigned_url` and
`get_tasks`; a profile outside the list is refused by the proxy. A tool hint (zse-claude's
`--append-system-prompt` in every session with profiles) says: name `aws_profile`
on every call; take the account from the ticket, the PR or the session; when it is
not clear, ask the user and do not guess.

**Context.** The profile depends on the task: one account (a ticket about one
dev account: `<account>.core-admin-read`) or several (audit-log work that reads
two accounts at once).

- zse's registry already has `aws_profile`. It becomes a list: `zse -a` takes
  one or more profiles (comma-separated); a `*.core-admin-read` profile goes to
  `ZSE_AWS_PROFILES` for the MCP. A write profile keeps today's flow (`assume` with
  the YubiKey), and its `core-admin-read` sibling becomes the MCP default.
- Ticket sessions: `/ticket-start` proposes the profiles from the ticket (account
  names in the text, labels, the repo) and asks; the answer goes into the registry
  with `zse aws NAME PROFILE...`. A change applies after `/mcp` reconnect (the
  proxy reads profiles at start).

**Risk.** The docs state no limit on the profile list. If several hundred
profiles are too many for the proxy or the tool schema, the list is only the session's profiles,
and a profile change needs `zse aws` and a reconnect.

**AWS links in Firefox.** Finicky (Homebrew cask in `hosts/concinnity/configuration.nix`,
config `~/.finicky.js` from home-manager) becomes the default browser (manual step:
macOS asks once):

- every AWS host → Firefox: `*.aws.amazon.com`, `*.aws`, `*.amazonaws.com`,
  `*.awsapps.com`, `*.aws.dev`;
- everything else → Dia.

Each profile has its own container. A link that names a role (the access portal,
`login <profile>`) opens in that profile's container through the
`open-url-in-container` add-on (`ext+container:name=<profile>&url=…`; the add-on is
already installed). A console deep link carries no role: it opens in Firefox, and
the container comes from the Firefox side (the active container or the picker).
Finicky does not guess a container.

**Docs.** `docs/usage/` gets an AWS MCP page; README lists Finicky.

**Out of scope.** Write access through the MCP; serenity; the other MCP servers.

### AWS credentials only in shell panes (roadmap #63)

Concinnity only. Today `zse -a <profile>` runs the whole Zellij session inside
`aws-vault exec`. Every pane inherits the credentials and `AWS_VAULT`, so:

- the Claude pane holds **write** credentials in its environment, although write
  access stays with a person (row 59; only the sandbox's network rules stop the
  `aws` CLI);
- `assume` in a pane fails (`running in an existing aws-vault subshell`), and
  `exit` closes the pane, not the aws-vault process, which is Zellij's parent.

**Change.**

- `zse -a` starts Zellij without `aws-vault`. The registry keeps the write
  profile (for the person) and the read profiles (for the AWS MCP, row 59).
  The YubiKey is no longer needed at start, so `-a` sessions can also start in
  the background and in `restore`.
- The Claude pane (`zse-claude`) unsets `AWS_ACCESS_KEY_ID`,
  `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`, `AWS_PROFILE`, `AWS_VAULT` and
  the expiry variables before it starts Claude Code.
- `assume <profile>` runs `aws-vault export --format=export-env <profile>` and
  evaluates the result in the current shell (with `ykman` on the PATH, 8 h or
  2 h for on-call write as today). A second `assume` replaces the profile.
  `assume <profile> -- CMD` keeps the old form (`aws-vault exec`, renewing).
  `unassume` unsets the variables. `login` stays as it is.
- The prompt shows the active profile and the expiry (Starship `aws` module).
- Because no pane gets credentials at start, the old limits go: `-a` with a
  write profile works inside Zellij and in the background, `restore`,
  `restart --all`, `migrate` and `switch` no longer skip such sessions, and
  the per-session side-car (`~/.cache/zse/sessions/<name>.env`) and its
  expiry warning are gone.

**Caveat (clarification).** `aws-vault exec` runs a local credential server
and renews the role credentials while the subshell runs. Exported variables are
a fixed copy: at `AWS_SESSION_EXPIRATION` every AWS call in that shell fails
with an expired-token error, and nothing renews them. Run `assume <profile>`
again; while the MFA session in 1Password is valid, no YubiKey touch is needed.
For long jobs use `assume <profile> -- CMD`. The credentials also stay in the
shell's environment and in every process started from it until `unassume`
or the shell ends.

**Decided.** No automatic `assume` of a write profile: a shell pane gets
credentials only when the person runs `assume <profile>` in it. The registry's
write profile is only a hint (`zse aws NAME` and the picker preview show it).

## Git Identity Isolation

- **Default identity** (Julius Blank / dev@juliusblank.de) comes from `home/common.nix`
  for every host. `signing.signByDefault = true` is set there too; the signing **key**
  is declared per-host (see below) so each machine signs with the pubkey whose private
  counterpart its local 1Password agent actually serves.
- **Per-host signing key:**
  - **serenity** signs with the personal SSH key served by the host's 1Password agent
    (`hosts/serenity/home.nix` sets `programs.git.signing.key`).
  - **concinnity** signs with a **dedicated personal signing key** served from the
    host's 1Password (`concinnity signing key` item, Employee vault) and registered
    as a signing key on juliusblank's GitHub account. This key is scoped to this host,
    so no personal 1Password account is required on the work laptop. GitHub binds any
    pubkey to exactly one account; the work key is already registered under the
    taktile-org identity, so it cannot double as a signing key for personal commits.
  - `home/common.nix` lists all three personal pubkeys in `personalAllowedSigners`,
    all tagged `dev@juliusblank.de`, so `git log --show-signature` verifies commits
    as me regardless of which host signed them. The work pubkey is **not** listed
    here — it signs only commits under the work `includeIf` paths on concinnity,
    verified via `custom.extraAllowedSigners` as `julius.blank@taktile.com`.
- **concinnity:** `programs.git.includes` in `hosts/concinnity/home.nix` applies work
  name, email, **and the work signing key** when `gitdir` matches
  `~/github/taktile-org/` (canonical for all work org clones) or `~/github/jbl-taktile/`
  (personal work-account repos, e.g. the `jbl-personal` Claude marketplace and
  daily-tasks; they push to the work GitHub account). `gitdir:~/work/` is
  still included for legacy checkouts until they are moved. Everything outside those
  paths signs with the concinnity personal signing key from the top-level default.
- **serenity:** no work `includeIf` on that machine.
- **Stray `~/.gitconfig` shadow.** Git reads both `~/.gitconfig` and
  `~/.config/git/config`, with the former winning on conflicting keys. 1Password
  onboarding and some work MDM setups write a `~/.gitconfig` that pins work
  identity, signing key, and cert overrides — silently shadowing home-manager and
  authoring every commit as the work identity, even in personal repos. `home/darwin.nix`
  removes the file on every activation; `gpg.ssh.program` (op-ssh-sign) is set in
  the same module so 1Password-backed SSH signing survives the removal. Aikido's
  cert bundle path (concinnity-only) is preserved via `programs.git.settings.http.sslCAInfo`
  in `hosts/concinnity/home.nix`.

### GitHub checkout layout (`~/github/` on concinnity)

| Directory | Purpose |
|---|---|
| `~/github/juliusblank/` | Personal GitHub account — **`nix-configs` must live here** (`~/github/juliusblank/nix-configs` on every macOS host) |
| `~/github/taktile-org/` | Work org (`taktile`) — all work repos; work git identity applies |

Keeping `nix-configs` under `juliusblank` (not inside `taktile-org/`) ensures this
repo never matches the work `includeIf` rules.

### Canonical clone path for `nix-configs` (macOS)

**Both serenity and concinnity:** `~/github/juliusblank/nix-configs`

Use this path in docs, scripts, and muscle memory on every macOS host so `flake`
URLs and examples stay consistent.

Nothing in nix-darwin/home-manager embeds the clone path; only commands you run do
(e.g. **`just deploy serenity`** from **`~/github/juliusblank/nix-configs`**, or a manual
**`sudo "$(nix build --no-link --print-out-paths …#darwin-rebuild)/bin/darwin-rebuild" switch --flake …`**
with the same flake path and nix-darwin pin as **`flake.nix`** / **`justfile`** — see
**`docs/usage/nix-system.md`**).

## Serenity and concinnity isolation

**Goal:** share nix modules and tooling while keeping **work credentials and access
patterns off the personal machine** and avoiding **personal-infra secrets on the work
machine** unless explicitly intended (e.g. SSH read access to selected personal repos).

| Concern | serenity | concinnity |
|---|---|---|
| Canonical `nix-configs` clone path | `~/github/juliusblank/nix-configs` | same (must **not** live under `~/github/taktile-org/`) |
| `shell.nix` `GH_TOKEN` / `AWS_PROFILE` for this repo | Injected when hostname is `serenity` | Not set by shellHook — no `op read` to personal-infra or `github_nix-configs` PAT for routine shell |
| Nix binary cache substituters | Enabled (see `hosts/serenity/configuration.nix`) | **Disabled** — avoid pulling personal closures onto a work-managed device |
| 1Password SSH agent (`~/.config/1password/ssh/agent.toml`) | Declared in `hosts/serenity/home.nix` (Private vault keys + Claude key item) | Declared in `hosts/concinnity/home.nix` — two keys from the work 1Password: the work GitHub key (access and work commit signing) and a concinnity-only signing key (non-work commits of the personal identity); omit keys for domains that must stay off work |
| Homebrew GUI apps | Declarative casks in nix-homebrew | Mostly company distribution (IRU); a few additive casks in nix-homebrew (`aerospace`, `finicky`, `ghostty`; `cleanup = "none"`), no brews; Google Chrome from Nix (`home.packages`, row 62). The Claude *desktop app* (chat GUI) is IRU-managed; `claude-code` (the CLI dev tool) is a separate product and is nix-managed on both hosts. |
| AWS profiles | `custom.aws` + 1Password `credential_process` for personal infra | Manually managed `~/.aws/config` (generated by a work GitHub workflow); `custom.aws` not enabled |
| Claude Code plugins | None declared | `taktile-skills` marketplace + `tktl-eng-data`, `tktl-eng-delivery`, `tktl-general` (`tktl-eng-frontend` declared `false`, #43); `jbl-personal` directory marketplace (`review-plus` declared `true`, row 48; `ticket`, `review`, `project` declared `false`, row 41); `tktl-eng-frontend@synced` declared `false`; `aws-serverless`, `deploy-on-aws` (`claude-plugins-official`) — plus the `sandbox` settings of row 33 (strict mode, excluded commands, write paths, sockets, domains) and the `statusLine` of row 75 — deep-merged into `~/.claude/settings.json` by a `home.activation` step in `hosts/concinnity/home.nix` (file stays writable). The same step runs `claude-plugin-sync`: adds missing marketplaces, updates all, installs / updates the plugins declared `true`, uninstalls the ones declared `false`; versions follow the marketplaces' default branches; a failure only warns |
| YubiKey + AWS | As needed | **`yubikey-manager`** (CLI **`ykman`**): MFA prompt for aws-vault (`assume` / `login`) and TOTP inside **`op-credential-process`** (`grassume` → `assumego`); all in **`hosts/concinnity/home.nix`** |

**Work project devShells:** live in a **separate flake repo** on the work GitHub account.
Each work repo uses `direnv` + `use flake …` pointing at that flake (`nix-direnv` is in
`home/common.nix`). This repo only provides the shared user environment that makes
that pattern work — not the work-specific package sets.

Once those work devShells are in place, **concinnity** can uninstall redundant Homebrew
CLIs that duplicate devShell or nix coverage: `mise`, `pyenv`, `pipx`, `prek` (pre-commit
via project shells), `tfenv`, `mkcert`, `lsd`. Brew **Python@** formulae may remain until
unused. **Neovim** is provided via `programs.neovim` in `home/common.nix` (placeholder
`init.lua` — extend in-repo when ready).

Everything else that still appears under `brew list --formula` (e.g. `autoconf`, `gettext`,
`luajit`, `openssl@3`, `cffi`, `sqlite`, `grep` as a brew duplicate of GNU grep, Neovim
build deps) is treated as **transitive** — **do not** add those formulae to this flake;
uninstall migrated **leaves** first (`brew leaves`), then **`brew autoremove`** to peel
orphaned deps.

## Claude Configuration

- `CLAUDE.md` at the repo root: conventions, nix style guide, commit style, and repo-specific instructions for Claude Code sessions
- Claude Code **user** settings (plugins, marketplaces, sandbox, status line) are declared in `hosts/concinnity/home.nix` and deep-merged into `~/.claude/settings.json` at activation (rows 28, 33, 75). The repo holds no project skill; user skills it installs live in `home/claude-skills/` (for example `explore`, row 82); there is no committed `.claude/settings.json`
- **Cursor:** `.cursor/rules/nix-configs.mdc` (`alwaysApply: true`) instructs agents to read `docs/SPEC.md` and follow `CLAUDE.md` so editor-based sessions match the same rules without duplicating long policy
- Goal: eliminate the manual onboarding that happens at the start of each session
- Conventions enforced via `CLAUDE.md`: spec-first workflow, conventional commits, always format after nix edits, safety rules around deployment

### Archidekt MCP for Claude Desktop (roadmap #74)

**Goal:** Claude Desktop on serenity can search cards and keep Magic decks on Archidekt, with no manual setup and no secret in a config file.

**Server:** [`domainellipticlanguage/command-tower-mcp`](https://github.com/domainellipticlanguage/command-tower-mcp) (Node, stdio; by Nathan Dunn per `LICENSE`, the same account owns `mtg-crucible`; `nathanfdunn/command-tower-mcp` does not exist). Tools: `create_deck`, `list_decks`, `read_deck`, `diff_decks`, `update_deck`, custom cards (Archidekt); `lookup_cards`, `search_cards` (Scryfall). It is an unvalidated fan project that receives the Archidekt password: read the source before the first pin and on every pin update. **Pin:** `008fab5` (2026-10-10), reviewed 2026-12-13: the credentials go only to `archidekt.com/api/rest-auth/login/`, other traffic only to `api.scryfall.com`, no child processes, no telemetry; the declared `puppeteer` and its stealth plugin are unused, so the build runs npm with `--ignore-scripts` (no Chrome download). **Prices:** neither `search_cards` nor `lookup_cards` returns prices (no EUR, no USD).

**Plan:**

1. **App:** add the `claude` cask to `hosts/serenity/configuration.nix`. concinnity is out of scope: its desktop app is IRU-managed and personal secrets stay off it (see *Serenity and concinnity isolation*).
2. **Package:** `home/modules/archidekt-mcp.nix` with `custom.archidektMcp.enable`, a `buildNpmPackage` from a pinned commit (comment with the reason and the review date). If the repo has no lock file, generate one in an overlay patch; do not fall back to `npm install` at runtime.
3. **Credentials:** a 1Password item `Archidekt` in the Private vault with a password used only for Archidekt (fields `username`, `password`). A wrapper `archidekt-mcp` (`writeShellApplication`) reads both with `op read` (assign first, then export), sets `ARCHIDEKT_USERNAME` / `ARCHIDEKT_PASSWORD` and `exec`s the server. Absolute store paths only: a GUI-launched app does not get the shell `PATH`. A locked 1Password makes the server fail at start; the error must say so.
4. **Registration:** an activation script merges `mcpServers.command-tower = { command = "/etc/profiles/per-user/$USER/bin/archidekt-mcp"; }` into `~/Library/Application Support/Claude/claude_desktop_config.json` with `jq`, only when the entry differs (the app rewrites the file; keep all other keys). Optional, same module: `claude mcp add` for Claude Code, as `aws-mcp.nix` does.
5. **Docs:** `docs/usage/archidekt-mcp.md` (1Password item, first start, troubleshooting); README tree entry for the module.

**Done when:** `just check` and `just build serenity` pass; after a deploy and an app restart, Claude Desktop lists the server; `list_decks` returns the account's decks; a `search_cards` call shows whether EUR prices come back (record the result in the usage doc).

## Changelog

- **`CHANGELOG.md`** generated from conventional commit messages using `git-cliff`
- Regenerated only at release time by `.github/workflows/release.yml` (via
  `orhun/git-cliff-action`); the per-commit pre-commit regen was removed because
  it caused merge conflicts on every PR without adding information — `git log`
  already carries the record `git-cliff` reads from
- `git-cliff` is still available in the devShell; run `just changelog` to preview
  or regenerate manually when needed
- Config lives in `cliff.toml` at the repo root

### Versioning & tagging

This repo uses **CalVer** (`v<year>.<month>.<n>`, e.g. `v2026.04.1`) rather than SemVer. SemVer's
breaking/feature/patch semantics don't map onto personal system configuration — CalVer reflects
that the cadence is time-driven, not API-driven.

- Tag after meaningful milestones (roadmap item shipped, major config overhaul, etc.) — not on every merge
- **Canonical path:** trigger `.github/workflows/release.yml` via `workflow_dispatch` in the GitHub UI
  — it always starts at `.1` and increments (`v2026.04.1` → `v2026.04.2` → ...), creates the tag,
  publishes a GitHub release with the notes for that tag only (`git-cliff --latest --strip header`),
  re-sections `CHANGELOG.md` under the new tag, and opens a PR; merge via the GitHub UI to publish
- GitHub releases exist from `v2026.11.1` on (`v2026.11.1`–`.4` backfilled by hand); older tags
  have notes in `CHANGELOG.md` only
- git-cliff sections the changelog by tag automatically; untagged commits appear under **Unreleased**

## Code Conventions

### Formatting

- **Indentation**: spaces only — use the count that matches the language's best practice (see table below)
- **Line length**: 100 characters maximum
- **Trailing whitespace**: never
- **File endings**: every file ends with a single newline

Where a dedicated formatter exists, it is the authority on style:

| Language | Formatter | Linter | Indentation |
|---|---|---|---|
| Nix | `nixfmt` (RFC style, `just fmt`) | `statix` (`just lint`) | 2 spaces |
| HCL | `tofu fmt` | — | 2 spaces |
| YAML | — (manual) | — | 2 spaces |
| Shell | — (manual) | `shellcheck` (`just lint-sh`, part of `just check`) | 2 spaces |
| Python | — (manual, PEP 8) | — | 4 spaces |

**Nix linting with statix:** `statix check` catches anti-patterns the formatter cannot fix — shadowed `with` scopes, useless `let … in`, redundant `inherit`, empty `let` blocks, and similar. Run `just lint` to check, `just lint-fix` to auto-remediate. The pre-commit hook runs statix on staged `.nix` files and blocks the commit if findings are present.

### Doc comments

All public-facing definitions must carry a doc comment sufficient for auto-completion discovery.
Describe *what* the thing is and any non-obvious constraints; omit comments that just restate the name.

| Language | Style |
|---|---|
| Nix | `/**` block comment immediately before the definition (nixdoc-compatible) |
| HCL | `#` description block before each `resource`, `variable`, `output`, or `module` |
| Shell | `#` comment block directly above the function |
| Python | Module docstring (purpose, inputs, read-only note); one-line docstring on functions |
| YAML | Top-level `#` comment on each workflow file; inline `#` on non-obvious steps |

### Language isolation

Each language or framework used in this repo lives in a dedicated subdirectory and is accompanied
by a `CLAUDE.md` scoped to that directory containing language-specific conventions.
The root `CLAUDE.md` covers Nix, which is the primary language of the repo.

| Directory | Language / Framework |
|---|---|
| `terraform/` | HCL (OpenTofu) |
| `.github/` | YAML (GitHub Actions) |
| `scripts/dj/` | Python 3, stdlib only (DJ toolchain helpers; run via `nix shell nixpkgs#python3`) |

## Development Workflow

1. Update `docs/SPEC.md` with desired changes
2. Use AI assistant (Claude) with spec as context to generate nix config
3. Test locally: `just check` or `just build <host>`
4. Open a PR — CI validates (`ci-passed` required status check)
5. Merge via GitHub UI (squash merge) — branch is auto-deleted
6. Deploy: `just deploy <host>`

PRs are squash-merged to keep a clean commit history on `main`. No review required (solo repo). `CHANGELOG.md` is regenerated only at release time (see *Changelog* above).

## Pre-commit Hooks

Installed automatically when entering the devShell (`nix develop`):

- **nixfmt** — formats all staged `.nix` files and re-stages them
- **statix** — lints all staged `.nix` files after nixfmt; blocks the commit if any findings are present (run `just lint-fix` to auto-remediate)
- **tofu fmt** — formats all staged `.tf` files and re-stages them
- **flake.lock check** — errors if `flake.nix` is staged but `flake.lock` has unstaged changes (catches forgotten `nix flake lock` runs)

## Backup

> **Implemented — manual backups on serenity** (repository initialised; scheduled runs pending, see *Scheduled backups while locked*).

Reliable, simple backup of serenity user data to AWS S3 using **restic**.

**Nix module:** `home/modules/backup.nix` — `custom.backup.*` options. Activated in `hosts/serenity/home.nix`.

**Backup groups (serenity).** restic has no group object; a group is a path set backed up in its own `restic backup --tag <group>` run, so each group has its own snapshot series. Configured as `custom.backup.sets.<group> = { paths; inhibitApps; }` in `hosts/serenity/home.nix`; `excludes` apply to all groups.

| Group | Paths | inhibitApps |
|---|---|---|
| `dj` | `~/Music/Library` (rekordbox's music incl. the import inbox `_Inbox`), `~/Music/rekordbox` (`Recording`, `Sampler`), plus the DJ app data: `~/Library/Pioneer/rekordbox` (library: `master.db` + its own rotating backups, analysis data, playlists, ~3 GB), `~/Library/Application Support/Pioneer` (rekordbox and rekordboxAgent settings, ~430 MB), `~/Library/Preferences/com.pioneerdj.{rekordboxdj,FwDownloader}.plist` (listed one by one — no globs in `paths`), `~/Library/APU Harmonic DJ` (library DB + Mixes), `~/Library/Application Support/APU Harmonic DJ` (settings) | `rekordbox`, `djay Pro AI`, `APU Harmonic DJ` |
| `music` | all of `~/Music` (`Library`, `Recordings`, `Productions`, `Archive`, `Music`, `rekordbox`) plus the same DJ app data | `rekordbox`, `djay Pro AI`, `APU Harmonic DJ` |
| `documents` | `~/Documents` (Bitwig projects, rekordbox exports), `~/Pictures` — `Photos Library.photoslibrary` excluded (iCloud Photos holds the originals) | — |

**Why `dj` and `music` (split 2026-12-04):** `master.db` points at the tracks by absolute path, so the library and its track files only make sense together — one snapshot is one consistent state, and the rekordbox inhibit protects the files too. `dj` holds exactly that (Library + DJ app data) and stays quick: the storage-migration inbox workflow runs it as a mandatory step before every rekordbox import (`just backup dj`, then a `restic ls` check of the inbox files). `music` is the complete restore point (all of `~/Music` with the app data), run regularly / overnight; it overlaps `dj` on purpose — deduplication means no extra upload, only a scan, and the Library stays covered when `dj` is not run. Trigger: the first `dj` run after the 2026-12-04 Dropbox pulls would have uploaded ~75 GB of new recordings / projects before an import could continue. The first run of each group after the split has no parent snapshot with the same paths, so restic reads all files once (no re-upload of known data). Until 2026-12-04 `dj` held all of `~/Music`: The whole folder (not only the track folders) is backed up until the cleanup (exploration [`music-collection-quality`](explorations/music-collection-quality.md)) settles the structure: files moved or renamed during the cleanup stay inside the group, and moves upload nothing new. The first `dj` snapshot is pinned with `just backup-baseline dj` and is never forgotten. Measured 2026-11-07: about 97 % of `rekordbox_backup` and almost all of `Music/2025` are byte-identical copies of `purchased` (sample of size matches, sha256), so they add little; the download zips (~16 GB in `purchased`) do not deduplicate. Expected unique data ~250–270 GB.

**Not backed up:** `~/Desktop`, `~/Downloads`, `~/github` (pushed to GitHub), `~/datensammelbox-pg` (old work-Mac dump — waits for the storage-migration project), iCloud Drive, caches and app data that can be rebuilt (`Library/Caches`, OrbStack, Bitwig `installed-packages`, `Movies/TV`). Dropbox is not synced on serenity; its backup to S3 belongs to the storage-migration project.

Deduplication works across groups: data already in the repository is not uploaded again. Snapshots taken before the groups existed have no tag and form their own series until retention removes them.

**S3 repository:** `s3:s3.eu-central-1.amazonaws.com/juliusblank-backups/serenity`
Bucket managed by OpenTofu (`terraform/s3-backup.tf`) — private, versioned, `prevent_destroy = true`.

**Secrets (read at runtime):** restic password from `op://github_nix-configs/Restic Backup Password/password` via `op read` — create this item manually before running `just backup-init`. AWS keys via `aws configure export-credentials --profile personal-nix-configs-infra` (restic's S3 client cannot resolve the profile's `credential_process`). Both need an unlocked 1Password.

**Commands:** `backup-run [--scheduled] [group…]` (one `restic backup --tag <group>` per group — all groups when none is named, in name order — then retention; runs under `caffeinate -i`, so the Mac does not idle-sleep) and `backup-check` (plain `restic check`: structure only, no data download), installed by `home/modules/backup.nix`; `just backup-check` is a different command: `restic check --read-data-subset=10%` (it also reads a 10 % sample of the data); `just backup [group…]` calls `backup-run` (e.g. `just backup dj` after a DJ session — only files changed since the last snapshot are read, so this is quick even with all of `~/Music`). An unknown group name aborts before anything runs. A failed group does not stop the others; the run then exits non-zero. Ctrl-C stops the whole run. Output goes to stdout: live progress in a terminal, one progress line per minute under launchd.

**Schedule (`custom.backup.automatic`, off on serenity for now):**
- **Daily at 02:00** — launchd agent (`com.juliusblank.backup`, runs `backup-run --scheduled`, all groups), logs to `~/Library/Logs/backup.log`, stderr to `~/Library/Logs/backup-error.log`
- **Sunday at 03:00** — launchd integrity check (`com.juliusblank.backup-check`, the installed `backup-check`), structural only (no data download), logs to `~/Library/Logs/backup-check.log`, stderr to `~/Library/Logs/backup-check-error.log`

Serenity backs up manually (`just backup`) until scheduled runs can get their secrets while the Mac is locked: `op read` and the 1Password-backed `credential_process` fail then. Planned fix: *Scheduled backups while locked* below.

**Inhibit behaviour:** a group is skipped while one of its `inhibitApps` runs (checked right before the group starts); the other groups still run. `dj` and `music` have inhibit apps: `rekordbox`, `djay Pro AI`, `APU Harmonic DJ` (the Harmonic DJ AUv3 inside a DAW is a different process and not covered). `just backup-pause` / `just backup-resume` pause scheduled runs only (sentinel file: `~/.config/backup/paused`); a manual `just backup` ignores the sentinel.

**Retention:** `restic forget --group-by host,tags --keep-tag baseline --keep-last 30 --keep-monthly 12 --prune` runs once after the groups, when at least one group was backed up — so retention applies per group (the tag defines the series; a changed path list does not start a new one). Snapshots tagged `baseline` (`just backup-baseline <group>` tags the group's latest snapshot) are never forgotten; they form their own series. Per-group retention values are possible later.

### Backup tailoring (planned)

> **TODO** — the first `dj` upload (~250–270 GB unique, ~5–6 h at ~13 MB/s) does not wait for these; they narrow the `dj` group after the Music cleanup.

**Open points:**
- **rekordbox access:** trace a normal session (`sudo fs_usage -w -f filesys rekordbox rekordboxAgent`, plus `find ~ /Volumes -newer <marker>` for writes) and list which folders it reads and writes; check whether `rekordboxAgent` writes while rekordbox is closed (inhibit). Track folders of the collection from a **copy** of `master.db` (read-only, e.g. `pyrekordbox`) — the backup must cover every folder tracks live in.
- **Exclusions:** caches/logs; whether rekordbox's own rotating copies (`master.backup*.db`, `*.backup*.edb`) are needed; `.git` is excluded today — unpushed local commits are not backed up.
- **Narrow `~/Music`:** partly done 2026-12-04 (`dj` = Library + app data, `music` = all of `~/Music`); still open: whether `music` drops `~/Music/Music` (Apple Music). Earlier note: after the cleanup (exploration `music-collection-quality`), back up only the collection folders, recordings and productions. Status 2026-11-17: the copies (`rekordbox_backup`, `2025`, `tmp`) and zips are gone from serenity, so `~/Music` already holds only `Library`, `Recordings`, `Productions` and the app folders `Music` (Apple Music: decide in or out) and `rekordbox` (`Recording`, `Sampler`). Since then `Archive` came in (the group table above lists the current folders). Narrow the path list after the Data drive step. The baseline `0f01c312` and the snapshots up to 2026-11-17 keep the trashed copies; restore of 1,386 files from `5ef00ec0` proved file-level restores into moved paths (via the storage-migration ledger).
- **Harmonic DJ:** done — paths and `inhibitApps` from `docs/harmonic-dj.md` → *Backup handoff* are in the `dj` group; the AUv3 inside a DAW is not covered by `inhibitApps`.
- **Storage class / cost:** `dj` is large and only grows — check restic's `-o s3.storage-class=STANDARD_IA` (data packs only; minimum storage duration and retrieval cost) against S3 Standard (~$6/month for ~260 GB).

### rekordbox restore test

Never restore over the live library; quit rekordbox before every comparison. Three levels:

1. **File level — complete and identical?** Safe; after every change to the `dj` group.
   `restic restore latest --tag dj --target /tmp/rb-restore`, then
   `diff -rq /tmp/rb-restore$HOME/Library/Pioneer/rekordbox ~/Library/Pioneer/rekordbox` (and the same for `Application Support/Pioneer`). No output when nothing changed since the backup.
2. **Database level — is `master.db` usable?** Safe; works on copies only. A read-only script in `scripts/dj/` (`pyrekordbox`, which handles the SQLCipher encryption) opens the **restored** `master.db` and a copy of the live one and compares counts: tracks, playlists, cue points, analysed tracks. Proves the backup is readable, not only present.
3. **Fire drill — does rekordbox start from the backup?** Strongest; occasionally, step by step:
   1. Quit rekordbox; cut the network if Cloud Library Sync is on, so an older state does not sync to the cloud or other devices.
   2. Rename the live folders (`~/Library/Pioneer/rekordbox` → `rekordbox.live`, same for `~/Library/Application Support/Pioneer`) — instant and reversible.
   3. `restic restore latest --tag dj --target /` (restores to the original paths).
   4. Start rekordbox: collection, playlists, cues, a few tracks play.
   5. Quit rekordbox, delete the restored folders, rename the `.live` folders back.

   Track paths in `master.db` are absolute (`/Users/jbl/Music/purchased/…`): tracks play only where the music sits at the same path — the `dj` group restores the music with the library, to the same paths. Level 1 (file level) on all of `~/Music` downloads ~260 GB; restrict it with `--include` to the rekordbox folders.

**Results.** Level 1 passed twice before the macOS 26 upgrade: 2026-11-08 (snapshot `1eacade4`, rekordbox 7.2.14) and 2026-11-09 (`dj` snapshot `fec59e55`, now baseline `0f01c312`, rekordbox 7.2.19). Restored to a scratch folder and compared with the live files: rekordbox library, settings and plists, both Harmonic DJ folders, and a random sample of 20 files from `~/Music`. All identical, with the same SHA-256 for `master.db` and `harmonic-dj.sqlite`. The only differences were excluded files (`.DS_Store`, `*.tmp`) and logs written after the backup. Levels 2 and 3 are still open.

### Scheduled backups while locked (planned)

> **TODO** — after the manual baseline has run for a while; then set `custom.backup.automatic = true`.

**Problem:** both secrets come from 1Password through the desktop app (`op read`, and `credential_process` for the AWS keys). While the Mac or 1Password is locked, the app needs Touch ID, so a 02:00 run cannot read them. IAM Identity Center (#37) does not help: SSO sessions expire and need a browser login.

**Decision: dedicated backup IAM user (C) + 1Password service account (A).**

- **C — `restic-backup` IAM user** (OpenTofu, `terraform/`): only object access to the repository prefix — `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` on `arn:aws:s3:::juliusblank-backups/serenity/*`, and `s3:ListBucket` on the bucket with an `s3:prefix` condition `serenity/*`. No bucket management, no IAM. The scheduled job no longer holds the `nix-configs-infra` keys, which can manage IAM. The access key is created outside OpenTofu (like `nix-configs-infra`'s), so the secret never lands in the state. Remove the restic object access from `nix-configs-infra-backup-access` once the job uses the new user (manual runs and restores use it too).
- **A — 1Password service account** with read-only access to a new vault `backup`, holding the restic password and the `restic-backup` access key. Service accounts cannot access `Private` or other built-in vaults, hence the dedicated vault (the restic password moves there from `github_nix-configs`). The service account token is stored in the **macOS login keychain**, which stays readable while the screen is locked. `backup-run` reads it with `security find-generic-password -w` and runs `op read` with `OP_SERVICE_ACCOUNT_TOKEN` — no desktop app, no Touch ID. AWS keys are exported directly as `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`; the AWS profile is no longer used by the backup.
- **Manual runs** use the same path, so manual and scheduled runs behave the same.

**Open points:** keychain item name and access (ACL) for the `security` call from a launchd agent; whether the login keychain stays unlocked during sleep on serenity (Keychain Access → settings: "lock after sleep" must be off); token rotation (service account tokens can expire — set an expiry and a reminder). If the MacBook is asleep or closed at 02:00, launchd runs the job at the next wake.

**Alternative considered:** secrets directly in the keychain (B) — simplest, but secrets live in two places and rotate by hand.

### One-time setup (serenity)

```bash
# 1. Create the 1Password item manually in the github_nix-configs vault:
#    Item: "Restic Backup Password" / Field: "password"

# 2. Deploy the nix config (installs restic, backup-run, backup-check; agents if automatic)
just deploy serenity

# 3. Initialise the restic repository in S3 (once only)
just backup-init

# 4. Seed the initial backup of all groups (can take hours; 1Password must stay unlocked)
just backup
```

### Day-to-day backup commands

```bash
just backup             # back up all groups now (interactive, live output)
just backup dj          # back up one group (or several: just backup dj documents)
just backup-pause       # pause scheduled backups (sentinel file)
just backup-resume      # resume scheduled backups
just backup-check       # integrity check — reads a 10 % data sample (the installed backup-check does not)
just backup-snapshots   # list snapshots, grouped by tag (= group)
just backup-snapshots dj  # snapshots of one group
just backup-baseline dj # keep the latest dj snapshot forever (tag `baseline`)
```

### Restore procedure

> A backup is only as good as its restore. Run through these steps after the initial seed to verify.

`just backup-restore` gets the credentials the same way as `just backup` (restic
cannot resolve the profile's `credential_process`, so the AWS CLI exports them).

```bash
# List snapshots (of one group: just backup-snapshots dj)
just backup-snapshots

# Spot-check: restore a single album to a temp directory
just backup-restore dj /tmp/restore-test ~/Music/Library/Purchased/SomeAlbum

# Full restore (e.g. after hardware failure, to a new machine): one restore per group.
# Snapshots hold absolute paths, so target / puts them back where they were (asks first).
# music holds all of ~/Music and the same DJ app data, so it covers dj; restore dj after
# it only when the latest dj snapshot is newer than the latest music one.
for g in music documents; do just backup-restore "$g" /; done
```

After the initial seed, periodically run `just backup-check` (10 % data sample) and occasionally a spot-check restore to confirm end-to-end integrity.

**Harmonic DJ data** (roadmap #32) is in the `dj` group: `~/Library/APU Harmonic DJ/` (library DB + Mixes) and `~/Library/Application Support/APU Harmonic DJ/` (settings); the group is skipped while the app runs. Details and restore steps: [docs/harmonic-dj.md](harmonic-dj.md#backup-handoff).

## Explorations

> **Done** (roadmap #34). Lightweight tracking for longer-running **private** topics,
> where exploring and deciding is most of the work and implementing is the smaller part.

**Principle.** Define *what I want to achieve* and *how I know it is done* before doing
anything; work in short iterations, each answering a question; when a question is
answered, mark it done and **apply its consequences** to everything else still open.

### Lifecycle

1. **New** — `/explore new <idea>`: short interview → scrutiny → verdict.
2. **Goal** — sharpen goal, non-goals and definition of done (avoid overshooting).
3. **Iterate** — `/explore iterate <slug>`, repeated:
   1. Pick the next **question** (not a task).
   2. Brainstorm approaches (as many as possible), score them, select the top **2 (max 3)**.
   3. Per selected approach: success criteria and a **budget** (time, money).
   4. Execute; record results.
   5. **Consequences**: apply each conclusion to the goal, the open questions, the
      approach backlog, the spec / roadmap and other explorations — then mark it done.
   6. **Goal check**: still valid? Update it, or close.
4. **Close** — `/explore close <slug>` when the goal is reached or discarded: a concise,
   precise summary (outcome, decisions, learnings, follow-ups).

**Status values:** `triage` → `active` → `done` | `deferred` | `discarded`.

### Interview (new)

Purpose (why I care) · goal (observable) · **non-goals / scope** · context (current
state) · **constraints and risk tolerance** (e.g. "no writes into rekordbox", local over
cloud) · prior knowledge and prior research (own docs) · references · **budget /
appetite** · success criteria / definition of done · open questions and assumptions.

### Scrutiny and verdict

- **Exists already?** In our own docs / explorations first, then on the web.
- **Makes sense?** Value against effort and risk.
- **Knowledge level:** how much do I know about topic and context (low / medium / high)?
- **Greenfield or researched before?** Link what exists.

Verdict: **pursue** · **reuse** (something existing covers it) · **defer** (with a
reason and a trigger to revisit) · **discard** (with a reason). Small ideas may end at
this **quick triage**; only *pursue* continues to the goal interview.

### Weighing approaches

Score each approach 1–3 per criterion; select the top two (max three):

| Criterion | Question |
|---|---|
| **Learning per effort** | How much uncertainty does it remove per hour? (most important) |
| Value toward the goal | If it works, how much closer are we? |
| Time to first signal | Do we know in an hour or in a week? |
| Risk / reversibility | Data safety, lock-in, privacy (cloud) |
| Cost | Money, subscriptions |
| Fit | Reuses existing tools, scripts, workflow |

### Drift guards

- Every iteration has **one question** and a **budget**. It ends when the question is
  answered **or** the budget is used — both are valid results.
- **End-of-budget review**: at the end of the budget, stop and decide — answered,
  continue with a new budget, or drop the approach. `/explore status` shows the
  remaining budget.

### Files

- `docs/explorations/<slug>.md` — one file per exploration, fixed sections: Header
  (status, dates, budget) · Brief · Scrutiny and verdict · Goal, non-goals, definition
  of done · Approach backlog (scored) · Iterations (question → approaches → criteria →
  results → conclusions → consequences applied) · Decisions · Open questions ·
  Summary (when closed). Detailed evidence can live in separate notes, linked.
- `docs/explorations/README.md` — index: slug, status, one-line goal, last update.
- Roadmap: one row per active exploration, pointing to its file.

### Tooling

- **Skill `/explore`** (`home/claude-skills/explore/SKILL.md`, a user skill that
  home-manager installs to `~/.claude/skills/explore/` on both hosts; row 82): modes
  `new`, `iterate`, `status`, `close`. It runs the interview,
  the scrutiny (own docs, then web search), the scoring and the consequence checklist,
  and keeps the exploration file and index up to date.
- **zse use case `explore`** (`zse -l explore <slug>`): session `exp-<slug>`;
  repo store: worktree `.claude/worktrees/<slug>` on branch `explore/<slug>` (no
  conflicts with other sessions; the branch is the PR branch); local store: no
  worktree (row 82). Panes: claude (`--own`,
  `ZSE_USE_CASE=explore`, `/explore status <slug>` sent on the first start) · the
  exploration file, re-rendered periodically · shell (one-time `EXPLORE` banner).
- **Separation work / private:** the skill lives in this repo and is installed by
  home-manager; the work marketplaces are not involved. Work explorations go to the
  local store, never into this repo (row 82).

### User skill (roadmap #82)

> **Built (2026-12-17), not deployed yet.** Trigger: a work topic started with `zse -l explore <slug>` in a work repo
> got `Unknown command: /explore`, because the skill was a project skill of this repo.
> Starting the session in this repo instead would have put a work topic into a public repo.

**Goal:** `/explore` works in every Claude session on both hosts; private DJ topics stay
in this repo as today; work topics stay on the machine, outside every repo.

1. **Skill as a user skill.** Move `.claude/skills/explore/SKILL.md` to
   `home/claude-skills/explore/SKILL.md` and install it with home-manager as
   `~/.claude/skills/explore/` (`home/common.nix`, both hosts). Remove the project copy,
   so there is one skill with one name. The skill text names no company, repo or topic.
2. **Store, chosen at the start of each run** and named in the skill's first line of
   output (`store: <path>`), so the user sees where the files go:
   - **Repo store:** the git top level of the current directory has `docs/explorations/`
     → files there, as today: index `README.md`, a roadmap row per active exploration,
     consequences applied to the spec and roadmap.
   - **Local store:** otherwise → `${ZSE_EXPLORE_DIR:-$HOME/.config/zse/explorations}/`
     with `<slug>.md` and the index `README.md` (the skill creates the folder). On
     concinnity, the Claude sandbox (`filesystem.allowWrite`) and
     `permissions.additionalDirectories` cover the default folder; another
     `ZSE_EXPLORE_DIR` needs its own grant. No roadmap
     row and no spec edits; consequences go to the exploration files and their open
     questions only. Same file template and sections as the repo store.
   - The skill never writes an exploration into a repo that has no `docs/explorations/`.
3. **zse.** `ZSE_EXPLORE_DIR` may be set in the work file; zse exports it into the panes.
   `zse -l explore <slug>`: when the start repo has `docs/explorations/`, the worktree on
   `explore/<slug>` as today; else no worktree and no branch, the session starts in the
   start directory, and the registry stores `store=local` (a new repo-store session:
   `store=repo`; a session registered before #82 keeps its worktree). `zse-explore` (the exploration
   pane) reads the file from the store of the session; the banner names the store.
4. **Tests** (`zse_test.zsh`, temporary repos, worktree and launch stubbed): a repo
   with `docs/explorations/` → repo store and the `explore/<slug>` worktree; a repo
   without it, and a directory outside any repo → local store, no worktree, no `wt`
   key; a session registered before #82 → keeps its worktree.
5. **Docs:** this section and *Tooling*, *Claude Configuration*, `docs/usage/zellij.md`
   (explore), `zse-work.example.zsh`, README tree.

**Not in scope:** moving the existing DJ explorations; backup or sync of the local store;
the work marketplaces.

**Open:** a private git repo as the local store (history, review by PR) instead of a plain
folder; decide after the first work exploration.

**Done when:** `just check`, the zse tests, `just lint` and `just build concinnity` pass;
after a deploy, `/explore status` works in a session started outside this repo and
reports the local store; `/explore status` in this repo still reports `docs/explorations/`.

## Project Conventions & Structure

> **Planned — ongoing improvement.**

Continuously improve the structure of the spec, Claude configuration, and project conventions to maximise efficiency of both developer time and AI resources.

**Scope:**
- Well-structured, navigable spec that serves as reliable AI context
- Scoped conventions per directory/topic (e.g. IaC-specific rules in `terraform/`, nix module conventions for `hosts/` and `home/`)
- `CLAUDE.md` structured to give Claude precise, relevant context without noise
- Nix module organisation conventions (when to split modules, naming, structure)

This is treated as an ongoing process rather than a one-time task — conventions are added and refined as the project grows.

## Tool Setup & Dotfiles

> **Planned — to be done step by step with AI assistance.**

Consolidate fine-tuned system and shell configuration from old personal repos into this repo.

**Source:** two or three existing repos containing configurations built up over time, primarily on Linux.

**Categories (non-exhaustive):** starship prompt, zsh setup, vim config, and other CLI tool configurations.

**Approach:**
1. Share old repos in a Claude session
2. Claude analyses the content and asks what to keep
3. Integrate selected config into `home/common.nix` (cross-platform) or platform-specific modules
4. Linux-specific config goes into NixOS host modules; macOS-compatible config into `home/darwin.nix` or `home/common.nix`

## DJ Toolchain

> **Planned.**

Rekordbox and DJ workflow automation lives in this repo — it is part of the personal toolchain, no different from developer or admin tool setup.

**Rekordbox automation & process improvement:**
- Streamline DJ workflow (library management, preparation, export)
- Automation scripts for recurring tasks
- Integration with existing system setup (e.g. file paths, backup)


**Rekordbox MCP server:**
> Exploratory. Project home and scope TBD pending broader decision on project organisation.

- Experiment with an MCP server interface to rekordbox data/functionality
- Relevant to AI-assisted DJ workflow tooling

### Harmonic DJ (APU Software)

> **Evaluation phase** (roadmap #32), tracked as the exploration
> [`dj-prep-workflow`](explorations/dj-prep-workflow.md) (goal, iterations, backlog,
> decisions — see *Explorations*). Research, test runs and all sources:
> [docs/harmonic-dj.md](harmonic-dj.md).

**Purpose.** Use Harmonic DJ to get good track and setlist suggestions from rich
harmonic data:
- modes (Ionian, Dorian, Phrygian, Lydian, Mixolydian, Aeolian);
- separate in / out keys;
- BPM and loudness;
- transition routes for a whole set.

**Intended use (decided 2026-10-18): set planning only.** Harmonic DJ compiles and
orders playlists from a pre-selected base list, using its extra data per track, to save
the time spent compiling lists and listening through them. rekordbox stays the analysis
source of truth and the library tool. Replacing rekordbox as the analyzer is **not
planned** (it would need a reliable tag path, see T3).

**Guiding rules:**
1. Exactly **one** system is the analysis source of truth for key and BPM at any time.
   During the evaluation, that system is **rekordbox**.
2. Harmonic DJ **must work reliably with rekordbox**, the library tool. A result that
   rekordbox cannot use without manual fixes does not count.

**Facts that drive the design** (verified 2026-10-17, v1.2.9):
- No CLI or API.
- No rekordbox XML import or export.
- Exchange: M3U/M3U8 import and M3U export, with absolute paths.
- Tags: it reads them (TagLib) and does not rewrite them.
- Its library is a plain SQLite database that we can read.

#### Packaging and host

| Item | Decision |
|---|---|
| Host | **serenity** only (next to rekordbox and the music library) |
| Edition | **Community** (free). Pro ($40, one-time) is decided at the decision gate |
| Packaging | Custom derivation: `fetchurl` of the versioned dmg (`https://apu.software/release/APU-HarmonicDJ-Installer-<v>.dmg`, pinned hash), `undmg` → `xar -xf` of the Standalone component → gzip cpio payload → `APU Harmonic DJ.app` only. No VST3 / AU / AAX plug-ins, no writes to `/Library` |
| Module | New `home/modules/harmonic-dj.nix` (`custom.harmonicDj.enable`), enabled in `hosts/serenity/home.nix` |
| Updates | Manual: bump version + hash. Old versions stay downloadable. There is no public changelog, so read the in-app release info |

The app bundle includes an AUv3 extension (`Contents/PlugIns/APU Harmonic DJ.appex`).
macOS registers it at first launch. We accept this, because removing it would break the
code signature. The vendor pkg is signed and notarized (Developer ID, team
`RPGGCLW336`).

#### License

- **Community:** no license.
- **Pro:** activate it by hand in **About**. Activation is local and offline (privacy
  policy).
- **The key:** store it in 1Password, never in the repo.
- **Unknown:** where the app stores the license, and the machine limits. To find out,
  see the TODO for serenity below.

#### Storage and settings

| Path | Content |
|---|---|
| `~/Library/APU Harmonic DJ/harmonic-dj.sqlite` | Library DB: tracks (absolute `path` is the key), analysis, key profiles, ratings, groups, Gems |
| `~/Library/APU Harmonic DJ/mixes.json`, `mixes/*.hdjmix`, `mix-history/` | Mixes and their revision history |
| `~/Library/Application Support/APU Harmonic DJ/APU Harmonic DJ.global.settings` | App settings (JUCE XML) |
| `~/Library/Application Support/APU Harmonic DJ/APU Harmonic DJ.settings` | Window position, audio setup, `filterState` (plugin editor state, JUCE base64) |

Confirmed on serenity (2026-10-17, v1.2.9, nix-store build). The non-global `.settings`
file was not seen on concinnity; it is in the same folder, so the backup covers it.

- **Location:** the default paths. We found no setting to move them, and the app
  ignores `HOME`.
- **Settings are not pinned declaratively.** The app rewrites its XML file, and there is
  no safe way to merge settings into it. Record the preferred values in
  `docs/harmonic-dj.md` after the evaluation: loudness profile, appearance, columns.
- **Backup:** part of #10. See the *Backup* section and the
  [handoff](harmonic-dj.md#backup-handoff).

#### Workflow and data flow (evaluation)

The current workflow, with the new Harmonic DJ steps in **bold**:

1. Dig tracks on Spotify and group them into playlists.
2. When a playlist is ready, purchase, download and extract the tracks into the library
   folder.
3. Import them into a rekordbox playlist per purchase date. **Add the same tracks to
   Harmonic DJ** (folder scan or M3U import), only from the evaluation folder.
4. Analyze in rekordbox and **in Harmonic DJ**.
5. Set cue points in rekordbox.
6. Build setlists with **Harmonic DJ** (the intended use):
   1. Pre-select the tracks for one set in a rekordbox playlist (the base list).
   2. Export it (**Playlist → Export a playlist to a file**, M3U8) and import it into a
      **new Harmonic DJ Mix** (Mix menu **… → Import Playlist**).
   3. Let Harmonic DJ compile the order — either **only from the base list**, or
      **adding fitting tracks** from the analyzed pool.
   4. Export the Mix as M3U and import it into rekordbox (**File → Import → Import
      Playlist**). rekordbox creates `<name> (1)`; delete or rename the old playlist.
      Check the track count: tracks with `#` in the path are dropped (known issue).
      **Planned (decision 2026-11-17):** convert the M3U into a rekordbox XML playlist
      (script in `scripts/dj`, TRACK elements copied verbatim from a fresh collection
      export), import it (Preferences → Advanced → rekordbox xml) and drag it onto the
      old playlist (rekordbox asks to replace it) — keeps `#` tracks, no `(1)`.

Data flow:
- **rekordbox → Harmonic DJ:** M3U playlist export, used as the base list.
- **Harmonic DJ → rekordbox:** M3U export of a planned Mix (planned: via an XML playlist
  import, step 6.4). Key, BPM and tags flow only through the deferred T3 experiment.
- **Extra fields** (modes, in / out keys, intensity / loudness): used only in Harmonic DJ
  for now. Later, some of them can go into rekordbox, for example in a comment or tag
  field.
- **MCP (#16):** the future MCP server reads `harmonic-dj.sqlite` **read-only**, so both
  analyses can be queried together. It never writes to the DB.
- **Beatport-preview verification:** not involved, because that pipeline is not built
  yet. When it is built, it uses rekordbox as the analyzer (see the decision gate).

#### Evaluation tests

All tests are manual, on serenity, with the evaluation folder. Record the results in
`docs/harmonic-dj.md`.

| # | Test | Pass when |
|---|---|---|
| T1 | **Setlist into rekordbox (MVP).** Plan a Mix in HDJ → M3U export → import into rekordbox | Every track resolves to the **existing** rekordbox collection entry (cue points, analysis and comments are kept). No duplicates, no "missing file" entries, no manual fixes |
| T2 | **Round trip.** Export a rekordbox playlist as M3U → import into HDJ as a base list → change the order and add / remove tracks in HDJ → M3U export → import into rekordbox **over the existing playlist** | The rekordbox playlist shows the new order and content. Tracks resolve as in T1. How rekordbox replaces or merges an existing playlist on import is documented |
| T3 | **Tag writing (experiment) — deferred.** Not needed for the intended use (planning only). Kept for a possible later "HDJ as analyzer" decision: write HDJ data into audio file tags with a script, on **copies** first | No lost updates: rekordbox cue points, beatgrid, comments and ratings are unchanged. Audio is bit-identical (compare a hash of the decoded audio). HDJ and rekordbox show the new tags after a rescan / reload (rekordbox: *Display key information on the database*). No conflict with rekordbox's own tag writes |
| T4 | **Analysis comparison.** Compare key and BPM of HDJ and rekordbox for every track in the evaluation folder (`scripts/dj/hdj_compare_keys.py`) | Rate of agreement is recorded. **Listening on disagreements is optional** (informative, not decisive for the intended use) |
| T5 | **Suggestion value (main test).** Run the set-planning workflow (step 6 above) with a **real pre-selected set**: (a) compile only from the base list; (b) let HDJ add fitting tracks from a larger analyzed pool. Tune the generator rules (BPM range, key strictness) as needed | The HDJ order saves time against your manual compiling and listening, and you judge its transitions better than or equal to your own ordering |
| T6 | **Base list with unknown tracks.** Import a base list that contains a track HDJ has not analyzed yet | What HDJ does is documented (adds and analyzes it, skips it, or errors) |

#### Decision gate

At the end of the evaluation:

- **Pass:** T1, T2 and T5 pass (T1 / T2 passed with known limitations, see
  [docs/harmonic-dj.md](harmonic-dj.md)). Then:
  - **Decide HDJ's analysis scope** (decide after T6) — which parts of the collection
    HDJ analyzes. HDJ only suggests tracks it has analyzed, so the scope is the pool
    for T5b.
    - **Options:** (1) **curated subset** — what you play (e.g. Beatport 2024+, main
      genre folders, the folders behind set playlists); (2) **grow on demand** — base
      lists add their tracks, plus a defined suggestion pool (only if T6 shows HDJ adds
      and analyzes unknown tracks); (3) **whole collection** — only after the cleanup,
      not as a start.
    - **Clean up first** — done on serenity (2026-11-17, `music-collection-quality`):
      `rekordbox_backup` is gone; the collection is `~/Music/Library` —
      `Purchased/Beatport` (2,486 audio files), `Purchased/Bandcamp` (157),
      `Purchased/Various` (50), `Friends` (398), `Collection/iTunes` (2,542, old stock).
      Own mixes live in `~/Music/Recordings` and are never analyzed as tracks.
    - **`#` paths:** HDJ handles them, but suggested tracks with `#` disappear on an M3U
      import into rekordbox. 54 are left (all in `Collection/iTunes`); the planned XML
      playlist import (step 6.4) keeps them.
    - **Absolute paths:** HDJ and rekordbox key tracks by full path. Do not move files
      after analysis, or plan the re-link in both.
    - **Structure:** mirror the scope in HDJ groups (e.g. per year or genre), so a Mix's
      suggestion source can be limited to them.
    - **Cost:** DB ≈ 24 KB per track (655 KB for 27; whole collection ≈ 150 MB — fine
      for the backup). Analysis time: not measured cleanly (27 tracks, 167 min of audio,
      in under ≈ 10 min); measure on the first larger batch.
    - **Record** the decision (folders, groups, exclusions) in `docs/harmonic-dj.md`.
  - Decide on **Pro**. Community saves at most **5 tracks per Mix**; a real set
    (≈15–30 tracks) needs Pro ($40 one-time) for the intended use.
- **HDJ as the single analyzer: not planned.** Revisit only if T3 brings key and BPM into
  rekordbox reliably and T4 (incl. listening) shows HDJ at least as good as rekordbox.
  Until then rekordbox stays the source of truth.
- **Fail:** remove the module, and leave a short record of the result in
  `docs/harmonic-dj.md`.

#### TODO for serenity

These tasks need serenity, because the music library and rekordbox run there:

1. Enable the module, deploy, and start the app. Confirm that the paths in *Storage* are
   the same.
2. Set the path of the evaluation folder (an existing, cleaned-up folder). Write it into
   `docs/harmonic-dj.md`. Add it to HDJ.
3. Restore test, **before** T1–T5 so that a failed restore costs no evaluation data:
   back up both folders with the app closed, then delete them, restore them, and start
   the app. The library must be complete, with no rescan. Optionally repeat it after T5,
   when the DB holds Mixes, ratings and groups. **Passed 2026-10-17** (DB byte-identical
   after the app ran, no rescan).
4. Run the tests. Status 2026-10-18: T1 and T2 passed with known limitations; T3
   deferred; T4 data done (listening optional); **T5 and T6 open**.
5. Only if you start the Pro trial: find where the license is stored (files changed
   after activation) and record it.
6. Hand the backup paths and the inhibit process name to the #10 backup work. **Done** —
   both folders and `APU Harmonic DJ` are in the `dj` backup group. See
   [docs/harmonic-dj.md](harmonic-dj.md#backup-handoff).
7. ~~Rename the ~126 library files / folders with `#` in the path.~~ Mostly done by the
   cleanup (`#` → `No.`, 54 left in `Collection/iTunes`); replaced by the XML playlist
   import (decision 2026-11-17). Next: write the M3U → rekordbox XML converter in
   `scripts/dj` and re-run T1 / T2 with it. See the known issue in
   [docs/harmonic-dj.md](harmonic-dj.md).

#### Open questions

- **Key codes — answered (serenity, 490 of 490 key values).** The number is the Camelot
  number of the mode's **parent major scale**; the letter is the mode (`B` ionian, `D`
  dorian, `P` phrygian, `L` lydian, `M` mixolydian, `A` aeolian). Same number = same
  scale, so `B`/`A` codes equal Camelot. Details: [docs/harmonic-dj.md](harmonic-dj.md).
- **Profiles.** The key changes with the loudness profile. Default in the UI:
  `ECMA-418 (Precise)` (`profile_id` `ecma418`) with level reference `K-System (83 dB SPL)`.
  The DB stores all 14 profiles per track. The choice is a **per-Mix** setting
  (`settings.keyProfile` in `mixes/<id>.hdjmix`, answered on serenity); a new Mix starts
  with `ecma418`. T4: the profile changes agreement with Beatport by at most one track
  of 27, so the default is fine unless listening says otherwise.
- **rekordbox vs HDJ keys (T4).** Roots agree almost always; rekordbox reports minor for
  25 of 26 tracks where Beatport and HDJ mostly say major / major mode. Listening on a
  few "parallel" cases decides which is right. See [docs/harmonic-dj.md](harmonic-dj.md).
- **Confidence.** The key accuracy was low (50–57 %) on the 4 test tracks. Is this
  typical?
- **Tags and modes.**
  - Does rekordbox take key and BPM from file tags at all for tracks that are already
    analyzed? Which tags does it read?
  - rekordbox stores only major or minor, so where does the mode go?
- **M3U path matching.** Partly answered (T1, serenity): rekordbox matches HDJ's paths
  to existing entries, also NFC vs NFD names. **Known issue:** tracks with `#` in the
  path are dropped silently (~2 % of the library then, 54 files now). This is a
  rekordbox 7.2.14 import limitation: it also drops them from its own `.m3u8` export,
  and no M3U spelling works; rekordbox's XML playlist import keeps them (workaround,
  decision 2026-11-17). See [docs/harmonic-dj.md](harmonic-dj.md). Moved files: not tested.
- **License.** Where is it stored, and is it bound to the machine?
- **AUv3 registration.** The app is symlinked from the nix store into
  `~/Applications/Home Manager Apps/`, so macOS registers the embedded AUv3 from a store
  path. After a version bump and a GC, does a stale registration stay behind
  (`pluginkit -m -v | grep -i harmonic`)?
