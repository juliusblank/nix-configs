/**
  placidity — home-manager for the user `claude` only (roadmap #95): zse, so that
  personal Claude sessions keep running in Zellij while serenity sleeps.

  Not home/common.nix: that file signs through 1Password, sets the Mac paths and
  loads the work config. `jbl` stays without home-manager (#91).

  Way in: `ssh jbl@placidity`, then `sudo -iu claude`, then `zse`.
*/
{
  pkgs,
  ...
}:

let
  # Repo clones: /srv/claude/github/<owner>/<repo>, so zse's <owner>/<repo>
  # paths work. The Remote Control server keeps starting in /srv/claude.
  githubDir = "/srv/claude/github";

  # Created by hand on placidity, never leaves it; registered on GitHub as a
  # signing key (public half in home/personal-allowed-signers.nix).
  signingKey = "/var/lib/claude/.ssh/id_ed25519_signing";
in
{
  imports = [ ../../home/modules/zellij.nix ];

  programs = {
    zsh = {
      enable = true;
      # The zse prelude comes from zellij.nix (programs.zsh.initContent).
      history = {
        size = 50000;
        save = 50000;
      };
    };

    fzf = {
      enable = true;
      enableZshIntegration = true;
    };

    git = {
      enable = true;
      signing = {
        format = "ssh";
        key = signingKey;
        signByDefault = true;
      };
      settings = {
        user.name = "Julius Blank";
        user.email = "dev@juliusblank.de";
        init.defaultBranch = "main";
        push.autoSetupRemote = true;
        pull.rebase = true;
        gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
        # HTTPS with the gh token (`gh auth login` once); no SSH key for GitHub.
        credential."https://github.com".helper = "!${pkgs.gh}/bin/gh auth git-credential";
        delivery.branchPrefix = "juliusblank";
      };
    };
  };

  home = {
    stateVersion = "26.05";

    sessionVariables = {
      ZSE_GITHUB_DIR = githubDir;
      ZSE_BRANCH_USER = "juliusblank";
    };

    file.".ssh/allowed_signers".text = import ../../home/personal-allowed-signers.nix;

    # claude, git, gh, jq, rg and fd come from services.claude-remote
    # (extraPackages); zellij and tig from zellij.nix. perl: shasum for zse;
    # procps: the `ps` zse expects.
    packages = with pkgs; [
      perl
      procps
    ];
  };
}
