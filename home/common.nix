{
  config,
  pkgs,
  lib,
  ...
}:

let
  # Public keys only — used for `git log --show-signature` / ssh signing verification.
  # All three keys are tagged as `dev@juliusblank.de` so commits verify as me regardless
  # of which host (and therefore which 1Password-served key) actually signed them.
  # The work key is NOT listed here — it signs only commits under the work includeIf
  # paths on concinnity, verified via `custom.extraAllowedSigners` as julius.blank@taktile.com.
  personalAllowedSigners = ''
    dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS
    dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE8Ng7SWMM85bS8nqmHqUZkEvgvrgNc/cnRLUIQyYDr3
    dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqzDzUYBHkpAe0EURy0G91tZMiUcoZAO4qjmBy/fbRQ
  '';

  # GitHub handle used as the branch prefix for ticket worktrees:
  # `<handle>/<ticket>` instead of Claude Code's default `worktree-<ticket>`.
  # Read by the delivery plugins' worktree.sh (`git config delivery.branchPrefix`)
  # and, until zse calls that script, by zse (ZSE_BRANCH_USER).
  branchUser = "juliusblank";

in
{
  imports = [
    ./modules/extra-allowed-signers.nix
    ./modules/zellij.nix
  ];

  programs = {
    # --- Shell ---
    starship = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        add_newline = false;
        character = {
          success_symbol = "[❯](bold green)";
          error_symbol = "[❯](bold red)";
          vimcmd_symbol = "[](bold cyan)";
        };
      };
    };

    zsh = {
      enable = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
      plugins = [
        {
          name = "you-should-use";
          src = "${pkgs.zsh-you-should-use}/share/zsh/plugins/you-should-use";
        }
      ];
      completionInit = ''
        # Use cached compinit dump; full rescan only when dump is >24h old (~700ms → ~27ms).
        autoload -U compinit
        if [[ -f ~/.zcompdump(N.mh-24) ]]; then
          compinit -C
        else
          compinit
        fi
      '';
      initContent = ''
        # just >= 1.4x: `just --completions zsh` only emits a loader that runs
        # `just` at every shell start (fails where just is not on PATH, i.e.
        # outside the devshell). Generate the full clap completer at build
        # time instead; it calls just by its store path.
        source ${
          pkgs.runCommand "just-completions" { } ''
            JUST_COMPLETE=zsh ${pkgs.just}/bin/just > $out
          ''
        }

        # Argument completion for this repo's host recipes, which just's own
        # completer lacks (it completes recipe names only). Active only inside a
        # nix-configs checkout (git root has hosts/ + flake.nix); elsewhere it
        # falls back to just's completer.
        #   just deploy|build|diff|push-cache <TAB>  → host names from hosts/
        #   just deploy <host> <TAB>                → release, v* tags (newest
        #                                             first), origin branches
        _just_nixcfg() {
          local root
          root=$(git rev-parse --show-toplevel 2>/dev/null)
          if [[ -n $root && -d $root/hosts && -f $root/flake.nix ]]; then
            case ''${words[2]} in
              deploy|build|diff|push-cache)
                if (( CURRENT == 3 )); then
                  local -a hosts=( $root/hosts/*(/N:t) )
                  compadd -a hosts
                  return
                elif (( CURRENT == 4 )) && [[ ''${words[2]} == deploy ]]; then
                  local -a tags branches
                  tags=( ''${(f)"$(git -C $root tag --list 'v*' --sort=-v:refname)"} )
                  branches=( ''${(M)''${(f)"$(git -C $root branch -r --format='%(refname:short)')"}:#origin/*} )
                  branches=( ''${branches#origin/} )
                  _alternative \
                    'special:latest:((release\:"newest v* tag"))' \
                    'tags:release tag:compadd -V tags -a tags' \
                    'branches:branch:compadd -a branches'
                  return
                fi
                ;;
            esac
          fi
          _clap_dynamic_completer_just "$@"
        }
        compdef _just_nixcfg just

        # mkdir + cd in one step
        mcd() { mkdir -p "$1" && cd "$1" }

        # jj to leave insert mode (vi mode)
        bindkey jj vi-cmd-mode
      '';
      shellAliases = {
        ".." = "cd ..";
        "..." = "cd ../..";
        ll = "eza -la";
        ls = "eza";
        l = "eza -lhg --git --icons";
        la = "eza -lahg --git --icons";
        d1 = "eza --tree -L 1 -D";
        d2 = "eza --tree -L 2 -D";
        d3 = "eza --tree -L 3 -D";
        cat = "bat";
        wat = "bat --plain --wrap=never";
        df = "df -h";
        tree = "eza --tree";
        rz = "exec zsh";
        v = "$EDITOR";
        g = "git";
        gs = "git status";
        gd = "git diff";
        gc = "git commit";
        gp = "git push";
      };
    };

    # --- GitHub CLI (global; config + credential helper via home-manager) ---
    # Auth: run `gh auth login` once per machine — tokens live in Keychain / gh state,
    # not in this repo. `hosts` below are optional; omit to manage hosts.yml only via CLI.
    gh = {
      enable = true;
      settings.git_protocol = "ssh";
      # gh CLI extensions — home-manager symlinks each derivation's
      # bin/gh-<pname> into ~/.local/share/gh/extensions/<pname>/, so
      # `gh <name>` (e.g. `gh stack`) resolves without a manual install.
      extensions = [
        (import ../lib/gh-stack-bin.nix { inherit pkgs; } "0.1.0")
      ];
    };

    # --- Git (personal identity, always) ---
    git = {
      enable = true;
      signing = {
        # Signing key is set per-host (hosts/<name>/home.nix) — whichever key
        # the 1Password agent on that machine actually serves.
        signByDefault = true;
      };
      settings = {
        alias = {
          co = "checkout";
          cob = "checkout -b";
          st = "status -sb";
          dc = "diff --cached";
          ds = "diff --staged";
          ba = "branch -a";
          lg = "log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
          bdm = "!git branch --merged | grep -v '*' | xargs -n 1 git branch -d";
        };
        user.name = "Julius Blank";
        user.email = "dev@juliusblank.de";
        init.defaultBranch = "main";
        push.autoSetupRemote = true;
        pull.rebase = true;
        gpg.format = "ssh";
        gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
        delivery.branchPrefix = branchUser;
      };
    };

    # --- Neovim (shared; expand in-tree over time) ---
    neovim = {
      enable = true;
      # home-manager wraps this itself; must be *-unwrapped (has `.lua`) — not `pkgs.neovim`.
      package = pkgs.neovim-unwrapped;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      plugins = with pkgs.vimPlugins; [
        nvim-treesitter.withAllGrammars
        monokai-pro-nvim
      ];
      # 26.05 changed both defaults to false; nothing here needs Ruby or Python providers.
      withRuby = false;
      withPython3 = false;
      initLua = ''
        -- TODO: migrate full Neovim layout (plugins, LSP, keymaps) from dotfiles / work machine.
        vim.opt.number = true
        vim.opt.relativenumber = true
        vim.cmd.colorscheme("monokai-pro")
        -- nvim-treesitter's new API has no `configs.setup`; Neovim starts highlighting
        -- itself. pcall: buffers without a parser keep regex highlighting.
        vim.api.nvim_create_autocmd('FileType', {
          callback = function(args) pcall(vim.treesitter.start, args.buf) end,
        })
      '';
    };

    # --- Direnv (auto-activate devShells) ---
    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    # Let home-manager manage itself
    home-manager.enable = true;
  };

  home = {
    # Branch prefix for `zse -l ticket` worktrees (see `branchUser` above).
    # Override per-host in hosts/<name>/home.nix if a host uses a different
    # handle; unset to fall back to Claude's default.
    sessionVariables.ZSE_BRANCH_USER = branchUser;

    file = {
      # Maps signing keys to emails for local `git log --show-signature` verification.
      # Hosts may append via `custom.extraAllowedSigners` (see concinnity).
      ".ssh/allowed_signers".text =
        personalAllowedSigners
        + lib.optionalString (config.custom.extraAllowedSigners != "") (
          "\n" + config.custom.extraAllowedSigners
        );
    };

    # --- Core CLI tools (every machine gets these) ---
    packages = with pkgs; [
      lazygit
      ripgrep
      fd
      jq
      yq-go
      bat
      eza
      fzf
      htop
      curl
      wget
      tree
      direnv
      nix-direnv
      gnupg
    ];

    # Import GitHub's GPG signing key so git can verify squash-merge commits
    # GitHub signs commits it creates (squash merges via web UI) with this key
    activation.importGitHubGpgKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${pkgs.curl}/bin/curl -sf https://github.com/web-flow.gpg \
        | ${pkgs.gnupg}/bin/gpg --import 2>&1 \
        || echo "Warning: GitHub GPG key import failed — will retry on next deploy"
    '';

    # `/explore` as a user skill (SPEC row 82): every Claude session on both
    # hosts has it, not only sessions started in this repo. The skill picks
    # the store per run (docs/explorations/ of the repo, else a local folder).
    file.".claude/skills/explore".source = ./claude-skills/explore;

    # `/friction` as a user skill (SPEC row 83): the weekly triage of the
    # groups that `zse-friction` collects from all Claude transcripts.
    file.".claude/skills/friction".source = ./claude-skills/friction;

    stateVersion = "25.05";
  };
}
