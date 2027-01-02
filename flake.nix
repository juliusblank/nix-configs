{
  description = "juliusblank's multi-system nix configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    # NixOS hosts (placidity): the darwin branch is not tested for NixOS.
    nixpkgs-nixos.url = "github:NixOS/nixpkgs/nixos-26.05";

    # Raspberry Pi hosts (wohnzimmer, kueche; roadmap #96): vendor kernel, firmware, config.txt.
    # Commit of develop (nixos-26.11; main and the newest tag have 26.05). No `follows`, so that its
    # binary cache has the kernel.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/5f753f3672bf9d83c4180964d3ef9cc01af855ab";
    # Only single packages, never a whole system:
    # - `soloist` (wohnzimmer, kueche): builds expire after 90 days, and 26.11 is behind;
    # - `home-assistant` and `adaptive_lighting` (luminosity): 26.05 is below the security release 2026.12.2.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Declarative disk layout for the first install with nixos-anywhere (placidity).
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs-nixos";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-code.url = "github:sadjow/claude-code-nix";

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-aerospace = {
      url = "github:nikitabobko/homebrew-tap";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixpkgs-nixos,
      disko,
      nixos-raspberrypi,
      nix-darwin,
      home-manager,
      nix-homebrew,
      ...
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "aarch64-darwin" # Apple Silicon Macs
        "x86_64-linux" # Standard Linux
        "aarch64-linux" # Raspberry Pi
      ];
    in
    {
      # --- Dev Shell (used by `nix develop`) ---
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = import ./shell.nix { inherit pkgs; };
        }
      );

      # --- macOS (nix-darwin) hosts ---
      darwinConfigurations = {
        serenity = nix-darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          specialArgs = { inherit inputs self; };
          modules = [
            ./hosts/serenity/configuration.nix
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                users.jbl = import ./hosts/serenity/home.nix;
              };
            }
            nix-homebrew.darwinModules.nix-homebrew
            {
              nix-homebrew = {
                enable = true;
                enableRosetta = true;
                user = "jbl";
                autoMigrate = true;
                taps = {
                  "homebrew/homebrew-core" = inputs.homebrew-core;
                  "homebrew/homebrew-cask" = inputs.homebrew-cask;
                  "nikitabobko/homebrew-tap" = inputs.homebrew-aerospace;
                };
                mutableTaps = false;
              };
            }
          ];
        };

        concinnity = nix-darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          specialArgs = { inherit inputs self; };
          modules = [
            ./hosts/concinnity/configuration.nix
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                users."julius.blank" = import ./hosts/concinnity/home.nix;
              };
            }
            nix-homebrew.darwinModules.nix-homebrew
            {
              nix-homebrew = {
                enable = true;
                enableRosetta = true;
                user = "julius.blank";
                autoMigrate = true;
                taps = {
                  "homebrew/homebrew-core" = inputs.homebrew-core;
                  "homebrew/homebrew-cask" = inputs.homebrew-cask;
                  "nikitabobko/homebrew-tap" = inputs.homebrew-aerospace;
                };
                mutableTaps = false;
              };
            }
          ];
        };
      };

      # --- NixOS hosts ---
      nixosConfigurations = {
        # Mac mini 2014: always-on Claude Code host (roadmap #91, docs/usage/placidity.md).
        placidity = nixpkgs-nixos.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs self; };
          modules = [
            disko.nixosModules.disko
            ./hosts/placidity/configuration.nix
            # home-manager for the user `claude` only: zse (roadmap #95).
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                users.claude = import ./hosts/placidity/home.nix;
              };
            }
          ];
        };

        # Raspberry Pi 4: Spotify player, evaluation (roadmap #96, docs/explorations/spotipy.md).
        wohnzimmer = nixos-raspberrypi.lib.nixosSystem {
          specialArgs = { inherit inputs self nixos-raspberrypi; };
          # The Pi never builds, so it does not need the third-party cache.
          trustCaches = false;
          modules = [ ./hosts/wohnzimmer/configuration.nix ];
        };

        # Raspberry Pi Zero 2 W: second Spotify player, evaluation (roadmap #96).
        kueche = nixos-raspberrypi.lib.nixosSystem {
          specialArgs = { inherit inputs self nixos-raspberrypi; };
          trustCaches = false;
          modules = [ ./hosts/kueche/configuration.nix ];
        };

        # Raspberry Pi 4: Home Assistant for the lights (roadmap #97, docs/usage/luminosity.md).
        luminosity = nixpkgs-nixos.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit inputs self; };
          modules = [ ./hosts/luminosity/configuration.nix ];
        };

        # pi-moodpi = nixpkgs.lib.nixosSystem {
        #   system = "aarch64-linux";
        #   modules = [
        #     ./hosts/pi-moodpi/configuration.nix
        #     home-manager.nixosModules.home-manager
        #     {
        #       home-manager.useGlobalPkgs = true;
        #       home-manager.useUserPackages = true;
        #       home-manager.users.julius = import ./hosts/pi-moodpi/home.nix;
        #     }
        #     agenix.nixosModules.default
        #   ];
        # };
      };
    };
}
