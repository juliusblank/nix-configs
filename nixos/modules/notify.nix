/**
  Push message through ntfy when a systemd unit fails (roadmap #91).

  Add `onFailure = [ "notify-failure@%n.service" ];` to a service. The topic is a
  secret (anyone who knows it can read and post), so it is read at run time from
  `/var/lib/secrets/ntfy-topic`. Without that file the unit only logs.
*/
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.custom.notify;
in
{
  options.custom.notify = {
    enable = lib.mkEnableOption "ntfy push messages for failed units";

    server = lib.mkOption {
      type = lib.types.str;
      default = "https://ntfy.sh";
      description = "ntfy server the messages go to.";
    };

    topicFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/secrets/ntfy-topic";
      description = "File with the ntfy topic (one line). Missing file: no push, only a log line.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services."notify-failure@" = {
      description = "Push message for failed unit %i";
      serviceConfig = {
        Type = "oneshot";
        # Needs the topic file under /var/lib/secrets (root only).
        User = "root";
      };
      scriptArgs = "%i";
      path = with pkgs; [
        curl
        systemd
      ];
      script = ''
        unit="$1"
        if [ ! -r "${cfg.topicFile}" ]; then
          echo "notify-failure: no topic file ${cfg.topicFile}; $unit failed"
          exit 0
        fi
        topic=$(head -n 1 "${cfg.topicFile}")
        log=$(journalctl -u "$unit" -n 15 --no-pager -o cat 2>/dev/null || true)
        curl -fsS --max-time 20 \
          -H "Title: ${config.networking.hostName}: $unit failed" \
          -H "Tags: warning" \
          -d "$log" \
          "${cfg.server}/$topic" >/dev/null
      '';
    };
  };
}
