/**
  Shared base of the Spotify players on a Raspberry Pi (wohnzimmer, kueche; roadmap #96):
  headless, SSH with keys only, small enough for an 8 GB card. Never build on the Pi.
  The host sets the board module, its name, the sound card and `system.stateVersion`.

  Does not import server-base.nix: that module sets journald options which NixOS 26.11
  removed (placidity is on 26.05), and its tools and Tailscale are not needed here.
*/
{
  modulesPath,
  nixos-raspberrypi,
  pkgs,
  ...
}:

{
  imports = [
    nixos-raspberrypi.nixosModules.sd-image
    ./soloist-player.nix
  ];
  # Rescue tools and extra file systems of the installer; too big for the 8 GB card.
  disabledModules = [ (modulesPath + "/profiles/base.nix") ];

  networking = {
    # Ethernet is always eth0, on the board or over USB (used in the firewall rule).
    usePredictableInterfaceNames = false;
    # IPv6 is up first; without IPv4 at its start, Soloist turns local discovery off for good
    # ("discovery is unavailable (error: 18)") and other accounts cannot find the player.
    dhcpcd.wait = "ipv4";
    # No self-assigned 169.254 address: it counts as "online" (cable without a router behind it).
    dhcpcd.extraConfig = "noipv4ll";
    # Evaluation only: Soloist listens on a TCP port that its docs do not name.
    firewall.trustedInterfaces = [
      "eth0"
      "wlan0"
    ];
    # Network name and password are only on the Pi, in /etc/wpa_supplicant/imperative.conf
    # (the repo is public). The cable wins when both are up.
    wireless = {
      enable = true;
      interfaces = [ "wlan0" ];
      allowAuxiliaryImperativeNetworks = true;
      extraConfig = "country=DE";
    };
  };

  # --- Small system (8 GB card) ---
  boot.loader.generic-extlinux-compatible.configurationLimit = 2;
  documentation.enable = false;
  environment = {
    defaultPackages = [ ];
    systemPackages = [
      pkgs.htop
      # Wi-Fi signal and rate
      pkgs.iw
      # serenity's terminal; without its terminfo, less/systemctl fail over SSH.
      pkgs.ghostty.terminfo
    ];
  };

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      # Deploys from serenity copy unsigned paths as the admin user.
      trusted-users = [
        "root"
        "@wheel"
      ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  services = {
    # Wi-Fi power save adds latency and drops; the player always has mains power.
    udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="net", KERNEL=="wlan0", RUN+="${pkgs.iw}/bin/iw dev wlan0 set power_save off"
    '';
    journald.settings.Journal.SystemMaxUse = "100M";
    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [ "jbl" ];
      };
    };
  };

  time.timeZone = "Europe/Berlin";

  # --- Users: only from the config, no passwords ---
  security.sudo.wheelNeedsPassword = false;
  users = {
    mutableUsers = false;
    users.jbl = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "audio"
        "pipewire"
      ];
      openssh.authorizedKeys.keys = [
        # serenity, served by the 1Password SSH agent (same key as for placidity).
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS dev@juliusblank.de"
      ];
    };
  };
}
