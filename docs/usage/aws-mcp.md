# AWS MCP Server (concinnity)

Claude Code reaches the AWS MCP Server through `mcp-proxy-for-aws`, which signs
every request with SigV4 from local credentials (roadmap #59 in
`docs/SPEC.md`). There is no OAuth and no browser link.

- **Read only.** The proxy gets only `*.core-admin-read` profiles and accepts
  no other profile. It runs without `--read-only`, because that flag also hides
  `run_script`; the read roles keep every call read-only. Write access stays with a person (`assume`, `login`, the
  console).
- **Profiles.** The session's profiles come first, then all other read
  profiles. Each `run_script`, `get_presigned_url` and `get_tasks` call can
  name `aws_profile`; without it, the first profile is used. A profile that is
  not in the list is refused.
- **Only in sessions with profiles.** Every Claude session starts `aws-mcp`,
  and each proxy asks 1Password once for credentials. Without a session
  profile, `aws-mcp` therefore starts no proxy: it runs `aws-mcp-idle`, an MCP
  server with no tools whose instructions tell Claude to ask for
  `zse aws NAME PROFILE` and a reconnect in `/mcp`.

## Commands

| Command | What it does |
|---|---|
| `aws-mcp` | The stdio MCP server. Regenerates the config when `~/.aws/config` is newer, builds the profile list, starts the pinned proxy. |
| `aws-mcp --print` | Prints the profile list and the proxy command; starts nothing. |
| `aws-mcp-config [SOURCE] [OUT]` | Writes `~/.config/aws-mcp/config` from `~/.aws/config`: the base profile and one profile per `*.core-admin-read` profile (`source_profile = aws-mcp-base`, no `mfa_serial`). |

The session's profiles: in a zse session the registry's `aws_profile`
(`zse -a`, `zse aws`), else `ZSE_AWS_PROFILES` (comma- or space-separated); then
`AWS_PROFILE`. Each one maps to its `<account>.core-admin-read` sibling, so a
session started with `zse -a <account>.core-engineer` still gets read access
only, to that account first.

**Per session (zse):**

- `zse -a a.core-admin-read,b.core-admin-read NAME` starts a session for two
  accounts. No profile needs `assume` or a YubiKey at start, so the session
  can also start in the background or from the picker. Claude gets no AWS
  credentials; `assume PROFILE` in a shell pane gives that pane access
  (`docs/usage/zellij.md`, *AWS handling*).
- `zse aws NAME` shows the profiles, `zse aws NAME PROFILE...` sets them, and
  `zse aws NAME none` clears them. In the session, run `/mcp` and reconnect
  `aws-mcp`: the wrapper reads the registry at each start.
- A claude pane of a session with profiles gets a short system prompt: name
  `aws_profile` on every call, take the account from the ticket, the PR or the
  list, and ask when it is not clear.

## Setup

- **Registration (the deploy does it):** each activation checks the
  user-scope `aws-mcp` entry in `~/.claude.json` and, when it is missing or
  different (for example the old OAuth HTTP entry), runs `claude mcp remove` /
  `claude mcp add aws-mcp --scope user -- /etc/profiles/per-user/$USER/bin/aws-mcp`.
  `custom.awsMcp.register = false` turns it off.
- **Credentials (one-time, local, not in the repo):** one line, the 1Password
  item with the IAM user's keys:

  ```bash
  mkdir -p ~/.config/aws-mcp
  printf '%s\n' 'op://<vault>/<item>' >~/.config/aws-mcp/credential-item
  ```

  `aws-mcp-config` builds the base profile's line from it and the first
  `mfa_serial` of a `*.core-admin-read` profile in `~/.aws/config`:
  `op-credential-process <item> <mfa ARN>`. Use the same item as the base
  profile in *AWS auth (concinnity)* (`docs/SPEC.md`).
- **Override:** a one-line `~/.config/aws-mcp/credential-process` (the full
  `credential_process`) wins over the item file.

**Check.** `aws-mcp --print` lists the profiles. In Claude Code, `/mcp`
shows `aws-mcp` as connected; the first call may ask for a YubiKey touch
(ykman notification). Restart running Claude sessions after the deploy.

## AWS links in Firefox (Finicky)

Finicky is the default browser and routes each link
(`home/modules/finicky.nix`):

- AWS hosts (`*.aws.amazon.com`, `*.aws`, `*.amazonaws.com`, `*.awsapps.com`,
  `*.aws.dev`) → Firefox;
- a link that names a role → the Firefox container of the profile with that
  role: the role-switch page (`signin.aws.amazon.com/switchrole?account=…&roleName=…`)
  and the access portal's console link (`…awsapps.com/start/#/console?account_id=…&role_name=…`);
- a console deep link names no role: Firefox, no container (the active
  container or the container picker decides);
- everything else → Dia.

`login <profile>` opens its own container directly and does not go through
Finicky.

`~/.finicky.js` is generated (not a store link): `finicky-config` writes it
from a template and a role → profile map of `~/.aws/config` at each
activation. It does not overwrite a `~/.finicky.js` it did not write.

**One-time:** after the first deploy, open Finicky once and make it the
default browser (macOS asks to confirm).

**After `~/.aws/config` changes** (new accounts): run `finicky-config`.

## Troubleshooting

- `aws-mcp` in `/mcp` has no tools: the session has no AWS profile. Run
  `zse aws NAME PROFILE` and reconnect.
- `aws-mcp-config: … credential-item is missing`: write the item file (Setup).
- `aws-mcp-config: no mfa_serial …`: `~/.aws/config` has no `mfa_serial` in a read profile; write `credential-process` instead.
- A new account is missing: `~/.aws/config` changed, so the next start
  regenerates; reconnect with `/mcp`.
- `aws-mcp` fails at start with `aws-mcp: no credentials for …`: the
  credential check before the proxy start failed (1Password, YubiKey or STS).
  The message shows the error. Before roadmap #87 the proxy hung instead, and
  Claude showed only `CONNECT_TIMEOUT` after 30 s. If the MFA session must be
  refreshed, touch the YubiKey when it rings, then reconnect.
- AccessDenied on `GetSessionToken`: the TOTP code was used already in this
  30 s window. Check that the vault has only one `session-<item>` cache item
  (`op-credential-process` archives older copies at its next refresh).
- The proxy reads its profile list at start: after a change of the session's
  profiles, reconnect with `/mcp`.
- A role link opens Firefox without a container: the role is not in
  `~/.aws/config` (run `finicky-config` after it changes), or Firefox lacks the
  container of that name (the open-url-in-container add-on asks to create it).
