# nix-configs

Multi-system nix configuration for macOS and NixOS hosts.

**Spec and roadmap:** [`docs/SPEC.md`](docs/SPEC.md) — what this repo manages, the
decisions behind it, and the [roadmap](docs/SPEC.md#roadmap) with the status of each item.

## Hosts

| Host            | OS    | Purpose        | Status                   |
|-----------------|-------|----------------|--------------------------|
| serenity        | macOS | Personal dev   | active                   |
| concinnity      | macOS | Work dev       | active                   |
| placidity       | NixOS | Claude Code host (Mac mini 2014) | active ([runbook](docs/usage/placidity.md)) |
| luminosity      | NixOS | Home Assistant (Raspberry Pi 4) | in progress ([runbook](docs/usage/luminosity.md)) |
| wohnzimmer      | NixOS | Spotify player (Raspberry Pi 4) | evaluation ([exploration](docs/explorations/spotipy.md)) |
| kueche          | NixOS | Spotify player (Raspberry Pi Zero 2 W) | evaluation |
| pi-moodpi       | NixOS | Moodpi service | planned (config pending) |

## Prerequisites

1. **Nix (macOS)** — multi-user **upstream** Nix with flakes, using the installer from
   [artifacts.nixos.org](https://artifacts.nixos.org/) (Nix Installer Working Group build;
   compatible with **nix-darwin** managing **`nix.conf`** — default **`nix.enable`**):

   ```bash
   curl -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install --enable-flakes
   ```

   More context: [`docs/usage/nix-system.md`](docs/usage/nix-system.md#installing-nix-macos).

   **After that install:**

   - Finish the installer’s prompts (including **`sudo`** where asked).
   - Open a **new** terminal (or `exec $SHELL`) so **`nix`** is on your **`PATH`**; run
     **`nix --version`** to confirm.
   - If another Nix distribution is already installed (e.g. a vendor-specific Nix), remove
     it first so only one daemon and **`/etc/nix/nix.conf`** story remains.
   - First time **nix-darwin** on this Mac: follow
     [First-time nix-darwin on macOS](#first-time-nix-darwin-on-macos) (bootstrap with
     **`just deploy`** or the **`sudo nix run …#darwin-rebuild`** fallback), then a new
     shell if you like.

2. **Repo devShell** — this flake’s shell (see `shell.nix`) provides **`just`**, OpenTofu,
   `nixfmt`, `git-cliff`, etc. Enter it in either way:
   - **`nix develop`** — works on any machine with Nix alone.
   - **`direnv allow`** — in this repo, after [direnv](https://direnv.net/docs/installation.html)
     is installed and hooked into your shell (`.envrc` is `use flake`).

   You do **not** need a global `just` from `nix-env` or Homebrew for normal work in
   this repository.

3. **1Password** — install the app and CLI when you will run recipes or devShell hooks
   that call **`op read`** (serenity infra, GitHub token in the devShell on serenity, etc.).
   On **concinnity**, plain **`just check`** / **`just build concinnity`** do not require
   `op`. Sign in with **`op signin`** before serenity-style setup or when something fails
   on missing secrets.

   AWS credentials and the 1Password SA token for personal infra live in documented
   vaults; see `docs/SPEC.md` — *Secrets Management*.

## Getting Started

**Clone path (both macOS hosts):** `~/github/juliusblank/nix-configs` — see
`docs/SPEC.md` (*Canonical clone path for nix-configs*, *GitHub checkout layout*).

**concinnity — work repos:** clone the `taktile` org under `~/github/taktile-org/`
(work git identity). Do not put `nix-configs` there.

**serenity** runs OpenTofu and gets personal-infra secrets in the devShell.
**concinnity** is the work laptop: deploy from this flake, but skip infra bootstrap
unless you intentionally use the same 1Password items from that machine (see
`docs/SPEC.md` — *Serenity and concinnity isolation*).

### First-time nix-darwin on macOS

The **`nix-darwin-26.05`** flake does **not** expose **`darwin-installer`** (only
**`darwin-rebuild`**, **`darwin-uninstaller`**, etc.). Upstream bootstraps with **`darwin-rebuild
switch`** — see [nix-darwin — Installing nix-darwin](https://github.com/nix-darwin/nix-darwin?tab=readme-ov-file#step-2-installing-nix-darwin).

On a Mac with Nix + flakes and **no** nix-darwin generation yet, from this repo (same
**`nix-darwin-26.05`** pin as **`flake.nix`** / **`justfile`**):

```bash
cd ~/github/juliusblank/nix-configs
nix develop   # or: direnv allow — need `just` on PATH for the next lines
just build <host>    # optional: serenity | concinnity
just deploy <host>
```

**Without `just`:** from the repo directory:

```bash
sudo nix run github:nix-darwin/nix-darwin/nix-darwin-26.05#darwin-rebuild -- switch --flake ".#<host>"
```

Replace **`<host>`** with **`serenity`** or **`concinnity`** (must match **`darwinConfigurations`**
in **`flake.nix`**). Then open a **new** terminal if **`darwin-rebuild`** is not on your
**`PATH`** yet.

### Getting started: serenity (personal)

```bash
git clone git@github.com:juliusblank/nix-configs.git ~/github/juliusblank/nix-configs
cd ~/github/juliusblank/nix-configs

# Sign in to 1Password CLI (secrets are injected automatically from here)
op signin

# Enter the dev shell (provides tofu, just, etc.) — or use direnv allow in this repo
nix develop

# Step 0a: Create S3 bucket + DynamoDB table for OpenTofu state, then bring
# them (and the IAM user) under tofu management
just setup-terraform-backend
just tf-import-backend
just tf-import-user

# Step 0b: Provision GitHub repo config + AWS OIDC + cache bucket
just setup-github

# Step 0c: Create 1Password Service Account for CI and provision OP_SERVICE_ACCOUNT_TOKEN
# (one-time — see docs/usage/infra.md for full instructions)
just tf-plan   # review, then:
just tf-apply

# Step 0d: Generate nix cache signing keys (once per machine)
just setup-nix-cache-keys

# Step 1: Deploy to serenity
just deploy serenity
```

### Getting started: concinnity (work)

Use the **same clone path** as serenity (`~/github/juliusblank/nix-configs`). If the
repo is not cloned yet:

```bash
git clone git@github.com:juliusblank/nix-configs.git ~/github/juliusblank/nix-configs
cd ~/github/juliusblank/nix-configs
```

**Enter the repo devShell** (flake supplies `just`, OpenTofu and formatters; the shell hook writes a git
pre-commit hook that runs nixfmt, statix and `tofu fmt` on staged files and checks that `flake.lock` is staged):

- **direnv:** with [direnv](https://direnv.net/docs/installation.html) installed and hooked
  into zsh, run **`direnv allow`** once in this directory (`.envrc` is `use flake`).
- **No direnv:** run **`nix develop`**, or from outside the shell e.g.
  **`nix develop -c just build concinnity`**.

Validate and build (no `sudo` yet):

```bash
just check
just build concinnity
```

**First nix-darwin on this Mac:** follow
[First-time nix-darwin on macOS](#first-time-nix-darwin-on-macos) (**`just deploy`** bootstraps
nix-darwin; no separate **`darwin-installer`**). You do **not** need **`darwin-rebuild`** on your
shell **`PATH`** for **`just deploy`**:
it **`nix build`**s **`nix_darwin_flake#darwin-rebuild`** (see the **`justfile`**, same pin as
**`flake.nix`**), then runs **`sudo <store>/bin/darwin-rebuild switch`** so activation runs as
root without **`sudo`** having to resolve the bare **`darwin-rebuild`** name.

Activate:

```bash
just deploy concinnity
```

**Work laptop — AWS + YubiKey:** **`assume <profile>`** exports the profile's credentials
into the current shell through **`aws-vault export`** (8h; 2h for on-call write; 1Password
desktop backend); a second `assume` switches, **`unassume`** clears, and
`assume <profile> -- CMD` runs **`aws-vault exec`**. The credentials do not renew: run
`assume` again when they expire. **`yubikey-manager`** (**`ykman`**) on
**`home.packages`** is the MFA prompt. **`login <profile>`** opens the console in a Firefox
container. Profiles that use **`op-credential-process`** go through **`grassume`**
(`assumego`). Use a **physical YubiKey** when running `assume`. When **`ykman`** waits for a touch, it plays
the macOS padlock sound and posts a notification (also when an agent runs `assume`).

Do **not** run the serenity infra steps (0a–0d) on concinnity unless you mean to
manage that infrastructure from the work machine with the same 1Password access as
serenity. The devShell does not export personal `GH_TOKEN` / AWS profile there by
design.

After the first successful deploy, follow **[docs/usage/concinnity-after-deploy.md](docs/usage/concinnity-after-deploy.md)** (auth, brew cleanup, AWS / Granted, devShells).

## Usage

### System configuration

Manage nix-darwin / NixOS host configuration: editing packages, shell setup, and system
settings, then building and deploying to a host.

See [docs/usage/nix-system.md](docs/usage/nix-system.md) for the full workflow, examples, and
[known issues: macOS and nix-darwin](docs/usage/nix-system.md#known-issues-macos-and-nix-darwin)
(`darwin-rebuild` / `PATH` / `sudo`).

### Infrastructure

Manage AWS and GitHub resources via OpenTofu: plan changes, review them, and apply — either
from `main` (standard path) or from a branch (for urgent fixes).

See [docs/usage/infra.md](docs/usage/infra.md) for the full workflow and examples.

## Upstream Watch

Workarounds that wait on an upstream fix are tracked as issues with the label
**`upstream-watch`**. A daily workflow comments when the upstream issue / PR changes state or
when a check is due; comment **`/checked`** after you checked it. See
[docs/usage/upstream-watch.md](docs/usage/upstream-watch.md).

## Day-to-Day

```bash
just --list              # show all recipes
just check               # validate flake + shellcheck the bash scripts (`just lint-sh`)
just build <host>        # build without activating
just deploy <host>       # build and activate the current checkout
just deploy <host> release   # deploy the newest release tag (or: a tag / branch / SHA)
just diff <host>         # show what would change
just lint                # statix lint (run before a PR); `just lint-fix` auto-fixes
just status              # active generation, HEAD drift, what each host runs
just push-cache <host>   # push to S3 binary cache
just fmt                 # format nix files
just update              # update flake inputs
just gc                  # delete generations older than 60 days, collect garbage (warns after 30 days; not in zellij)
just changelog           # regenerate CHANGELOG.md locally
just backup [group…]     # run backup now (serenity; all groups, or e.g. `just backup dj`)
just backup-snapshots [group]  # list snapshots, grouped by backup group
just backup-restore <group> <target> [path…]  # restore the latest snapshot (target / = original place, asks first)
just backup-baseline <group>   # keep a group's latest snapshot forever
just backup-pause        # pause scheduled backups
just backup-resume       # resume scheduled backups
just backup-check        # verify backup integrity (10 % sample)
```

## Repo Structure

```
├── flake.nix              # entry point
├── justfile               # all task recipes
├── home/
│   ├── common.nix         # shared tools + shell config (all hosts)
│   ├── claude-skills/     # user skills for Claude Code (explore, friction), installed to ~/.claude/skills
│   ├── darwin.nix         # macOS-specific home additions
│   ├── ghostty.nix        # Ghostty terminal config (imported by darwin.nix)
│   └── modules/
│       ├── aerospace.nix  # AeroSpace tiling WM
│       ├── alerter.nix    # alerter: persistent macOS notifications, upstream release binary (concinnity)
│       ├── archidekt-mcp.nix  # Archidekt MCP server (command-tower-mcp) for Claude Desktop, login from 1Password (serenity)
│       ├── aws.nix        # declarative ~/.aws/config (serenity)
│       ├── aws-mcp.nix    # AWS MCP Server via mcp-proxy-for-aws, read profiles only (concinnity)
│       ├── finicky.nix    # Finicky: AWS links → Firefox containers, the rest → Dia (concinnity)
│       ├── backup.nix     # restic S3 backup in groups: backup-run / backup-check (+ optional launchd agents)
│       ├── granted.nix    # Granted AWS credential manager
│       ├── harmonic-dj.nix  # Harmonic DJ app derivation (serenity, evaluation)
│       ├── zellij.nix     # Zellij layouts + config
│       ├── zse.zsh        # zse session CLI (ls/pick/color/stop/kill/done/restore/restart/switch/migrate/log/manual-report/aws/stats/agent)
│       ├── zse_test.zsh   # unit checks for the zse name helpers (zsh home/modules/zse_test.zsh)
│       ├── zse-ci.sh / .jq  # review status pane (gh: CI, new since my last review)
│       ├── zse_ci_test.sh # unit checks for zse-ci.jq
│       ├── zse-release.sh / .jq  # shift layout: release pane (clock, pipeline board, problems)
│       ├── zse_release_test.sh  # unit checks for zse-release (bash home/modules/zse_release_test.sh)
│       ├── zse-sh.sh / .jq  # shift layout: support pane (pages, incidents, SH requests, triage)
│       ├── zse_sh_test.sh # unit checks for zse-sh (bash home/modules/zse_sh_test.sh)
│       ├── zse-shift-cover.sh  # shift cover requests through incident.io (zse shift cover)
│       ├── zse_shift_cover_test.sh  # unit checks for zse-shift-cover (bash home/modules/zse_shift_cover_test.sh)
│       ├── zse-inc.sh     # shift layout: incident tab (status, update timer, timeline; zse shift incident)
│       ├── zse_inc_test.sh  # unit checks for zse-inc (bash home/modules/zse_inc_test.sh)
│       ├── zse-radar.sh   # oncall layout: radar tab (pages, incidents, firing alerts; zse -l oncall)
│       ├── zse_radar_test.sh  # unit checks for zse-radar (bash home/modules/zse_radar_test.sh)
│       ├── zse-notify.sh  # zse notifications: alerter in the background, click → zse switch; osascript fallback
│       ├── zse-hib.sh     # automatic hibernation: rules, watch of stopped sessions, close row, done kill (zse-hib tick | plan; run by the zse agent)
│       ├── zse_hib_test.sh  # unit checks for zse-hib (bash home/modules/zse_hib_test.sh)
│       ├── zse-friction.sh / .jq  # friction collector: events from all Claude transcripts, groups, states (zse-friction tick | scan | report | show | set; run by the zse agent)
│       ├── zse_friction_test.sh  # unit checks for zse-friction (bash home/modules/zse_friction_test.sh)
│       ├── zse_notify_test.sh  # unit checks for zse-notify (bash home/modules/zse_notify_test.sh)
│       ├── zse-handover.sh  # shift layout: handover pane (week facts, draft, copy, Slack draft)
│       ├── zse_handover_test.sh  # unit checks for zse-handover (bash home/modules/zse_handover_test.sh)
│       ├── zse-statusline.sh  # Claude Code status line: the session's AWS profile and resources
│       ├── zse_statusline_test.sh  # unit checks for zse-statusline.sh
│       ├── zse-tips/      # shift layout: example tips and log signatures (yours: ~/.config/zse/tips)
│       ├── zse-work.example.zsh  # example work settings for zse (copy to ~/.config/zse/work.zsh)
│       └── extra-allowed-signers.nix  # per-host SSH allowed_signers
├── hosts/
│   ├── serenity/          # nix-darwin + home-manager
│   ├── concinnity/        # nix-darwin + home-manager (work Mac)
│   ├── placidity/         # NixOS, headless Claude Code host (disko layout, home-manager for `claude` only)
│   ├── wohnzimmer/        # NixOS, Spotify player on a Raspberry Pi 4 (evaluation)
│   ├── kueche/            # NixOS, Spotify player on a Raspberry Pi Zero 2 W (evaluation)
│   ├── luminosity/        # NixOS, Home Assistant on a Raspberry Pi 4
│   └── pi-moodpi/         # NixOS + home-manager (planned)
├── lib/                   # helper derivations (e.g. gh-stack-bin.nix)
├── nixos/modules/         # NixOS modules (server base, claude-remote, notify, Home Assistant, Spotify player)
├── overlays/              # placeholder (not imported by flake.nix yet)
├── scripts/dj/            # DJ toolchain helpers (Python, read-only analysis)
├── terraform/             # GitHub, AWS and Tailscale infrastructure (OpenTofu)
├── scripts/               # repo scripts (upstream-watch.sh, placidity-install.sh)
├── .github/workflows/     # CI
└── docs/
    ├── SPEC.md            # living specification
    ├── ci.md              # CI job graph
    ├── remote-ssh-auth.md # remote SSH auth + signing options (open)
    ├── harmonic-dj.md     # Harmonic DJ research, test run, backup handoff
    ├── explorations/      # goal-first private explorations of this repo (/explore skill, repo store)
    └── usage/
        ├── nix-system.md
        ├── infra.md       # OpenTofu day-to-day workflow
        ├── zellij.md      # Claude Code session layouts (zse, incl. explore)
        ├── aws-mcp.md     # AWS MCP server for Claude Code (concinnity)
        ├── archidekt-mcp.md  # Archidekt MCP server for Claude Desktop (serenity)
        ├── luminosity.md  # luminosity: image, first start, update, way back
        ├── placidity.md   # placidity: install, one-time steps, deploy, recovery
        ├── tailscale.md   # tailnet: access rules, serenity login, OAuth client for OpenTofu
        ├── upstream-watch.md  # reminders for upstream fixes (issues + daily workflow)
        └── concinnity-after-deploy.md  # post-deploy checklist (work Mac)
```

## AWS Isolation

On **serenity**, AWS keys for personal infra are read at runtime via `op read` (see
`docs/SPEC.md` for vault layout). They are never committed. **concinnity** uses
its manually managed `~/.aws/config` (generated by a work GitHub workflow;
`custom.aws` is not enabled there) instead of the serenity devShell defaults. Details: *AWS Isolation* and *Serenity and concinnity isolation* in
`docs/SPEC.md`.

## Git Identity Isolation

- Default identity: `Julius Blank <dev@juliusblank.de>` (from `home/common.nix`)
- Signing key is **per-host** — each machine signs with a personal SSH key its
  1Password agent serves. serenity uses the main personal key; concinnity uses a
  dedicated signing key stored in the work-side 1Password (so no personal 1Password
  account is needed on the work laptop). All personal pubkeys are listed in
  `home/common.nix` `personalAllowedSigners` so commits verify as me from either host.
- **concinnity:** repos under `~/github/taktile-org/`, `~/github/jbl-taktile/` (and legacy `~/work/`) use the
  work email **and the work SSH signing key** via `includeIf` in
  `hosts/concinnity/home.nix`.
- **Both macOS hosts:** `nix-configs` lives at `~/github/juliusblank/nix-configs`
  (personal GitHub layout), **not** under `~/github/taktile-org/`, so this repo always
  uses the **personal** identity (see `docs/SPEC.md`).

## Secrets

Secrets are never stored in the repo. They live across two 1Password vaults (`infrastructure` and `github_nix-configs`) and are injected at runtime via `op read`.
The 1Password SSH agent serves SSH keys to all SSH connections via `IdentityAgent` in
`~/.ssh/config` (managed by home-manager).

| Secret | Vault | 1Password item | Field(s) |
|---|---|---|---|
| AWS IAM access keys | `infrastructure` | `personal-nix-configs-infra` | `access_key_id`, `secret_access_key` |
| GitHub PAT | `github_nix-configs` | `GitHub PAT nix-configs` | `token` |
| 1Password SA token (CI) | `infrastructure` | `github-actions-nix-configs` | `token` |
| Nix cache signing key (CI) | `github_nix-configs` | `Nix Cache Signing Key` | `private_key`, `public_key` |
| Restic backup password | `github_nix-configs` | `Restic Backup Password` | `password` |

## Workflow

1. Update `docs/SPEC.md` with desired changes
2. Use Claude (or Claude Code) with spec as context to generate nix config
3. Test locally: `just check` / `just build <host>`
4. Commit and push — CI validates
5. Deploy: `just deploy <host>`
