/**
  wohnzimmer — Raspberry Pi 4 B with Allo DigiOne Signature as a Spotify player
  (roadmap #96, evaluation; exploration docs/explorations/spotipy.md).
*/
{ nixos-raspberrypi, ... }:

{
  imports = [
    nixos-raspberrypi.nixosModules.raspberry-pi-4.base
    ../../nixos/modules/soloist-host.nix
  ];

  networking.hostName = "wohnzimmer";

  custom.soloistPlayer = {
    enable = true;
    deviceName = "Wohnzimmer";
    soundCard = "allo-digione";
  };

  # Set once at the first install; never change (see CLAUDE.md).
  system.stateVersion = "26.11";
}
