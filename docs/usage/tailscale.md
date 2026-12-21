# Tailscale (tailnet, serenity)

The tailnet connects serenity, the phone and placidity, at home and away.
Spec and decisions: `docs/SPEC.md`, *Tailscale: serenity and the tailnet in OpenTofu
(roadmap #92)*.

- **serenity:** `services.tailscale` (nix-darwin) runs `tailscaled` as a launchd daemon.
  There is no menu bar app; use the CLI. Do not install the Tailscale app as well.
- **Tailnet settings:** `terraform/tailscale.tf` (access rules, MagicDNS, placidity's tag
  and key expiry). Change them there, not in the admin console: every apply writes the
  policy file again.

## Access rules

| From | To | Ports |
|---|---|---|
| my devices | my devices | all |
| my devices | `tag:server` (placidity) | `tcp:22` |
| `tag:server` | anything | none |

New services on placidity add their port to the second rule in `terraform/tailscale.tf`.

## One-time setup

1. **OAuth client for OpenTofu:** admin console → Settings → OAuth clients → generate a
   client with the scopes `policy_file` (write), `dns` (write) and `devices:core` (write,
   tag `tag:server`). Store it in 1Password `github_nix-configs` /
   `Tailscale OAuth nix-configs` with the fields `client_id` and `client_secret`. The
   PR's `tofu plan` and the apply after the merge need it.
2. **serenity:** after the deploy, `sudo tailscale up` and confirm the login in the browser.

## Day to day

```bash
tailscale status                          # devices and their tailnet IPs
tailscale up / sudo tailscale down        # connect / disconnect serenity
ssh jbl@placidity.<tailnet>.ts.net        # from anywhere; `ssh jbl@placidity` only at home
```

`<tailnet>` is the tailnet's MagicDNS name (admin console → DNS); `tailscale status`
shows the full names.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `tailscale: command not found` after the deploy | open a new shell (the binary is in the system profile) |
| `*.ts.net` names do not resolve | `ls /etc/resolver/`: tailscaled writes `ts.net` and `<tailnet>.ts.net` (`nameserver 100.100.100.100`) while logged in; MagicDNS on in `terraform/tailscale.tf` |
| `tailscale status`: "openat ts.net: path escapes from parent" | `/etc/resolver/ts.net` is a symlink (nix-darwin's static copy); it must be off in `hosts/serenity/configuration.nix`, then deploy and `sudo tailscale down && sudo tailscale up` |
| a device is locked out after an apply | fix the rule in the admin console's policy editor to get back in, then the same fix in `terraform/tailscale.tf` (the next apply overwrites the console) |
| placidity must log in again | `sudo tailscale up --advertise-tags=tag:server` (a tagged device belongs to the tailnet, not a user) |
