{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.custom.diskKeepalive;
  home = config.home.homeDirectory;

  /**
    Writes the date to `/Volumes/<name>/.keepalive` for each volume name given
    as an argument, so a USB dock does not put the disk to sleep and drop it. A volume that is
    not mounted is skipped: writing to `/Volumes/<name>` then would create a
    folder on the internal disk. Exits non-zero if a write fails, so
    `launchctl print` shows it.
  */
  keepaliveScript = pkgs.writeShellApplication {
    name = "disk-keepalive";
    text = ''
      status=0
      for name in "$@"; do
        vol="/Volumes/$name"
        /sbin/mount | grep -q " on $vol (" || continue
        if ! { /bin/date > "$vol/.keepalive" && /bin/sync; }; then
          echo "$(/bin/date '+%F %T') disk-keepalive: write to $vol failed" >&2
          status=1
        fi
      done
      exit "$status"
    '';
  };
in
{
  options.custom.diskKeepalive = {
    enable = lib.mkEnableOption "keep-alive writes to external volumes";

    volumes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "storage" ];
      description = "Volume names under /Volumes. One volume per physical disk is enough.";
    };

    interval = lib.mkOption {
      type = lib.types.ints.positive;
      default = 60;
      description = "Seconds between writes (launchd StartInterval).";
    };
  };

  config = lib.mkIf cfg.enable {
    launchd.agents."com.juliusblank.disk-keepalive" = {
      enable = true;
      config = {
        Label = "com.juliusblank.disk-keepalive";
        ProgramArguments = [ "${keepaliveScript}/bin/disk-keepalive" ] ++ cfg.volumes;
        StartInterval = cfg.interval;
        RunAtLoad = true;
        StandardErrorPath = "${home}/Library/Logs/disk-keepalive-error.log";
      };
    };
  };
}
