/**
  Home Assistant for the lights (roadmap #97; first user: luminosity).

  The module comes from the host's nixpkgs, the packages from nixos-unstable: 26.05 is below
  2026.12.2, the critical security release. Account, location and the pairing with the Hue
  Bridge are made once in the web UI and live in /var/lib/hass, never in the repo.
*/
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.custom.homeAssistant;
  unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  options.custom.homeAssistant.enable = lib.mkEnableOption "Home Assistant with the Hue Bridge and daylight colour";

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.versionAtLeast unstable.home-assistant.version "2026.12.2";
        message = "Home Assistant must be 2026.12.2 or later (critical security release).";
      }
    ];

    services.home-assistant = {
      enable = true;
      # Without the test suite, like the module's own default.
      package = unstable.home-assistant.overrideAttrs { doInstallCheck = false; };
      extraComponents = [
        "default_config"
        "hue"
        "met"
      ];
      # Daylight colour; its lights are set after the pairing (docs/usage/luminosity.md).
      customComponents = [ unstable.home-assistant-custom-components.adaptive_lighting ];
      # 8123/tcp, web UI and phone app. No port forwarding in the router.
      openFirewall = true;
      config = {
        default_config = { };
        # Any of these in the file locks name and location in the web UI. The location is
        # private (public repo) and needed for sunrise and sunset, so all are set there.
        homeassistant = {
          name = null;
          latitude = null;
          longitude = null;
          time_zone = null;
          unit_system = null;
        };
        # Fewer writes to the SD card.
        recorder = {
          purge_keep_days = 7;
          commit_interval = 30;
        };
      };
    };

    # mDNS: finds the Hue Bridge, and the phone app finds Home Assistant.
    networking.firewall.allowedUDPPorts = [ 5353 ];
  };
}
