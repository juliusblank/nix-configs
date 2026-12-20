/**
  Minimal headless NixOS base for always-on hosts (first user: placidity, roadmap #91).

  No desktop, no docs, no default packages. SSH with keys only, firewall on,
  Tailscale for access from outside, nix gc, a capped journal, no sleep.
*/
{
  lib,
  pkgs,
  ...
}:

{
  # --- Minimal system ---
  documentation.enable = false;
  environment.defaultPackages = [ ];
  programs.command-not-found.enable = false;
  services.xserver.enable = false;
  environment.systemPackages = with pkgs; [
    git
    htop
    ripgrep
    zellij
    # serenity's terminal; without its terminfo, less/systemctl fail over SSH.
    ghostty.terminfo
  ];

  # --- Nix ---
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      # Remote builds and deploys from serenity run as the admin user.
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

  # --- Users: only from the config, no passwords ---
  users.mutableUsers = false;
  # Key-only login; sudo for wheel without a password (there is none).
  security.sudo.wheelNeedsPassword = false;

  # --- SSH ---
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # --- Network ---
  networking = {
    firewall.enable = true;
    # Ethernet only; NetworkManager is not needed on a server.
    useDHCP = lib.mkDefault true;
    wireless.enable = false;
  };
  hardware.bluetooth.enable = false;

  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  # --- Always on ---
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  # --- Housekeeping ---
  services.journald.extraConfig = "SystemMaxUse=500M";
  services.fstrim.enable = true;

  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "de";
}
