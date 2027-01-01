# zse architecture: core, extensions, Go

| | |
|---|---|
| **Slug** | `zse-architecture` |
| **Status** | active |
| **Started / last update** | 2026-12-18 / 2027-01-01 |
| **Budget** | about 6 hours of work until a decision with a prototype; the migration is planned separately |
| **Roadmap** | — (row on approval) |

## Brief

- **Purpose** — zse has grown into a large single zsh file. Changes are slow and risky, parallel PRs conflict, and
  the code is hard for anyone else to read or extend.
- **Goal** — zse is easy and safe to change, and is structured like an open-source tool: a generic **core** with
  optional **extensions**, and my work-specific parts as a separate pack on top. Good docs and a clear contribution
  path, even if nobody else contributes yet.
  zse alone (core and generic extensions) is fully usable on my personal machine (serenity); the work pack is added
  only on the work machine (concinnity).
- **Non-goals / scope** — no new features while the architecture changes; no change in behaviour that I can see.
  The bash helpers (`zse-*.sh`, `zse-*.jq`) count as part of zse.
- **Context** (measured 2026-12-18, main `e5159c1`):
  - `zse.zsh`: 5,870 lines, 192 functions, 25 sections; all zse code about 15,500 lines in 27 files, plus 213 bash
    functions in the helpers. `zellij.nix`: 1,700 lines (wrappers, layouts, colours).
  - 236 different `ZSE_*` variables.
  - 69 commits to `zse.zsh` since 2026-10 (63 in November and December), 15 of them fixes.
  - 40 of 80 roadmap rows are zse; about 580 of 1,833 `SPEC.md` lines.
  - `zse_test.zsh`: 1,750 lines, 22 s; mostly white-box (calls `_z_*` functions).
  - Sourcing zse takes 10–20 ms. `zse` changes nothing in the calling shell (no exported state, no persistent
    `cd`), so it can be a normal program; only completion must stay a shell script.
  - External calls in `zse.zsh`: `jq` ≈ 64, `claude` 38, `gh` 29, `zellij` 29, `fzf` 21.
  - zsh bugs seen on 2026-12-18 alone: `$n:repo` read as the `:r` modifier; parse errors in nested `${(l:…:)}`; a
    merge dropped one `}` and the whole file stopped loading; launchd with no locale could not parse the icons
    earlier. shellcheck cannot check zsh.
  - Parallel zse PRs conflict on `zse.zsh`, `zse_test.zsh`, the roadmap rows and `zellij.md`. CI builds the whole
    host config for a zse change; two builds stopped after 15 min.
- **Constraints / risk tolerance** — zse is my daily tool: step-by-step change only, every step deployable, no
  big-bang rewrite. Work-specific values and features stay out of this public repo. Language: **Go**.
- **Prior knowledge / research** — roadmap #69 (work values in an untracked `~/.config/zse/work.zsh`: the first
  public/work split); roadmap #77 (Rex idea: about 1,000 lines are Zellij-specific, a multiplexer layer is step 2);
  `docs/usage/zellij.md`.
- **References** — see *Scrutiny*.

## Scrutiny and verdict

- **Exists already?** Not with zse's scope (registry, grouped picker, review requests, Claude activity, background
  agent, hibernation). Close tools, all tmux-first except where noted:
  [claudew](https://github.com/pmossman/claudew), [cwt-cli](https://pkg.go.dev/github.com/jlaneve/cwt-cli),
  [moomux](https://github.com/erickgnclvs/moomux), [go-cctl](https://pkg.go.dev/github.com/geoah/go-cctl) (Go,
  Claude sessions, tmux); [git-worktree-manager](https://docs.rs/crate/git-worktree-manager/0.1.11/source/README.md)
  (Rust, can open a Zellij session); [sesh](https://www.github.com/joshmedeski/sesh) (Go, tmux only),
  [zesh](https://docs.rs/crate/zesh/0.4.0) (Rust, Zellij), [zeshion](https://pkg.go.dev/github.com/OneNoted/zeshion)
  (Go, tmux and Zellij, fork of sesh). Useful as references for structure, not as a replacement. (One search each,
  not verified in depth.)
- **Makes sense?** Yes: zse is half of the roadmap and grows each week; every month in one file makes the move
  more expensive.
- **Knowledge level** — high on zse itself; medium on Go project structure and extension mechanisms.
- **Greenfield or researched before?** Partly: #69 (config split) and #77 (multiplexer layer) did parts of the
  analysis.
- **Verdict** — **pursue**. No existing tool covers it; the cost of waiting grows.

## Goal and definition of done

- **Goal** — a decided target architecture and migration plan for zse: core vs extensions vs work pack, Go, repo
  layout, extension mechanism, docs and contribution setup, proven by one prototype.
- **Non-goals** — the migration itself (planned as roadmap rows after the decision); new features.
- **Done when**
  - the core / extension / work-pack boundary is written down, with each current section mapped to one of them;
  - serenity runs zse with no work config and no work code and loses nothing it needs; only the concinnity host
    config adds the work pack;
  - the extension mechanism is chosen (how an extension adds picker rows, preview, agent hooks, layouts, settings),
    including where the work pack lives and how it is installed without a private input in this public flake;
  - the repo decision is made (stay here as a package, or a separate repo; when);
  - one Go prototype (one subcommand, for example the preview or `zse ls`) runs next to the zsh code and has
    numbers: lines, speed, test time;
  - a step-by-step migration plan exists, each step deployable, with roadmap rows;
  - docs and contribution plan: README, architecture page, extension guide, CONTRIBUTING, tests and CI for zse
    alone.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Map every `zse.zsh` section and helper to core / extension / work pack (table with lines and dependencies) | 3 | 3 | 3 | 3 | 3 | 3 | done at section level (I2) |
| Extension mechanism A: external executables `zse-<ext>` on PATH with a JSON protocol (git / kubectl style) | 3 | 3 | 2 | 3 | 3 | 2 | open |
| Extension mechanism B: compile-time Go packages, one binary per build (work build adds the work pack) | 2 | 3 | 2 | 2 | 3 | 2 | open |
| Extension mechanism C: Go `plugin` package (.so) | 1 | 1 | 2 | 1 | 3 | 1 | open (likely drop: host and plugin must be built with the same Go and dependency versions) |
| Go prototype of the preview (`_z_pick_preview`) behind the zsh shim; measure lines, speed, tests | 3 | 2 | 2 | 3 | 3 | 3 | open |
| Go prototype of `zse ls` (the 805-line panel view) | 2 | 3 | 1 | 3 | 3 | 3 | open |
| Black-box CLI tests (run `zse …` with stubbed `gh`, `zellij`, `claude`) as the migration safety net | 2 | 3 | 2 | 3 | 3 | 3 | open |
| Repo layout: `pkgs/zse/` package in this repo with its own flake output, CI job and docs | 2 | 3 | 3 | 3 | 3 | 3 | open |
| Separate public repo now | 1 | 2 | 2 | 2 | 2 | 1 | open (likely later) |
| One config file (TOML) instead of 236 variables; schema per extension | 2 | 2 | 2 | 3 | 3 | 2 | open |
| Study the structure of sesh / zeshion / cwt-cli (Go CLI layout, config, tests) | 2 | 2 | 3 | 3 | 3 | 2 | open |
| Zsh-only refactor first (split into modules), Go later | 2 | 2 | 3 | 3 | 3 | 3 | open (fallback) |
| Language check: cinch and rattle against Go | 3 | 2 | 3 | 3 | 3 | 2 | done (I1): Go stays |
| One `Exec` interface for every external call; tests swap in fakes, `testscript` for black-box CLI tests (idea from cinch's effect handlers) | 3 | 3 | 2 | 3 | 3 | 3 | open (from I1) |
| Stale, done and hibernation rules as pure functions (facts in, decisions out) with table and property tests | 2 | 3 | 2 | 3 | 3 | 3 | open (from I1) |
| A zse Agent Skill for the Go code: patterns, package layout, how to test (idea from rattle's skills) | 2 | 2 | 3 | 3 | 3 | 3 | open (from I1) |
| Replace registry, session keeping and hibernation with Claude Code background sessions | 3 | 3 | 3 | 3 | 3 | 3 | done (I2): keeper and hibernation yes, registry shrinks |
| Agent instructions, hooks and skills as one Claude Code plugin | 2 | 2 | 3 | 3 | 3 | 3 | open (from I2) |
| One definition file per session type (start context, layout, first prompt, done rule) | 3 | 3 | 2 | 3 | 3 | 3 | open (I3, next) |

## Iterations

### I1 — Is cinch or rattle a better basis than Go? (2026-12-21)

- **Selected approaches** (with success criteria and budget):
  1. One research agent per candidate: read the site, the docs and the real source (cloned, not run), score it
     against Go on 12 points, sketch `zse ls` in it, verdict — done when each point has evidence — budget 30 min.
     Project maturity counts for one line at most.
- **Results** —
  - **[rattle](https://github.com/anthropics/rattle)** (Anthropic's research language for formally proven programs,
    a Rust dialect with proofs, Apache-2.0): ruled out by two facts, each enough alone (verified in the source).
    It runs only on x86-64 Linux (`rattle/README.md`: "Rattle only supports x86-64 Linux"), and it cannot start
    child processes by design (`rattle/logic/linux/calls/src/Calls.antt`: `fork`, `execve`, `wait4` banned, "A
    program starts no child"). It also has no HTTP, JSON or TOML library and builds only with Bazel.
  - **[cinch](https://cinch.systems/)** ([source](https://github.com/iand675/cinch), strict functional language
    with dependent and refinement types, effect rows, linear ownership, native binaries, Apache-2.0): possible,
    but worse than Go for zse. `process-run` captures only stdout, has no timeout and no working dir
    (`packages/stdlib/effect/process.cinch`, verified); the toolchain is its own flake with a 4-stage bootstrap and
    a cache server (no `buildGoModule` equivalent); Claude knows almost nothing of its syntax and library. Strong
    points: effect handlers make fakes for `gh` or `zellij` easy in tests; a broad library (JSON, TOML, YAML,
    HTTP with TLS, a TUI package); refinement types.
  - Scores against Go (1–5; rattle / cinch / Go): process glue 1 / 3 / 5; concurrency 2 / 4 / 5; picker and TUI
    1 / 3 / 5; extensions and work pack 1 / 3 / 4; tests 2 / 4 / 4; static safety 5 / 5 / 4; startup 4 / 4 / 5;
    Nix on macOS 1 / 2 / 5; LLM authoring 2 / 1 / 5; step-by-step migration 1 / 4 / 4–5; libraries for zse
    1 / 3 / 5.
- **Conclusions** — Go stays. zse is process glue that Claude writes: the three things that matter most are
  cheap and reliable LLM authoring, an easy Nix build, and plain process calls with stderr and timeouts. Go wins
  all three. Neither candidate is worth a mix with Go (rattle does not run on macOS; cinch would add a second
  toolchain for a small gain).
- **Consequences applied** — three ideas from the candidates are now in the backlog: one `Exec` interface with
  fakes (cinch's effect handlers), the rules as pure functions with table and property tests, and a zse Agent
  Skill for the Go code (rattle ships skills for its language). The Go decision below gets the date of this check.
- **Goal check** — not reached. Next question, as proposed before: **which parts of zse are core, which are
  extensions, and which are the work pack?** It shapes every other decision (extension mechanism, repo, prototype).

### I2 — What are the parts of zse, and what can we stop building ourselves? (2027-01-01)

- **Selected approaches** (with success criteria and budget):
  1. Assign every section of `zse.zsh` and every helper to one part — done when nothing is left over — budget 1 h.
  2. Check what Claude Code, rune and the Charm tools already do — done when each part has a proposal — budget 2 h.
  3. Test whether Claude Code background sessions can replace the registry, Zellij as keeper of the sessions, and
     hibernation — done when each of the three has a yes or no — budget 2 h — done (about 30 min).
- **Results** —
  - **Parts** (main `474caf6`, `zse.zsh` 6,280 lines; assigned by section title and file header, not line by line):

    | Part | Today | Lines | Proposal |
    |---|---|---|---|
    | Session handling | registry, Zellij state, worktrees, names, launch, activity, background agent, hibernation; `zse-hib` | 1,376 + 528 | Claude Code's own functions where they are enough (approach 3) |
    | Window | picker, preview, `zse ls`, icons, tint, CLI output, completion; `zse-statusline`, `zse-notify`; layouts in `zellij.nix` | 1,741 + 400 | replaceable: Zellij now, rune as a trial |
    | Rules | stale and done sessions; `zse-ci` | 756 + 277 | **core**: pure functions, facts in, decision out |
    | Session types | review requests, reviews by URL, weekly checks; `zse-friction` | 847 + 292 | **core** has the mechanism, each type is one small definition |
    | Work pack | shift, AWS profiles, work settings; `zse-inc`, `-radar`, `-release`, `-sh`, `-handover`, `-shift-cover` | 808 + 3,100 | separate, only on concinnity |
    | Instructions and skills | system prompt lines, first prompts, `home/claude-skills/` | not counted | one Claude Code plugin |
    | Remote access | SSH, Remote Control | — | keep, build nothing |
    | Mixed | commands, log | 695 | split along the parts above |

    Not in the table: 20 lines of deprecated aliases (drop) and the file header. AWS profiles may turn out to be a
    generic extension.
  - **Claude Code** ([agent view](https://code.claude.com/docs/en/agent-view.md), research preview): `claude --bg`,
    `attach`, `logs`, `stop`, `respawn`, `rm`, and a JSON list. Background sessions survive sleep but not a shutdown;
    idle ones may be stopped to free memory. It also has
    [worktrees](https://code.claude.com/docs/en/worktrees.md) with cleanup. zse uses only the JSON list so far.
  - **rune**: a candidate for the window, not for the rest → own exploration [`rune-trial`](rune-trial.md).
  - **Charm** ([charm.land](https://charm.land/)): Bubble Tea, Bubbles and Lip Gloss (Go, MIT, active) fit the
    picker and `zse ls`; Huh and Glamour are optional. Not used: gum (fzf does it), Wish (SSH and Tailscale do it),
    Crush (an agent of its own). None of them handles sessions.
  - **Background sessions** (approach 3, tested 2027-01-01 on serenity, Claude Code 2.1.346, 12 throwaway sessions with
    Haiku, all removed):

    | Question | Result |
    |---|---|
    | See which session needs me | Yes: `claude agents --json` gives `working`, `blocked`, `done`, `stopped`, and for a blocked one `waitingFor: permission prompt` |
    | Crash of a session (`kill -9`) | `claude attach` restarts it with conversation, system prompt and Remote Control |
    | Service stopped (stands in for a reboot) | All sessions stay in the list; `attach` brings them back with conversation and `--settings`. Nothing restarts by itself; a session stopped in the middle of work stays `stopped` |
    | Move an existing conversation | `claude --bg --resume <id>` continues it under the same ID, if it is not open elsewhere |
    | Own variables (`ZSE_USE_CASE`, `ZELLIJ_SESSION_NAME`) | **Trap:** a session gets the values of whoever started the service, not its own. `AWS_PROFILE` was passed per session. Fix: `--settings` with an `env` block; it also survives a restart |
    | Own session ID | Not possible, `--session-id` is ignored. The ID comes from the JSON list |
    | Flags on a resume | Flags start a **copy**; without flags the session itself continues. A running session cannot be sent a prompt with `--bg --resume` either (also a copy) |
    | New folder | Refused until the folder is trusted once in an interactive `claude` |
    | Memory | About 330 MB per session (session and its terminal host), plus one pre-started spare |

    Not tested: a real reboot, placidity (Linux), attaching inside a Zellij pane, and the automatic stop of idle
    sessions after about an hour (from the docs).
  - **Verdict per part:**
    - **Zellij as keeper of the sessions: yes, replaceable.** The sessions no longer depend on a window. Side panes are
      only views and can be rebuilt.
    - **Hibernation: yes, mostly.** `claude stop` and `attach` do the work. zse keeps only the rule *when* to stop.
    - **Registry: no, but it shrinks.** Name, folder, ID and state come from Claude Code. Type, PR, ticket and AWS
      profiles have no place there, so zse keeps a small file per session, keyed by the session ID.
- **Conclusions** — the core of zse is small: **session types and rules**. Session handling, window and remote access
  exist elsewhere, in different quality. Three levers decide if a feature is worth keeping: I see which session needs
  me, work starts with the right context, finished sessions go away.
- **Consequences applied** — new exploration `rune-trial`; backlog and open questions updated; UI library decided.
  The engine is Claude Code background sessions (see Decisions); `rune-trial` and Zellij become two windows on them.
- **Goal check** — not reached. Next question: **what does one session type definition contain?** Prototype: the `code`
  type in Go, started as a background session and attached in a Zellij pane, next to the zsh version.

## Decisions

- 2026-12-18 — Go as the target language — one fast binary, built-in exec and JSON (no `jq` glue), easy Nix build,
  typed tests; Haskell scored lower for glue-heavy code, slow compiles and fewer readers. Checked again on
  2026-12-21 against cinch and rattle (I1): Go stays.
- 2026-12-18 — zse alone is fully usable on serenity; the work pack is added only on concinnity — the core must
  not need any work value or work code.
- 2026-12-18 — treat zse like an open-source tool with core, extensions and a separate work pack — makes it usable
  for others with different opinions and keeps work-specific parts out of the public repo.
- 2027-01-01 — reinvent as little as possible: zse keeps session types and rules; other parts use existing tools where
  they are good enough.
- 2027-01-01 — Bubble Tea, Bubbles and Lip Gloss when the picker and `zse ls` move to Go; fzf until then.
- 2027-01-01 — Claude Code background sessions are the engine (proposed) — they survive crashes and a stopped service,
  and report their state; zse keeps types, rules and a small file per session. Agent view is a research preview, so
  every call goes through one `Exec` interface and Zellij stays usable as before until the prototype has proven it.

## Open questions

- [x] Which sections are core, extension, work pack? → table in I2.
- [x] Background sessions: Remote Control, name and AWS profile work (I2); own variables only through `--settings`.
- [ ] Background sessions on placidity: what does a real reboot do, and does attaching in a Zellij pane feel right (keys,
  scrolling, copy)?
- [ ] How do blocked sessions reach me: zse notification from the JSON list, or the Claude app?
- [ ] What does one session type definition contain, and who may add one (core, extension, work pack)?
- [ ] Extension mechanism: external executables, compile-time packages, or both?
- [ ] Where does the work pack live (private repo, work flake, local only), and how does only the concinnity config
  install it without a private input that breaks the public flake (for example for serenity or CI)?
- [ ] Which current zse features does serenity use today, and which are missing or broken there without the work
  file?
- [ ] Stay in this repo as a package first, or a separate repo now? What triggers the move?
- [ ] Is the Zellij layer (#77) part of the core design now (multiplexer interface), or later?
- [x] Is fzf kept for the picker? → until the picker moves to Go, then Bubble Tea (I2).
- [ ] How do the bash helpers move: into Go one by one, or stay as extensions behind the protocol?
- [ ] Migration order and how the zsh shim delegates migrated subcommands.

## Summary (when closed)

Outcome · decisions · learnings · artifacts · follow-ups.
