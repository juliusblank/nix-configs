/**
  Spotify Connect player on a Raspberry Pi: Spotify Soloist → system-wide PipeWire →
  sound card (Allo DigiOne or a WM8960 board). Used by wohnzimmer and kueche (roadmap #96,
  exploration `spotipy`).

  The Soloist binary is unfree and must not be redistributed: never push a closure with
  this module to the public S3 cache. Builds stop 90 days after their build date.
*/
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.custom.soloistPlayer;
  wm8960 = cfg.soundCard == "wm8960";
in
{
  options.custom.soloistPlayer = {
    enable = lib.mkEnableOption "the Spotify Soloist player";

    deviceName = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "Name of the player in the Spotify app.";
    };

    soundCard = lib.mkOption {
      type = lib.types.enum [
        "allo-digione"
        "wm8960"
      ];
      description = "Sound card on the GPIO header: Allo DigiOne (S/PDIF) or WM8960 (RaspiAudio ULTRA++).";
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/secrets/soloist-api-key";
      description = "File on the host with the Soloist API key. Written by hand, never in the repo.";
    };
  };

  config = lib.mkIf cfg.enable {
    nixpkgs = {
      config.allowUnfreePredicate = pkg: lib.getName pkg == "soloist";
      # Newer than the 1.3.10 in nixos-26.11, which expires by 2027-01-28. Built with the
      # host's own packages, so the closure gets no second glibc or PipeWire.
      overlays = [
        (final: _prev: {
          soloist =
            (final.callPackage "${inputs.nixpkgs-unstable}/pkgs/by-name/so/soloist/package.nix" { })
            .overrideAttrs
              {
                # nixpkgs loads the archive from the Wayback Machine, which refused the download
                # (HTTP 429). Same version from Spotify; the URL always serves the newest build,
                # so an update needs a new hash (nix store prefetch-file <url>).
                src = final.fetchurl {
                  url = "https://soloist-builds.spotifycdn.com/soloist_release_arm64.tar.gz";
                  hash = "sha256-OzkpXm4XDPmb0vnp/ESZU14de3DCgJk+lzRSfQ7L80I=";
                };
              };
        })
      ];
    };

    # --- Sound card ---
    hardware.raspberry-pi.config.all = {
      dt-overlays = {
        allo-digione.enable = lib.mkIf (cfg.soundCard == "allo-digione") true;
        wm8960-soundcard.enable = lib.mkIf wm8960 true;
        # The name has to sort after wm8960-soundcard: the firmware loads overlays in this order.
        wm8960-soundcard-pins.enable = lib.mkIf wm8960 true;
        # Headless: no display driver, so no HDMI sound cards either.
        vc4-kms-v3d.enable = lib.mkForce false;
      };
      # No headphone jack: the GPIO sound card is the only output.
      base-dt-params.audio = {
        enable = lib.mkForce true;
        value = lib.mkForce "off";
      };
    };

    # The vendor firmware files plus our own overlay.
    boot.loader.raspberry-pi.firmwarePackage = lib.mkIf wm8960 (
      pkgs.runCommand "raspberrypifw-wm8960" { nativeBuildInputs = [ pkgs.dtc ]; } ''
        mkdir -p $out/share/raspberrypi
        cp -r ${pkgs.raspberrypifw}/share/raspberrypi/boot $out/share/raspberrypi/boot
        chmod -R u+w $out
        dtc -@ -I dts -O dtb \
          -o $out/share/raspberrypi/boot/overlays/wm8960-soundcard-pins.dtbo ${./wm8960-soundcard-pins.dts}
      ''
    );

    # The headphone jack still shows up with audio=off (seen on wohnzimmer): block its driver.
    boot.blacklistedKernelModules = [ "snd_bcm2835" ];

    # Soloist looks for client.conf only in /etc and /usr/share, and skips PipeWire without it
    # ("client.conf not found in standard locations"); playback then never starts.
    systemd = {
      services = {
        soloist = {
          environment.PIPEWIRE_CONFIG_DIR = "${config.services.pipewire.package}/share/pipewire";
          # Without the key the service would restart every 5 s; wait until the file is there.
          unitConfig.ConditionPathExists = cfg.apiKeyFile;
          requires = [ "soloist-network.service" ];
          after = [ "soloist-network.service" ];
        };
        # Soloist tries the login and the discovery only once, at its start. Wait as long as it takes
        # for IPv4 and for Spotify's name: after a power cut the router is slower than the Pi.
        soloist-network = {
          description = "Wait for the internet before Soloist starts";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          path = [
            pkgs.getent
            pkgs.iproute2
          ];
          serviceConfig = {
            Type = "oneshot";
            TimeoutStartSec = "infinity";
          };
          script = ''
            until [ -n "$(ip -4 route show default)" ] && getent ahosts api.spotify.com >/dev/null; do
              sleep 2
            done
          '';
        };
        # The WM8960 starts with its outputs muted. DAC at 0 dB, headphones at -17 dB (104, the vendor
        # preset; the maximum is +6 dB): they also feed active speakers. The speaker
        # amplifier (terminals and the small speakers on the board) is switched off.
        wm8960-mixer = lib.mkIf wm8960 {
          description = "Mixer levels of the WM8960 sound card";
          wantedBy = [ "multi-user.target" ];
          before = [
            "pipewire.service"
            "soloist.service"
          ];
          path = [ pkgs.alsa-utils ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            card=wm8960soundcard
            for _ in $(seq 30); do
              [ -e /proc/asound/$card ] && break
              sleep 1
            done
            set_control() { amixer -q -c "$card" cset "name=$1" "$2"; }
            set_control "Left Output Mixer PCM Playback Switch" on
            set_control "Right Output Mixer PCM Playback Switch" on
            set_control "Playback Volume" 255
            set_control "Headphone Playback Volume" 104
            set_control "Speaker Playback Volume" 0
            set_control "Speaker Switch" off
          '';
        };
      };
      tmpfiles.rules = [ "d /var/lib/secrets 0700 root root -" ];
    };

    # --- PipeWire ---
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      # Required by services.soloist (no user session on this host).
      systemWide = true;
      alsa.enable = true;
      # WirePlumber starts sinks at 0.4 (about -24 dB): only Spotify and the amplifier set the volume.
      wireplumber.extraConfig."10-volume"."wireplumber.settings"."device.routes.default-sink-volume" =
        1.0;
      # Plain ALSA nodes for the WM8960: the card profiles (ACP) mute the headphone output when
      # PipeWire starts. Volume is in software only; wm8960-mixer sets the analog levels.
      wireplumber.extraConfig."15-wm8960" = lib.mkIf wm8960 {
        "monitor.alsa.rules" = [
          {
            matches = [ { "device.name" = "~alsa_card.*"; } ];
            actions.update-props."api.alsa.use-acp" = false;
          }
        ];
      };
      # Spotify streams at 44.1 kHz: no resampling.
      extraConfig.pipewire."10-rates"."context.properties" = {
        "default.clock.rate" = 44100;
        "default.clock.allowed-rates" = [
          44100
          48000
        ];
      };
    };

    # --- Soloist ---
    services.soloist = {
      enable = true;
      inherit (cfg) deviceName apiKeyFile;
      initialVolume = 30;
      cacheSize = 500;
    };

    # aplay, speaker-test
    environment.systemPackages = [ pkgs.alsa-utils ];
  };
}
