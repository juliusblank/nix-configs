/**
  placidity — Mac mini (Late 2014, Macmini7,1) as an always-on NixOS host (roadmap #91).

  Main job: Claude Code Remote Control server, so sessions keep running when serenity
  is off. Headless, Ethernet only, minimal. Install: docs/usage/placidity.md.
*/
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  backupCfg = config.custom.placidity.backup;
in
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ../../nixos/modules/server-base.nix
    ../../nixos/modules/notify.nix
    ../../nixos/modules/claude-remote.nix
  ];

  options.custom.placidity.backup.enable = lib.mkEnableOption ''
    the nightly restic backup to S3. Needs /var/lib/secrets/restic-password and
    /var/lib/secrets/restic-aws.env (access key of a backup IAM user limited to
    placidity/ prefix; see docs/SPEC.md, roadmap #91)
  '';

  config = {
    nixpkgs = {
      config.allowUnfree = true;
      # Same Claude Code build as on the Macs.
      overlays = [ inputs.claude-code.overlays.default ];
    };

    # --- Boot ---
    boot.loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      # Do not write Apple's NVRAM; the firmware boots the fallback loader
      # (EFI/BOOT/BOOTX64.EFI) that systemd-boot installs anyway.
      efi.canTouchEfiVariables = false;
    };

    networking.hostName = "placidity";

    # --- Mac mini hardware ---
    # Wi-Fi (Broadcom) and Bluetooth stay unused.
    boot.blacklistedKernelModules = [
      "b43"
      "bcma"
      "brcmsmac"
      "brcmfmac"
      "wl"
      "btusb"
    ];
    # Power on again after a power cut: clear the "stay off after power loss" bit in
    # the LPC bridge (00:1f.0, register 0xa4). Value from guides for Intel Mac minis;
    # check after the install: pull the plug, plug it in again, placidity must start.
    systemd.services.mac-autopoweron = {
      description = "Mac mini: power on after power loss";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.pciutils}/bin/setpci -s 00:1f.0 0xa4.b=0";
      };
    };

    # --- Users ---
    users.users = {
      jbl = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
          # Read access to the Claude work folder.
          config.services.claude-remote.user
        ];
        openssh.authorizedKeys.keys = [
          # serenity, served by the 1Password SSH agent (same key as the signing key in
          # hosts/serenity/home.nix). Check before the install: `ssh-add -L` on serenity.
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS dev@juliusblank.de"
        ];
      };
      # zse (roadmap #95) is zsh: `sudo -iu claude` lands in zsh, configured by
      # home-manager (hosts/placidity/home.nix). Still no SSH login as `claude`.
      ${config.services.claude-remote.user}.shell = lib.mkForce pkgs.zsh;
    };
    programs.zsh.enable = true;

    # --- Services ---
    custom.notify.enable = true;

    services = {
      # Fan control through the SMC (loads applesmc and coretemp).
      mbpfan.enable = true;

      openssh.settings.AllowUsers = [ "jbl" ];

      claude-remote = {
        enable = true;
        # Sessions start in /srv/claude, which holds several repo clones (not one git
        # repo), so the worktree mode does not apply.
        spawn = "same-dir";
        permissionMode = "default";
      };

      restic.backups.placidity = lib.mkIf backupCfg.enable {
        initialize = true;
        repository = "s3:s3.eu-central-1.amazonaws.com/juliusblank-backups/placidity";
        passwordFile = "/var/lib/secrets/restic-password";
        environmentFile = "/var/lib/secrets/restic-aws.env";
        paths = [
          "/srv/claude"
          "/var/lib/claude"
        ];
        exclude = [
          "/var/lib/claude/.claude/.credentials.json"
          # Secrets of the zse user (roadmap #95): made again rather than restored.
          "/var/lib/claude/.config/gh/hosts.yml"
          "/var/lib/claude/.ssh/id_ed25519_signing"
        ];
        timerConfig = {
          OnCalendar = "03:30";
          RandomizedDelaySec = "30m";
          Persistent = true;
        };
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 6"
        ];
      };
    };
    systemd.services.restic-backups-placidity.onFailure = lib.mkIf backupCfg.enable [
      "notify-failure@%n.service"
    ];

    # Set once at the first install; never change (see CLAUDE.md).
    system.stateVersion = "26.05";
  };
}
