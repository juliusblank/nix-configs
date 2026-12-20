# mini — Mac mini homeserver (NixOS)

Runbook for `mini`, the Mac mini (Late 2014) that runs Claude Code around the clock.
Spec and decisions: `docs/SPEC.md`, *mini: NixOS homeserver (roadmap #91)*.

## Before the install

1. **Hardware:** SSD in the 2.5" bay, Ethernet cable in. For the first boot only: monitor
   (HDMI), USB keyboard.
2. **Router:** after the first boot, a DHCP reservation for the mini's MAC address. Until
   then, use the IP the installer gets.
3. **SSH key:** `ssh-add -L` on serenity must list the key in
   `hosts/mini/configuration.nix` (`users.users.julius.openssh.authorizedKeys.keys`).
   If not, put the right public key there before the install.
4. **1Password items:**

   | Item | Field | Needed for | Status |
   |---|---|---|---|
   | `github_nix-configs` / `Restic Backup Password` | `password` | backup | exists |
   | `infrastructure` / `mini ntfy` | `topic` | push on failure | create: a long random topic name, subscribe to it in the ntfy app |

   A missing item only switches its feature off; the install goes on.
5. **This branch merged**, or check it out on serenity. The install uses the local checkout.

## Install

1. Write the NixOS **minimal ISO (x86_64)** to a USB stick, for example with
   `sudo dd if=nixos-minimal-…-x86_64-linux.iso of=/dev/rdiskN bs=4m` on serenity
   (`diskutil list` shows N; check twice).
2. Plug the stick into the mini, power it on and hold **Option (Alt)**. Choose
   **EFI Boot**.
3. In the installer:

   ```bash
   sudo passwd root      # temporary, only for the install
   ip -4 a               # note the IP
   lsblk                 # the SSD should be /dev/sda
   ```

4. On serenity, in the repo root:

   ```bash
   scripts/mini-install.sh <ip>            # or: scripts/mini-install.sh <ip> /dev/sdX
   ```

   The script reads the secrets from 1Password, asks you to type `mini`, then runs
   nixos-anywhere: partition and format (disko), build on the mini, install, reboot.
   It also writes the real `hosts/mini/hardware-configuration.nix`.
5. Commit the generated hardware file on a branch and open a PR:
   `git add hosts/mini/hardware-configuration.nix`.
6. Pull the USB stick. Monitor and keyboard can go once SSH works.

## One-time steps after the first boot

```bash
ssh julius@<ip>

# Tailscale: log in once (prints a URL; open it on any device)
sudo tailscale up

# Claude: login and the two first-start questions (need a terminal)
sudo -iu claude
claude auth login                 # choose the claude.ai account, not an API key
cd /srv/claude
claude remote-control             # answer y (trust folder) and y (enable Remote Control), then Ctrl-C
gh auth login                     # optional: fine-grained token, only the repos Claude may change
git clone https://github.com/<owner>/<repo>   # the repos Claude should work on
exit

sudo systemctl restart claude-remote
systemctl status claude-remote
```

Open claude.ai/code or the Claude app: the server's session (title `mini`) is in the
session list. Open it and check that it runs on the mini (for example ask for `hostname`).
More sessions come from the same server (up to 32 at once).

**If the service does not start without a terminal** (`journalctl -u claude-remote`
shows it waiting for input or exiting at once): tell Claude in nix-configs; the fix is
to wrap `ExecStart` in a pseudo terminal (`script -qfc` or `abduco`) in
`nixos/modules/claude-remote.nix`.

## Checks (*Done when* in the spec)

- [ ] `ssh julius@mini` over the LAN and over Tailscale (`ssh julius@mini.<tailnet>.ts.net`)
- [ ] a session started on the phone runs on the mini while serenity is off
- [ ] `sudo systemctl kill claude-remote` → push message on the phone, service back after 15 s
- [ ] pull the power plug, plug it in: the mini starts by itself and the service comes back
      (if not: the `setpci` register in `hosts/mini/configuration.nix` is wrong for this model)

## Day to day

```bash
just build mini          # evaluates the config (a Mac cannot build x86_64-linux)
just deploy mini         # builds on the mini and switches; MINI_SSH=julius@<ip> if `mini` does not resolve
ssh julius@mini          # then: sudo -iu claude; zellij  — for interactive sessions
```

Logs: `journalctl -u claude-remote -f`. Restart: `sudo systemctl restart claude-remote`.

## Backup (off for now)

`custom.mini.backup.enable = false` until there is a backup IAM user limited to the
`juliusblank-backups/mini/*` prefix. Then:

1. Put its keys on the mini (root only):

   ```bash
   printf 'AWS_ACCESS_KEY_ID=%s\nAWS_SECRET_ACCESS_KEY=%s\n' "$id" "$secret" \
     | ssh julius@mini 'sudo install -m 400 /dev/stdin /var/lib/secrets/restic-aws.env'
   ```

2. Set `custom.mini.backup.enable = true;` in `hosts/mini/configuration.nix`, deploy.
3. `sudo systemctl start restic-backups-mini` once and check the log.

## Recovery

- **Bad deploy:** at boot, the systemd-boot menu lists the last 10 generations; pick an
  older one (keyboard and monitor). Or over SSH: `sudo nixos-rebuild switch --rollback`.
- **No password anywhere:** login is by SSH key only; there is no console password. With a
  broken network, boot an older generation, or boot the installer stick again.
- **Reinstall:** run the install again; it erases the disk. `/srv/claude` and
  `/var/lib/claude` come back from the backup (when it is on), the rest from the flake.
