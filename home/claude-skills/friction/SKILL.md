---
name: friction
description: Weekly triage of friction in Claude sessions on this machine. Reads the groups of failures and corrections that `zse-friction` collected from all transcripts, finds the root cause of each new or regressed group, and proposes one fix at a time (a PR in the repo that owns the cause, only after the user's OK). Use when the user runs /friction, opens the weekly friction row of the zse picker, or asks to triage repeated errors, sandbox denials, timeouts or corrections across sessions.
argument-hint: "[SIG ...] (default: the top ten new and regressed groups)"
---

# /friction — weekly friction triage

A user skill, installed by home-manager from `juliusblank/nix-configs`
(`home/claude-skills/friction/`). The design is in that repo's `docs/SPEC.md` →
**zse: friction collector and triage (roadmap #83)**; in that repo, read it first (it
wins over this file).

`zse-friction` (a command on PATH) collects the events. Do not read the transcripts
in bulk: use the commands below, and read a transcript only around a sample line.

## Commands

| Command | What it gives |
|---|---|
| `zse-friction report --json` | open groups (new, regressed, watch) with 2+ events, sorted |
| `zse-friction report` | the same as a table |
| `zse-friction show SIG [N]` | up to N (3) samples: the lines before each event |
| `zse-friction set SIG STATE [--pr URL] [--note TEXT]` | STATE: `new` `watch` `fixed` `wontfix` |
| `zse-friction triaged` | writes `last-triage`; the weekly row goes away |

Group fields: `sig`, `state`, `kind` (`tool_error` `sandbox` `timeout` `silent` `retry`
`correction` `self_report`), `tool`, `cmd` (80 characters), `err` (300 characters),
`count`, `sessions`, `projects`, `first`, `last`, `samples` (`<file>:<line>` under
`~/.claude/projects`), `pr`, `note`.

## Steps

1. Run `zse-friction report --json`. Take the regressed groups first, then the new ones,
   ten in all (or the SIGs in the arguments). `self_report` and `correction` groups are
   weak signals: take them only when nothing stronger is left, or when they repeat in
   many sessions.
2. For each group, run `zse-friction show SIG 3`. Read more of a transcript only when
   the samples do not show the cause (`sed -n` around the line).
3. Decide the root cause, one of:
   - **sandbox grant**: a path, socket or host that the sandbox denies (fix: a grant in
     nix-configs, `hosts/<host>/home.nix`);
   - **rule**: a `CLAUDE.md` or memory rule is missing or unclear;
   - **skill of mine**: a bug in a skill or command in one of my repos;
   - **zse**: a bug in zse or its tools (nix-configs);
   - **upstream**: a shared plugin, an MCP server or Claude Code itself;
   - **environment**: network, 1Password, sleep, a sign-in that expired;
   - **noise**: an expected failure (a `grep` with no match, a probe).
4. **Overview first.** Before the first group, show one short table of all groups, so
   that the user sees the whole week before the first decision:

   | # | What (plain words) | Events / sessions | Cause | My recommendation |
   |---|---|---|---|---|

   "What" is a title a person understands without the transcript, for example
   "Linear lookups failed silently after the Claude sign-in expired", not the `cmd` or
   `err` text. "Cause" is the category from step 3. Mention groups merged by one cause.

5. Then propose **one group at a time**, in plain words, in this shape:

   ```
   ### <n>/<total> — <the same plain title>

   **What happened:** <one or two sentences; counts and dates; one short sample only
   when it helps>
   **Why:** <the cause in one or two sentences>
   **Proposed fix:** <what changes for the user, in one or two sentences>
   <the file and change, and the repo, in one line> (or: no fix, and why)
   **My recommendation:** <fix / skip / won't fix / watch, and why in one sentence>

   <sig> · <kind> · <projects>
   ```

   Write for a reader who has not seen the transcript: no group hashes, internal kinds
   (`self_report`) or function names in the first lines; they go in the last line. Do
   not quote a credential, a customer name or other private data from a sample.

   Then ask with **AskUserQuestion** (one question; put the recommended option first
   and add "(Recommended)" to its label). Each option says in its description what
   happens next:
   - **Fix it**: I make the proposed fix on its own branch and open a PR.
   - **Fix it differently**: you say what to change; then I do it as with Fix it.
   - **Skip for now**: no change; the group comes back next week.
   - **Won't fix**: I mark it as won't fix with the reason; it is hidden from now on.
   - **Watch**: I mark it to watch, with what to look for.

   AskUserQuestion takes four options at most: leave out the one that fits least (for
   example Fix it differently when there is no fix, or Watch for a clear bug); the user
   can still type it under "Other". Without AskUserQuestion, list the same options with
   their descriptions as text.
6. Act on the answer:
   - **Fix it** (or **Fix it differently**, then the same): make the fix on its own branch, with a PR in
     the target repo, by that repo's rules (in nix-configs: the SPEC first for a
     non-trivial change, `just fmt`, `just check`). One PR per fix; never merge. For
     **upstream**, write a draft issue text only and show it; post nothing without the
     user's OK on the exact text. Then
     `zse-friction set SIG fixed --pr <URL> --note "<cause>"`.
   - **Won't fix**: `zse-friction set SIG wontfix --note "<why>"`.
   - **Watch**: `zse-friction set SIG watch --note "<what to look for>"`.
   - **Skip for now**: no change; the group stays new.
7. At the end: `zse-friction triaged`, then a short summary: groups handled per answer,
   PRs opened (links), and the groups left for next week.

## Rules

- Never merge a PR. Never post to GitHub, Slack, Linear or Notion without the user's OK
  on the exact text.
- A fixed group that comes back shows as `regressed`: check first whether the fix was
  deployed (for nix-configs: merged and `just deploy` run) before proposing a new fix.
- Several groups with one cause: say so in the first proposal and set all of them with
  the same PR.
