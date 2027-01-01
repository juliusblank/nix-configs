# rune as the window on my Claude sessions

| | |
|---|---|
| **Slug** | `rune-trial` |
| **Status** | active |
| **Started / last update** | 2027-01-01 / 2027-01-01 |
| **Budget** | 3 hours of setup and tests, plus 1 week of daily use on serenity; €0 |
| **Roadmap** | — |

## Brief

- **Purpose** — zse builds its own window layer (layouts, picker, `zse ls`, tint). If a finished tool does that
  well, zse gets smaller.
- **Goal** — know from daily use whether [rune](https://github.com/unstablebuild/rune) can replace Zellij and the
  zse picker as the window on my sessions.
- **Non-goals / scope** — no move of zse logic into rune; rune's own agent, its editor and its language features
  are not judged; no use on concinnity.
- **Context** — zse runs in Zellij on serenity and placidity (roadmap #95). The structure of zse itself is
  [`zse-architecture`](zse-architecture.md).
- **Constraints / risk tolerance** — daily tool: zse and Zellij keep working all the time. Telemetry off. No
  rune account. Phase 1 stays on serenity, outside the tailnet.
- **References** — rune docs in the repo (`docs/docs/`), linked below.

## Scrutiny and verdict

Read in the docs and the repo on 2027-01-01 (v1.4.4). Nothing was installed or run.

- **Exists already?** rune is the existing tool. Other projects have the same name (also `rune` in nixpkgs, a
  scripting language).
- **Fits**
  - Status of every Claude session on tabs and in an inbox, without hooks
    ([Claude Code](https://github.com/unstablebuild/rune/blob/main/docs/docs/agent/claude-code.md)), through
    OSC 7501. I found no sign that Zellij supports OSC 7501 (one search).
  - Terminals on another machine survive sleep, a lost connection and quitting rune on the client; they end when
    the rune that serves them restarts
    ([detached terminals](https://github.com/unstablebuild/rune/blob/main/docs/docs/learn/terminal/detached-terminals.md)).
  - Workspaces over the own tailnet, without a rune account
    ([Tailscale](https://github.com/unstablebuild/rune/blob/main/docs/docs/learn/tailscale.md)).
  - Worktree commands are plain aliases that can be changed
    ([worktrees](https://github.com/unstablebuild/rune/blob/main/docs/docs/learn/worktrees.md)).
  - Extensions are separate programs with Go and Python SDKs; the Go SDK is Apache-2.0, rune itself GPL-3.0.
- **Against**
  - Young and mostly one person: repo public since 2026-09, one developer has nearly all commits.
  - Not in nixpkgs; the release updates itself. It needs an own package with the self-update off.
  - No session types, PR rules or hibernation found in the docs. These stay in zse.
  - Extensions run on the client, not on the machine that holds the sessions.
  - Terminals of a local workspace end when rune quits. Zellij keeps them.
  - Telemetry includes the host name; new installs are asked, a config without the setting counts as on
    ([telemetry](https://github.com/unstablebuild/rune/blob/main/docs/docs/learn/telemetry.md)).
- **Knowledge level** — medium (docs only).
- **Greenfield or researched before?** Greenfield.
- **Verdict** — **pursue as a trial, not as the base of zse**. The window is the replaceable part; the value of zse
  is in session types and rules.

## Goal and definition of done

- **Done when** one of these is decided, with reasons: **adopt** (rune becomes a window for zse, next to or
  instead of Zellij), **watch** (with a trigger to look again), **discard**.
- **Adopt only if**
  - I find a waiting session faster than with the zse picker, in daily use for a week;
  - no session is lost in that week;
  - it installs from this repo, with telemetry and self-update off;
  - zse can start a session in it from a script.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Run rune on serenity for a week with 2–3 real Claude sessions | 3 | 3 | 3 | 3 | 3 | 2 | open (I1) |
| Package it in Nix (release binary or `buildGoModule`), telemetry and self-update off | 2 | 2 | 2 | 3 | 3 | 3 | open (I1, needed first) |
| Start a session from a script: `rune --exec`, `runectl`, aliases, or a small Go extension | 3 | 3 | 2 | 3 | 3 | 2 | open |
| `rune --tui` inside Ghostty instead of the GUI | 2 | 1 | 3 | 3 | 3 | 2 | open |
| `rune --headless` on placidity over the tailnet | 2 | 3 | 1 | 1 | 2 | 2 | open (only after a good I1) |

## Iterations

### I1 — Do I see faster which session needs me? (not started)

- **Selected approaches**:
  1. Package for serenity — done when `rune` starts from the repo config and sends no telemetry — budget 2 h.
  2. One week with real sessions — done when I can answer the *Adopt only if* list — budget 1 week, 1 h of setup.

## Decisions

- 2027-01-01 — trial on serenity only, zse unchanged — reversible, and it answers the most uncertain question first.
- 2027-01-01 — not the base of zse — age, one main developer, and none of zse's own logic exists there.

## Open questions

- [ ] Does a Nix package work on macOS (GUI app, signing), and how is the self-update switched off?
- [ ] Can a script open a workspace with a given layout and start Claude in it?
- [ ] Do Remote Control and the Claude app work unchanged for sessions started in rune? (expected: yes, it is the
  normal `claude`)
- [ ] placidity: headless rune joins the tailnet as a **second device**. Signed in as me without a tag, it can reach
  all my devices and breaks the rule "servers reach nothing" (`terraform/tailscale.tf`). It needs `tag:server`, and
  a grant for TCP 7473 and 7474 with `rune.build/cap/workspace`. Is that worth it compared with SSH and Zellij?

## Summary (when closed)
