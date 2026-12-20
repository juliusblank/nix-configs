/**
  Claude Code Remote Control server as a systemd service (roadmap #91).

  `claude remote-control` runs headless; sessions are started and driven from
  claude.ai/code or the Claude app. One-time setup on the host (needs a terminal):

    sudo -iu claude
    claude auth login            # claude.ai login, not `claude setup-token`
    cd /srv/claude && claude remote-control   # answer y twice, then Ctrl-C
    exit
    sudo systemctl restart claude-remote
*/
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.claude-remote;
  home = "/var/lib/${cfg.user}";
in
{
  options.services.claude-remote = {
    enable = lib.mkEnableOption "the Claude Code Remote Control server";

    package = lib.mkPackageOption pkgs "claude-code" { };

    user = lib.mkOption {
      type = lib.types.str;
      default = "claude";
      description = "System user the server and its sessions run as; its home holds the Claude login.";
    };

    workDir = lib.mkOption {
      type = lib.types.str;
      default = "/srv/claude";
      description = "Folder new sessions start in (a git repo, for the worktree spawn mode).";
    };

    spawn = lib.mkOption {
      type = lib.types.enum [
        "same-dir"
        "worktree"
      ];
      default = "worktree";
      description = "`worktree`: each session gets its own git worktree; `same-dir`: all sessions share the files.";
    };

    name = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      defaultText = lib.literalExpression "config.networking.hostName";
      description = "Session title shown in the session list at claude.ai/code.";
    };

    permissionMode = lib.mkOption {
      type = lib.types.str;
      default = "default";
      example = "acceptEdits";
      description = "Starting permission mode of new sessions.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = with pkgs; [
        git
        gh
        ripgrep
        fd
        jq
        curl
        gnumake
      ];
      description = "Tools on the PATH of the server and its sessions.";
    };

    notifyOnFailure = lib.mkOption {
      type = lib.types.bool;
      default = config.custom.notify.enable or false;
      defaultText = lib.literalExpression "config.custom.notify.enable";
      description = "Send a push message (custom.notify) when the service fails.";
    };
  };

  config = lib.mkIf cfg.enable {
    users = {
      groups.${cfg.user} = { };
      users.${cfg.user} = {
        isSystemUser = true;
        group = cfg.user;
        inherit home;
        createHome = true;
        # For the one-time interactive login (`sudo -iu claude`).
        shell = pkgs.bashInteractive;
        packages = [ cfg.package ] ++ cfg.extraPackages;
      };
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.workDir} 0750 ${cfg.user} ${cfg.user} -"
    ];

    systemd.services.claude-remote = {
      description = "Claude Code Remote Control server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      onFailure = lib.optional cfg.notifyOnFailure "notify-failure@%n.service";

      path = [
        cfg.package
        pkgs.bashInteractive
        pkgs.coreutils
        config.nix.package
      ]
      ++ cfg.extraPackages;

      environment = {
        HOME = home;
        # Updates come through the flake (claude-code input).
        DISABLE_AUTOUPDATER = "1";
      };

      serviceConfig = {
        User = cfg.user;
        Group = cfg.user;
        WorkingDirectory = cfg.workDir;
        ExecStart = lib.escapeShellArgs [
          (lib.getExe cfg.package)
          "remote-control"
          "--name"
          cfg.name
          "--spawn"
          cfg.spawn
          "--permission-mode"
          cfg.permissionMode
        ];
        # The server exits after about 10 minutes without network; start it again.
        Restart = "always";
        RestartSec = 15;

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ReadWritePaths = [
          cfg.workDir
          home
        ];
      };
    };
  };
}
