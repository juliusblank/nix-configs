{ config, pkgs, ... }:

let
  # The 1Password entry name is the single source of truth — the AWS CLI
  # profile name and op:// references are both derived from it.
  # TODO: replace credentialProcess with `op-credential-process` once SSO is configured.
  opVault = "infrastructure";
  opEntry = "personal-nix-configs-infra";

  credProcess = pkgs.writeShellScript "aws-creds-${opEntry}" ''
    set -euo pipefail

    op=${pkgs._1password-cli}/bin/op

    read_or_die() {
      local ref=$1
      local result
      if ! result=$("$op" read "$ref" 2>&1); then
        echo "aws-creds-${opEntry}: failed to read $ref from 1Password" >&2
        echo "Make sure 1Password is unlocked and '${opEntry}' exists in the ${opVault} vault." >&2
        exit 1
      fi
      printf '%s' "$result"
    }

    id=$(read_or_die 'op://${opVault}/${opEntry}/access_key_id')
    secret=$(read_or_die 'op://${opVault}/${opEntry}/secret_access_key')

    exec ${pkgs.jq}/bin/jq -cn \
      --arg id "$id" \
      --arg secret "$secret" \
      '{"Version":1,"AccessKeyId":$id,"SecretAccessKey":$secret}'
  '';
in
{
  imports = [
    ../../home/common.nix
    ../../home/darwin.nix
    ../../home/modules/granted.nix
    ../../home/modules/aws.nix
    ../../home/modules/harmonic-dj.nix
    ../../home/modules/backup.nix
    ../../home/modules/archidekt-mcp.nix
  ];

  home = {
    username = "jbl";
    homeDirectory = "/Users/jbl";
    # 1Password SSH agent — which keys to expose on this machine
    file.".config/1password/ssh/agent.toml".text = ''
      # All SSH keys from the Private vault (includes the personal "serenity" key)
      [[ssh-keys]]
      vault = "Private"

      # Claude Code signing key
      [[ssh-keys]]
      item = "Claude github SSH key"
      vault = "github_nix-configs"
    '';
  };

  programs = {
    # Firefox with container tabs for multi-account AWS console access.
    # multi-account-containers: named containers per AWS account.
    # open-url-in-container: handles ext+container: protocol from `login` function.
    # granted: Granted AWS extension for console session management.
    firefox = {
      enable = true;
      profiles.default = {
        isDefault = true;
        extensions.packages = with pkgs.nur.repos.rycee.firefox-addons; [
          multi-account-containers
          open-url-in-container
          onepassword-password-manager
        ];
      };
    };

    # Chrome extensions via External Extensions JSON files (the app is a Homebrew cask).
    # Chrome asks once on its next start before it enables a new extension.
    google-chrome = {
      enable = true;
      package = null;
      extensions = [
        { id = "fcoeoabgfenejglbffodgkkbkcdhcgfn"; } # Claude in Chrome (Claude Code /chrome)
      ];
    };

    # Default signing key for commits on this host — personal SSH key served by the
    # 1Password agent (Private vault). Matches the first entry in `personalAllowedSigners`.
    git.signing.key = "key::ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS";

    # Volumio player in the living room (Raspberry Pi 4 + Allo DigiOne). Reached via
    # mDNS: the Fritz!Box DNS also keeps a stale DHCP lease for the same name.
    # Key auth via the 1Password agent (IdentityAgent from home/darwin.nix).
    ssh.settings.volumio = {
      HostName = "wohnzimmer-soundbox.local";
      User = "volumio";
    };
  };

  custom = {
    # Granted for AWS credential management
    granted.enable = true;

    # Harmonic DJ, evaluation phase (roadmap #32; docs/harmonic-dj.md)
    harmonicDj.enable = true;

    # Archidekt MCP server in Claude Desktop (roadmap #74; docs/usage/archidekt-mcp.md)
    archidektMcp.enable = true;

    # Restic S3 backup in groups — one snapshot series per group (`just backup [group…]`)
    backup = {
      enable = true;
      # Manual backups (`just backup`) until scheduled runs can get secrets while the
      # Mac is locked — op read / credential_process need an unlocked 1Password.
      automatic = false;
      bucket = "juliusblank-backups";
      sets =
        let
          home = config.home.homeDirectory;
          # rekordbox: library (master.db, analysis), settings, preferences;
          # Harmonic DJ: library DB + Mixes, settings (docs/harmonic-dj.md → Backup handoff)
          djApps = [
            "${home}/Library/Pioneer/rekordbox"
            "${home}/Library/Application Support/Pioneer"
            "${home}/Library/Preferences/com.pioneerdj.rekordboxdj.plist"
            "${home}/Library/Preferences/com.pioneerdj.FwDownloader.plist"
            "${home}/Library/APU Harmonic DJ"
            "${home}/Library/Application Support/APU Harmonic DJ"
          ];
          # The Harmonic DJ AUv3 inside a DAW is not covered (different process)
          djInhibit = [
            "rekordbox"
            "djay Pro AI"
            "APU Harmonic DJ"
          ];
        in
        {
          # rekordbox's music (incl. the import inbox ~/Music/Library/_Inbox) with the apps'
          # data: small and quick, run before every rekordbox import (storage-migration
          # inbox workflow, mandatory backup step). master.db points at the tracks by
          # absolute path, so library and track files belong in one snapshot.
          dj = {
            paths = [
              "${home}/Music/Library"
              "${home}/Music/rekordbox"
            ]
            ++ djApps;
            inhibitApps = djInhibit;
          };
          # All of ~/Music (Library, Recordings, Productions, Archive, Music) with the apps'
          # data: one complete restore point; overlaps dj on purpose (deduplicated, no extra
          # upload), so the Library stays covered even when dj is not run.
          music = {
            paths = [ "${home}/Music" ] ++ djApps;
            inhibitApps = djInhibit;
          };
          # Bitwig projects, rekordbox exports, loose images (Photos library excluded below).
          # Desktop, Downloads and ~/github are not backed up.
          documents.paths = [
            "${config.home.homeDirectory}/Documents"
            "${config.home.homeDirectory}/Pictures"
          ];
        };
      excludes = [
        # iCloud Photos holds the originals (Optimize Mac Storage); plain-file archive
        # of the photos is explored in docs/explorations (photo-archive)
        "${config.home.homeDirectory}/Pictures/Photos Library.photoslibrary"
        ".DS_Store"
        "node_modules"
        ".git"
        "*.tmp"
        "*.pyc"
        "__pycache__"
      ];
    };

    # AWS CLI profiles
    aws = {
      enable = true;
      profiles = [
        {
          name = opEntry;
          credentialProcess = "${credProcess}";
        }
      ];
    };
  };
}
