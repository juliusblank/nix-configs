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
    Keep-alive for USB disks. For each volume name given as an argument, writes
    the date plus `DISK_KEEPALIVE_KIB` KiB of random data to
    `/Volumes/<name>/.keepalive`, then `sync`, so a USB dock sees real disk
    traffic and does not drop the disk.

    A volume that is not mounted is skipped: writing to `/Volumes/<name>` then
    would create a folder on the internal disk.

    Logs one line to stdout when a volume appears or disappears, with how long
    it was mounted and the last successful write. State per volume lives in
    `$XDG_STATE_HOME/disk-keepalive/<name>`: `<state> <since> <last write>`
    (epoch seconds). Exits non-zero if a write fails, so `launchctl print`
    shows it.
  */
  keepaliveScript = pkgs.writeShellApplication {
    name = "disk-keepalive";
    text = ''
      kib=''${DISK_KEEPALIVE_KIB:-0}
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/disk-keepalive"
      mkdir -p "$state_dir"
      ts() { /bin/date -r "$1" '+%F %T'; }
      now=$(/bin/date +%s)
      status=0

      for name in "$@"; do
        vol="/Volumes/$name"
        sf="$state_dir/$name"
        prev=missing since=$now last=0
        if [ -f "$sf" ]; then read -r prev since last < "$sf" || true; fi

        if dev=$(/sbin/mount | grep " on $vol (" | cut -d' ' -f1) && [ -n "$dev" ]; then
          if [ "$prev" != mounted ]; then
            echo "$(ts "$now") $vol mounted ($dev)"
            since=$now
          fi
          if { /bin/date; /bin/dd if=/dev/urandom bs=1024 count="$kib" 2>/dev/null; } > "$vol/.keepalive" && /bin/sync; then
            last=$now
          else
            echo "$(ts "$now") disk-keepalive: write to $vol failed" >&2
            status=1
          fi
          echo "mounted $since $last" > "$sf"
        else
          if [ "$prev" = mounted ]; then
            lastw=never
            [ "$last" -gt 0 ] && lastw=$(ts "$last")
            echo "$(ts "$now") $vol missing (was mounted $(((now - since) / 60)) min; last write $lastw)"
            since=$now
          fi
          echo "missing $since $last" > "$sf"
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

    sizeKiB = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 1024;
      description = "KiB of random data written each time, so the write reaches the disk (0 = date only).";
    };
  };

  config = lib.mkIf cfg.enable {
    launchd.agents."com.juliusblank.disk-keepalive" = {
      enable = true;
      config = {
        Label = "com.juliusblank.disk-keepalive";
        ProgramArguments = [ "${keepaliveScript}/bin/disk-keepalive" ] ++ cfg.volumes;
        EnvironmentVariables.DISK_KEEPALIVE_KIB = toString cfg.sizeKiB;
        StartInterval = cfg.interval;
        RunAtLoad = true;
        StandardOutPath = "${home}/Library/Logs/disk-keepalive.log";
        StandardErrorPath = "${home}/Library/Logs/disk-keepalive-error.log";
      };
    };
  };
}
