{
  config,
  pkgs,
  lib,
  ...
}:

let
  # Work SSH signing — public key from 1Password → "github ssh key" (Employee vault).
  # `includes[].contents` uses the same shape as `git-config(5)` / HM `toGitINI` (camelCase keys).
  workGitIdentity = {
    user = {
      name = "Julius Blank";
      email = "julius.blank@taktile.com";
      signingKey = "key::ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAwfAJRp8a2KepH2l6HNikRiebYfO6/EYs7OX1eewUfm";
    };
    gpg.format = "ssh";
    commit.gpgSign = true;
  };

  # `yubikey-manager` whose `ykman` rings when it waits for a touch: it passes every call
  # to the real ykman and, when ykman prints "Touch your YubiKey…", plays the macOS
  # padlock sound and posts a notification. Helps when an agent runs `assume` / `login`
  # in a pane you are not looking at. Based on a script by Osama Akhtar in #claude-code
  # (Slack, C0A9JRTHHFZ). macOS may ask once to allow notifications from Script Editor.
  ykman = pkgs.symlinkJoin {
    name = "yubikey-manager-touch-notify";
    paths = [ pkgs.yubikey-manager ];
    postBuild = ''
      rm "$out/bin/ykman"
      cp ${pkgs.writeShellScript "ykman" ''
        sound=/System/Library/Frameworks/SecurityInterface.framework/Versions/A/Resources/unlock.aif
        ring() {
          /usr/bin/afplay "$sound" &>/dev/null &
          /usr/bin/osascript -e 'display notification "Touch your YubiKey" with title "YubiKey"' &>/dev/null &
        }
        # stderr passes through tee unchanged and unbuffered, so prompts without a
        # newline still show; a copy goes to the watcher.
        "${pkgs.yubikey-manager}/bin/ykman" "$@" 2> >(tee /dev/stderr | while IFS= read -r line; do
          [[ $line == "Touch your YubiKey"* ]] && ring
        done)
      ''} "$out/bin/ykman"
    '';
  };

  # Nix `ykman` must win over any Homebrew `ykman` (concinnity prepends brew to system PATH).
  ykmanBinPath = lib.makeBinPath [ ykman ];
in
{
  imports = [
    ../../home/common.nix
    ../../home/darwin.nix
    ../../home/modules/granted.nix
    ../../home/modules/aws-mcp.nix
    ../../home/modules/finicky.nix
    ../../home/modules/alerter.nix
  ];

  home = {
    username = "julius.blank";
    homeDirectory = "/Users/julius.blank";

    # --- 1Password SSH agent ---
    #
    # Controls which SSH keys the 1Password agent exposes to this machine.
    # Keys are referenced by item name + vault. The agent serves the private
    # key to SSH/git; only the item name is configured here (no secrets).
    #
    # Isolation model:
    #   - the work GitHub key → work GitHub access + work commit signing
    #   - the concinnity signing key → signs non-work commits
    #     (personal identity)
    #
    # Repos that should NOT be accessible from the work machine (DJ tooling,
    # purely private projects) should use a different SSH key that is not
    # listed here.
    file.".config/1password/ssh/agent.toml".text = ''
      # Work SSH key — used for cloning/pushing work GitHub repos and for signing
      # commits made under ~/github/taktile-org/, ~/github/jbl-taktile/ and ~/work/
      # (via workGitIdentity below).
      [[ssh-keys]]
      item = "github ssh key"
      vault = "Employee"

      # Personal signing key dedicated to this host — signs every non-work commit
      # authored as dev@juliusblank.de. Registered as a signing key on juliusblank's
      # GitHub account; private key never leaves 1Password.
      [[ssh-keys]]
      item = "concinnity signing key"
      vault = "Employee"
    '';

    packages = with pkgs; [
      ykman # yubikey-manager with touch notification (see let) — MFA prompt for aws-vault and granted
      aws-vault # AWS credential exec/login with 1Password Desktop backend
      granted # AWS credential manager (SSO, credential-process) — used via grassume
      uv # `uvx` — starts the MCP servers of the AWS Claude Code plugins
      # drawio-export: export a draw.io file next to itself. It is excluded from
      # the Claude Code sandbox (SPEC row 33): draw.io is an Electron app, and the
      # sandbox blocks the macOS services it needs. So the script itself keeps the
      # export where Claude can write anyway: the source must be in the current
      # git repo (or the current directory) or in the Claude temp dir, and the
      # output is the source path with the new extension, never a symlink.
      # draw.io comes from the Homebrew cask, not from nixpkgs.
      # Usage:  drawio-export [-f png|svg|pdf] [-s SCALE] FILE.drawio...
      (writeShellScriptBin "drawio-export" ''
        set -euo pipefail
        DRAWIO=/opt/homebrew/bin/drawio
        fmt=png scale=2
        usage() { echo "usage: drawio-export [-f png|svg|pdf] [-s SCALE] FILE.drawio..." >&2; exit 2; }
        while getopts f:s:h o; do
          case $o in
            f) case $OPTARG in png | svg | pdf) fmt=$OPTARG ;; *) usage ;; esac ;;
            s) [[ $OPTARG =~ ^[0-9]+([.][0-9]+)?$ ]] || usage; scale=$OPTARG ;;
            *) usage ;;
          esac
        done
        shift $((OPTIND - 1))
        (($#)) || usage
        [[ -x $DRAWIO ]] || { echo "drawio-export: $DRAWIO not found (Homebrew cask drawio)" >&2; exit 1; }
        root=$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)
        root=$(cd "$root" && pwd -P)
        tmp=$(cd "/private/tmp/claude-$(id -u)" 2>/dev/null && pwd -P || echo /nonexistent)
        rc=0
        for f in "$@"; do
          [[ -f $f ]] || { echo "drawio-export: no such file: $f" >&2; rc=1; continue; }
          src="$(cd "$(dirname "$f")" && pwd -P)/$(basename "$f")"
          case $src in
            "$root"/* | "$tmp"/*) ;;
            *) echo "drawio-export: refused, outside $root and $tmp: $src" >&2; rc=1; continue ;;
          esac
          out="''${src%.*}.$fmt"
          [[ -L $out ]] && { echo "drawio-export: refused, output is a symlink: $out" >&2; rc=1; continue; }
          if "$DRAWIO" -x -f "$fmt" -s "$scale" -o "$out" "$src" >/dev/null 2>&1; then
            echo "$out"
          else
            echo "drawio-export: draw.io failed on $src" >&2; rc=1
          fi
        done
        exit "$rc"
      '')
      # Diagrams in Claude Code (SPEC row 62): the `tktl-eng-render-diagram` skill
      # renders SVG / HTML to PNG in headless Chrome (CHROME_PATH below) and needs
      # node 22+. nixpkgs `chromium` is Linux-only. Chrome runs in the Claude
      # Code sandbox (tested). Also puts `node` on the global PATH (row 43).
      google-chrome
      nodejs_22
      # credential_process wrapper for granted — fetches IAM keys from 1Password,
      # calls GetSessionToken with YubiKey MFA, caches session in 1Password.
      # Usage:  credential_process = op-credential-process op://vault/item arn:aws:iam::…:mfa/user
      (writeShellScriptBin "op-credential-process" ''
        set -euo pipefail
        OP="${_1password-cli}/bin/op"
        YKMAN="${ykman}/bin/ykman"
        AWS="${awscli2}/bin/aws"
        JQ="${jq}/bin/jq"

        item="$1"
        mfa_serial="''${2:-}"

        # Without MFA serial, return raw IAM keys from 1Password.
        if [ -z "$mfa_serial" ]; then
          ak=$($OP read "''${item}/access_key_id")
          sk=$($OP read "''${item}/secret_access_key")
          printf '{"Version":1,"AccessKeyId":"%s","SecretAccessKey":"%s"}' "$ak" "$sk"
          exit 0
        fi

        # Derive vault and cache item name from the op:// URI.
        vault=$(echo "$item" | sed 's|op://\([^/]*\)/.*|\1|')
        item_name=$(echo "$item" | sed 's|op://[^/]*/||')
        cache_item="session-''${item_name}"

        # Helper: extract a field from op item JSON by label.
        _op_field() { echo "$1" | $JQ -r --arg l "$2" '.fields[] | select(.label==$l) | .value // empty'; }

        # Check 1Password cache: single op call, extract all fields with jq.
        cached=$($OP item get "$cache_item" --vault "$vault" --format json 2>/dev/null || true)
        if [ -n "$cached" ]; then
          expiration=$(_op_field "$cached" "Expiration")
          if [ -n "$expiration" ]; then
            exp_epoch=$(date -d "$expiration" "+%s" 2>/dev/null \
                     || date -jf "%Y-%m-%dT%H:%M:%S%z" "$expiration" "+%s" 2>/dev/null \
                     || echo 0)
            now_epoch=$(date "+%s")
            if [ "$now_epoch" -lt "$((exp_epoch - 300))" ]; then
              $JQ -n \
                --arg ak "$(_op_field "$cached" "AccessKeyId")" \
                --arg sk "$(_op_field "$cached" "SecretAccessKey")" \
                --arg st "$(_op_field "$cached" "SessionToken")" \
                --arg ex "$expiration" \
                '{Version:1,AccessKeyId:$ak,SecretAccessKey:$sk,SessionToken:$st,Expiration:$ex}'
              exit 0
            fi
          fi
        fi

        # Fetch raw IAM keys from 1Password (single call).
        raw=$($OP item get "$item_name" --vault "$vault" --format json)
        ak=$(_op_field "$raw" "access_key_id")
        sk=$(_op_field "$raw" "secret_access_key")

        # Generate TOTP from YubiKey.
        totp=$($YKMAN oath accounts code --single "$mfa_serial")

        # Call GetSessionToken with MFA.
        unset AWS_SESSION_TOKEN AWS_PROFILE AWS_DEFAULT_PROFILE AWS_CREDENTIAL_EXPIRATION 2>/dev/null || true
        session=$(AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" \
          $AWS sts get-session-token \
            --serial-number "$mfa_serial" \
            --token-code "$totp" \
            --output json)

        s_ak=$(echo "$session" | $JQ -r '.Credentials.AccessKeyId')
        s_sk=$(echo "$session" | $JQ -r '.Credentials.SecretAccessKey')
        s_st=$(echo "$session" | $JQ -r '.Credentials.SessionToken')
        s_ex=$(echo "$session" | $JQ -r '.Credentials.Expiration')

        # Cache in 1Password.
        if [ -n "$cached" ]; then
          $OP item edit "$cache_item" --vault "$vault" \
            "AccessKeyId[text]=$s_ak" "SecretAccessKey[password]=$s_sk" \
            "SessionToken[password]=$s_st" "Expiration[text]=$s_ex" >/dev/null
        else
          $OP item create --vault "$vault" --category "API Credential" \
            --title "$cache_item" \
            "AccessKeyId[text]=$s_ak" "SecretAccessKey[password]=$s_sk" \
            "SessionToken[password]=$s_st" "Expiration[text]=$s_ex" >/dev/null
        fi

        $JQ -n --arg ak "$s_ak" --arg sk "$s_sk" --arg st "$s_st" --arg ex "$s_ex" \
          '{Version:1,AccessKeyId:$ak,SecretAccessKey:$sk,SessionToken:$st,Expiration:$ex}'
      '')
    ];
  };

  programs = {
    # --- Git identity isolation ---
    #
    # Default identity (personal) comes from common.nix. Canonical clone for this
    # repo on both macOS hosts: ~/github/juliusblank/nix-configs — a sibling of the
    # work tree, so it never matches the includeIf rules below.
    #
    # Work repos:
    #   - ~/github/taktile-org/ — org-owned work repos (primary).
    #   - ~/github/jbl-taktile/ — personal-but-work-owned repos under the jbl-taktile
    #     GitHub user (e.g. the Claude Code plugin marketplace jbl-personal lives at
    #     ~/github/jbl-taktile/claude-skills). The owner is a work GitHub account, so
    #     commits must author + sign as work, same as taktile-org/*. The signing key
    #     (`workGitIdentity.user.signingKey`) is the same 1Password-served "github
    #     ssh key" already registered on the jbl-taktile GitHub account for auth; add
    #     it there a second time as a Signing key for GitHub to verify these commits.
    #   - ~/work/ — legacy path, kept so old checkouts keep working until moved.
    git = {
      includes = [
        {
          condition = "gitdir:~/github/taktile-org/";
          contents = workGitIdentity;
        }
        {
          condition = "gitdir:~/github/jbl-taktile/";
          contents = workGitIdentity;
        }
        {
          condition = "gitdir:~/work/";
          contents = workGitIdentity;
        }
      ];

      # Default signing key for commits on this host — a personal SSH key dedicated
      # to concinnity. Served by 1Password (`concinnity signing key` in Employee vault)
      # and registered as a signing key on juliusblank's GitHub account. The work key
      # from above still signs commits under ~/github/taktile-org/ and ~/work/ via
      # `workGitIdentity.user.signingKey`.
      signing.key = "key::ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqzDzUYBHkpAe0EURy0G91tZMiUcoZAO4qjmBy/fbRQ";

      # Trust the corporate root CA that Aikido Security's endpoint protection
      # uses to inspect outbound HTTPS. Required for git-over-HTTPS on this host;
      # SSH-only remotes are unaffected. Path is stable per Aikido's install layout.
      settings.http.sslCAInfo = "/Library/Application Support/AikidoSecurity/EndpointProtection/run/endpoint-protection-openssl-combined-ca.pem";
    };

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
        ];
      };
    };

    zsh = {
      # aws-vault 1Password Desktop backend.
      sessionVariables = {
        AWS_VAULT_BACKEND = "op-desktop";
        AWS_VAULT_PROMPT = "ykman";
        AWS_VAULT_OP_VAULT_ID = "7awg3jx7uqzj5z5q33tqx4iv7e";
        AWS_VAULT_OP_DESKTOP_ACCOUNT_ID = "CZFGJNG3BVFZRLCMXWTVVTBPZ4";
        # The render-diagram skill takes this binary first (SPEC row 62).
        CHROME_PATH = "${pkgs.google-chrome}/bin/google-chrome-stable";
      };

      # Shell functions: assume/login (aws-vault), grassume (granted).
      # bashcompinit: superuser.com/a/1740258 (CC BY-SA 4.0).
      initContent = lib.mkAfter ''
        autoload -U +X bashcompinit && bashcompinit

        # assume <profile>              — start an interactive subshell with
        #                                 the profile's credentials.
        # assume <profile> -- CMD ARGS… — run CMD under the profile and exit
        #                                 (used by `zse -a` to launch Zellij
        #                                 inside an aws-vault subshell).
        # assume PROFILE — export the profile's credentials into this shell
        # (SPEC row 63): no subshell, so a second `assume` switches the profile
        # in place. The credentials do not renew: at AWS_CREDENTIAL_EXPIRATION
        # (8 h, 2 h for on-call write) run `assume` again; while the MFA session
        # in 1Password is valid, no YubiKey touch. `assume PROFILE -- CMD` runs
        # CMD in `aws-vault exec` (renews; for long jobs).
        assume() {
        	if [ -z "$1" ]; then
        		echo "Usage: assume <profile> [-- CMD ARGS...]";
        		return 1;
        	fi;
        	local profile="$1" duration="8h" out
        	shift
        	[[ "$profile" == *on-call-engineer-write* ]] && duration="2h"
        	if [[ "''${1:-}" == "--" ]]; then
        		shift
        		env -u AWS_VAULT -u AWS_PROFILE -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN PATH="${ykmanBinPath}:$PATH" aws-vault exec "$profile" -d "$duration" -- "$@"
        		return
        	fi
        	out=$(env -u AWS_VAULT -u AWS_PROFILE -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN PATH="${ykmanBinPath}:$PATH" aws-vault export --format=export-env "$profile" -d "$duration") || return
        	unassume
        	eval "$out"
        	# Like `aws-vault exec`: the prompt (Starship aws module) shows it.
        	export AWS_VAULT="$profile"
        }

        # unassume — drop the credentials that `assume` exported.
        unassume() {
        	unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN \
        	      AWS_SESSION_EXPIRATION AWS_CREDENTIAL_EXPIRATION AWS_VAULT AWS_PROFILE \
        	      AWS_REGION AWS_DEFAULT_REGION
        }

        login() {
        	if [ -z "$1" ]; then
        		echo "Usage: login <profile>";
        		return 1;
        	fi;
        	local profile="$1" duration="8h"
        	[[ "$profile" == *on-call-engineer-write* ]] && duration="2h"
        	local url
        	url=$(PATH="${ykmanBinPath}:$PATH" aws-vault login "$profile" -d "$duration" -s)
        	local url_escaped=''${url//&/%26}
        	# Use the exact bundle path so LaunchServices does not resolve `Firefox`
        	# to a stale nix-store bundle retained by an older system generation.
        	# finalPackage, not pkgs.firefox: only home-manager's wrapper carries the
        	# profile location (MOZ_APP_DATA, see home/darwin.nix firefox.configPath).
        	open -a "${config.programs.firefox.finalPackage}/Applications/Firefox.app" "ext+container:name=''${profile}&url=''${url_escaped}"
        }

        # grassume: granted via assumego — for profiles using op-credential-process.
        grassume() {
        	if [ -z "$1" ]; then
        		echo "Usage: grassume <profile>";
        		return 1;
        	fi;
        	export GRANTED_ALIAS_CONFIGURED=true
        	local _out _ret flag v1 v2 v3 v4 v5 v6 _rest
        	_out=$(${pkgs.granted}/bin/assumego "$@")
        	_ret=$?
        	unset GRANTED_ALIAS_CONFIGURED
        	IFS=' ' read -r flag v1 v2 v3 v4 v5 v6 _rest <<< "$_out"
        	if [[ "$flag" == Granted@(A|De)sume ]]; then
        		unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN \
        		      AWS_PROFILE AWS_REGION AWS_DEFAULT_REGION \
        		      AWS_SESSION_EXPIRATION AWS_CREDENTIAL_EXPIRATION
        	fi
        	if [ "$flag" = "GrantedAssume" ]; then
        		[ "$v1" != "None" ] && export AWS_ACCESS_KEY_ID="$v1"
        		[ "$v2" != "None" ] && export AWS_SECRET_ACCESS_KEY="$v2"
        		[ "$v3" != "None" ] && export AWS_SESSION_TOKEN="$v3"
        		[ "$v4" != "None" ] && export AWS_PROFILE="$v4"
        		[ "$v5" != "None" ] && export AWS_REGION="$v5" AWS_DEFAULT_REGION="$v5"
        		[ "$v6" != "None" ] && export AWS_SESSION_EXPIRATION="$v6" AWS_CREDENTIAL_EXPIRATION="$v6"
        	fi
        	return $_ret
        }

        # Lazy completion: resolve profile names on first tab, not at shell init.
        _aws_profile_completions() {
        	reply=(''${(f)"$(${pkgs.awscli2}/bin/aws configure list-profiles 2>/dev/null)"})
        }
        compctl -K _aws_profile_completions assume login grassume

        # daily-tasks capture: `todo "…"` runs /todo headlessly against the local vault.
        # Repo: ~/github/jbl-taktile/daily-tasks. See its CLAUDE.md and spec/SPEC.md.
        # concinnity-only — the vault path is a work tree.
        todo() { (cd "$HOME/github/jbl-taktile/daily-tasks" && claude -p "/todo $*"); }
      '';
    };
  };

  custom = {
    # AWS MCP Server via mcp-proxy-for-aws: read profiles only (SPEC #59).
    # The activation registers it with Claude Code. One-time, local (not in
    # the repo): ~/.config/aws-mcp/credential-item (docs/usage/aws-mcp.md).
    awsMcp.enable = true;
    # AWS links → Firefox (a container per profile), the rest → Dia (#59).
    finicky.enable = true;
    # Persistent macOS alerts for zse-notify (pages, hibernation news; #79).
    alerter.enable = true;
    # zse background agent (#78): `zse agent tick` every 5 min, for `zse stats`
    # and the hibernation hook (#79).
    zse.agent.enable = true;

    # Granted config (Firefox browser, usage tips, etc.) — grassume uses granted.
    granted = {
      enable = true;
      assumeShellAlias = false;
    };

    # Work signing key for `git log --show-signature` (append to global allowed_signers from common.nix).
    extraAllowedSigners = ''
      julius.blank@taktile.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAwfAJRp8a2KepH2l6HNikRiebYfO6/EYs7OX1eewUfm
    '';
  };

  # Claude Code: skill marketplaces + plugins + sandbox allowlist.
  # Equivalent to:
  #   claude plugin marketplace add taktile-org/taktile-skills
  #   claude plugin marketplace add ~/github/jbl-taktile/claude-skills   (jbl-personal)
  #   claude plugin install tktl-eng-data tktl-eng-frontend
  #   claude plugin install tktl-eng-delivery tktl-general
  #   claude plugin disable ticket@jbl-personal review@jbl-personal project@jbl-personal
  #   claude plugin install aws-serverless@claude-plugins-official deploy-on-aws@claude-plugins-official
  #   edit ~/.claude/settings.json → the `sandbox` block below
  # Claude Code writes to settings.json at runtime (/config, /model), so home.file
  # (read-only symlink) won't work. Deep-merge only these keys each activation; all other
  # settings are preserved. The merge re-enables a declared plugin on every
  # activation: disable one here, not in Claude Code.
  #
  # After the merge, `claude-plugin-sync` brings the installed plugins in line with
  # the declared ones: it adds missing marketplaces, updates (in parallel) the
  # marketplaces that declared plugins come from, then
  # installs (or updates) every plugin declared `true` and uninstalls every
  # installed plugin declared `false`. Versions follow each marketplace's default
  # branch (no flake pin: taktile-skills is private, CI could not fetch it). It needs
  # network and GitHub access; a failure prints a warning and the deploy goes on.
  # Running sessions keep the old plugin until they restart.
  #
  # `jbl-personal` is a local directory marketplace: the claude-skills repo (work
  # GitHub account) must be cloned at ~/github/jbl-taktile/claude-skills, otherwise
  # Claude Code reports the marketplace as unavailable.
  #
  # `sandbox.excludedCommands`: run these tools outside the Claude Code sandbox.
  # - `gh`: TLS verification needs the macOS trust service (trustd), which the
  #   sandbox blocks by default — breaks Go-based tools like `gh` with an opaque
  #   `x509: OSStatus -26276` error.
  # - `git fetch` / `pull` / `push`: the remotes use SSH, and the sandbox lets only
  #   HTTP(S) out through its proxy (and can block the 1Password agent socket), so
  #   these fail even for an allowed host. This is the fallback the Claude Code
  #   sandbox docs give; their fix is HTTPS remotes (not tested yet). Unsandboxed,
  #   they can reach any host, and `git push` runs pre-push hooks unsandboxed. A
  #   `git fetch` inside a script (for example a plugin's `worktree.sh`) does not
  #   match and stays sandboxed.
  # - `open`: macOS `open` hands a file or URL to LaunchServices, which the
  #   sandbox blocks; review-plus opens its diagram PNG with it.
  # - `drawio-export`: draw.io (Electron) cannot run in the sandbox; the script
  #   keeps the export inside the repo or the Claude temp dir (see packages).
  # - `dig`: it sends raw DNS packets, and the sandbox lets traffic out only
  #   through its HTTP proxy. It only reads DNS.
  # The excluded commands still go through Claude Code's normal permission
  # prompt — they just skip the sandbox wrapper. `aws` is not excluded: AWS work
  # goes through the AWS MCP server (read-only), and an `aws` command runs in the
  # sandbox. An exclusion matches only the start of the command: `cd x && gh …`
  # runs in the sandbox.
  #
  # `sandbox.allowUnsandboxedCommands = false` (strict mode): Claude cannot retry a
  # blocked command outside the sandbox (`dangerouslyDisableSandbox`). A command
  # the sandbox blocks fails; the fix is a grant here. Grants (SPEC row 33, from a
  # scan of the bypasses in the transcripts):
  # - `filesystem.allowWrite`: the caches of prek (pre-commit hook on
  #   `git commit`), zse, gh (run logs) and review-plus, the state of zse and
  #   review-plus (the review log of the improver), the local store of
  #   `/explore` (row 82), and the Claude temp dir of other sessions
  #   (`/tmp/claude-<uid>`).
  # - `network.allowUnixSockets`: the 1Password SSH agent (git over SSH from a
  #   script or a compound command; 1Password asks to approve each use), the
  #   1Password desktop socket (`aws-vault` with the `op-desktop` backend; 1Password
  #   asks to approve the app), and the Nix daemon (`nix develop`, `nix shell`,
  #   `just check`; builds into the store, no writes to other files).
  # - `network.allowedDomains`: the hosts `gh run view --log` downloads logs from,
  #   and the OpenTofu registry (`tofu init`).
  home.activation.claudePlugins =
    let
      /**
        Claude Code status line (SPEC row 75): the AWS profile that zse gave the
        session (name, role, account ID, region when not the home region), then
        the session's memory, CPU and MCP servers from the zse agent's last
        sample (#78 part 1b). Read-only; logic and tests in
        home/modules/zse-statusline.sh and zse_statusline_test.sh.
      */
      statusLine = pkgs.writeShellScript "zse-statusline" ''
        export ZSE_JQ=${pkgs.jq}/bin/jq
        exec ${pkgs.bash}/bin/bash ${../../home/modules/zse-statusline.sh} "$@"
      '';
      pluginSettings = pkgs.writeText "claude-plugin-settings.json" (
        builtins.toJSON {
          statusLine = {
            type = "command";
            command = "${statusLine}";
          };
          extraKnownMarketplaces = {
            taktile-skills.source = {
              source = "github";
              repo = "taktile-org/taktile-skills";
            };
            jbl-personal.source = {
              source = "directory";
              path = "${config.home.homeDirectory}/github/jbl-taktile/claude-skills";
            };
          };
          enabledPlugins = {
            "tktl-eng-data@taktile-skills" = true;
            # Off: since 0.19.0 its hooks run `node …/decide-ui.mjs` on every
            # turn; they failed with exit 127 while `node` was not on the PATH
            # (SPEC roadmap #43). `nodejs_22` is there now (row 62); it stays
            # off by choice. Turn on again for decide-ui work.
            "tktl-eng-frontend@taktile-skills" = false;
            # The same plugin from claude.ai's org plugin sync (`@synced`,
            # ~/.claude/plugins/synced): not in installed_plugins.json, so the
            # sync loop below leaves it alone; `false` here disables it.
            "tktl-eng-frontend@synced" = false;
            "tktl-eng-delivery@taktile-skills" = true;
            "tktl-general@taktile-skills" = true;
            # Moved to tktl-eng-delivery (taktile-org/taktile-skills#344). `false`,
            # not removed: the merge keeps keys it does not declare, so a removed
            # entry would stay enabled in settings.json.
            "ticket@jbl-personal" = false;
            "review@jbl-personal" = false;
            "project@jbl-personal" = false;
            # A local wrapper around tktl-eng-delivery:review, under test
            # (SPEC roadmap #48); the zse review layout sends its command.
            "review-plus@jbl-personal" = true;
            "aws-serverless@claude-plugins-official" = true;
            "deploy-on-aws@claude-plugins-official" = true;
          };
          # The local store of /explore (SPEC row 82): Claude's file tools may
          # edit there without a prompt. `jq *` replaces arrays: this is the only
          # entry, keep it complete here.
          permissions.additionalDirectories = [ "~/.config/zse/explorations" ];
          sandbox = {
            allowUnsandboxedCommands = false;
            excludedCommands = [
              "gh"
              "git fetch *"
              "git pull *"
              "git push *"
              # `git worktree add` checks out the repo's `.mcp.json`, which the
              # sandbox does not let a command write (review sessions in
              # a work repo: the first attempt failed, Claude retried
              # unsandboxed after a prompt). Local writes inside the repo only.
              "git worktree *"
              "open *"
              "dig *"
              "drawio-export *"
            ];
            filesystem.allowWrite = [
              "~/.cache/prek"
              "~/.cache/zse"
              "~/.local/state/zse"
              "~/.cache/gh"
              "~/.cache/review-plus"
              "~/.local/state/review-plus"
              # The local store of /explore (SPEC row 82).
              "~/.config/zse/explorations"
              "/private/tmp/claude-502"
            ];
            network.allowUnixSockets = [
              "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
              "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/s.sock"
              "/nix/var/nix/daemon-socket/socket"
            ];
            network.allowedDomains = [
              "results-receiver.actions.githubusercontent.com"
              "productionresultssa1.blob.core.windows.net"
              "registry.opentofu.org"
            ];
          };
        }
      );

      /**
        Syncs the installed Claude Code plugins with a declared settings file:
        adds missing marketplaces, updates the ones in use, installs / updates enabled plugins,
        uninstalls disabled ones. Never fails; prints a warning per failed step.
      */
      pluginSync = pkgs.writeShellScript "claude-plugin-sync" ''
        set -u
        declared="$1"
        # Activation runs with a minimal PATH. Claude Code needs git to refresh
        # marketplaces and for git-subdir plugins; /usr/bin has the ssh that
        # reaches the 1Password agent for the private taktile-skills clone.
        export PATH="${pkgs.git}/bin:/usr/bin:/bin:$PATH"
        jq=${pkgs.jq}/bin/jq
        state="$HOME/.claude/plugins"
        # `claude plugin` can exit 0 after a partial failure ("✘ Updated 4
        # marketplaces, but not all"): treat a ✘ line as a failure too, and show
        # the last lines of the output with the warning. `T` sets the timeout (s).
        cli() {
          out=$(${pkgs.coreutils}/bin/timeout "''${T:-180}" ${pkgs.claude-code}/bin/claude plugin "$@" </dev/null 2>&1)
          rc=$?
          case $out in *✘*) rc=1 ;; esac
          [ "$rc" -eq 0 ] || printf '%s\n' "$out" | tail -n 2 | sed 's/^/  /' >&2
          return "$rc"
        }
        warn() { echo "claude-plugin-sync: warning: $*" >&2; }

        # Marketplaces: add the declared ones that Claude Code does not know yet.
        "$jq" -r '.extraKnownMarketplaces | to_entries[]
          | "\(.key)\t\(.value.source.repo // .value.source.path)"' "$declared" |
          while IFS="$(printf '\t')" read -r name src; do
            known=$("$jq" -r --arg n "$name" 'has($n)' "$state/known_marketplaces.json" 2>/dev/null || echo false)
            [ "$known" = true ] || cli marketplace add "$src" || warn "marketplace add $name ($src) failed"
          done
        # Update only the marketplaces that declared plugins come from, each by
        # name and in parallel. The unnamed `marketplace update` also refreshes
        # the built-in directory, which can hang until the timeout stops it.
        for m in $("$jq" -r '.enabledPlugins | to_entries[] | select(.value) | .key | select(contains("@"))
            | split("@")[1] | select(. != "synced")' "$declared" | sort -u); do
          (T=90 cli marketplace update "$m" || warn "marketplace update $m failed") &
        done
        wait

        # Plugins: true → install or update, false → uninstall if installed.
        "$jq" -r '.enabledPlugins | to_entries[] | "\(.key) \(.value)"' "$declared" |
          while read -r plugin enabled; do
            have=$("$jq" -r --arg p "$plugin" '[.plugins[$p][]? | select(.scope == "user")] | length > 0' "$state/installed_plugins.json" 2>/dev/null || echo false)
            if [ "$enabled" = true ]; then
              if [ "$have" = true ]; then
                cli update "$plugin" || warn "update $plugin failed"
              else
                cli install "$plugin" || warn "install $plugin failed"
              fi
            elif [ "$have" = true ]; then
              cli uninstall "$plugin" || warn "uninstall $plugin failed"
            fi
          done
      '';
    in
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      settings="$HOME/.claude/settings.json"
      mkdir -p "$HOME/.claude"
      [ -s "$settings" ] || echo '{}' > "$settings"
      tmp=$(mktemp)
      ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$settings" ${pluginSettings} > "$tmp"
      cat "$tmp" > "$settings" && rm "$tmp"
      ${pluginSync} ${pluginSettings} || true
    '';

  # ~/.aws/config is manually managed on concinnity — generated by a
  # work GitHub workflow, then copied into place.
  # Do not enable custom.aws here; it overwrites the file on every activation.
  # See docs/SPEC.md #22.
}
