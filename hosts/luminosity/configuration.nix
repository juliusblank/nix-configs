/**
  luminosity — Raspberry Pi 4 as a Home Assistant host for the lights (roadmap #97,
  exploration docs/explorations/home-lighting.md). Headless, Ethernet, in the small room.
  Install and day-to-day use: docs/usage/luminosity.md.
*/
{ modulesPath, ... }:

{
  imports = [
    # Generic aarch64 SD image; it has the boot files for the Pi 4.
    (modulesPath + "/installer/sd-card/sd-image-aarch64.nix")
    ../../nixos/modules/server-base.nix
    ../../nixos/modules/home-assistant.nix
  ];
  # Rescue tools and extra file systems (ZFS) of the installer; not needed here.
  disabledModules = [ (modulesPath + "/profiles/base.nix") ];

  networking.hostName = "luminosity";
  # Keep old generations few: /boot is on the root partition of the SD card.
  boot.loader.generic-extlinux-compatible.configurationLimit = 5;

  # The system is built on serenity (OrbStack), never on the Pi.
  custom.homeAssistant.enable = true;

  users.users.jbl = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      # serenity, served by the 1Password SSH agent (same key as for placidity).
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS dev@juliusblank.de"
    ];
  };
  services.openssh.settings.AllowUsers = [ "jbl" ];

  # Set once at the first install; never change (see CLAUDE.md).
  system.stateVersion = "26.05";
}
