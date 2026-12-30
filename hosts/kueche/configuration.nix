/**
  kueche — Raspberry Pi Zero 2 W with RaspiAudio ULTRA++ (WM8960) as a Spotify player
  (roadmap #96, evaluation; exploration docs/explorations/spotipy.md).

  Ethernet over the Waveshare ETH/USB HUB HAT (B) for the first start, then 2.4 GHz Wi-Fi.
  512 MB RAM (wohnzimmer uses about 430 MB): everything below that saves memory is on purpose.
*/
{ nixos-raspberrypi, ... }:

{
  imports = [
    nixos-raspberrypi.nixosModules.raspberry-pi-02.base
    ../../nixos/modules/soloist-host.nix
  ];

  networking.hostName = "kueche";

  custom.soloistPlayer = {
    enable = true;
    deviceName = "Küche";
    soundCard = "wm8960";
  };

  hardware.raspberry-pi.config.all = {
    # USB port as host: the Ethernet HAT hangs on it (Waveshare's setting).
    dt-overlays.dwc2 = {
      enable = true;
      params.dr_mode = {
        enable = true;
        value = "host";
      };
    };
    # Headless: 32 MB for the GPU instead of 64.
    options.gpu_mem = {
      enable = true;
      value = 32;
    };
  };

  # Compressed swap in RAM; no swap on the SD card.
  zramSwap.enable = true;

  # No cameras and no Bluetooth audio: WirePlumber needs 50 MB with them.
  services.pipewire.wireplumber.extraConfig."20-small"."wireplumber.profiles".main-systemwide = {
    "monitor.bluez" = "disabled";
    "monitor.libcamera" = "disabled";
    "monitor.v4l2" = "disabled";
  };

  # Set once at the first install; never change (see CLAUDE.md).
  system.stateVersion = "26.11";
}
